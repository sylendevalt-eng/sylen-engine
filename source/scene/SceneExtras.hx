package scene;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.effects.FlxTrail;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import triggers.TriggerSystem;

using StringTools;

private typedef FlashState =
{
	var spr:FlxSprite;
	var start:Float;
	var peak:Float;
	var fin:Float;
	var hold:Float;
	var fout:Float;
	var until:Bool;
	var ease:Float->Float;
	var place:String;
	var key:String;
	var fit:String;
}

private typedef FloatState =
{
	var ch:Character;
	var amp:Float;
	var speed:Float;
	var start:Float;
	var follow:Bool;
	var applied:Float;
	var trail:FlxTrail;
	var stopAt:Float;
}

typedef ExtraChar =
{
	var id:String;
	var ch:Character;
	/** 0 opponent, 1 player, 2 girlfriend **/
	var side:Int;
	/** along (sings with its side), marked (only notes marked for it) **/
	var sing:String;
}

/**
	The newer scene triggers, shared by the game and the chart editor's preview:
	the "camera" group, Screen Flash layers, Cinematic Bars, Character Float (+ trail), Subtitles
	and extra characters (Add / Remove Character).

	Cameras: `cam` is the game world. `midCam` sits between the world and the HUD (bars, flashes "in
	front of the characters"), `topCam` above everything (flashes "in front of everything", subtitles).
	In the editor preview the extra cameras are small copies over the preview.
**/
class SceneExtras
{
	public static inline var MAX_EXTRAS:Int = 30;

	var scene:SongScene;
	public var midCam:FlxCamera;
	public var topCam:FlxCamera;

	/** Stand-in for the game camera in triggers (group "camera"): its x / y / angle / size / alpha / colour are added on top. **/
	public var camProxy:FlxSprite;

	var flashes:Array<FlashState> = [];

	// bars
	var barTop:FlxSprite;
	var barBottom:FlxSprite;
	var barFrom:Float = 0;
	var barTo:Float = 0;
	var barStart:Float = 0;
	var barDur:Float = 0;
	var barEase:Float->Float;
	var barSides:String = "both";
	public var barArrows:Bool = false;
	public var barHideHud:Bool = false;
	/** Called with the bars' height (pixels) whenever it changes. **/
	public var onBars:Float->Void;

	var floats:Array<FloatState> = [];
	var subs:FlxText;
	var subStart:Float = -1;
	var subEnd:Float = -1;

	public var extras:Array<ExtraChar> = [];

	// Shader trigger
	var shaderOn:Array<{t:triggers.TriggerSystem.TriggerTarget, sh:shaders.RuntimeShader}> = [];
	var uniformTweens:Array<{sh:shaders.RuntimeShader, name:String, from:Float, to:Float, start:Float, dur:Float, ease:Float->Float}> = [];
	/** Called when an extra character arrives or leaves (the game adds its health icon). **/
	public var onExtrasChanged:Void->Void;

	public function new(scene:SongScene)
	{
		this.scene = scene;
		camProxy = new FlxSprite();
		camProxy.makeGraphic(1, 1, 0);
		camProxy.visible = false;
		camProxy.alpha = 1;
		scene.triggers.addSprite("camera", camProxy);
		barEase = flixel.tweens.FlxEase.quadInOut;
	}

	/** The game gives its cameras once they exist (before any event runs). **/
	public function setCameras(mid:FlxCamera, top:FlxCamera):Void
	{
		midCam = mid;
		topCam = top;
	}

	/** Small (editor preview) cameras show the whole game screen scaled down: shift things to match. **/
	static inline function ox(c:FlxCamera):Float
		return (c.width - FlxG.width) / 2;

	static inline function oy(c:FlxCamera):Float
		return (c.height - FlxG.height) / 2;

	inline function mid():FlxCamera
		return midCam != null ? midCam : scene.cam;

	inline function top():FlxCamera
		return topCam != null ? topCam : (scene.hudCam != null ? scene.hudCam : scene.cam);

	// ------------------------------------------------------------------ camera group

	var lastMul:Float = 1;

	/** Every frame after the camera has moved: add the "camera" group's changes. **/
	public function applyCamera():Void
	{
		scene.cam.targetOffset.set(camProxy.x, camProxy.y);
		scene.cam.angle = camProxy.angle;
		scene.cam.alpha = camProxy.alpha;
		scene.cam.color = camProxy.color;
	}

