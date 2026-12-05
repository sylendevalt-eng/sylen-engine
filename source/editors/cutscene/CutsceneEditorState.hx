package editors.cutscene;

import cutscenes.CutsceneData;
import cutscenes.CutscenePlayer;
import editors.AssetPicker.AssetLists;
import editors.notes.NoteTypeEditorState.ColorPopup;
import editors.ui.UI;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import scene.SongScene;

using StringTools;

/**
	Cutscene editor (final phase). A cutscene is a list of steps on a timeline, played on the song's
	own stage with its characters: animations, moves, camera moves and zoom, sounds and music,
	showing / hiding things, pictures, dialogue, fades, flashes, waiting for Enter, videos.
	data/<song>/cutscene.json plays before the song, cutsceneEnd.json after it (story mode, and
	Freeplay when "Dialogue & cutscenes in Freeplay" is on). Saves into the mod you are working on.
**/
class CutsceneEditorState extends MusicBeatState
{
	var song:String;
	var end:Bool;
	var data:CutsceneFile;
	var savedText:String = "";
	var sel:Int = -1;
	var time:Float = 0;
	var playing:Bool = false;

	var titleTxt:FlxText;
	var toast:UIToast;
	var listGroup:FlxTypedGroup<FlxBasic>;
	var propGroup:FlxTypedGroup<FlxBasic>;
	var timeline:FlxSpriteGroup;
	var playhead:FlxSprite;
	var timeTxt:FlxText;
	var binds:Array<Void->Void> = [];
	var refreshing:Bool = false;

	// preview
	var cam:FlxCamera;
	var topCam:FlxCamera;
	var scene:SongScene;
	var player:CutscenePlayer;
	var problem:FlxText;

	static inline var LW = 300;
	static inline var PVX = 310;
	static inline var PVY = 40;
	static inline var PVW = 640;
	static inline var PVH = 360;
	static inline var TLX = 310;
	static inline var TLY = 430;
	static inline var TLW = 640;
	static inline var RX = 962;

