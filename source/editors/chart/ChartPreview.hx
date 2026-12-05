package editors.chart;

import chart.ChartData;
import chart.ChartIO;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import scene.SongScene;
import triggers.TriggerSystem;

using StringTools;

/**
	The chart editor's small live preview: the real game scene (stage, characters, camera,
	Character Camera triggers, beat zoom, group triggers) drawn in a little window, following
	the editor's playhead. It only reads the chart; nothing it does is saved.
**/
class ChartPreview extends FlxGroup
{
	public static inline var W:Int = 384;
	public static inline var H:Int = 216;
	/** The game screen is 1280 wide; the preview shows the same view at this size. **/
	public static inline var SCALE:Float = W / 1280;

	public var cam(default, null):FlxCamera;
	public var scene(default, null):SongScene;

	var builtKey:String = null;
	var lastTime:Float = -1;
	var lastBeat:Int = -999;
	var wasPlaying:Bool = false;
	/** Error building the scene (missing files…): shown instead of the picture. **/
	public var problem(default, null):String = null;

	/** Test hook (CLAUDE_TRACE_CAM=1): prints the preview camera like the game's camera trace. **/
	static var traceCam:Bool = #if sys Sys.getEnv("CLAUDE_TRACE_CAM") == "1" #else false #end;
	var traceTimer:Float = 0;

	/** Cameras over the preview for bars / flashes / subtitles (like the game's middle and top cameras). **/
	var midCam:FlxCamera;
	var topCam:FlxCamera;

	public function new(x:Float, y:Float)
	{
		super();
		cam = new FlxCamera(Std.int(x), Std.int(y), W, H);
		cam.bgColor = 0xFF000000;
		FlxG.cameras.add(cam, false); // draws only the preview scene, never the editor's own UI
		midCam = new FlxCamera(Std.int(x), Std.int(y), W, H);
		midCam.bgColor = 0;
		midCam.zoom = SCALE;
		FlxG.cameras.add(midCam, false);
		topCam = new FlxCamera(Std.int(x), Std.int(y), W, H);
		topCam.bgColor = 0;
		topCam.zoom = SCALE;
		FlxG.cameras.add(topCam, false);
	}

	public function setPosition(x:Float, y:Float):Void
	{
		for (c in [cam, midCam, topCam])
		{
			c.x = x;
			c.y = y;
		}
	}

	public function setShown(v:Bool):Void
	{
		visible = active = v;
		cam.visible = v;
		midCam.visible = topCam.visible = v;
	}

	static function keyFor(c:Chart):String
		return [c.meta.song, c.meta.player1, c.meta.player2, c.meta.gfVersion, c.meta.stage].join("|");

	/** Build (or rebuild after the characters/stage changed) the scene for this chart. **/
	function build(chart:Chart):Void
	{
		if (scene != null)
		{
			remove(scene, true);
			scene.destroy();
			scene = null;
		}
		builtKey = keyFor(chart);
		problem = null;
		try
		{
			var song = ChartIO.toSwagSong(chart);
			scene = new SongScene(song, cam, null, chart.events, false);
			scene.extras.setCameras(midCam, topCam);
			scene.viewScale = SCALE;
			scene.cameraOnNote = options.Settings.cameraOnNote;
			scene.zoomsAllowed = options.Settings.zoomsOn();
			scene.flashingLights = options.Settings.flashingLights;
			useCamera(scene);
			add(scene);
			scene.startCamera();
		}
		catch (e:Dynamic)
		{
			problem = "Preview couldn't load this stage or a character:\n" + Std.string(e);
			scene = null;
		}
		lastTime = -1;
	}

