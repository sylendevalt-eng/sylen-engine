package cutscenes;

import cutscenes.CutsceneData;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import scene.SongScene;

using StringTools;

/**
	Plays a cutscene on the song's scene (stage + characters + camera).

	Moves, camera moves, fades, flashes and showing / hiding are worked out from the time alone,
	so the editor can jump anywhere on the timeline (seek) and see exactly what the game shows.
	One-off things (sounds, music, dialogue, waiting for Enter, videos) only happen while playing;
	dialogue, waiting and videos stop the clock until they are done.
**/
class CutscenePlayer extends FlxBasic
{
	public var file(default, null):CutsceneFile;
	public var time(default, null):Float = 0;
	public var finished(default, null):Bool = false;
	public var onDone:Void->Void;
	/** What the clock is waiting for ("" = running). **/
	public var waitingFor(default, null):String = "";

	var scene:SongScene;
	var topCam:FlxCamera;
	var song:String;
	var preview:Bool;
	var started:Bool = false;
	var fired:Int = 0;
	var length:Float = 0;

	var bases:Map<String, {x:Float, y:Float, visible:Bool, alpha:Float}> = new Map();
	var pictures:Map<String, FlxSprite> = new Map();
	var camStart:Array<Float>;
	var overlay:FlxSprite;
	var flash:FlxSprite;
	var hint:FlxText;
	var music:FlxSound;
	var sounds:Array<FlxSound> = [];
	var hudWas:Bool = true;
	var hudCam:FlxCamera;

	/**
		scene: the song's world. topCam: a camera above everything (fades, dialogue, the skip hint).
		preview: the editor drives the time with seek(); nothing one-off plays.
	**/
	public function new(file:CutsceneFile, scene:SongScene, topCam:FlxCamera, song:String, preview:Bool = false, ?hudCam:FlxCamera)
	{
		super();
		this.file = file;
		this.scene = scene;
		this.topCam = topCam;
		this.song = song;
		this.preview = preview;
		this.hudCam = hudCam;
		length = CutsceneData.length(file);
	}

	public function begin():Void
	{
		if (started)
			return;
		started = true;
		camStart = scene.cameraNow();
		// remember how everything the cutscene touches looked at the start
		for (s in file.steps)
			if (s.target != null && s.target != "" && !bases.exists(s.target))
			{
				var spr = scene.findTarget(s.target);
				if (spr != null)
					bases.set(s.target, {
						x: spr.x,
						y: spr.y,
						visible: spr.visible,
						alpha: spr.alpha
					});
			}
		// pictures exist from the start, hidden until their step
		var firstChar = Std.int(Math.min(Math.min(idx(scene.gf), idx(scene.dad)), idx(scene.boyfriend)));
		for (s in file.steps)
			if (s.type == "picture" && s.target != null && s.target != "" && !pictures.exists(s.target))
			{
				var p = new FlxSprite();
				var img = s.file == null ? "" : s.file;
				if (Paths.exists('images/' + img + '.xml'))
				{
					p.frames = Paths.getSparrowAtlas(img);
					p.animation.addByPrefix('idle', '', 24, true);
					p.animation.play('idle');
				}
				else if (Paths.exists('images/' + img + '.png'))
					p.loadGraphic(Paths.image(img));
				else
					p.makeGraphic(100, 100, 0xFFFF00FF);
				var sc = s.scale != null && s.scale > 0 ? s.scale : 1;
				p.scale.set(sc, sc);
				p.updateHitbox();
				p.antialiasing = true;
				p.visible = false;
				p.cameras = [scene.cam];
				if (s.front == true || firstChar < 0)
					scene.add(p);
				else
					scene.insert(firstChar, p);
				pictures.set(s.target, p);
				bases.set(s.target, {
					x: s.x != null ? s.x : 0,
					y: s.y != null ? s.y : 0,
					visible: false,
					alpha: 1
				});
			}

		overlay = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
		overlay.setGraphicSize(FlxG.width * 2, FlxG.height * 2);
		overlay.updateHitbox();
		overlay.screenCenter();
		overlay.scrollFactor.set();
		overlay.alpha = 0;
		overlay.cameras = [topCam];
		flash = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
		flash.setGraphicSize(FlxG.width * 2, FlxG.height * 2);
		flash.updateHitbox();
		flash.screenCenter();
		flash.scrollFactor.set();
		flash.alpha = 0;
		flash.cameras = [topCam];
		FlxG.state.add(overlay);
		FlxG.state.add(flash);
		if (!preview)
		{
			if (file.hideHud != false && hudCam != null)
			{
				hudWas = hudCam.visible;
				hudCam.visible = false;
			}
			hint = new FlxText(0, FlxG.height - 30, FlxG.width - 20, file.skippable != false ? "Enter: skip" : "", 16);
			hint.setFormat("assets/fonts/vcr.ttf", 16, FlxColor.WHITE, RIGHT, OUTLINE, FlxColor.BLACK);
			hint.alpha = 0.6;
			hint.cameras = [topCam];
			FlxG.state.add(hint);
		}
		apply(0);
	}

