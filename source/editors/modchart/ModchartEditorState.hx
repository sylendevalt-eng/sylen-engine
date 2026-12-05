package editors.modchart;

import editors.ui.UI;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import modchart.Modchart;

using StringTools;

/**
	Modchart editor (final phase): moves (keyframes that ease an arrow, a side or every arrow to a new
	place / angle / size / see-through amount) and ready-made effects (wave, drunk, spin, flip…) on a
	timeline in beats. The preview shows the song's real notes with the same maths the game uses.
	One file per song (data/<song>/modchart.json), shared by every difficulty.
**/
class ModchartEditorState extends MusicBeatState
{
	var song:String;
	var data:ModchartFile;
	var savedText:String = "";
	/** "key" or "effect" **/
	var selKind:String = "";
	var sel:Int = -1;
	var beat:Float = 0;
	var playing:Bool = false;
	var keys:Int = 4;
	var notesList:Array<{t:Float, side:Int, lane:Int}> = [];
	var speed:Float = 1;

	var titleTxt:FlxText;
	var toast:UIToast;
	var listGroup:FlxTypedGroup<FlxBasic>;
	var propGroup:FlxTypedGroup<FlxBasic>;
	var timeline:FlxSpriteGroup;
	var playhead:FlxSprite;
	var timeTxt:FlxText;

	// preview
	var cam:FlxCamera;
	var strums:Array<StrumNote> = [];
	var notePool:Array<Note> = [];
	var tmp:ModState = new ModState();

	static inline var LW = 300;
	static inline var PVX = 310;
	static inline var PVY = 40;
	static inline var PVW = 640;
	static inline var PVH = 360;
	static inline var TLX = 310;
	static inline var TLY = 430;
	static inline var TLW = 640;
	static inline var RX = 962;
	static inline var SPAN = 32.0;

	static var lastSong:String;

	public function new(?song:String)
	{
		super();
		this.song = song;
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
		data = Modchart.forSong(song);
		if (data == null)
			data = {keys: [], effects: []};
		savedText = Modchart.toText(data);
		loadSong();

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		titleTxt = UI.text(12, 7, 300, "", 13, UI.TEXT, true);
		add(titleTxt);
		add(new UIDropdown(240, 4, 180, songs, song, function(v) confirmDiscard(function() FlxG.switchState(new ModchartEditorState(v))),
			"The song (one modchart is shared by all its difficulties)"));
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S: saves into the mod you are working on"));
		bx -= 156;
		add(new UIButton(bx, 4, 152, 22, "Test from here", testInGame, "Play the song from the playhead (the bot plays; Esc comes back)"));

		// left: moves and effects
		add(UI.rect(0, 30, LW, FlxG.height - 30, UI.PANEL_LIGHT));
		listGroup = new FlxTypedGroup<FlxBasic>();
		add(listGroup);

		// preview
		cam = new FlxCamera(PVX, PVY, PVW, PVH);
		cam.bgColor = 0xFF101014;
		cam.zoom = PVW / FlxG.width;
		// show the whole game screen (0..1280 × 0..720) in the small view
		cam.scroll.set((FlxG.width - PVW) / 2, (FlxG.height - PVH) / 2);
		FlxG.cameras.add(cam, false);
		buildPreview();

		// timeline
		add(UI.rect(PVX, TLY - 22, TLW, 104, UI.PANEL_LIGHT));
		add(new UIButton(PVX + 4, TLY - 20, 80, 20, "Play", togglePlay, "Space: play / pause with the music"));
		add(new UIButton(PVX + 88, TLY - 20, 80, 20, "To start", function()
		{
			stop();
			setBeat(0);
		}));
		timeTxt = UI.text(PVX + 176, TLY - 18, 400, "", 12, UI.TEXT);
		add(timeTxt);
		timeline = new FlxSpriteGroup();
		add(timeline);
		playhead = new FlxSprite(TLX, TLY).makeGraphic(2, 76, 0xFFFF4060);
		add(playhead);
		add(UI.text(PVX, TLY + 84, TLW, "Click or drag on the timeline to move the playhead. Mouse wheel over it scrolls. Top rows: moves, bottom: effects.", 11,
			UI.TEXT_QUIET));

		add(UI.rect(RX - 6, 30, FlxG.width - RX + 6, FlxG.height - 30, UI.PANEL_LIGHT));
		propGroup = new FlxTypedGroup<FlxBasic>();
		add(propGroup);

		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		rebuildAll();
		super.create();
	}

