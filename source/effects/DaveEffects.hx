package effects;

import flixel.FlxSprite;
import flixel.system.FlxAssets.FlxShader;

using StringTools;

/**
	Dave & Bambi style background effects (Phase 3.4), on any stage object or character:
	- glitch:  the wavy "3D background" warp (D&B GlitchEffect; what mods call addGlitchEffect)
	- pulse:   the colour-scrambling corruption (D&B PulseEffect)
	- distort: a glitchy dark outline (D&B DistortBGEffect)
	All three can be on one picture at once (one combined shader). The formulas are the D&B ones,
	so values from D&B / Psych mods (amount 0.1, speed 2, frequency 2–9) look the same.

	Low-end mode skips the shader and uses a cheap stand-in: the picture sways (glitch / distort)
	and its colours shift (pulse).
**/
class DaveShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header
		uniform float uTime;
		uniform float gAmp;
		uniform float gSpeed;
		uniform float gFreq;
		uniform float dAmp;
		uniform float dSpeed;
		uniform float dFreq;
		uniform float pAmp;
		uniform float pSpeed;
		uniform float pFreq;

		uniform vec4 uFrame; // the frame place in its picture (left, top, right, bottom)

		// The waves are worked out on the whole picture like D&B does; reading is kept inside the current
		// frame, so spritesheets never show their neighbouring frames
		bool inFrame(vec2 p) { return p.x >= uFrame.x && p.x <= uFrame.z && p.y >= uFrame.y && p.y <= uFrame.w; }

		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			if (gAmp != 0.0)
			{
				// D&B GlitchShader
				float ox = sin(uv.y * gFreq + uTime * gSpeed) * (gAmp / uv.x * uv.y);
				float oy = sin(uv.x * gFreq - uTime * gSpeed) * (gAmp / uv.y * uv.x);
				uv = clamp(vec2(uv.x + ox, uv.y + oy), uFrame.xy, uFrame.zw);
			}
			vec4 col = flixel_texture2D(bitmap, uv);
			if (dAmp != 0.0)
			{
				// D&B DistortBGShader: a warped copy added as a black outline
				float dx = sin(uv.x * dFreq + uTime * dSpeed) * (dAmp / uv.x * uv.y);
				float dy = sin(uv.y * dFreq - uTime * dSpeed) * dAmp;
				vec2 d = vec2(uv.x + dx, uv.y + dy);
				if (inFrame(d))
				{
					vec4 o = flixel_texture2D(bitmap, d);
					col = vec4(col.rgb, min(1.0, col.a + o.a));
				}
			}
			if (pAmp != 0.0)
			{
				// D&B PulseShader
				float offX = sin(col.y * pFreq + uTime * pSpeed);
				float offY = sin(col.x * (pFreq * 2.0) - (uTime / 2.0) * pSpeed);
				float offZ = sin(col.z * (pFreq / 2.0) + (uTime / 3.0) * pSpeed);
				vec4 p = col;
				p.x = mix(p.x, sin(p.x / 2.0 * p.y + (5.0 * offX) * p.z), pAmp);
				p.y = mix(p.y, sin(p.y / 3.0 * p.z + (2.0 * offZ) - p.x), pAmp);
				p.z = mix(p.z, sin(p.z / 6.0 * (p.x * offY) - (50.0 * offZ) * (p.z * offX)), pAmp);
				col = vec4(p.xyz, col.a);
			}
			gl_FragColor = col;
		}')
	public function new()
	{
		super();
		uTime.value = [0];
		uFrame.value = [0, 0, 1, 1];
		for (u in [gAmp, gSpeed, gFreq, dAmp, dSpeed, dFreq, pAmp, pSpeed, pFreq])
			u.value = [0];
	}
}

/** One effect type's current values. **/
class FxValues
{
	public var amount:Float = 0;
	public var speed:Float = 2;
	public var frequency:Float = 2;

	public function new(amount:Float = 0, speed:Float = 2, frequency:Float = 2)
	{
		this.amount = amount;
		this.speed = speed;
		this.frequency = frequency;
	}

	public function copy():FxValues
		return new FxValues(amount, speed, frequency);
}

/** A change of one effect over song time (seekable, like trigger moves). **/
typedef FxRamp =
{
	type:String,
	start:Float,
	dur:Float,
	ease:Float->Float,
	from:Null<Float>,
	to:Float,
	speed:Null<Float>,
	frequency:Null<Float>
}

/** The effects on one sprite. **/
class SpriteFx
{
	public var spr:FlxSprite;
	public var shader:DaveShader = null;
	public var base:Map<String, FxValues> = new Map();
	public var cur:Map<String, FxValues> = new Map();
	public var ramps:Array<FxRamp> = [];
	// low-end stand-in: how far the sprite is moved right now
	var lowX:Float = 0;
	var lowY:Float = 0;
	var lowColour:Bool = false;