	public inline function zoomMul():Float
		return camProxy.scale.x;

	// ------------------------------------------------------------------ flashes

	function flashLayer(n:Int):FlashState
	{
		while (flashes.length < n)
		{
			var s = new FlxSprite();
			s.makeGraphic(1, 1, 0xFFFFFFFF);
			s.alpha = 0;
			s.scrollFactor.set();
			s.visible = false;
			var st:FlashState = {
				spr: s,
				start: -1,
				peak: 1,
				fin: 0,
				hold: 0,
				fout: 0.5,
				until: false,
				ease: flixel.tweens.FlxEase.linear,
				place: "",
				key: "",
				fit: "stretch"
			};
			flashes.push(st);
			scene.triggers.addSprite("flash", s);
			scene.triggers.addSprite("flash" + flashes.length, s);
		}
		return flashes[n - 1];
	}

	/** Put a flash layer in its place: stage, chars, hud (front of characters, behind the HUD), top. **/
	function placeFlash(f:FlashState, place:String):Void
	{
		if (place == f.place)
			return;
		var s = f.spr;
		if (f.place == "stage" || f.place == "chars")
			scene.remove(s, true);
		else if (f.place != "")
			FlxG.state.remove(s, true);
		f.place = place;
		switch (place)
		{
			case "stage":
				s.cameras = [scene.cam];
				scene.insert(0, s);
			case "chars":
				s.cameras = [scene.cam];
				var i = Std.int(Math.min(Math.min(idx(scene.gf), idx(scene.dad)), idx(scene.boyfriend)));
				scene.insert(i >= 99999 ? scene.members.length : i, s);
			case "hud":
				s.cameras = [mid()];
				FlxG.state.add(s);
			default:
				s.cameras = [top()];
				FlxG.state.add(s);
		}
	}

	inline function idx(b:flixel.FlxBasic):Int
	{
		var i = scene.members.indexOf(b);
		return i < 0 ? 99999 : i;
	}

	/**
		"Screen Flash": v1 = layer 1-3. v2: color=FFFFFF image= fit=stretch|fit alpha=1 in=0 hold=0 out=0.5 ease=
		place=top|hud|chars|stage blend=normal|add|multiply until (stays until the next flash), move (only moves the layer).
	**/
	public function flash(v1:String, p:Map<String, String>, time:Float):Void
	{
		var n = Std.parseInt(v1 == null ? "" : v1.trim());
		if (n == null || n < 1 || n > 3)
			n = 1;
		var f = flashLayer(n);
		var place = p.exists("place") ? p.get("place").toLowerCase() : "top";
		placeFlash(f, place);
		if (p.exists("move"))
			return;
		var img = p.exists("image") ? p.get("image") : "";
		var fit = p.exists("fit") ? p.get("fit").toLowerCase() : "stretch";
		var key = img != "" ? "img:" + img + ":" + fit : "col";
		if (key != f.key || f.fit != fit)
		{
			f.key = key;
			f.fit = fit;
			if (img != "" && Paths.exists('images/' + img + '.png'))
			{
				f.spr.loadGraphic(Paths.image(img));
				f.spr.color = FlxColor.WHITE;
			}
			else
				f.spr.makeGraphic(1, 1, 0xFFFFFFFF);
		}
		if (img == "" || !Paths.exists('images/' + img + '.png'))
			f.spr.color = colorOf(p.get("color"), FlxColor.WHITE);
		f.spr.blend = switch (p.exists("blend") ? p.get("blend").toLowerCase() : "")
		{
			case "add": openfl.display.BlendMode.ADD;
			case "multiply": openfl.display.BlendMode.MULTIPLY;
			default: openfl.display.BlendMode.NORMAL;
		};
		f.start = time;
		f.peak = Math.max(0, Math.min(1, num(p, "alpha", 1)));
		f.fin = Math.max(0, num(p, "in", 0)) * 1000;
		f.hold = Math.max(0, num(p, "hold", 0)) * 1000;
		f.fout = Math.max(0, num(p, "out", 0.5)) * 1000;
		f.until = p.exists("until");
		f.ease = TriggerSystem.easeOf(p);
		fitFlash(f);
	}