	// ------------------------------------------------------------------ song + preview

	function loadSong():Void
	{
		var sw:Song.SwagSong = null;
		for (name in [song, song + "-hard", song + "-easy"])
			try
			{
				sw = Song.loadFromJson(name, song);
				break;
			}
			catch (e:Dynamic) {}
		if (sw == null)
			return;
		PlayState.SONG = sw;
		keys = NoteLayout.clampKeys(sw.keys == null ? 4 : sw.keys);
		PlayState.keyCount = keys;
		speed = sw.speed;
		Conductor.mapBPMChanges(sw);
		Conductor.changeBPM(sw.bpm);
		for (sec in sw.notes)
			for (n in sec.sectionNotes)
			{
				var d:Int = Std.int(n[1]);
				if (d < 0)
					continue;
				var player = (d >= keys) != sec.mustHitSection;
				notesList.push({t: n[0], side: player ? 1 : 0, lane: d % keys});
			}
		notesList.sort(function(a, b) return a.t < b.t ? -1 : 1);
	}

	function buildPreview():Void
	{
		var y = options.Settings.downscroll ? FlxG.height - 150 : 50;
		for (side in 0...2)
			for (i in 0...keys)
			{
				var st = new StrumNote(NoteLayout.strumX(keys, i, side), y, i, keys, false);
				st.cameras = [cam];
				st.scrollFactor.set(1, 1);
				st.mod = new ModState();
				strums.push(st);
				add(st);
			}
	}

	function msAt(b:Float):Float
	{
		var bpm = PlayState.SONG != null ? PlayState.SONG.bpm : 100.0, ms = 0.0, step = 0.0;
		for (c in Conductor.bpmChangeMap)
			if (c.stepTime / 4 <= b)
			{
				bpm = c.bpm;
				ms = c.songTime;
				step = c.stepTime;
			}
		return ms + (b - step / 4) * 60000 / bpm;
	}

	function updatePreview():Void
	{
		var down = options.Settings.downscroll;
		var spacing = NoteLayout.spacing(keys);
		var gap = NoteLayout.strumX(keys, 0, 1) - NoteLayout.strumX(keys, 0, 0);
		for (st in strums)
		{
			var side = strums.indexOf(st) >= keys ? 1 : 0;
			Modchart.strum(data, beat, side, st.lane, keys, spacing, gap, down, false, st.mod);
		}
		// notes coming up (heads only)
		var now = msAt(beat);
		var used = 0;
		var k = 0.45 * FlxMath.roundDecimal(speed, 2);
		for (n in notesList)
		{
			if (n.t < now - 200)
				continue;
			if (n.t > now + 2200)
				break;
			var note:Note = null;
			if (used < notePool.length)
				note = notePool[used];
			else
			{
				note = new Note(0, 0, null, false, keys);
				note.cameras = [cam];
				note.scrollFactor.set(1, 1);
				note.mod = new ModState();
				notePool.push(note);
				add(note);
			}
			if (note.noteData != n.lane)
			{
				// a note picture for the right lane
				remove(note, true);
				note.destroy();
				note = new Note(0, n.lane, null, false, keys);
				note.cameras = [cam];
				note.scrollFactor.set(1, 1);
				note.mod = new ModState();
				notePool[used] = note;
				add(note);
			}
			used++;
			var st = strums[n.side * keys + n.lane];
			var dist = (now - n.t) * k;
			note.visible = true;
			note.x = st.x + note.offsetX;
			note.y = down ? st.y + dist : st.y - dist;
			Modchart.note(data, beat, n.side, n.lane, -dist, false, tmp);
			note.mod.copyFrom(tmp);
			note.mod.x += st.mod.x;
			note.mod.y += st.mod.y;
			note.mod.scale *= st.mod.scale;
			note.mod.alpha *= st.mod.alpha;
			note.mod.angle += st.mod.angle;
		}
		for (i in used...notePool.length)
			notePool[i].visible = false;
	}

	// ------------------------------------------------------------------ playback

	function togglePlay():Void
	{
		if (playing)
		{
			stop();
			return;
		}
		playing = true;
		try
		{
			FlxG.sound.playMusic(Paths.inst(song), 0.8, false);
			FlxG.sound.music.time = Math.max(0, msAt(beat));
		}
		catch (e:Dynamic) {}
	}