	public function new(spr:FlxSprite)
		this.spr = spr;

	public function reset():Void
	{
		ramps = [];
		cur = new Map();
		for (k in base.keys())
			cur.set(k, base.get(k).copy());
	}

	public function get(type:String):FxValues
	{
		var v = cur.get(type);
		if (v == null)
		{
			var b = base.get(type);
			v = b != null ? b.copy() : new FxValues(0, DaveEffects.DEFAULTS.get(type)[1], DaveEffects.DEFAULTS.get(type)[2]);
			cur.set(type, v);
		}
		return v;
	}

	public function active():Bool
	{
		for (v in cur)
			if (v.amount != 0)
				return true;
		return ramps.length > 0;
	}

	/** Push the values to the shader (or the low-end stand-in). **/
	public function apply(time:Float, lowEnd:Bool):Void
	{
		var g = get("glitch"), d = get("distort"), p = get("pulse");
		var any = g.amount != 0 || d.amount != 0 || p.amount != 0;
		if (lowEnd)
		{
			if (shader != null && spr.shader == shader)
				spr.shader = null;
			// sway for the warps, colour shift for the pulse
			var nx = 0.0, ny = 0.0;
			if (g.amount != 0)
			{
				nx += Math.sin(time * g.speed) * g.amount * 120;
				ny += Math.cos(time * g.speed * 0.8) * g.amount * 60;
			}
			if (d.amount != 0)
				nx += Math.sin(time * d.speed * 3) * d.amount * 40;
			spr.x += nx - lowX;
			spr.y += ny - lowY;
			lowX = nx;
			lowY = ny;
			if (p.amount != 0 || lowColour)
			{
				var a = p.amount * 120;
				var ct = spr.colorTransform;
				spr.setColorTransform(ct.redMultiplier, ct.greenMultiplier, ct.blueMultiplier, ct.alphaMultiplier,
					Std.int(Math.sin(time * p.speed) * a), Std.int(Math.sin(time * p.speed + 2) * a), Std.int(Math.sin(time * p.speed + 4) * a), 0);
				lowColour = p.amount != 0;
			}
			return;
		}
		if (lowX != 0 || lowY != 0)
		{
			spr.x -= lowX;
			spr.y -= lowY;
			lowX = lowY = 0;
		}
		if (!any)
		{
			if (shader != null && spr.shader == shader)
				spr.shader = null;
			return;
		}
		if (shader == null)
			shader = new DaveShader();
		if (spr.shader != shader)
			spr.shader = shader;
		shader.uTime.value[0] = time;
		if (spr.frame != null && spr.frame.uv != null)
		{
			var r = spr.frame.uv;
			shader.uFrame.value = [r.x, r.y, r.width, r.height];
		}
		shader.gAmp.value[0] = g.amount;
		shader.gSpeed.value[0] = g.speed;
		shader.gFreq.value[0] = g.frequency;
		shader.dAmp.value[0] = d.amount;
		shader.dSpeed.value[0] = d.speed;
		shader.dFreq.value[0] = d.frequency;
		shader.pAmp.value[0] = p.amount;
		shader.pSpeed.value[0] = p.speed;
		shader.pFreq.value[0] = p.frequency;
	}

	/** The sprite was put back where it started (triggers reset): the stand-in's move is gone with it. **/
	public function dropLowEnd():Void
		lowX = lowY = 0;

	/** Undo the low-end stand-in's move (before the sprite is put back or saved). **/
	public function clearLowEnd():Void
	{
		spr.x -= lowX;
		spr.y -= lowY;
		lowX = lowY = 0;
	}
}

/**
	Keeps every sprite's effects running: the stage file's effects, and "Stage Effect" triggers that change
	them over song time. Used by songs, the chart editor's preview and the stage editor.
**/
class DaveEffects
{
	public static var TYPES = ["glitch", "pulse", "distort"];
	public static var NAMES = ["Glitch wave", "Pulse", "Distort outline"];

	/** Default amount, speed, frequency per type (the D&B values). **/
	public static var DEFAULTS:Map<String, Array<Float>> = ["glitch" => [0.1, 2, 2], "pulse" => [0.5, 2, 5], "distort" => [0.03, 2, 10]];

	public var lowEnd:Bool = false;
	var fx:Array<SpriteFx> = [];
	var clock:Float = 0;

	public function new(lowEnd:Bool = false)
		this.lowEnd = lowEnd;

	public static function typeOf(s:String):String
	{
		var t = s == null ? "" : s.trim().toLowerCase();
		return switch (t)
		{
			case "glitch" | "wave" | "warp" | "3d": "glitch";
			case "pulse" | "colour" | "color" | "scramble": "pulse";
			case "distort" | "outline": "distort";
			default: null;
		};
	}

