package modchart;

import haxe.Json;

using StringTools;

/**
	A move: from `beat`, over `len` beats, `prop` of `target` eases to `value`.
	Values are changes from the arrow's normal place: x / y in pixels, angle in degrees,
	size and alpha as multipliers (1 = normal).
**/
typedef ModKey =
{
	var beat:Float;
	@:optional var len:Float;
	@:optional var ease:String;
	/** all, opponent, player, opponent1..N, player1..N **/
	var target:String;
	/** x, y, angle, size, alpha **/
	var prop:String;
	var value:Float;
}

/** A ready-made effect, on from `start` to `end` (beats). **/
typedef ModEffect =
{
	var start:Float;
	var end:Float;
	var effect:String;
	var target:String;
	@:optional var strength:Float;
	@:optional var speed:Float;
}

typedef ModchartFile =
{
	var keys:Array<ModKey>;
	var effects:Array<ModEffect>;
}

/** How an arrow or note is changed this frame (applied only while it is drawn). **/
class ModState
{
	public var x:Float = 0;
	public var y:Float = 0;
	public var angle:Float = 0;
	public var scale:Float = 1;
	public var alpha:Float = 1;

	public function new() {}

	public inline function reset():Void
	{
		x = y = angle = 0;
		scale = alpha = 1;
	}

	public inline function copyFrom(o:ModState):Void
	{
		x = o.x;
		y = o.y;
		angle = o.angle;
		scale = o.scale;
		alpha = o.alpha;
	}

	public inline function isPlain():Bool
		return x == 0 && y == 0 && angle == 0 && scale == 1 && alpha == 1;
}

class Modchart
{
	public static var PROPS = ["x", "y", "angle", "size", "alpha"];
	public static var EFFECTS = [
		"wave", "drunk", "tipsy", "spin", "beat", "flip", "swap", "mirror", "hidden", "sudden", "stealth", "tornado", "bumpy", "shake", "mini", "big",
		"confusion"
	];
	public static var EFFECT_NAMES:Map<String, String> = [
		"wave" => "Wave", "drunk" => "Drunk", "tipsy" => "Tipsy", "spin" => "Spin", "beat" => "Beat bounce", "flip" => "Flip", "swap" => "Swap sides",
		"mirror" => "Mirror lanes", "hidden" => "Hidden", "sudden" => "Sudden", "stealth" => "Stealth", "tornado" => "Tornado", "bumpy" => "Bumpy",
		"shake" => "Shake", "mini" => "Mini", "big" => "Big", "confusion" => "Confusion"
	];
	public static var EFFECT_TIPS:Map<String, String> = [
		"wave" => "The arrows bob up and down in a wave", "drunk" => "Arrows and notes sway from side to side",
		"tipsy" => "The arrows wobble up and down", "spin" => "The arrows keep turning", "beat" => "The arrows jump sideways on every beat",
		"flip" => "Each side's lanes swap ends (left ↔ right)", "swap" => "The two sides trade places", "mirror" => "Neighbouring lanes swap places",
		"hidden" => "Notes vanish as they get close", "sudden" => "Notes only appear when they get close",
		"stealth" => "Notes become see-through", "tornado" => "Notes swirl sideways on their way", "bumpy" => "Notes grow and shrink on their way",
		"shake" => "The arrows shake", "mini" => "Everything smaller", "big" => "Everything bigger", "confusion" => "Notes and arrows spin"
	];
	/** Effects that mostly move arrows into other lanes: their strength is a blend (1 = fully). **/
	public static var BLENDS = ["flip", "swap", "mirror", "stealth", "mini", "big", "hidden", "sudden"];

	public static function key(song:String):String
		return "data/" + Paths.formatSong(song) + "/modchart.json";

	public static function forSong(song:String):ModchartFile
	{
		var raw = Paths.getText(key(song));
		if (raw == null || raw.trim() == "")
			return null;
		try
		{
			var f = parse(raw);
			return f.keys.length + f.effects.length > 0 ? f : null;
		}
		catch (e:Dynamic)
		{
			ModNotices.problem(key(song) + " has a mistake (" + ModNotices.why(e) + "): the song plays without the modchart");
			return null;
		}
	}