	function stop():Void
	{
		playing = false;
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		updatePlayhead();
	}

	function setBeat(b:Float):Void
	{
		beat = Math.max(0, b);
		updatePlayhead();
	}

	var viewStart:Float = 0;

	function updatePlayhead():Void
	{
		if (beat < viewStart || beat > viewStart + SPAN)
		{
			viewStart = Math.max(0, Math.floor(beat / 4) * 4 - 4);
			buildTimeline();
		}
		playhead.x = TLX + (beat - viewStart) / SPAN * TLW;
		var sec = msAt(beat) / 1000;
		timeTxt.text = "Beat " + (Math.round(beat * 100) / 100) + "   (" + Std.int(sec / 60) + ":" + StringTools.lpad("" + Std.int(sec % 60), "0", 2) + ")"
			+ (playing ? "  playing" : "");
	}

	// ------------------------------------------------------------------ lists + timeline

	function targetNames():Array<String>
	{
		var out = ["all", "opponent", "player"];
		for (i in 0...keys)
			out.push("opponent" + (i + 1));
		for (i in 0...keys)
			out.push("player" + (i + 1));
		return out;
	}

	static function targetLabel(t:String):String
	{
		if (t == "all")
			return "Every arrow";
		if (t == "opponent")
			return "Opponent side";
		if (t == "player")
			return "Player side";
		if (t.startsWith("opponent"))
			return "Opponent arrow " + t.substr(8);
		if (t.startsWith("player"))
			return "Player arrow " + t.substr(6);
		return t;
	}

	static var PROP_LABELS:Map<String, String> = [
		"x" => "Move X", "y" => "Move Y", "angle" => "Angle", "size" => "Size", "alpha" => "See-through"
	];

	function buildList():Void
	{
		for (m in listGroup.members)
			if (m != null)
				m.destroy();
		listGroup.clear();
		var y = 38.0;
		listGroup.add(UI.text(10, y, 120, "Moves", 13, UI.TEXT, true));
		listGroup.add(new UIButton(LW - 116, y - 2, 110, 22, "Add a move", addKey, "Ease something to a new place / angle / size at the playhead"));
		y += 26;
		var idx = [for (i in 0...data.keys.length) i];
		idx.sort(function(a, b) return data.keys[a].beat < data.keys[b].beat ? -1 : (data.keys[a].beat > data.keys[b].beat ? 1 : a - b));
		var shown = 0;
		for (i in idx)
		{
			if (shown >= 13)
			{
				listGroup.add(UI.text(10, y, LW - 20, "…and " + (idx.length - shown) + " more (pick them on the timeline)", 11, UI.TEXT_QUIET));
				y += 18;
				break;
			}
			var k = data.keys[i], ii = i;
			var b = new UIButton(6, y, LW - 40, 22,
				"b" + (Math.round(k.beat * 100) / 100) + "  " + targetLabel(k.target) + " · " + PROP_LABELS.get(k.prop) + " " + k.value, function()
			{
				select("key", ii);
				setBeat(data.keys[ii].beat);
			});
			b.toggled = selKind == "key" && sel == i;
			listGroup.add(b);
			listGroup.add(new UIButton(LW - 32, y, 26, 22, "✕", function() deleteItem("key", ii)));
			y += 24;
			shown++;
		}
		if (data.keys.length == 0)
		{
			listGroup.add(UI.text(10, y, LW - 20, "None yet.", 11, UI.TEXT_QUIET));
			y += 18;
		}
		y += 10;
		listGroup.add(UI.text(10, y, 120, "Effects", 13, UI.TEXT, true));
		listGroup.add(new UIDropdown(LW - 160, y - 2, 154, ["Add an effect…"].concat([for (e in Modchart.EFFECTS) Modchart.EFFECT_NAMES.get(e)]),
			"Add an effect…", function(v)
		{
			for (e in Modchart.EFFECTS)
				if (Modchart.EFFECT_NAMES.get(e) == v)
					addEffect(e);
		}, "A ready-made effect from the playhead for 8 beats"));
		y += 26;
		for (i in 0...data.effects.length)
		{
			if (y > FlxG.height - 30)
				break;
			var e = data.effects[i], ii = i;
			var b = new UIButton(6, y, LW - 40, 22,
				"b" + e.start + "-" + e.end + "  " + Modchart.EFFECT_NAMES.get(e.effect) + " · " + targetLabel(e.target), function()
			{
				select("effect", ii);
				setBeat(data.effects[ii].start);
			});
			b.toggled = selKind == "effect" && sel == i;
			listGroup.add(b);
			listGroup.add(new UIButton(LW - 32, y, 26, 22, "✕", function() deleteItem("effect", ii)));
			y += 24;
		}
		if (data.effects.length == 0)
			listGroup.add(UI.text(10, y, LW - 20, "None yet.", 11, UI.TEXT_QUIET));
	}