	/** A cover at the start of the song (Song tab): layer 1, fully on until the first flash on that layer. **/
	public function startCover(color:String):Void
	{
		if (color == null || color.trim() == "")
			return;
		var p:Map<String, String> = ["color" => color, "alpha" => "1", "until" => "", "place" => "top"];
		flash("1", p, -999999);
	}

	function fitFlash(f:FlashState):Void
	{
		var s = f.spr;
		var world = f.place == "stage" || f.place == "chars";
		var z = world ? scene.cam.zoom : 1;
		var w = FlxG.width / z, h = FlxG.height / z;
		if (world)
		{
			w *= 1.2;
			h *= 1.2;
		}
		if (f.key.startsWith("img:") && f.fit == "fit")
		{
			var k = Math.min(w / s.frameWidth, h / s.frameHeight);
			s.scale.set(k, k);
		}
		else
			s.scale.set(w / s.frameWidth, h / s.frameHeight);
		s.updateHitbox();
		s.x = (FlxG.width - s.width) / 2;
		s.y = (FlxG.height - s.height) / 2;
		if (!world)
		{
			s.x += ox(s.cameras[0]);
			s.y += oy(s.cameras[0]);
		}
		if (scene.viewScale != 1 && !world)
		{
			// editor preview: the small top camera shows the game screen scaled down
		}
	}

	function flashAlpha(f:FlashState, now:Float):Float
	{
		if (f.start < -999998)
			return f.until ? f.peak : 0;
		var t = now - f.start;
		if (t < 0)
			return 0;
		if (t < f.fin)
			return f.peak * f.ease(t / f.fin);
		if (f.until)
			return f.peak;
		t -= f.fin;
		if (t < f.hold)
			return f.peak;
		t -= f.hold;
		if (t < f.fout)
			return f.peak * (1 - f.ease(t / f.fout));
		return 0;
	}

	// ------------------------------------------------------------------ cinematic bars

	/**
		"Cinematic Bars": v1 = in / out. v2: size=12 (% of the screen height, each bar) time=1 ease= side=both|top|bottom
		color=000000 image= tilt=0 arrows (the arrows slide in with them) hidehud.
	**/
	public function bars(v1:String, p:Map<String, String>, time:Float, instant:Bool):Void
	{
		if (barTop == null)
		{
			barTop = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
			barBottom = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
			for (b in [barTop, barBottom])
			{
				b.scrollFactor.set();
				b.cameras = [mid()];
				FlxG.state.add(b);
				scene.triggers.addSprite("bars", b);
			}
		}
		var on = !(v1 != null && ["out", "off", "hide", "0"].indexOf(v1.trim().toLowerCase()) >= 0);
		var size = Math.max(0, Math.min(50, num(p, "size", 12))) / 100 * FlxG.height;
		barFrom = barHeight(time);
		barTo = on ? size : 0;
		barStart = time;
		barDur = instant ? 0 : Math.max(0, num(p, "time", 1)) * 1000;
		barEase = TriggerSystem.easeOf(p);
		barSides = p.exists("side") ? p.get("side").toLowerCase() : "both";
		var col = colorOf(p.get("color"), FlxColor.BLACK);
		var img = p.exists("image") ? p.get("image") : "";
		for (b in [barTop, barBottom])
		{
			if (img != "" && Paths.exists('images/' + img + '.png'))
			{
				b.loadGraphic(Paths.image(img));
				b.color = FlxColor.WHITE;
			}
			else
			{
				b.makeGraphic(1, 1, 0xFFFFFFFF);
				b.color = col;
			}
			b.angle = num(p, "tilt", 0);
		}
		barArrows = p.exists("arrows");
		barHideHud = p.exists("hidehud");
	}

	public function barHeight(now:Float):Float
	{
		if (barDur <= 0 || now >= barStart + barDur)
			return now >= barStart ? barTo : barFrom;
		if (now < barStart)
			return barFrom;
		return barFrom + (barTo - barFrom) * barEase((now - barStart) / barDur);
	}

	// ------------------------------------------------------------------ float + trail