	public static function parse(raw:String):ModchartFile
	{
		var d:Dynamic = Json.parse(raw);
		var f:ModchartFile = {keys: [], effects: []};
		var ks:Array<Dynamic> = d.keys;
		if (ks != null)
			for (k in ks)
				if (k != null && PROPS.indexOf(k.prop) >= 0 && k.target != null)
					f.keys.push(k);
		var es:Array<Dynamic> = d.effects;
		if (es != null)
			for (e in es)
				if (e != null && EFFECTS.indexOf(e.effect) >= 0)
					f.effects.push(e);
		sort(f);
		return f;
	}

	public static function sort(f:ModchartFile):Void
		f.keys.sort(function(a, b) return a.beat < b.beat ? -1 : (a.beat > b.beat ? 1 : 0));

	public static function toText(f:ModchartFile):String
		return Json.stringify({keys: f.keys, effects: f.effects}, null, "\t");

	/** Does a target name cover this arrow? side: 0 opponent, 1 player; lane from 0. **/
	public static inline function covers(target:String, side:Int, lane:Int):Bool
	{
		var s = side == 0 ? "opponent" : "player";
		return target == "all" || target == s || target == s + (lane + 1);
	}

	/** Beat at a song time (ms), following BPM changes. **/
	public static function beatAt(ms:Float):Float
	{
		var bpm = Conductor.bpm, startMs = 0.0, startStep = 0.0;
		if (Conductor.bpmChangeMap.length > 0 || true)
		{
			var base = PlayState.SONG != null ? PlayState.SONG.bpm : Conductor.bpm;
			bpm = base;
			for (c in Conductor.bpmChangeMap)
				if (c.songTime <= ms)
				{
					bpm = c.bpm;
					startMs = c.songTime;
					startStep = c.stepTime;
				}
		}
		return startStep / 4 + (ms - startMs) / (60000 / bpm);
	}

	// ------------------------------------------------------------------ the maths

	/** Value of one property of one arrow at a beat, from the moves. **/
	static function keyValue(f:ModchartFile, prop:String, beat:Float, side:Int, lane:Int):Float
	{
		var mult = prop == "size" || prop == "alpha";
		var total = mult ? 1.0 : 0.0;
		// each target that covers the arrow has its own track; the tracks add up (sizes multiply)
		var tracks:Map<String, Float> = null;
		for (k in f.keys)
		{
			if (k.prop != prop || !covers(k.target, side, lane) || k.beat > beat)
				continue;
			if (tracks == null)
				tracks = new Map();
			var prev = tracks.exists(k.target) ? tracks.get(k.target) : (mult ? 1.0 : 0.0);
			var len = k.len != null && k.len > 0 ? k.len : 0;
			var p = len <= 0 ? 1.0 : Math.min(1, (beat - k.beat) / len);
			var e = cutscenes.CutsceneData.easeFn(k.ease)(p);
			tracks.set(k.target, prev + (k.value - prev) * e);
		}
		if (tracks != null)
			for (v in tracks)
				total = mult ? total * v : total + v;
		return total;
	}

	/** How strong an effect is right now (fades in and out over half a beat). **/
	static inline function amount(e:ModEffect, beat:Float, lowEnd:Bool):Float
	{
		if (beat < e.start || beat > e.end)
			return 0;
		var fade = Math.min(0.5, (e.end - e.start) / 2);
		var k = fade <= 0 ? 1.0 : Math.min(1, Math.min((beat - e.start) / fade, (e.end - beat) / fade));
		var s = (e.strength != null ? e.strength : 1) * k;
		return lowEnd && BLENDS.indexOf(e.effect) < 0 ? s * 0.5 : s;
	}