	static var PROP_COLORS:Map<String, Int> = ["x" => 0xFF5DA9FF, "y" => 0xFF6FCF6F, "angle" => 0xFFFFC94D, "size" => 0xFFD08CFF, "alpha" => 0xFFAAAAAA];

	function buildTimeline():Void
	{
		for (m in timeline.members)
			if (m != null)
				m.destroy();
		timeline.clear();
		timeline.add(new FlxSprite(TLX, TLY).makeGraphic(TLW, 76, 0xFF1C1E24));
		for (b in 0...Std.int(SPAN) + 1)
		{
			var beatN = viewStart + b;
			var x = TLX + b / SPAN * TLW;
			timeline.add(new FlxSprite(x, TLY).makeGraphic(1, beatN % 4 == 0 ? 10 : 4, 0xFF60636E));
			if (beatN % 4 == 0)
				timeline.add(UI.text(x + 2, TLY + 1, 30, "" + Std.int(beatN), 9, UI.TEXT_QUIET));
		}
		var rows = ["x" => 0, "y" => 1, "angle" => 2, "size" => 3, "alpha" => 4];
		for (i in 0...data.keys.length)
		{
			var k = data.keys[i];
			if (k.beat + (k.len != null ? k.len : 0) < viewStart || k.beat > viewStart + SPAN)
				continue;
			var x = TLX + (k.beat - viewStart) / SPAN * TLW;
			var y = TLY + 14 + rows.get(k.prop) * 7;
			var col = PROP_COLORS.get(k.prop);
			if (k.len != null && k.len > 0)
			{
				var bar = new FlxSprite(x, y + 2).makeGraphic(Std.int(Math.max(2, k.len / SPAN * TLW)), 3, col);
				bar.alpha = 0.5;
				timeline.add(bar);
			}
			timeline.add(new FlxSprite(x - 2, y).makeGraphic(5, 6, selKind == "key" && sel == i ? 0xFFFFFFFF : col));
		}
		var ey = TLY + 52;
		for (i in 0...data.effects.length)
		{
			var e = data.effects[i];
			if (e.end < viewStart || e.start > viewStart + SPAN)
				continue;
			var x0 = TLX + Math.max(0, (e.start - viewStart) / SPAN) * TLW;
			var x1 = TLX + Math.min(1, (e.end - viewStart) / SPAN) * TLW;
			var bar = new FlxSprite(x0, ey + (i % 3) * 7).makeGraphic(Std.int(Math.max(2, x1 - x0)), 5,
				selKind == "effect" && sel == i ? 0xFFFFFFFF : 0xFFFF9A5C);
			timeline.add(bar);
		}
	}

	// ------------------------------------------------------------------ the picked item

	function select(kind:String, i:Int):Void
	{
		selKind = kind;
		sel = i;
		rebuildAll();
	}