	inline function idx(b:FlxBasic):Int
	{
		var i = scene.members.indexOf(b);
		return i < 0 ? 99999 : i;
	}

	// ------------------------------------------------------------------ state at a time

	/** Show the cutscene exactly as it is at time t (everything that isn't a one-off). **/
	public function apply(t:Float):Void
	{
		// positions, showing / hiding (per target, steps in order)
		for (name in bases.keys())
		{
			var spr = pictures.exists(name) ? pictures.get(name) : scene.findTarget(name);
			if (spr == null)
				continue;
			var b = bases.get(name);
			var px = b.x, py = b.y, vis = b.visible, alpha = b.alpha;
			for (s in file.steps)
			{
				if (s.target != name || s.time > t)
					continue;
				var d = s.duration != null && s.duration > 0 ? s.duration : 0;
				var k = d <= 0 ? 1.0 : CutsceneData.easeFn(s.ease)(Math.min(1, (t - s.time) / d));
				switch (s.type)
				{
					case "move":
						var tx = s.relative == false ? (s.x != null ? s.x : px) : px + (s.x != null ? s.x : 0);
						var ty = s.relative == false ? (s.y != null ? s.y : py) : py + (s.y != null ? s.y : 0);
						if (k >= 1)
						{
							px = tx;
							py = ty;
						}
						else
						{
							px = px + (tx - px) * k;
							py = py + (ty - py) * k;
						}
					case "picture":
						vis = true;
						alpha = s.alpha != null ? s.alpha : 1;
					case "show":
						var to = s.alpha != null ? s.alpha : 1;
						var from = vis ? alpha : 0;
						vis = true;
						alpha = from + (to - from) * k;
					case "hide":
						var from = vis ? alpha : 0;
						alpha = from * (1 - k);
						if (k >= 1)
							vis = false;
					default:
				}
			}
			spr.x = px;
			spr.y = py;
			spr.visible = vis;
			spr.alpha = alpha;
		}

		// camera
		var cx = camStart[0], cy = camStart[1], cz = camStart[2];
		var camUsed = false;
		for (s in file.steps)
		{
			if (s.type != "camera" || s.time > t)
				continue;
			camUsed = true;
			var to = camTarget(s);
			var tz = s.zoom != null && s.zoom > 0 ? s.zoom : cz;
			var d = s.duration != null && s.duration > 0 ? s.duration : 0;
			var k = d <= 0 ? 1.0 : CutsceneData.easeFn(s.ease)(Math.min(1, (t - s.time) / d));
			cx += (to[0] - cx) * k;
			cy += (to[1] - cy) * k;
			cz += (tz - cz) * k;
		}
		if (camUsed)
			scene.cutsceneLook(cx, cy, cz);

		// screen fade (colour + amount) and flashes
		var fa = 0.0, fc = 0xFF000000;
		var fl = 0.0, flc = 0xFFFFFFFF;
		for (s in file.steps)
		{
			if (s.time > t)
				continue;
			var d = s.duration != null && s.duration > 0 ? s.duration : 0;
			var p = d <= 0 ? 1.0 : Math.min(1, (t - s.time) / d);
			if (s.type == "fade")
			{
				var to = s.alpha != null ? s.alpha : 1;
				var col = MenuData.colorOf(s.color, 0xFF000000);
				if (fa <= 0)
					fc = col;
				fa = fa + (to - fa) * CutsceneData.easeFn(s.ease)(p);
				if (p >= 1 || to > 0)
					fc = col;
			}
			else if (s.type == "flash")
			{
				var dd = d <= 0 ? 0.5 : d;
				var q = (t - s.time) / dd;
				if (q < 1)
				{
					fl = 1 - q;
					flc = MenuData.colorOf(s.color, 0xFFFFFFFF);
				}
			}
		}
		if (overlay != null)
		{
			overlay.color = fc;
			overlay.alpha = fa;
			flash.color = flc;
			flash.alpha = options.Settings.flashingLights ? fl : fl * 0.25;
		}

		// in the editor: characters show the animation they would be playing
		if (preview)
			for (name in bases.keys())
			{
				var last:CutStep = null;
				for (s in file.steps)
					if (s.type == "anim" && s.target == name && s.time <= t)
						last = s;
				var spr = scene.findTarget(name);
				if (spr == null)
					continue;
				if (last == null)
					continue;
				playAnim(spr, last.anim);
				if (spr.animation.curAnim != null)
				{
					var f = Std.int((t - last.time) * spr.animation.curAnim.frameRate);
					var n = spr.animation.curAnim.numFrames;
					spr.animation.curAnim.curFrame = spr.animation.curAnim.looped ? f % n : Std.int(Math.min(f, n - 1));
					spr.animation.curAnim.paused = true;
				}
			}
	}