	/** "Character Float": v1 = who. v2: amount=20 speed=1 trail trailLength=4 trailAlpha=0.4 camfollow off **/
	public function float(v1:String, p:Map<String, String>, time:Float):Void
	{
		var targets:Array<Character> = [];
		for (part in (v1 == null ? "" : v1).split(","))
		{
			var c = character(part);
			if (c != null)
				targets.push(c);
		}
		for (c in targets)
		{
			var old = floats.filter(function(f) return f.ch == c)[0];
			if (old != null)
			{
				removeFloat(old);
				floats.remove(old);
			}
			if (p.exists("off") || p.exists("stop"))
				continue;
			var st:FloatState = {
				ch: c,
				amp: num(p, "amount", 20),
				speed: num(p, "speed", 1),
				start: time,
				follow: p.exists("camfollow"),
				applied: 0,
				trail: null,
				stopAt: -1
			};
			if (p.exists("trail") && !options.Settings.lowEnd)
			{
				st.trail = new FlxTrail(c, null, Std.int(Math.max(1, Math.min(10, num(p, "traillength", 4)))), 4, num(p, "trailalpha", 0.4), 0.069);
				st.trail.cameras = [scene.cam];
				var i = scene.members.indexOf(c);
				scene.insert(i < 0 ? 0 : i, st.trail);
			}
			floats.push(st);
		}
	}

	function removeFloat(f:FloatState):Void
	{
		if (f.follow)
			f.ch.y -= f.applied;
		f.ch.floatY = 0;
		if (f.trail != null)
		{
			scene.remove(f.trail, true);
			f.trail.destroy();
		}
	}

	// ------------------------------------------------------------------ subtitles

	/** "Subtitles": v1 = the text (| = new line). v2: time=3 color=FFFFFF size=28 pos=bottom|top|middle **/
	public function subtitle(v1:String, p:Map<String, String>, time:Float):Void
	{
		if (subs == null)
		{
			subs = new FlxText(0, 0, FlxG.width - 160, "", 28);
			subs.scrollFactor.set();
			subs.cameras = [top()];
			FlxG.state.add(subs);
		}
		var size = Std.int(Math.max(8, Math.min(96, num(p, "size", 28))));
		subs.setFormat("assets/fonts/vcr.ttf", size, colorOf(p.get("color"), FlxColor.WHITE), CENTER, OUTLINE, FlxColor.BLACK);
		subs.borderSize = 2;
		subs.text = (v1 == null ? "" : v1).replace("|", "\n");
		subs.x = 80 + ox(subs.cameras[0]);
		var pos = p.exists("pos") ? p.get("pos").toLowerCase() : "bottom";
		subs.y = (pos == "top" ? 40 : (pos == "middle" ? (FlxG.height - subs.height) / 2 : FlxG.height - subs.height - 110)) + oy(subs.cameras[0]);
		subStart = time;
		subEnd = time + Math.max(0.1, num(p, "time", 3)) * 1000;
	}

	// ------------------------------------------------------------------ extra characters

	/** A character by name: bf / dad / gf or an extra character's id. **/
	public function character(name:String):Character
	{
		var n = name == null ? "" : name.trim();
		if (n == "")
			return null;
		if (SongScene.isBf(n))
			return scene.boyfriend;
		if (SongScene.isGf(n))
			return scene.gf;
		switch (n.toLowerCase())
		{
			case "dad" | "opponent" | "1":
				return scene.dad;
		}
		for (e in extras)
			if (e.id.toLowerCase() == n.toLowerCase())
				return e.ch;
		return null;
	}