	public function new(?song:String, end:Bool = false)
	{
		super();
		this.song = song;
		this.end = end;
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();

		var songs = editors.chart.ChartEditorState.listGameSongs();
		if (song == null || songs.indexOf(song) < 0)
			song = lastSong != null && songs.indexOf(lastSong) >= 0 ? lastSong : (songs.indexOf("bopeebo") >= 0 ? "bopeebo" : songs[0]);
		lastSong = song;
		data = CutsceneData.forSong(song, end);
		if (data == null)
			data = {steps: [], skippable: true, hideHud: true};
		savedText = CutsceneData.toText(data);
		if (data.steps.length > 0)
			sel = 0;

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		titleTxt = UI.text(12, 7, 300, "", 13, UI.TEXT, true);
		add(titleTxt);
		add(new UIDropdown(190, 4, 180, songs, song, function(v) confirmDiscard(function() FlxG.switchState(new CutsceneEditorState(v, end))),
			"The song this cutscene belongs to"));
		var bb = new UIButton(376, 4, 110, 22, "Before song", function() if (end) confirmDiscard(function() FlxG.switchState(new CutsceneEditorState(song, false))),
			"data/<song>/cutscene.json");
		bb.toggled = !end;
		add(bb);
		var ab = new UIButton(488, 4, 110, 22, "After song", function() if (!end) confirmDiscard(function() FlxG.switchState(new CutsceneEditorState(song, true))),
			"data/<song>/cutsceneEnd.json");
		ab.toggled = end;
		add(ab);
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S: saves into the mod you are working on"));
		bx -= 116;
		add(new UIButton(bx, 4, 112, 22, "Test in game", testInGame, "Play it in the real game (Esc comes back here)"));

		// left: steps
		add(UI.rect(0, 30, LW, FlxG.height - 30, UI.PANEL_LIGHT));
		add(UI.text(10, 38, 200, "Steps", 13, UI.TEXT, true));
		var types = [for (t in CutsceneData.TYPES) CutsceneData.NAMES.get(t)];
		add(new UIDropdown(64, 36, 150, ["Add a step…"].concat(types), "Add a step…", function(v)
		{
			if (v == "Add a step…")
				return;
			for (t in CutsceneData.TYPES)
				if (CutsceneData.NAMES.get(t) == v)
					addStep(t);
		}, "Adds a step at the playhead"));
		add(new UIButton(218, 36, 76, 22, "Copy", duplicate, "Copy the picked step (half a second later)"));
		listGroup = new FlxTypedGroup<FlxBasic>();
		add(listGroup);
		var opt1 = new UICheckbox(10, FlxG.height - 54, "Enter skips it", data.skippable != false, function(v)
		{
			data.skippable = v;
			changed(false);
		});
		add(opt1);
		var opt2 = new UICheckbox(10, FlxG.height - 30, "Hide the HUD while it plays", data.hideHud != false, function(v)
		{
			data.hideHud = v;
			changed(false);
		});
		add(opt2);

		// preview
		cam = new FlxCamera(PVX, PVY, PVW, PVH);
		cam.bgColor = 0xFF000000;
		FlxG.cameras.add(cam, false);
		topCam = new FlxCamera(PVX, PVY, PVW, PVH);
		topCam.bgColor = 0;
		topCam.zoom = PVW / FlxG.width;
		FlxG.cameras.add(topCam, false);
		problem = UI.text(PVX + 10, PVY + 10, PVW - 20, "", 12, UI.DANGER);
		add(problem);
		buildScene();

		// timeline
		add(UI.rect(PVX, TLY - 22, TLW, 92, UI.PANEL_LIGHT));
		add(new UIButton(PVX + 4, TLY - 20, 80, 20, "Play", function() togglePlay(), "Space: play / pause the preview (sounds and dialogue only play in the game)"));
		add(new UIButton(PVX + 88, TLY - 20, 80, 20, "To start", function()
		{
			playing = false;
			setTime(0);
		}));
		timeTxt = UI.text(PVX + 176, TLY - 18, 300, "", 12, UI.TEXT);
		add(timeTxt);
		timeline = new FlxSpriteGroup();
		add(timeline);
		playhead = new FlxSprite(TLX, TLY).makeGraphic(2, 62, 0xFFFF4060);
		add(playhead);
		add(UI.text(PVX, TLY + 68, TLW, "Click or drag on the timeline to move the playhead. Steps are the marks; their length shows as a bar.", 11,
			UI.TEXT_QUIET));

		// right: the picked step
		add(UI.rect(RX - 6, 30, FlxG.width - RX + 6, FlxG.height - 30, UI.PANEL_LIGHT));
		propGroup = new FlxTypedGroup<FlxBasic>();
		add(propGroup);

		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		rebuildAll();
		super.create();
	}

	static var lastSong:String;

	// ------------------------------------------------------------------ scene

	function loadChart():Song.SwagSong
	{
		for (name in [song, song + "-hard", song + "-easy"])
			try
			{
				return Song.loadFromJson(name, song);
			}
			catch (e:Dynamic) {}
		return null;
	}

	function buildScene():Void
	{
		try
		{
			var sw = loadChart();
			if (sw == null)
				throw "No chart for " + song;
			scene = new SongScene(sw, cam, null, Song.lastChart != null ? Song.lastChart.events : [], true);
			scene.viewScale = PVW / FlxG.width;
			useCamera(scene, [cam]);
			add(scene);
			scene.startCamera();
			// settle the camera on its start spot
			for (i in 0...30)
				cam.update(0.1);
		}
		catch (e:Dynamic)
		{
			problem.text = "The preview couldn't load this song's stage or characters:\n" + Std.string(e);
			scene = null;
		}
	}