	function camTarget(s:CutStep):Array<Float>
	{
		var ox = s.x != null ? s.x : 0.0, oy = s.y != null ? s.y : 0.0;
		var name = s.target == null ? "" : s.target.trim().toLowerCase();
		switch (name)
		{
			case "bf" | "boyfriend" | "player":
				var p = SongScene.cameraPoint(0, scene.boyfriend, scene.bfCamOffset);
				var r = [p.x + ox, p.y + oy];
				p.put();
				return r;
			case "dad" | "opponent":
				var p = SongScene.cameraPoint(1, scene.dad, scene.dadCamOffset);
				var r = [p.x + ox, p.y + oy];
				p.put();
				return r;
			case "gf" | "girlfriend":
				var p = SongScene.cameraPoint(2, scene.gf, scene.gfCamOffset);
				var r = [p.x + ox, p.y + oy];
				p.put();
				return r;
			case "":
				return [ox, oy];
		}
		var spr = pictures.exists(s.target) ? pictures.get(s.target) : scene.findTarget(s.target);
		if (spr == null)
			return [ox, oy];
		var m = spr.getGraphicMidpoint();
		var r = [m.x + ox, m.y + oy];
		m.put();
		return r;
	}

	static function playAnim(spr:FlxSprite, anim:String):Void
	{
		if (anim == null || anim == "")
			return;
		if (Std.isOfType(spr, Character))
			(cast spr : Character).playAnim(anim, true);
		else if (spr.animation.getByName(anim) != null)
			spr.animation.play(anim, true);
	}

	/** The editor: jump to a time. **/
	public function seek(t:Float):Void
	{
		if (!started)
			begin();
		time = t;
		apply(t);
	}