	/**
		"Add Character": v1 = character file. v2: id=name side=opponent|player|gf spot=<a stage spot> x=0 y=0
		sing=along|marked. Up to 30.
	**/
	public function addCharacter(v1:String, p:Map<String, String>, spots:Dynamic):Void
	{
		var file = v1 == null ? "" : v1.trim();
		if (file == "" || extras.length >= MAX_EXTRAS)
			return;
		var id = p.exists("id") && p.get("id") != "" ? p.get("id") : file;
		if (extras.filter(function(e) return e.id == id).length > 0)
			return;
		var sideName = p.exists("side") ? p.get("side").toLowerCase() : "opponent";
		var side = sideName.startsWith("p") || sideName == "bf" ? 1 : (sideName.startsWith("g") ? 2 : 0);
		var ch:Character;
		try
		{
			ch = side == 1 ? new Boyfriend(0, 0, file) : new Character(0, 0, file, false);
		}
		catch (e:Dynamic)
			return;
		var main:Character = side == 1 ? scene.boyfriend : (side == 2 ? scene.gf : scene.dad);
		// where it stands: a named spot from the stage file, else beside its side's main character
		var spot:Array<Float> = null;
		if (p.exists("spot") && spots != null)
			spot = Reflect.field(spots, p.get("spot"));
		var bx:Float, by:Float;
		if (spot != null && spot.length >= 2)
		{
			bx = spot[0] + ch.positionArray[0];
			by = spot[1] + ch.positionArray[1];
		}
		else
		{
			var n = extras.filter(function(e) return e.side == side).length + 1;
			bx = main.x + (side == 1 ? 1 : -1) * 160 * n;
			by = main.y + main.height - ch.height;
		}
		ch.setPosition(bx + num(p, "x", 0), by + num(p, "y", 0));
		ch.scrollFactor.set(main.scrollFactor.x, main.scrollFactor.y);
		ch.cameras = [scene.cam];
		var i = scene.members.indexOf(main);
		scene.insert(i < 0 ? scene.members.length : i, ch);
		var sing = p.exists("sing") ? p.get("sing").toLowerCase() : "along";
		extras.push({
			id: id,
			ch: ch,
			side: side,
			sing: sing
		});
		scene.triggers.addSprite(id, ch);
		scene.triggers.addSprite("extras", ch);
		if (onExtrasChanged != null)
			onExtrasChanged();
	}

	/** "Remove Character": v1 = id (blank = every extra character). **/
	public function removeCharacter(v1:String):Void
	{
		var id = v1 == null ? "" : v1.trim().toLowerCase();
		for (e in extras.copy())
			if (id == "" || e.id.toLowerCase() == id)
			{
				scene.remove(e.ch, true);
				e.ch.visible = false;
				extras.remove(e);
			}
		if (onExtrasChanged != null)
			onExtrasChanged();
	}

	public function danceExtras(beat:Int):Void
	{
		for (e in extras)
		{
			var a = e.ch.animation.curAnim;
			if (a == null || !a.name.startsWith("sing") || e.ch.holdTimer > 0.6)
				if (beat % (e.side == 2 ? scene.gfSpeed : 1) == 0)
					e.ch.dance();
		}
	}

	// ------------------------------------------------------------------ shaders

	/**
		"Shader": v1 = who (groups: camera, hud, bf, dad, stage objects…). v2: shader=name (shaders/name.frag) or off;
		other name=value pairs set the shader's numbers (uniforms), eased over time= with ease=.
		Psych Engine shader files work. Off in low-end mode.
	**/
	public function shader(v1:String, p:Map<String, String>, time:Float):Void
	{
		if (options.Settings.lowEnd)
			return;
		var targets = scene.triggers.resolve(v1);
		if (p.exists("off"))
		{
			for (t in targets)
				removeShader(t);
			return;
		}
		var name = p.exists("shader") ? p.get("shader") : "";
		if (name != "")
		{
			var sh = shaders.RuntimeShader.load(name);
			if (sh == null)
				return;
			for (t in targets)
			{
				removeShader(t);
				if (t.cam != null)
					t.cam.setFilters([new openfl.filters.ShaderFilter(sh)]);
				else if (t.spr == camProxy)
					scene.cam.setFilters([new openfl.filters.ShaderFilter(sh)]);
				else if (t.spr != null)
					t.spr.shader = sh;
				shaderOn.push({t: t, sh: sh});
			}
		}
		// numbers: on the shaders these targets have now
		var dur = p.exists("time") ? Math.max(0, num(p, "time", 0)) * 1000 : 0.0;
		var ease = triggers.TriggerSystem.easeOf(p);
		var done:Array<shaders.RuntimeShader> = [];
		for (on in shaderOn)
		{
			if (targets.indexOf(on.t) < 0 || done.indexOf(on.sh) >= 0)
				continue;
			done.push(on.sh);
			for (k in p.keys())
			{
				if (["shader", "time", "ease", "off"].indexOf(k) >= 0)
					continue;
				var nums = [for (n in p.get(k).split(",")) Std.parseFloat(n)].filter(function(f) return !Math.isNaN(f));
				if (nums.length == 0)
					continue;
				if (nums.length == 1 && dur > 0)
				{
					var from = on.sh.values.exists(k) ? on.sh.values.get(k) : 0.0;
					uniformTweens = uniformTweens.filter(function(u) return !(u.sh == on.sh && u.name == k));
					uniformTweens.push({sh: on.sh, name: k, from: from, to: nums[0], start: time, dur: dur, ease: ease});
				}
				else
					on.sh.set(k, nums);
			}
		}
	}