	public function of(spr:FlxSprite, make:Bool = true):SpriteFx
	{
		for (f in fx)
			if (f.spr == spr)
				return f;
		if (!make)
			return null;
		var f = new SpriteFx(spr);
		fx.push(f);
		return f;
	}

	/**
		The effects saved on a stage object / character slot: "effects": [{"type": "glitch", "amount": 0.1,
		"speed": 2, "frequency": 6}, …]. Replaces what the sprite had from its data before.
	**/
	public function setFromData(spr:FlxSprite, data:Dynamic, positionFresh:Bool = false):Void
	{
		var list:Array<Dynamic> = data == null ? null : Reflect.field(data, "effects");
		var f = of(spr, list != null && list.length > 0);
		if (f == null)
			return;
		if (positionFresh)
			f.dropLowEnd(); // the sprite was just put at its saved spot
		f.base = new Map();
		if (list != null)
			for (e in list)
			{
				var t = typeOf(e.type);
				if (t == null)
					continue;
				var d = DEFAULTS.get(t);
				f.base.set(t, new FxValues(num(e.amount, d[0]), num(e.speed, d[1]), num(e.frequency, d[2])));
			}
		f.reset();
		f.apply(clock, lowEnd);
	}

	/** Forget a sprite (it was destroyed / replaced). **/
	public function remove(spr:FlxSprite):Void
	{
		var f = of(spr, false);
		if (f != null)
		{
			f.clearLowEnd();
			fx.remove(f);
		}
	}

	/** Everything back to the stage file's effects (song restart / scrubbing). **/
	public function resetAll(positionsReset:Bool = false):Void
	{
		for (f in fx)
		{
			if (positionsReset)
				f.dropLowEnd();
			f.reset();
		}
	}

	/**
		"Stage Effect" trigger on some sprites. p: type=glitch amount=0.1 speed=2 frequency=6 time=1 ease=smooth
		for=0 out=1 reverse. Amount fades over `time` seconds; with for=N it stays N seconds then fades back to
		off over `out` seconds. amount=0 turns it off. reverse = the waves run the other way.
	**/
	public function trigger(sprites:Array<FlxSprite>, p:Map<String, String>, time:Float, ease:Float->Float):Void
	{
		var t = typeOf(p.get("type"));
		if (t == null)
			t = "glitch";
		var d = DEFAULTS.get(t);
		inline function n(k:String, def:Float):Float
		{
			var f = p.exists(k) ? Std.parseFloat(p.get(k)) : Math.NaN;
			return Math.isNaN(f) ? def : f;
		}
		var amount = n("amount", d[0]);
		var dur = Math.max(0, n("time", 0)) * 1000;
		var speed:Null<Float> = p.exists("speed") ? n("speed", d[1]) : null;
		if (speed != null && p.exists("reverse"))
			speed = -Math.abs(speed);
		var freq:Null<Float> = p.exists("frequency") ? n("frequency", d[2]) : null;
		var hold = n("for", 0) * 1000, out = Math.max(0, n("out", 1)) * 1000;
		for (s in sprites)
		{
			var f = of(s);
			f.ramps.push({type: t, start: time, dur: dur, ease: ease, from: null, to: amount, speed: speed, frequency: freq});
			if (hold > 0)
				f.ramps.push({type: t, start: time + dur + hold, dur: out, ease: ease, from: null, to: 0, speed: null, frequency: null});
		}
	}

	/** Every frame: `elapsed` seconds for the waves, `songTime` (ms) for the triggers. **/
	public function update(elapsed:Float, songTime:Float):Void
	{
		clock += elapsed;
		for (f in fx)
		{
			if (f.spr == null || !f.spr.exists)
				continue;
			var i = 0;
			while (i < f.ramps.length)
			{
				var r = f.ramps[i];
				if (songTime < r.start)
				{
					i++;
					continue;
				}
				var v = f.get(r.type);
				if (r.from == null)
				{
					r.from = v.amount;
					if (r.speed != null)
						v.speed = r.speed;
					if (r.frequency != null)
						v.frequency = r.frequency;
				}
				var p = r.dur <= 0 ? 1.0 : Math.min(1, (songTime - r.start) / r.dur);
				v.amount = r.from + (r.to - r.from) * (p >= 1 ? 1 : r.ease(p));
				if (p >= 1)
					f.ramps.splice(i, 1);
				else
					i++;
			}
			f.apply(clock, lowEnd);
		}
	}

	static inline function num(v:Dynamic, def:Float):Float
	{
		if (v == null)
			return def;
		var f = Std.parseFloat(Std.string(v));
		return Math.isNaN(f) ? def : f;
	}
}