	// ------------------------------------------------------------------ playing

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (!started || finished || preview)
			return;
		if (waitingFor == "enter")
		{
			if (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE)
			{
				waitingFor = "";
				hint.text = file.skippable != false ? "Enter: skip" : "";
			}
			return;
		}
		if (waitingFor != "")
			return;
		if (file.skippable != false && FlxG.keys.justPressed.ENTER)
		{
			skip();
			return;
		}
		time += elapsed;
		while (fired < file.steps.length && file.steps[fired].time <= time)
		{
			var s = file.steps[fired];
			fired++;
			oneOff(s);
			if (finished)
				return;
			if (waitingFor != "")
			{
				// the clock stops here
				time = s.time;
				break;
			}
		}
		apply(time);
		if (fired >= file.steps.length && time >= length && waitingFor == "")
			finish();
	}

	function oneOff(s:CutStep):Void
	{
		switch (s.type)
		{
			case "anim":
				var spr = scene.findTarget(s.target);
				if (spr != null)
					playAnim(spr, s.anim);
			case "sound":
				if (s.file != null && s.file != "")
					sounds.push(FlxG.sound.play(Paths.sound(s.file), s.volume != null ? s.volume : 1));
			case "music":
				if (music != null)
					music.stop();
				if (s.file != null && s.file != "")
				{
					music = FlxG.sound.load(Paths.music(s.file), s.volume != null ? s.volume : 1, s.loop != false);
					music.play();
				}
			case "stopmusic":
				if (music != null)
				{
					var d = s.duration != null && s.duration > 0 ? s.duration : 0;
					if (d > 0)
						music.fadeOut(d, 0);
					else
						music.stop();
				}
			case "dialogue":
				var dlg = loadDialogue(s.file);
				if (dlg != null)
				{
					waitingFor = "dialogue";
					var p = new dialogue.DialoguePlayer(dlg);
					p.cameras = [topCam];
					p.finishThing = function() waitingFor = "";
					FlxG.state.add(p);
				}
			case "waitenter":
				waitingFor = "enter";
				hint.text = "Press Enter";
			case "video":
				waitingFor = "video";
				VideoCutscene.play(s.file, function() waitingFor = "", file.skippable != false);
			case "end":
				apply(s.time);
				finish();
			default:
		}
	}

	function loadDialogue(name:String):dialogue.DialogueData.DialogueFile
	{
		if (name == null || name == "")
			name = "dialogue.json";
		if (!name.endsWith(".json"))
			name += ".json";
		var key = "data/" + Paths.formatSong(song) + "/" + name;
		var raw = Paths.getText(key);
		if (raw == null)
			raw = Paths.getText("data/dialogue/" + name);
		if (raw == null)
			return null;
		try
		{
			var f = dialogue.DialogueData.DialogueFile.fromJsonText(raw);
			return f.lines.length > 0 ? f : null;
		}
		catch (e:Dynamic)
			return null;
	}

	/** Jump to the end: everything lands where the cutscene leaves it. **/
	public function skip():Void
	{
		apply(Math.max(time, length));
		for (s in file.steps)
			if (s.type == "anim" && s.time > time)
			{
				// the last animation of each character still shows
				var spr = scene.findTarget(s.target);
				if (spr != null)
					playAnim(spr, s.anim);
			}
		finish();
	}

	function finish():Void
	{
		if (finished)
			return;
		finished = true;
		for (snd in sounds)
			if (snd != null)
				snd.stop();
		if (music != null)
			music.stop();
		cleanup();
		if (onDone != null)
			onDone();
	}

	/** Take away what the cutscene added (pictures, fades) and give back the camera and HUD. **/
	public function cleanup():Void
	{
		for (p in pictures)
		{
			scene.remove(p, true);
			p.destroy();
		}
		pictures = new Map();
		for (s in [overlay, flash, hint])
			if (s != null)
			{
				FlxG.state.remove(s, true);
				s.destroy();
			}
		overlay = flash = null;
		hint = null;
		if (!preview)
		{
			scene.endCutsceneCamera(false);
			if (hudCam != null)
				hudCam.visible = hudWas;
		}
	}

	/** The editor: put everything back as it was before the cutscene. **/
	public function restore():Void
	{
		for (name in bases.keys())
		{
			if (pictures.exists(name))
				continue;
			var spr = scene.findTarget(name);
			var b = bases.get(name);
			if (spr == null)
				continue;
			spr.x = b.x;
			spr.y = b.y;
			spr.visible = b.visible;
			spr.alpha = b.alpha;
			if (spr.animation.curAnim != null)
				spr.animation.curAnim.paused = false;
		}
		cleanup();
		if (camStart != null)
			scene.cutsceneLook(camStart[0], camStart[1], camStart[2]);
	}
}