	static function useCamera(b:FlxBasic, cams:Array<FlxCamera>):Void
	{
		b.cameras = cams;
		if (Std.isOfType(b, FlxTypedSpriteGroup))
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

	/** Rebuild the preview player after the steps changed, then show the playhead's moment. **/
	function rebuildPlayer():Void
	{
		if (scene == null)
			return;
		if (player != null)
		{
			player.restore();
			remove(player, true);
			player.destroy();
		}
		var copy:CutsceneFile = {steps: data.steps.copy(), skippable: data.skippable, hideHud: data.hideHud};
		CutsceneData.sort(copy);
		player = new CutscenePlayer(copy, scene, topCam, song, true);
		add(player);
		player.seek(time);
	}

	function setTime(t:Float):Void
	{
		time = Math.max(0, t);
		if (player != null)
			player.seek(time);
		updatePlayhead();
	}

	function togglePlay():Void
	{
		playing = !playing;
		if (playing && time >= totalLength())
			setTime(0);
	}

	function totalLength():Float
		return Math.max(1, CutsceneData.length(data));

	function timelineSpan():Float
		return Math.max(8, Math.ceil(totalLength() + 2));

	// ------------------------------------------------------------------ steps list + timeline

	function sortedIndex():Array<Int>
	{
		var idx = [for (i in 0...data.steps.length) i];
		idx.sort(function(a, b)
		{
			var ta = data.steps[a].time, tb = data.steps[b].time;
			return ta < tb ? -1 : (ta > tb ? 1 : a - b);
		});
		return idx;
	}

	function stepLabel(s:CutStep):String
	{
		var t = CutsceneData.NAMES.get(s.type);
		var what = switch (s.type)
		{
			case "anim": s.target + " · " + s.anim;
			case "move", "show", "hide": s.target;
			case "camera": s.target != null && s.target != "" ? "to " + s.target : "to a spot";
			case "sound", "music", "dialogue", "video": s.file;
			case "picture": s.target + " (" + s.file + ")";
			case "fade": "to " + Math.round((s.alpha != null ? s.alpha : 1) * 100) + "%";
			default: "";
		}
		return (Math.round(s.time * 100) / 100) + "s  " + t + (what != null && what != "" ? "  " + what : "");
	}

	function buildList():Void
	{
		for (m in listGroup.members)
			if (m != null)
				m.destroy();
		listGroup.clear();
		var y = 66.0;
		if (data.steps.length == 0)
			listGroup.add(UI.text(10, y, LW - 20, "No steps yet. Pick one in \"Add a step…\": it goes where the playhead is.", 12, UI.TEXT_QUIET));
		for (i in sortedIndex())
		{
			if (y > FlxG.height - 90)
				break;
			var ii = i;
			var b = new UIButton(6, y, LW - 40, 22, stepLabel(data.steps[i]), function()
			{
				sel = ii;
				setTime(data.steps[ii].time);
				rebuildAll();
			});
			b.toggled = i == sel;
			listGroup.add(b);
			listGroup.add(new UIButton(LW - 32, y, 26, 22, "✕", function() deleteStep(ii), "Delete this step"));
			y += 24;
		}
	}

	static var TYPE_COLORS:Map<String, Int> = [
		"anim" => 0xFF6FCF6F, "move" => 0xFF5DA9FF, "camera" => 0xFFFFC94D, "sound" => 0xFFD08CFF, "music" => 0xFFD08CFF,
		"stopmusic" => 0xFFD08CFF, "show" => 0xFF9AE6E6, "hide" => 0xFF9AE6E6, "picture" => 0xFF9AE6E6, "dialogue" => 0xFFFF9A5C,
		"fade" => 0xFFAAAAAA, "flash" => 0xFFFFFFFF, "waitenter" => 0xFFFF6B6B, "video" => 0xFFFF6B6B, "end" => 0xFFFF4060
	];

	function buildTimeline():Void
	{
		for (m in timeline.members)
			if (m != null)
				m.destroy();
		timeline.clear();
		var span = timelineSpan();
		timeline.add(new FlxSprite(TLX, TLY).makeGraphic(TLW, 62, 0xFF1C1E24));
		for (sec in 0...Std.int(span) + 1)
		{
			var x = TLX + sec / span * TLW;
			timeline.add(new FlxSprite(x, TLY).makeGraphic(1, sec % 5 == 0 ? 10 : 5, 0xFF60636E));
			if (sec % 2 == 0)
				timeline.add(UI.text(x + 2, TLY + 2, 30, sec + "s", 9, UI.TEXT_QUIET));
		}
		// steps: a row per kind of thing, so they don't sit on top of each other
		var rowsOf = ["anim" => 0, "move" => 1, "show" => 1, "hide" => 1, "picture" => 1, "camera" => 2, "fade" => 3, "flash" => 3];
		for (i in 0...data.steps.length)
		{
			var s = data.steps[i];
			var row = rowsOf.exists(s.type) ? rowsOf.get(s.type) : 4;
			var x = TLX + s.time / span * TLW;
			var y = TLY + 16 + row * 9;
			var col = TYPE_COLORS.exists(s.type) ? TYPE_COLORS.get(s.type) : 0xFFFFFFFF;
			var d = s.duration != null && s.duration > 0 ? s.duration : 0;
			if (d > 0)
			{
				var bar = new FlxSprite(x, y + 2).makeGraphic(Std.int(Math.max(2, d / span * TLW)), 4, col);
				bar.alpha = 0.5;
				timeline.add(bar);
			}
			var m = new FlxSprite(x - 3, y).makeGraphic(6, 8, i == sel ? 0xFFFFFFFF : col);
			timeline.add(m);
		}
		updatePlayhead();
	}

	function updatePlayhead():Void
	{
		playhead.x = TLX + Math.min(1, time / timelineSpan()) * TLW;
		timeTxt.text = (Math.round(time * 100) / 100) + "s  of  " + (Math.round(totalLength() * 100) / 100) + "s" + (playing ? "  (playing)" : "");
	}

	// ------------------------------------------------------------------ the picked step

	function cur():CutStep
		return sel >= 0 && sel < data.steps.length ? data.steps[sel] : null;

	function targets():Array<String>
	{
		var out = ["bf", "dad", "gf"];
		if (scene != null)
		{
			var names = [for (k in scene.stageObjects.keys()) k];
			names.sort(function(a, b) return a < b ? -1 : 1);
			out = out.concat(names);
		}
		for (s in data.steps)
			if (s.type == "picture" && s.target != null && s.target != "" && out.indexOf(s.target) < 0)
				out.push(s.target);
		return out;
	}

	function animsOf(target:String):Array<String>
	{
		var spr = scene != null ? scene.findTarget(target) : null;
		if (spr == null)
			return ["idle"];
		var l = spr.animation.getNameList();
		l.sort(function(a, b) return a < b ? -1 : 1);
		return l.length > 0 ? l : ["idle"];
	}

	function buildProps():Void
	{
		binds = [];
		for (m in propGroup.members)
			if (m != null)
				m.destroy();
		propGroup.clear();
		var s = cur();
		var x = RX, y = 40.0;
		if (s == null)
		{
			propGroup.add(UI.text(x, y, FlxG.width - x - 10, "Pick a step on the left (or add one) to change it here.", 12, UI.TEXT_QUIET));
			return;
		}
		propGroup.add(UI.text(x, y, 300, CutsceneData.NAMES.get(s.type), 14, UI.TEXT, true));
		y += 28;
		function lbl(t:String)
			propGroup.add(UI.text(x, y + 3, 100, t, 12, UI.TEXT));
		var fx = x + 104, fw = FlxG.width - fx - 10;

		lbl("Time (s)");
		propGroup.add(new UIStepper(fx, y, 120, s.time, 0.1, 0, 600, 2, function(v)
		{
			s.time = v;
			changed(true);
		}, "When it happens (seconds from the start of the cutscene)"));
		y += 28;

		function stepper(name:String, key:String, def:Float, step:Float, min:Float, max:Float, dec:Int, tip:String)
		{
			lbl(name);
			var v:Dynamic = Reflect.field(s, key);
			propGroup.add(new UIStepper(fx, y, 120, v == null ? def : v, step, min, max, dec, function(nv)
			{
				Reflect.setField(s, key, nv);
				changed(false);
			}, tip));
			y += 28;
		}
		function dropdown(name:String, key:String, options:Array<String>, def:String, tip:String, ?after:Void->Void)
		{
			lbl(name);
			var v:Dynamic = Reflect.field(s, key);
			var curV = v == null || v == "" ? def : Std.string(v);
			if (options.indexOf(curV) < 0)
				options = [curV].concat(options);
			propGroup.add(new UIDropdown(fx, y, fw, options, curV, function(nv)
			{
				Reflect.setField(s, key, nv == "(none)" ? "" : nv);
				changed(after != null);
				if (after != null)
					after();
			}, tip));
			y += 28;
		}
		function check(name:String, key:String, def:Bool, tip:String)
		{
			var v:Dynamic = Reflect.field(s, key);
			propGroup.add(new UICheckbox(x, y + 2, name, v == null ? def : v == true, function(nv)
			{
				Reflect.setField(s, key, nv);
				changed(false);
			}, tip));
			y += 26;
		}
		function text(name:String, key:String, tip:String)
		{
			lbl(name);
			var v:Dynamic = Reflect.field(s, key);
			propGroup.add(new UITextField(fx, y, fw, v == null ? "" : Std.string(v), function(nv)
			{
				Reflect.setField(s, key, nv.trim());
				changed(true);
			}, tip));
			y += 28;
		}
		function colour(name:String, def:Int)
		{
			lbl(name);
			var sw = UI.box(fx, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
			sw.color = MenuData.colorOf(s.color, def);
			propGroup.add(sw);
			propGroup.add(new UIButton(fx + 28, y, 60, 22, "Pick", function()
			{
				new ColorPopup(MenuData.colorOf(s.color, def), function(c)
				{
					s.color = "#" + c.toHexString(false, false);
					changed(true);
				}).open();
			}));
			y += 28;
		}
		function easing()
			dropdown("Curve", "ease", CutsceneData.EASES.copy(), "quadOut", "How the change speeds up and slows down");
		function duration(def:Float, tip:String)
			stepper("Takes (s)", "duration", def, 0.1, 0, 60, 2, tip);

		switch (s.type)
		{
			case "anim":
				dropdown("Who", "target", targets(), "dad", "A character or a stage object", function() rebuildAll());
				dropdown("Animation", "anim", animsOf(s.target), "idle", "The animation to play");
			case "move":
				dropdown("Who", "target", targets(), "bf", "A character, a stage object or a picture");
				check("Move by (off: move to)", "relative", true, "On: X / Y are added to where it is. Off: X / Y are its new place.");
				stepper("X", "x", 0, 10, -5000, 5000, 0, "");
				stepper("Y", "y", 0, 10, -5000, 5000, 0, "");
				duration(1, "0 = jump at once");
				easing();
			case "camera":
				dropdown("Look at", "target", ["(a spot)"].concat(targets()), "(a spot)", "A character / object, or a spot (X / Y)");
				if (s.target == "(a spot)")
					s.target = "";
				stepper("X (or nudge)", "x", 0, 10, -5000, 5000, 0, "The spot, or a nudge from what it looks at");
				stepper("Y (or nudge)", "y", 0, 10, -5000, 5000, 0, "");
				stepper("Zoom", "zoom", 1, 0.05, 0.1, 5, 2, "1 = normal");
				duration(1, "0 = jump at once");
				easing();
				propGroup.add(new UIButton(x, y, 200, 22, "Use the preview's view", function()
				{
					if (scene == null)
						return;
					var c = scene.cameraNow();
					s.target = "";
					s.x = Math.round(c[0]);
					s.y = Math.round(c[1]);
					s.zoom = Math.round(c[2] * 100) / 100;
					changed(true);
				}, "Copy where the preview camera is looking now"));
				y += 28;
			case "sound":
				dropdown("Sound", "file", [for (f in AssetLists.files("sounds", ".ogg")) f.name], "", "sounds/ folder");
				stepper("Volume", "volume", 1, 0.1, 0, 1, 2, "");
				previewSoundButton(x, y, false);
				y += 28;
			case "music":
				dropdown("Music", "file", [for (f in AssetLists.files("music", ".ogg")) f.name], "", "music/ folder (it stops when the cutscene ends)");
				stepper("Volume", "volume", 1, 0.1, 0, 1, 2, "");
				check("Loop", "loop", true, "Start again when it ends");
				previewSoundButton(x, y, true);
				y += 28;
			case "stopmusic":
				duration(0, "Fade out over this time (0 = stop at once)");
			case "show", "hide":
				dropdown("What", "target", targets(), "bf", "A character, a stage object or a picture");
				if (s.type == "show")
					stepper("Up to (0-1)", "alpha", 1, 0.1, 0, 1, 2, "How see-through (1 = solid)");
				duration(0.5, "Fade time (0 = at once)");
			case "picture":
				text("Name", "target", "A name for this picture (to move, show or hide it later)");
				lbl("Picture");
				propGroup.add(new UITextField(fx, y, fw - 90, s.file == null ? "" : s.file, function(nv)
				{
					s.file = nv.trim();
					changed(true);
				}, "Picture in images/ (an .xml next to it makes it animated)"));
				propGroup.add(new UIButton(FlxG.width - 96, y, 86, 22, "Import…", function() importPicture(s), "Copy a PNG into your mod"));
				y += 28;
				stepper("X", "x", 0, 10, -5000, 5000, 0, "Place on the stage");
				stepper("Y", "y", 0, 10, -5000, 5000, 0, "");
				stepper("Size", "scale", 1, 0.05, 0.05, 10, 2, "");
				check("In front of the characters", "front", true, "Off: behind the characters");
			case "dialogue":
				dropdown("Dialogue", "file", dialogueFiles(), "dialogue.json", "A dialogue file in this song's folder (make it in the Dialogue editor)");
				propGroup.add(UI.text(x, y, FlxG.width - x - 10, "The cutscene waits until the dialogue is done. Dialogue only shows in the game.", 11,
					UI.TEXT_QUIET));
				y += 34;
			case "fade":
				colour("Colour", 0xFF000000);
				stepper("To (0-1)", "alpha", 1, 0.1, 0, 1, 2, "1 = fully covered, 0 = clear again");
				duration(0.5, "");
				easing();
			case "flash":
				colour("Colour", 0xFFFFFFFF);
				duration(0.5, "How long it takes to fade");
			case "waitenter":
				propGroup.add(UI.text(x, y, FlxG.width - x - 10, "The cutscene stops here until the player presses Enter (in the game).", 12, UI.TEXT_QUIET));
				y += 34;
			case "video":
				dropdown("Video", "file", videoFiles(), "", "videos/ folder (.mp4)");
				propGroup.add(new UIButton(x, y, 200, 22, "Import a video…", function() importVideo(s), "Copy an .mp4 into your mod's videos folder"));
				y += 28;
				propGroup.add(UI.text(x, y, FlxG.width - x - 10, "The video plays over everything, then the cutscene carries on. Videos only play in the game.",
					11, UI.TEXT_QUIET));
				y += 34;
			case "end":
				propGroup.add(UI.text(x, y, FlxG.width - x - 10, "The cutscene ends here (anything after it is skipped).", 12, UI.TEXT_QUIET));
				y += 34;
		}
	}

	function previewSoundButton(x:Float, y:Float, music:Bool):Void
	{
		propGroup.add(new UIButton(x, y, 120, 22, "▶ Listen", function()
		{
			var s = cur();
			if (s != null && s.file != null && s.file != "")
				FlxG.sound.play(music ? Paths.music(s.file) : Paths.sound(s.file), s.volume != null ? s.volume : 1);
		}));
	}

	function dialogueFiles():Array<String>
	{
		var out:Array<String> = [];
		#if sys
		var dirs = [for (d in Paths.modDirs) d + "data/" + song + "/"].concat(["assets/data/" + song + "/"]);
		for (d in dirs)
			if (sys.FileSystem.exists(d))
				for (f in sys.FileSystem.readDirectory(d))
					if (f.toLowerCase().indexOf("dialogue") >= 0 && f.endsWith(".json") && out.indexOf(f) < 0)
						out.push(f);
		#end
		if (out.length == 0)
			out.push("dialogue.json");
		return out;
	}

	function videoFiles():Array<String>
	{
		var out = [for (f in AssetLists.files("videos", ".mp4")) f.name];
		return out.length == 0 ? ["(none)"] : out;
	}

	function importPicture(s:CutStep):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var base = path.substr(0, path.length - 4);
			var name = Paths.formatSong(base.substr(base.lastIndexOf("/") + 1));
			var dest = Paths.savePath("images/cutscenes/" + name);
			var dir = haxe.io.Path.directory(dest);
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			sys.io.File.copy(path, dest + ".png");
			if (sys.FileSystem.exists(base + ".xml"))
				sys.io.File.copy(base + ".xml", dest + ".xml");
			s.file = "cutscenes/" + name;
			changed(true);
			toast.show("Copied to " + dest + ".png", UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a PNG");
		#end
	}

	function importVideo(s:CutStep):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var name = path.substr(path.lastIndexOf("/") + 1);
			var dest = Paths.savePath("videos/" + name);
			var dir = haxe.io.Path.directory(dest);
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			sys.io.File.copy(path, dest);
			s.file = name.substr(0, name.lastIndexOf("."));
			changed(true);
			toast.show("Copied to " + dest, UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "mp4", null, "Choose a video");
		#end
	}

	// ------------------------------------------------------------------ editing

	function addStep(type:String):Void
	{
		var s:CutStep = {time: Math.round(time * 100) / 100, type: type};
		switch (type)
		{
			case "anim":
				s.target = "dad";
				s.anim = "singUP";
			case "move":
				s.target = "bf";
				s.x = 100;
				s.y = 0;
				s.relative = true;
				s.duration = 1;
				s.ease = "quadOut";
			case "camera":
				s.target = "dad";
				s.zoom = 1;
				s.duration = 1;
				s.ease = "quadInOut";
			case "sound":
				s.file = "confirmMenu";
				s.volume = 1;
			case "music":
				s.file = "breakfast";
				s.volume = 1;
				s.loop = true;
			case "show", "hide":
				s.target = "gf";
				s.duration = 0.5;
			case "picture":
				var n = 1;
				while (targets().indexOf("picture" + n) >= 0)
					n++;
				s.target = "picture" + n;
				s.file = "logo";
				s.x = 300;
				s.y = 100;
				s.scale = 0.5;
				s.front = true;
			case "dialogue":
				s.file = dialogueFiles()[0];
			case "fade":
				s.color = "#000000";
				s.alpha = 1;
				s.duration = 0.5;
			case "flash":
				s.color = "#FFFFFF";
				s.duration = 0.5;
			case "video":
				s.file = videoFiles()[0] == "(none)" ? "" : videoFiles()[0];
			default:
		}
		data.steps.push(s);
		sel = data.steps.length - 1;
		changed(true);
	}

	function duplicate():Void
	{
		var s = cur();
		if (s == null)
			return;
		var c:CutStep = Reflect.copy(s);
		c.time = Math.round((s.time + 0.5) * 100) / 100;
		data.steps.push(c);
		sel = data.steps.length - 1;
		changed(true);
	}

	function deleteStep(i:Int):Void
	{
		data.steps.splice(i, 1);
		if (sel >= data.steps.length)
			sel = data.steps.length - 1;
		changed(true);
	}

	/** Something changed: rebuild what shows it. full = also the settings panel. **/
	function changed(full:Bool):Void
	{
		rebuildPlayer();
		buildList();
		buildTimeline();
		if (full)
			buildProps();
		refresh();
	}

	function rebuildAll():Void
	{
		rebuildPlayer();
		buildList();
		buildTimeline();
		buildProps();
		refresh();
	}

	function refresh():Void
	{
		titleTxt.text = "Cutscenes" + (isDirty() ? "  (not saved)" : "");
		updatePlayhead();
	}

	function isDirty():Bool
		return CutsceneData.toText(data) != savedText;

	function save():Void
	{
		var key = CutsceneData.key(song, end);
		var p = Paths.saveTarget(Paths.resolve(key), key);
		#if sys
		var dir = haxe.io.Path.directory(p);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/cutscenes"))
				sys.FileSystem.createDirectory("backups/cutscenes");
			sys.io.File.copy(p, "backups/cutscenes/" + song + "-" + CutsceneData.fileName(end) + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S"));
		}
		if (data.steps.length == 0 && sys.FileSystem.exists(p))
			sys.FileSystem.deleteFile(p);
		else
			sys.io.File.saveContent(p, CutsceneData.toText(data));
		#end
		savedText = CutsceneData.toText(data);
		refresh();
		toast.show(data.steps.length == 0 ? "No steps: the cutscene file was removed" : "Saved " + p, UI.GOOD);
	}

	function testInGame():Void
	{
		if (data.steps.length == 0)
		{
			toast.show("Add some steps first", UI.DANGER);
			return;
		}
		var sw = loadChart();
		if (sw == null)
			return;
		PlayState.SONG = sw;
		PlayState.isStoryMode = false;
		PlayState.storyDifficulty = 1;
		var copy:CutsceneFile = {steps: data.steps.copy(), skippable: data.skippable, hideHud: data.hideHud};
		CutsceneData.sort(copy);
		PlayState.cutsceneTest = {file: copy, song: song, end: end, saved: savedText, data: CutsceneData.toText(data)};
		FlxG.switchState(new PlayState());
	}

	/** Back from "Test in game" with the unsaved steps. **/
	public static function backFromTest(t:Dynamic):Void
	{
		var st = new CutsceneEditorState(t.song, t.end);
		st.pending = t;
		FlxG.switchState(st);
	}

	var pending:Dynamic = null;

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to this cutscene are not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function() FlxG.switchState(new editors.EditorHubState()));