	/**
		An arrow's change at a beat. spacing = distance between lanes, sideGap = distance between the two
		sides' first lanes, down = downscroll (up / down moves flip).
	**/
	public static function strum(f:ModchartFile, beat:Float, side:Int, lane:Int, keys:Int, spacing:Float, sideGap:Float, down:Bool, lowEnd:Bool,
			out:ModState):Void
	{
		out.reset();
		var flipY = down ? -1 : 1;
		out.x = keyValue(f, "x", beat, side, lane);
		out.y = keyValue(f, "y", beat, side, lane) * flipY;
		out.angle = keyValue(f, "angle", beat, side, lane);
		out.scale = keyValue(f, "size", beat, side, lane);
		out.alpha = keyValue(f, "alpha", beat, side, lane);
		for (e in f.effects)
		{
			if (!covers(e.target, side, lane))
				continue;
			var s = amount(e, beat, lowEnd);
			if (s == 0)
				continue;
			var v = e.speed != null && e.speed > 0 ? e.speed : 1;
			switch (e.effect)
			{
				case "wave":
					out.y += s * 20 * Math.sin(beat * Math.PI * v + lane * 0.8) * flipY;
				case "drunk":
					out.x += s * 30 * Math.cos(beat * Math.PI * v * 0.5 + lane * 0.6);
				case "tipsy":
					out.y += s * 20 * Math.cos(beat * Math.PI * v + lane * 1.2) * flipY;
				case "spin":
					out.angle += beat * 90 * v * s;
				case "beat":
					var fr = beat - Math.floor(beat);
					var dir = Math.floor(beat) % 2 == 0 ? 1 : -1;
					out.x += s * 25 * Math.pow(1 - fr, 3) * dir;
				case "flip":
					out.x += (keys - 1 - 2 * lane) * spacing * s;
				case "swap":
					out.x += (side == 0 ? 1 : -1) * sideGap * s;
				case "mirror":
					if (!(keys % 2 == 1 && lane == keys - 1))
						out.x += (lane % 2 == 0 ? 1 : -1) * spacing * s;
				case "shake":
					if (!lowEnd)
					{
						out.x += (Math.random() * 2 - 1) * 6 * s;
						out.y += (Math.random() * 2 - 1) * 6 * s;
					}
				case "mini":
					out.scale *= 1 - 0.5 * Math.min(1, s);
				case "big":
					out.scale *= 1 + 0.5 * s;
				case "confusion":
					out.angle += beat * 90 * v * s;
				default:
			}
		}
	}

	/**
		A note's extra change on top of its arrow's, `ahead` pixels before it reaches the arrow
		(negative once it has passed).
	**/
	public static function note(f:ModchartFile, beat:Float, side:Int, lane:Int, ahead:Float, lowEnd:Bool, out:ModState):Void
	{
		out.reset();
		for (e in f.effects)
		{
			if (!covers(e.target, side, lane))
				continue;
			var s = amount(e, beat, lowEnd);
			if (s == 0)
				continue;
			var v = e.speed != null && e.speed > 0 ? e.speed : 1;
			switch (e.effect)
			{
				case "drunk":
					// on top of the arrow's own sway: the further away, the more it sways
					out.x += s * 30 * (Math.cos(beat * Math.PI * v * 0.5 + lane * 0.6 + ahead / 180) - Math.cos(beat * Math.PI * v * 0.5 + lane * 0.6));
				case "tornado":
					out.x += s * 40 * (Math.sin(ahead / 120 * v + lane) - Math.sin(lane));
				case "bumpy":
					out.scale *= 1 + s * 0.3 * Math.sin(ahead / 50 * v);
				case "hidden":
					out.alpha *= 1 - s * (1 - clamp((ahead - 160) / 120));
				case "sudden":
					out.alpha *= 1 - s * (1 - clamp((420 - ahead) / 120));
				case "stealth":
					out.alpha *= 1 - Math.min(1, s);
				case "confusion":
					out.angle += ahead * 0.5 * s;
				default:
			}
		}
	}

	static inline function clamp(v:Float):Float
		return v < 0 ? 0 : (v > 1 ? 1 : v);

	/** Apply a change to a sprite just before it is drawn; returns what to put back with pop(). **/
	public static function push(spr:flixel.FlxSprite, m:ModState):Array<Float>
	{
		var saved = [spr.x, spr.y, spr.angle, spr.scale.x, spr.scale.y, spr.alpha];
		spr.x += m.x;
		spr.y += m.y;
		spr.angle += m.angle;
		spr.scale.set(saved[3] * m.scale, saved[4] * m.scale);
		spr.alpha = saved[5] * (m.alpha < 0 ? 0 : (m.alpha > 1 ? 1 : m.alpha));
		return saved;
	}

	public static function pop(spr:flixel.FlxSprite, saved:Array<Float>):Void
	{
		spr.x = saved[0];
		spr.y = saved[1];
		spr.angle = saved[2];
		spr.scale.set(saved[3], saved[4]);
		spr.alpha = saved[5];
	}
}