	function removeShader(t:triggers.TriggerSystem.TriggerTarget):Void
	{
		for (on in shaderOn.copy())
			if (on.t == t)
			{
				if (t.cam != null)
					t.cam.setFilters([]);
				else if (t.spr == camProxy)
					scene.cam.setFilters([]);
				else if (t.spr != null)
					t.spr.shader = null;
				shaderOn.remove(on);
				uniformTweens = uniformTweens.filter(function(u) return u.sh != on.sh);
			}
	}

	// ------------------------------------------------------------------ every frame / reset

	public function update(now:Float, elapsed:Float):Void
	{
		for (f in flashes)
		{
			var a = flashAlpha(f, now);
			f.spr.alpha = a;
			f.spr.visible = a > 0.001;
			if (f.place == "stage" || f.place == "chars")
				fitFlash(f);
		}
		if (barTop != null)
		{
			var h = barHeight(now);
			var showTop = barSides != "bottom", showBottom = barSides != "top";
			barTop.setGraphicSize(FlxG.width + 200, Std.int(Math.max(1, h)));
			barTop.updateHitbox();
			var c = barTop.cameras[0];
			barTop.setPosition(-100 + ox(c), oy(c));
			barBottom.setGraphicSize(FlxG.width + 200, Std.int(Math.max(1, h)));
			barBottom.updateHitbox();
			barBottom.setPosition(-100 + ox(c), FlxG.height - h + oy(c));
			barTop.visible = showTop && h > 0.5;
			barBottom.visible = showBottom && h > 0.5;
			if (onBars != null)
				onBars(h);
		}
		for (f in floats)
		{
			var off = f.amp * Math.sin((now - f.start) / 1000 * f.speed * Math.PI);
			if (f.follow)
			{
				f.ch.y += off - f.applied;
				f.applied = off;
			}
			else
				f.ch.floatY = off;
		}
		for (u in uniformTweens.copy())
		{
			var k = u.dur <= 0 ? 1.0 : Math.max(0, Math.min(1, (now - u.start) / u.dur));
			u.sh.setFloat(u.name, u.from + (u.to - u.from) * u.ease(k));
			if (k >= 1)
				uniformTweens.remove(u);
		}
		var seen:Array<shaders.RuntimeShader> = [];
		for (on in shaderOn)
			if (seen.indexOf(on.sh) < 0)
			{
				seen.push(on.sh);
				on.sh.setFloat("iTime", now / 1000);
			}
		if (subs != null)
		{
			var fade = 200;
			var a = now < subStart || now > subEnd ? 0.0 : Math.min(1, Math.min((now - subStart) / fade, (subEnd - now) / fade));
			subs.alpha = a;
			subs.visible = a > 0;
		}
	}

	/** Editor preview jumping around: everything off again. **/
	public function reset():Void
	{
		for (f in flashes)
		{
			f.start = -1;
			f.until = false;
			f.spr.alpha = 0;
			f.spr.visible = false;
		}
		barFrom = barTo = 0;
		barDur = 0;
		for (f in floats)
			removeFloat(f);
		floats = [];
		subEnd = -1;
		removeCharacter("");
		camProxy.setPosition(0, 0);
		for (on in shaderOn.copy())
			removeShader(on.t);
		uniformTweens = [];
	}

	/** The scene is going away: take out what was put on the screen outside it. **/
	public function dispose():Void
	{
		for (f in flashes)
			if (f.place == "top" || f.place == "hud")
				FlxG.state.remove(f.spr, true);
		for (b in [barTop, barBottom, subs])
			if (b != null)
				FlxG.state.remove(b, true);
		flashes = [];
		barTop = barBottom = null;
		subs = null;
	}

	static function num(p:Map<String, String>, key:String, def:Float):Float
	{
		if (!p.exists(key))
			return def;
		var f = Std.parseFloat(p.get(key));
		return Math.isNaN(f) ? def : f;
	}

	static function colorOf(s:String, def:FlxColor):FlxColor
	{
		if (s == null || s.trim() == "")
			return def;
		var c = FlxColor.fromString(s.startsWith("#") || s.startsWith("0x") ? s : "#" + s);
		return c == null ? def : c;
	}
}