	function buildProps():Void
	{
		for (m in propGroup.members)
			if (m != null)
				m.destroy();
		propGroup.clear();
		var x = RX, y = 40.0, fx = RX + 104, fw = FlxG.width - RX - 114;
		function lbl(t:String)
			propGroup.add(UI.text(x, y + 3, 100, t, 12, UI.TEXT));
		function stepper(name:String, obj:Dynamic, key:String, def:Float, step:Float, min:Float, max:Float, dec:Int, tip:String, ?full:Bool = false)
		{
			lbl(name);
			var v:Dynamic = Reflect.field(obj, key);
			propGroup.add(new UIStepper(fx, y, 130, v == null ? def : v, step, min, max, dec, function(nv)
			{
				Reflect.setField(obj, key, nv);
				changed(full);
			}, tip));
			y += 28;
		}
		function targetDrop(obj:Dynamic)
		{
			lbl("Which arrows");
			var names = targetNames();
			propGroup.add(new UIDropdown(fx, y, fw, [for (n in names) targetLabel(n)], targetLabel(obj.target), function(v)
			{
				for (n in names)
					if (targetLabel(n) == v)
						obj.target = n;
				changed(false);
			}));
			y += 28;
		}
		if (selKind == "key" && sel >= 0 && sel < data.keys.length)
		{
			var k = data.keys[sel];
			propGroup.add(UI.text(x, y, 300, "Move", 14, UI.TEXT, true));
			y += 28;
			stepper("At beat", k, "beat", 0, 0.25, 0, 9999, 2, "When it starts", true);
			stepper("Over (beats)", k, "len", 1, 0.25, 0, 999, 2, "How long it takes (0 = at once)");
			lbl("Curve");
			var eases = cutscenes.CutsceneData.EASES;
			propGroup.add(new UIDropdown(fx, y, fw, eases, k.ease == null ? "linear" : k.ease, function(v)
			{
				k.ease = v;
				changed(false);
			}));
			y += 28;
			targetDrop(k);
			lbl("What");
			propGroup.add(new UIDropdown(fx, y, fw, [for (p in Modchart.PROPS) PROP_LABELS.get(p)], PROP_LABELS.get(k.prop), function(v)
			{
				for (p in Modchart.PROPS)
					if (PROP_LABELS.get(p) == v)
					{
						if (k.prop != p)
							k.value = p == "size" || p == "alpha" ? 1 : 0;
						k.prop = p;
					}
				changed(true);
			}));
			y += 28;
			var mult = k.prop == "size" || k.prop == "alpha";
			stepper("To", k, "value", mult ? 1 : 0, mult ? 0.05 : (k.prop == "angle" ? 15 : 10), mult ? 0 : -5000, mult ? 10 : 5000, 2,
				switch (k.prop)
				{
					case "x": "Pixels to the right (left if below 0) from the normal place";
					case "y": "Pixels down (up if below 0); flips in downscroll";
					case "angle": "Degrees";
					case "size": "1 = normal size";
					default: "1 = solid, 0 = invisible";
				});
			y += 6;
			propGroup.add(UI.text(x, y, FlxG.width - x - 10,
				"Moves are changes from the arrows' normal places, so they work with downscroll and middlescroll. Moves for \"Every arrow\", a side and one arrow add up.",
				11, UI.TEXT_QUIET));
		}
		else if (selKind == "effect" && sel >= 0 && sel < data.effects.length)
		{
			var e = data.effects[sel];
			propGroup.add(UI.text(x, y, 300, Modchart.EFFECT_NAMES.get(e.effect), 14, UI.TEXT, true));
			y += 22;
			propGroup.add(UI.text(x, y, FlxG.width - x - 10, Modchart.EFFECT_TIPS.get(e.effect), 11, UI.TEXT_QUIET));
			y += 26;
			stepper("From beat", e, "start", 0, 1, 0, 9999, 2, "", true);
			stepper("To beat", e, "end", 8, 1, 0, 9999, 2, "", true);
			targetDrop(e);
			var blend = Modchart.BLENDS.indexOf(e.effect) >= 0;
			stepper(blend ? "Amount (0-1)" : "Strength", e, "strength", 1, 0.1, 0, blend ? 1 : 10, 2, blend ? "1 = fully" : "1 = normal");
			if (["wave", "drunk", "tipsy", "spin", "tornado", "bumpy", "confusion"].indexOf(e.effect) >= 0)
				stepper("Speed", e, "speed", 1, 0.1, 0.1, 10, 2, "1 = normal");
			y += 6;
			propGroup.add(UI.text(x, y, FlxG.width - x - 10, "Effects fade in and out over half a beat. Low-end mode makes them gentler and stops Shake.", 11,
				UI.TEXT_QUIET));
		}
		else
			propGroup.add(UI.text(x, y, FlxG.width - x - 10, "Pick a move or an effect on the left (or add one) to change it here.", 12, UI.TEXT_QUIET));
	}

	// ------------------------------------------------------------------ editing

	function addKey():Void
	{
		data.keys.push({
			beat: Math.round(beat * 4) / 4,
			len: 1,
			ease: "quadOut",
			target: "all",
			prop: "y",
			value: 50
		});
		select("key", data.keys.length - 1);
	}