	/** Draw everything in the scene with the preview camera only. **/
	static function useCamera(b:FlxBasic, ?cams:Array<FlxCamera>):Void
	{
		if (cams == null)
			cams = [(cast b : SongScene).cam];
		b.cameras = cams;
		if (Std.isOfType(b, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
		{
			var sg:FlxSpriteGroup = cast b;
			for (m in sg.members)
				if (m != null)
					useCamera(m, cams);
		}
		else if (Std.isOfType(b, FlxTypedGroup))
		{
			var g:FlxTypedGroup<Dynamic> = cast b;
			for (m in g.members)
				if (m != null)
					useCamera(m, cams);
		}
	}

	/** Force the next sync to jump (after chart edits, so the picture shows the new events). **/
	public function invalidate():Void
		lastTime = -1;

	/**
		Every frame. `time` = the editor's playhead (ms), `playing` = the song is playing,
		`rate` = playback speed (so camera moves keep pace).
	**/
	public function sync(chart:Chart, time:Float, playing:Bool, rate:Float, elapsed:Float):Void
	{
		if (!visible)
			return;
		if (builtKey != keyFor(chart))
			build(chart);
		if (scene == null)
			return;
		Conductor.changeBPM(chart.bpmAtTime(time));
		scene.songTime = time;

		var jumped = lastTime < 0 || time < lastTime - 1 || (time - lastTime) > 400 || (playing != wasPlaying && !playing);
		if (!playing || jumped)
		{
			// Paused or scrubbing: show the exact state at the playhead, camera already in place
			if (jumped || time != lastTime)
				jumpTo(chart, time);
		}
		else
		{
			// Playing: run what the playhead passed, exactly like the game does
			for (e in chart.events)
				if (e.time > lastTime && e.time <= time)
				{
					if (SongScene.handles(e.name))
						scene.runEvent(e.name, e.value1, e.value2, e.time, false);
					else if (TriggerSystem.isTrigger(e.name))
						scene.triggers.run(e.name, e.value1, e.value2, e.time, false);
				}
			for (n in chart.notes)
				if (n.time > lastTime && n.time <= time)
					sing(chart, n);
			var beat = Math.floor(chart.timeToBeat(time));
			if (beat != lastBeat)
			{
				for (b in (lastBeat + 1)...(beat + 1))
				{
					scene.beatZoom(b);
					scene.beatDance(b, mustHitAt(chart, time));
				}
				lastBeat = beat;
			}
			scene.sectionFocus(mustHitAt(chart, time));
			scene.updateCamera(elapsed * rate);
			// Boyfriend goes back to idle a moment after his notes (the game does this when keys are released)
			var bf = scene.boyfriend;
			if (bf.animation.curAnim != null && bf.animation.curAnim.name.startsWith("sing") && bf.holdTimer > Conductor.stepCrochet * 4 * 0.001
				&& !holding(chart, 0, time))
				bf.dance();
		}
		scene.triggers.update(time);
		lastTime = time;
		wasPlaying = playing;
		#if sys
		if (traceCam)
		{
			traceTimer += elapsed;
			if (traceTimer >= 0.05)
			{
				traceTimer = 0;
				Sys.println('[pcam] t=' + Math.round(time) + ' target=' + scene.camTarget + ' zoom=' + Math.round(cam.zoom / SCALE * 1000) / 1000 + ' follow='
					+ Math.round(scene.camFollow.x) + ',' + Math.round(scene.camFollow.y) + ' center=' + Math.round(cam.scroll.x + cam.width / 2) + ','
					+ Math.round(cam.scroll.y + cam.height / 2));
			}
		}
		#end
	}

	/** How far back a jump starts replaying camera motion (longer than any usual camera move). **/
	static inline var PREROLL:Float = 3000;

	/**
		Show the exact picture at `time`: everything up to a few seconds before lands instantly, then
		those last seconds of camera motion are replayed in 1/60 s steps, so a camera that is half-way
		through a move is shown half-way, like in the game.
	**/
	function jumpTo(chart:Chart, time:Float):Void
	{
		var start = Math.max(0, time - PREROLL);
		scene.seek(start, chart.events, function(t) return mustHitAt(chart, t));
		scene.camZooming = hasOpponentNoteBefore(chart, start);
		lastBeat = Math.floor(chart.timeToBeat(start));
		var t = start;
		while (t < time)
		{
			var nt = Math.min(time, t + 1000 / 60);
			for (e in chart.events)
				if (e.time > t && e.time <= nt)
				{
					if (e.name == "Camera Trigger")
					{
						var a = e.value1 == null ? "" : e.value1.trim().toLowerCase();
						if (a != "shake" && a != "flash") // no shaking or flashing while paused
							scene.triggers.run(e.name, e.value1, e.value2, e.time, true);
					}
					else if (TriggerSystem.isTrigger(e.name))
						scene.triggers.run(e.name, e.value1, e.value2, e.time, false);
					else if (SongScene.handles(e.name))
						scene.runEvent(e.name, e.value1, e.value2, e.time, false);
				}
			if (!scene.camZooming && hasOpponentNoteBefore(chart, nt))
				scene.camZooming = true;
			var beat = Math.floor(chart.timeToBeat(nt));
			if (beat != lastBeat)
			{
				for (b in (lastBeat + 1)...(beat + 1))
					scene.beatZoom(b);
				lastBeat = beat;
			}
			scene.triggers.update(nt);
			scene.sectionFocus(mustHitAt(chart, nt));
			scene.updateCamera((nt - t) / 1000);
			cam.update((nt - t) / 1000);
			t = nt;
		}
		restCharacters();
	}

	function restCharacters():Void
	{
		for (c in [scene.boyfriend, scene.dad])
			if (c.animation.curAnim != null && c.animation.curAnim.name.startsWith("sing"))
				c.dance();
	}

	static function mustHitAt(chart:Chart, t:Float):Bool
	{
		var i = chart.sectionAtTime(t);
		return i >= 0 && i < chart.sections.length ? chart.sections[i].mustHit : true;
	}

	/** The game starts beat zooming once the opponent has sung. **/
	static function hasOpponentNoteBefore(chart:Chart, t:Float):Bool
	{
		for (n in chart.notes)
		{
			if (n.time > t)
				return false;
			if (n.strum == 1)
				return true;
		}
		return false;
	}

	function holding(chart:Chart, strum:Int, t:Float):Bool
	{
		for (n in chart.notes)
			if (n.strum == strum && n.length > 0 && n.time <= t && n.time + n.length >= t)
				return true;
		return false;
	}

	function sing(chart:Chart, n:ChartNote):Void
	{
		// What the note type does (the preview plays as if every note is hit)
		var t = notes.NoteTypes.NoteTypes.get(n.type);
		var kind = notes.NoteTypes.NoteTypes.kindOf(t);
		if (kind == "avoid" || (n.strum == 1 && !notes.NoteTypes.NoteTypes.opponentHits(t)))
			return;
		var fx = t != null ? t.hit : null;
		var a = fx != null && fx.anim != null ? fx.anim : "normal";
		if (a == "none")
			return;
		var ch = fx != null && fx.who == "gf" ? scene.gf : (n.strum == 0 ? scene.boyfriend : scene.dad);
		var anim = NoteLayout.singAnim(chart.meta.keys, n.column);
		if (a == "hey")
			anim = ch == scene.gf ? "cheer" : "hey";
		else if (a == "custom" && fx.animName != null)
			anim = fx.animName;
		else if (a == "miss")
			anim += "miss";
		else if (a == "alt" && ch.animation.getByName(anim + "-alt") != null)
			anim += "-alt";
		if (ch.animation.getByName(anim) == null)
			return;
		ch.playAnim(anim, true);
		ch.holdTimer = 0;
		if (n.strum == 1)
			scene.camZooming = true;
	}

	override function destroy()
	{
		if (cam != null && FlxG.cameras.list.indexOf(cam) >= 0)
			FlxG.cameras.remove(cam);
		for (c in [midCam, topCam])
			if (c != null && FlxG.cameras.list.indexOf(c) >= 0)
				FlxG.cameras.remove(c);
		super.destroy();
	}
}