	var dragging:Bool = false;

	override function update(elapsed:Float)
	{
		if (pending != null)
		{
			// restore the unsaved steps after a test
			data = CutsceneData.parse(pending.data);
			savedText = pending.saved == pending.data ? CutsceneData.toText(data) : pending.saved;
			pending = null;
			sel = data.steps.length > 0 ? 0 : -1;
			rebuildAll();
		}
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (playing)
		{
			setTime(time + elapsed);
			if (time >= totalLength() + 0.5)
			{
				playing = false;
				updatePlayhead();
			}
		}
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			var mx = FlxG.mouse.screenX, my = FlxG.mouse.screenY;
			if (FlxG.mouse.justPressed && mx >= TLX && mx <= TLX + TLW && my >= TLY && my <= TLY + 62)
				dragging = true;
			if (!FlxG.mouse.pressed)
				dragging = false;
			if (dragging)
			{
				playing = false;
				setTime((mx - TLX) / TLW * timelineSpan());
			}
			if (FlxG.keys.justPressed.SPACE)
				togglePlay();
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
			else if (FlxG.keys.justPressed.DELETE && cur() != null)
				deleteStep(sel);
		}
	}

	override function destroy()
	{
		// everything goes with the state (the cameras are reset by the switch)
		player = null;
		super.destroy();
	}
}