	function addEffect(e:String):Void
	{
		var b = Math.round(beat);
		data.effects.push({
			start: b,
			end: b + 8,
			effect: e,
			target: "all",
			strength: 1,
			speed: 1
		});
		select("effect", data.effects.length - 1);
	}

	function deleteItem(kind:String, i:Int):Void
	{
		if (kind == "key")
			data.keys.splice(i, 1);
		else
			data.effects.splice(i, 1);
		if (selKind == kind && sel >= i)
			sel--;
		if (sel < 0)
			selKind = "";
		rebuildAll();
	}

	function changed(full:Bool):Void
	{
		buildList();
		buildTimeline();
		if (full)
			buildProps();
		refresh();
	}

	function rebuildAll():Void
	{
		buildList();
		buildTimeline();
		buildProps();
		refresh();
	}

	function refresh():Void
	{
		titleTxt.text = "Modcharts" + (isDirty() ? "  (not saved)" : "");
		updatePlayhead();
	}

	function isDirty():Bool
		return Modchart.toText(data) != savedText;

	function save():Void
	{
		var key = Modchart.key(song);
		var p = Paths.saveTarget(Paths.resolve(key), key);
		#if sys
		var dir = haxe.io.Path.directory(p);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/modcharts"))
				sys.FileSystem.createDirectory("backups/modcharts");
			sys.io.File.copy(p, "backups/modcharts/" + song + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".json");
		}
		if (data.keys.length + data.effects.length == 0 && sys.FileSystem.exists(p))
			sys.FileSystem.deleteFile(p);
		else
			sys.io.File.saveContent(p, Modchart.toText(data));
		#end
		savedText = Modchart.toText(data);
		refresh();
		toast.show("Saved " + p, UI.GOOD);
	}

	static var botWas:Bool = false;

	function testInGame():Void
	{
		stop();
		if (PlayState.SONG == null)
			return;
		var copy:ModchartFile = Modchart.parse(Modchart.toText(data));
		botWas = PlayState.botplayOn;
		PlayState.botplayOn = true;
		PlayState.isStoryMode = false;
		PlayState.storyDifficulty = 1;
		PlayState.modchartTest = {
			file: copy,
			song: song,
			beat: beat,
			saved: savedText,
			data: Modchart.toText(data)
		};
		PlayState.hotReloadAt = Math.max(0, msAt(beat) - 500);
		FlxG.switchState(new PlayState());
	}

	/** Back from "Test from here" with the unsaved changes. **/
	public static function backFromTest(t:Dynamic):Void
	{
		PlayState.botplayOn = botWas;
		var st = new ModchartEditorState(t.song);
		st.pending = t;
		FlxG.switchState(st);
	}

	var pending:Dynamic = null;

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to this modchart are not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function()
		{
			stop();
			FlxG.switchState(new editors.EditorHubState());
		});

	var dragging:Bool = false;

	override function update(elapsed:Float)
	{
		if (pending != null)
		{
			data = Modchart.parse(pending.data);
			savedText = pending.saved == pending.data ? Modchart.toText(data) : pending.saved;
			beat = pending.beat;
			pending = null;
			rebuildAll();
		}
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (playing)
		{
			if (FlxG.sound.music != null && FlxG.sound.music.playing)
				beat = Modchart.beatAt(FlxG.sound.music.time);
			else
				beat += elapsed * (PlayState.SONG != null ? PlayState.SONG.bpm : 100) / 60;
			updatePlayhead();
		}
		updatePreview();
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			var mx = FlxG.mouse.screenX, my = FlxG.mouse.screenY;
			var overTl = mx >= TLX && mx <= TLX + TLW && my >= TLY && my <= TLY + 76;
			if (FlxG.mouse.justPressed && overTl)
				dragging = true;
			if (!FlxG.mouse.pressed)
				dragging = false;
			if (dragging)
			{
				if (playing)
					stop();
				setBeat(Math.round((viewStart + (mx - TLX) / TLW * SPAN) * 4) / 4);
			}
			if (overTl && FlxG.mouse.wheel != 0)
			{
				viewStart = Math.max(0, viewStart - FlxG.mouse.wheel * 4);
				buildTimeline();
				playhead.x = TLX + (beat - viewStart) / SPAN * TLW;
			}
			if (FlxG.keys.justPressed.SPACE)
				togglePlay();
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
		}
	}
}
