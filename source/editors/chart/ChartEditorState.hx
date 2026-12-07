package editors.chart;

import chart.CameraSettings;
import chart.CameraSettings.CameraSide;
import scene.SongScene;
import chart.ChartData;
import chart.ChartIO;
import chart.PlaytestResults;
import chart.MidiFile;
import chart.MidiImport;
import editors.chart.ChartChecker;
import editors.chart.ChartHistory;
import editors.chart.EditorSettings;
import editors.chart.EventForms;
import editors.AssetPicker;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.input.keyboard.FlxKey;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.geom.Rectangle;

using StringTools;

/** Everything about the song being edited that must survive a playtest round trip. **/
class EditorSession
{
	public var songId:String = "untitled";
	/** Folder that holds the chart files (absolute or game-relative), or null for a new unsaved song. **/
	public var chartDir:String = null;
	public var diffs:Array<String> = [];
	public var curDiff:String = "normal";
	public var charts:Map<String, Chart> = new Map();
	public var histories:Map<String, ChartHistory> = new Map();
	public var savedVersions:Map<String, Int> = new Map();
	public var instPath:String = null;
	public var vocalFiles:Array<{path:String, owner:Int}> = [];
	public var time:Float = 0;
	public var lastEventName:String = "Hey!";
	public var placeType:String = "";
	public var loopA:Float = -1;
	public var loopB:Float = -1;
	/** Backup of the original file was already made this session (before first overwrite). **/
	public var backedUp:Map<String, Bool> = new Map();
	public var lastAutosave:Float = 0;

	public function new() {}

	public function chart():Chart
		return charts.get(curDiff);

	public function history():ChartHistory
		return histories.get(curDiff);

	public function isDirty(diff:String):Bool
	{
		var h = histories.get(diff);
		return h != null && h.version != savedVersions.get(diff);
	}

	public function anyDirty():Bool
	{
		for (d in diffs)
			if (isDirty(d))
				return true;
		return false;
	}
}

typedef EditorTestInfo =
{
	var startTime:Float;
	var quick:Bool;
	var instPath:String;
	var vocals:Array<{path:String, owner:Int}>;
}

/**
	SylenEngine chart editor.

	Layout (1280×720): menu bar on top, settings panel on the left, the song
	timeline in the middle (opponent lanes left, player lanes right, events
	lane at the edge), an overview strip on the right, and the transport bar,
	shortcut hints and status line at the bottom.
**/
class ChartEditorState extends MusicBeatState
{
	public static var session:EditorSession = null;
	/** Set by PlayState while an editor playtest is running. **/
	public static var test:EditorTestInfo = null;

	// ---- Layout ----
	static inline var GX:Int = 320;
	static inline var GY:Int = 34;
	static inline var GW:Int = 832;
	static inline var GH:Int = 590;
	// Lane sizes and the x of the columns depend on the chart's key count (see relayout()).
	var LANE:Int = 44;
	var NOTE:Int = 40;
	static inline var RULER_W:Int = 50;
	static inline var STRIPE_X:Int = 50;
	static inline var OPP_WAVE_X:Int = 56;
	static inline var WAVE_W:Int = 40;
	var OPP_X:Int = 98;
	var INST_WAVE_X:Int = 280;
	var PLR_X:Int = 326;
	var PLR_WAVE_X:Int = 506;
	var EV_X:Int = 556;
	var EV_W:Int = 270;
	static inline var OV_X:Int = 1160;
	static inline var OV_W:Int = 112;

	/** Note colours by colour letter (A-D are the normal four arrows). **/
	static var LETTER_COLORS:Map<String, FlxColor> = [
		"A" => 0xFFC24B99, "B" => 0xFF00FFFF, "C" => 0xFF12FA05, "D" => 0xFFF9393F, "E" => 0xFFCCCCCC,
		"F" => 0xFFFFFF00, "G" => 0xFF8B4AFF, "H" => 0xFFC00000, "I" => 0xFF0033FF
	];

	/** Key count the grid is currently laid out for. **/
	var gridKeys:Int = 4;

	function laneColor(column:Int):FlxColor
		return LETTER_COLORS.get(NoteLayout.letter(gridKeys, column));

	function laneTail(column:Int):FlxColor
	{
		var c = laneColor(column);
		return FlxColor.fromRGB(Std.int(c.red * 0.62), Std.int(c.green * 0.62), Std.int(c.blue * 0.62));
	}

	/**
		Lay the grid out for a key count. 4 keys (and fewer) keep the normal 44 px lanes;
		more keys share the space, so the event column gets a little narrower.
	**/
	function relayout(keys:Int):Void
	{
		gridKeys = keys;
		EV_W = keys > 4 ? 200 : 270;
		var room = GW - (98 + 6 + 46 + 4 + 50 + EV_W);
		LANE = keys <= 4 ? 44 : Std.int(Math.min(44, room / (keys * 2)));
		NOTE = LANE - 4;
		OPP_X = 98;
		INST_WAVE_X = OPP_X + keys * LANE + 6;
		PLR_X = INST_WAVE_X + 46;
		PLR_WAVE_X = PLR_X + keys * LANE + 4;
		EV_X = PLR_WAVE_X + 50;
		// Note sprites use the art of this key count (and the chart's own note skin, if it has one): rebuild them.
		var skinName:String = null;
		try
		{
			if (chart != null && chart.meta.extraFields.exists("arrowSkin"))
				skinName = Std.string(chart.meta.extraFields.get("arrowSkin"));
		}
		catch (e:Dynamic) {}
		notes.NoteArt.NoteSkins.songSkin = skinName;
		noteFrames = NoteLayout.frames(keys);
		for (n in notePool)
		{
			noteLayer.remove(n, true);
			n.destroy();
		}
		notePool = [];
		if (ghost != null)
		{
			remove(ghost, true);
			ghost.destroy();
		}
		ghost = makeNoteSprite();
		ghost.alpha = 0.45;
		insert(members.indexOf(noteLayer) + 1, ghost);
	}
	static inline var PLAYER_COLOR:FlxColor = 0xFF31B0D1;
	static inline var OPP_COLOR:FlxColor = 0xFFAF66CE;

	var s:EditorSession;
	var chart(get, never):Chart;
	var history(get, never):ChartHistory;

	inline function get_chart():Chart
		return s.chart();

	inline function get_history():ChartHistory
		return s.history();

	var audio:EditorAudio;
	var waveInst:WaveformData;
	var waveVocals:Array<WaveformData> = [];

	var songTime:Float = 0;
	var playing:Bool = false;
	var playClockStart:Float = 0;

	// ---- Drawing ----
	var canvas:FlxSprite;
	var overlay:FlxSprite;
	var overview:FlxSprite;
	var noteFrames:FlxAtlasFrames;
	var countdownCheck:UICheckbox;
	var countdownStyleDrop:UIDropdown;
	var startCoverCheck:UICheckbox;
	var copyBackStep:UIStepper;
	var copySideDrop:UIDropdown;
	var copyEventsCheck:UICheckbox;
	var notePool:Array<FlxSprite> = [];
	var notesUsed:Int = 0;
	var noteLayer:FlxTypedGroup<FlxSprite>;
	var ghost:FlxSprite;
	var textPool:Array<FlxText> = [];
	var textsUsed:Int = 0;
	var textLayer:FlxTypedGroup<FlxText>;
	var rect:Rectangle = new Rectangle();

	// ---- UI ----
	var uiLayer:FlxGroup;
	var tabButtons:Array<UIButton> = [];
	var tabGroups:Array<FlxSpriteGroup> = [];
	var curTab:Int = 0;
	var titleText:FlxText;
	var timeText:FlxText;
	var posText:FlxText;
	var hintText:FlxText;
	var statusText:FlxText;
	var statusRight:FlxText;
	var playButton:UIButton;
	var speedText:FlxText;
	var snapDrop:UIDropdown;

	// ---- Pattern brush (hold B and drag) ----
	static var BRUSHES = ["stream", "stairs up", "stairs down", "roll", "trill", "jackhammer", "zigzag", "spiral"];
	static var brushPattern:String = "stream";
	var brushDrop:UIDropdown;
	var brushing:Bool = false;
	var brushT0:Float = 0;
	var brushLane0:Int = 0;
	var brushT1:Float = 0;
	var brushLane1:Int = 0;

	/** The brush's notes: [time, strum, column] for the stretch dragged so far. **/
	function brushNotes():Array<{time:Float, strum:Int, column:Int}>
	{
		var out = [];
		var strum = laneStrum(brushLane0);
		var c0 = laneColumn(brushLane0);
		// lanes dragged across, on the side where the drag started
		var c1 = laneStrum(brushLane1) == strum ? laneColumn(brushLane1) : (brushLane1 < brushLane0 ? 0 : gridKeys - 1);
		var lo = Std.int(Math.min(c0, c1)), hi = Std.int(Math.max(c0, c1));
		var cols = [for (c in lo...hi + 1) c];
		var a = snapTime(Math.min(brushT0, brushT1), 0), b = snapTime(Math.max(brushT0, brushT1), 0);
		var times:Array<Float> = [];
		var t = a;
		var guard = 0;
		while (t <= b + 0.5 && guard < 4096)
		{
			times.push(t);
			t = chart.beatToTime(chart.timeToBeat(t) + 1 / snapDiv());
			guard++;
		}
		var m = cols.length;
		var seed = Std.int(Math.abs(a)) + 17;
		var prev = -1;
		for (i in 0...times.length)
		{
			var c:Int;
			switch (brushPattern)
			{
				case "stairs up":
					c = cols[i % m];
				case "stairs down":
					c = cols[m - 1 - i % m];
				case "roll":
					// outside in: first, last, second, second last…
					var k = i % m;
					c = cols[k % 2 == 0 ? Std.int(k / 2) : m - 1 - Std.int(k / 2)];
				case "trill":
					c = cols[i % 2 == 0 ? 0 : m - 1];
				case "jackhammer":
					c = cols[0];
				case "zigzag":
					var period = m <= 1 ? 1 : 2 * (m - 1);
					var k = i % period;
					c = cols[k < m ? k : period - k];
				case "spiral":
					// 0, 2, 1, 3 … (every other lane, then the ones between)
					var order = [for (k in 0...m) if (k % 2 == 0) k].concat([for (k in 0...m) if (k % 2 == 1) k]);
					c = cols[order[i % m]];
				default:
					// stream: a mixed run with no repeats in a row (same drag = same pattern)
					seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
					c = cols[(seed >> 16) % m];
					if (m > 1 && c == prev)
						c = cols[(cols.indexOf(c) + 1 + (seed >> 20) % (m - 1)) % m];
			}
			prev = c;
			out.push({time: times[i], strum: strum, column: c});
		}
		return out;
	}

	function finishBrush():Void
	{
		brushing = false;
		var made = brushNotes();
		if (made.length == 0)
			return;
		var strum = made[0].strum;
		var a = made[0].time - 0.5, b = made[made.length - 1].time + 0.5;
		var cols = [for (n in made) n.column];
		var lo = Lambda.fold(cols, function(c, acc) return c < acc ? c : acc, 999), hi = Lambda.fold(cols, function(c, acc) return c > acc ? c : acc, -1);
		var c0 = laneColumn(brushLane0);
		var c1 = laneStrum(brushLane1) == strum ? laneColumn(brushLane1) : c0;
		lo = Std.int(Math.min(lo, Math.min(c0, c1)));
		hi = Std.int(Math.max(hi, Math.max(c0, c1)));
		var e = history.begin("Pattern brush (" + brushPattern + ")");
		for (n in chart.notes.copy())
			if (n.strum == strum && n.column >= lo && n.column <= hi && n.time >= a && n.time <= b)
				e.removeNote(n);
		for (m in made)
			e.addNote(new ChartNote(m.time, m.strum, m.column, 0, s.placeType));
		history.commit(e);
		chart.sortNotes();
		toast.show(made.length + " notes (" + brushPattern + ")", null, 2);
		refreshAll();
	}
	public var toast:UIToast;
	var tooltip:UITooltip;
	var hsPlayerBtn:UIButton;
	var hsOppBtn:UIButton;
	var metroBtn:UIButton;

	// Song tab
	var songNameField:UITextField;
	var bpmStepper:UIStepper;
	var speedStepper:UIStepper;
	var offsetStepper:UIStepper;
	var keysStepper:UIStepper;
	var p1Field:UITextField;
	var p2Field:UITextField;
	var gfField:UITextField;
	var stageField:UITextField;
	var voicesCheck:UICheckbox;
	var diffDrop:UIDropdown;
	var audioInfo:FlxText;
	// Section tab
	var secTitle:FlxText;
	var secName:UITextField;
	var secJump:UIDropdown;
	var secBeats:UIStepper;
	var secCamera:UICheckbox;
	var secGF:UICheckbox;
	var secAlt:UICheckbox;
	var secChangeBpm:UICheckbox;
	var secBpm:UIStepper;
	var keepOnBeats:UICheckbox;
	var sectionClipboard:Array<ChartNote> = null;
	// Note tab
	var noteTitle:FlxText;
	var noteTime:UITextField;
	var noteHold:UIStepper;
	var noteTypeDrop:UIDropdown;
	var noteTypeInfo:FlxText;
	var placeTypeDrop:UIDropdown;
	// Event tab
	var evPlaceDrop:UIDropdown;
	var evInfo:FlxText;
	var evTitle:FlxText;
	var evName:UIDropdown;
	var evV1:UITextField;
	var evV2:UITextField;
	var evV1Hint:FlxText;
	var evV2Hint:FlxText;
	var evTime:UITextField;
	var evShared:UICheckbox;
	var evForm:EventFormView;
	var evRaw:UICheckbox;
	var evRawY:Float = 0;
	var historyText:FlxText;
	var historyLine:FlxSprite;
	var historyTitle:FlxText;

	// ---- Interaction state ----
	var hoverLane:Int = -2; // -1 = events lane, 0..7 = note lanes (0-3 opponent, 4-7 player), -2 = none
	var hoverTime:Float = 0;
	var dragMode:Int = 0; // 0 none, 1 hold-draw, 2 move, 3 box, 4 scrub, 5 overview, 6 event move
	var dragNote:ChartNote = null;
	var dragEdit:ChartEdit = null;
	var dragStartTime:Float = 0;
	var dragStartLane:Int = 0;
	var dragOriginals:Array<{n:ChartNote, time:Float, strum:Int, column:Int}> = [];
	var dragEvent:ChartEvent = null;
	var dragEventStart:Float = 0;
	var boxX0:Float = 0;
	var boxY0:Float = 0;
	var boxTime0:Float = 0;
	var mouseDownX:Float = 0;
	var mouseDownY:Float = 0;
	var dragMoved:Bool = false;
	var clipboard:Array<ChartNote> = [];
	var clipboardEvents:Array<ChartEvent> = [];
	var selectedEvent:ChartEvent = null;
	var lastSelectionKey:String = "";

	// Live input
	// Live input: one slot per lane (up to 9)
	var liveHeld:Array<ChartNote> = [for (i in 0...NoteLayout.MAX_KEYS) null];
	var liveEdit:Array<ChartEdit> = [for (i in 0...NoteLayout.MAX_KEYS) null];
	var liveStart:Array<Float> = [for (i in 0...NoteLayout.MAX_KEYS) 0];

	// Sounds
	var hitsound:FlxSound;
	var hitsoundOpp:FlxSound;
	var metroHi:FlxSound;
	var metroLo:FlxSound;
	var lastTickTime:Float = 0;

	var checkIssues:Array<CheckIssue> = [];
	var helpOverlay:FlxSpriteGroup = null;
	var autosaveTimer:Float = 0;
	var savedSoundKeys:Array<Array<FlxKey>> = null;

	public function new(?newSession:EditorSession)
	{
		super();
		if (newSession != null)
			session = newSession;
	}

	// =====================================================================
	// Opening songs
	// =====================================================================

	/** Open the editor on a song from the game's assets (e.g. from PlayState with key 7). **/
	public static function openSong(songId:String, ?diff:String, ?time:Float = 0):ChartEditorState
	{
		var sess = loadSession(songDataDir(songId), Paths.formatSong(songId), diff);
		if (sess != null)
			sess.time = time;
		return new ChartEditorState(sess);
	}

	/** Load every difficulty of a song folder. Returns null and shows nothing if none could be read. **/
	public static function loadSession(dir:String, songId:String, ?preferDiff:String):EditorSession
	{
		var sess = new EditorSession();
		sess.songId = songId;
		sess.chartDir = dir;
		var files = listChartFiles(dir, songId);
		for (f in files)
		{
			var raw = Song.readText(dir + "/" + f.file);
			if (raw == null)
				continue;
			try
			{
				var c = ChartIO.parse(raw, dir + "/" + f.file);
				var ev = Song.readText(dir + "/events.json");
				if (ev != null)
					ChartIO.mergeEventsFile(c, ev);
				sess.diffs.push(f.diff);
				sess.charts.set(f.diff, c);
				var h = new ChartHistory(c);
				sess.histories.set(f.diff, h);
				sess.savedVersions.set(f.diff, h.version);
			}
			catch (e:Dynamic)
			{
				trace('Could not load ${f.file}: $e');
				lastLoadErrors.push(f.file + ": " + Std.string(e));
			}
		}
		if (sess.diffs.length == 0)
			return null;
		sess.curDiff = (preferDiff != null && sess.diffs.indexOf(preferDiff) >= 0) ? preferDiff : (sess.diffs.indexOf("normal") >= 0 ? "normal" : sess.diffs[0]);
		var c = sess.charts.get(sess.curDiff);
		findAudio(sess, c.meta.song);
		return sess;
	}

	public static var lastLoadErrors:Array<String> = [];

	/** Chart files for a song: id.json (normal), id-easy.json, id-hard.json, id-<anything>.json **/
	public static function listChartFiles(dir:String, songId:String):Array<{file:String, diff:String}>
	{
		var out:Array<{file:String, diff:String}> = [];
		var names:Array<String> = [];
		#if sys
		if (sys.FileSystem.exists(dir) && sys.FileSystem.isDirectory(dir))
			names = sys.FileSystem.readDirectory(dir);
		#end
		for (a in openfl.utils.Assets.list())
			if (a.startsWith(dir + "/") && a.endsWith(".json"))
			{
				var n = a.substr(dir.length + 1);
				if (n.indexOf("/") < 0 && names.indexOf(n) < 0)
					names.push(n);
			}
		var id = songId.toLowerCase();
		for (n in names)
		{
			var l = n.toLowerCase();
			if (!l.endsWith(".json") || l == "events.json" || l == "songinfo.json" || l == "hud.json" || l.endsWith(".claude.json"))
				continue;
			var base = l.substr(0, l.length - 5);
			if (base == id)
				out.push({file: n, diff: "normal"});
			else if (base.startsWith(id + "-"))
				out.push({file: n, diff: base.substr(id.length + 1)});
		}
		var order = ["easy", "normal", "hard"];
		out.sort(function(a, b)
		{
			var ia = order.indexOf(a.diff), ib = order.indexOf(b.diff);
			if (ia < 0)
				ia = 10;
			if (ib < 0)
				ib = 10;
			if (ia != ib)
				return ia - ib;
			return a.diff < b.diff ? -1 : 1;
		});
		return out;
	}

	public static function chartFileName(songId:String, diff:String):String
		return diff == "normal" ? songId + ".json" : songId + "-" + diff + ".json";

	/** Find the instrumental and vocals for a song (base game, Psych layouts). **/
	public static function findAudio(sess:EditorSession, songName:String):Void
	{
		var id = sess.songId;
		var dirs:Array<String> = [];
		if (sess.chartDir != null)
		{
			var d = sess.chartDir.replace("\\", "/");
			var parts = d.split("/");
			if (parts.length >= 2)
			{
				var root = parts.slice(0, parts.length - 2).join("/");
				dirs.push((root == "" ? "" : root + "/") + "songs/" + id);
			}
			dirs.push(d);
		}
		dirs.push("assets/songs/" + id);
		sess.instPath = null;
		sess.vocalFiles = [];
		for (dir in dirs)
		{
			var inst = dir + "/Inst.ogg";
			if (fileExists(inst))
			{
				sess.instPath = inst;
				sess.vocalFiles = vocalsIn(dir);
				return;
			}
		}
		// Original game layout: assets/music/<Song>_Inst.ogg
		var names = [songName, capitalize(id), capitalize(songName), id];
		for (n in names)
		{
			if (n == null)
				continue;
			var inst = "assets/music/" + n + "_Inst.ogg";
			if (fileExists(inst))
			{
				sess.instPath = inst;
				var v = "assets/music/" + n + "_Voices.ogg";
				if (fileExists(v))
					sess.vocalFiles.push({path: v, owner: -1});
				return;
			}
		}
	}

	/** Vocals in a song folder: Voices-bf + Voices-dad (or Voices-Player + Voices-Opponent), else Voices. **/
	public static function vocalsIn(dir:String):Array<{path:String, owner:Int}>
	{
		var out:Array<{path:String, owner:Int}> = [];
		for (pair in [{names: ["Voices-bf", "Voices-Player"], owner: 0}, {names: ["Voices-dad", "Voices-Opponent"], owner: 1}])
			for (n in pair.names)
				if (fileExists(dir + "/" + n + ".ogg"))
				{
					out.push({path: dir + "/" + n + ".ogg", owner: pair.owner});
					break;
				}
		if (out.length == 0 && fileExists(dir + "/Voices.ogg"))
			out.push({path: dir + "/Voices.ogg", owner: -1});
		return out;
	}

	/** Folder holding a song's charts: a mod's data/<song> wins over the base game's. **/
	public static function songDataDir(songId:String):String
	{
		var key = "data/" + Paths.formatSong(songId);
		#if sys
		for (d in Paths.modDirs)
			if (sys.FileSystem.exists(d + key) && sys.FileSystem.isDirectory(d + key))
				return d + key;
		#end
		return "assets/" + key;
	}

	static function capitalize(s:String):String
	{
		if (s == null || s.length == 0)
			return s;
		var parts = s.split("-");
		return [for (p in parts) p.charAt(0).toUpperCase() + p.substr(1)].join("-");
	}

	static function fileExists(path:String):Bool
	{
		#if sys
		if (sys.FileSystem.exists(path))
			return true;
		#end
		return openfl.utils.Assets.exists(path);
	}

	/** Songs available in the game folder (assets/data/<song>/ with chart files). **/
	public static function listGameSongs():Array<String>
	{
		var out:Array<String> = [];
		#if sys
		var roots = [for (m in Paths.modDirs) m + "data"];
		roots.push("assets/data");
		for (root in roots)
			if (sys.FileSystem.exists(root) && sys.FileSystem.isDirectory(root))
				for (d in sys.FileSystem.readDirectory(root))
					if (out.indexOf(d) < 0 && sys.FileSystem.isDirectory(root + "/" + d) && listChartFiles(root + "/" + d, d).length > 0)
						out.push(d);
		#end
		out.sort(function(a, b) return a < b ? -1 : 1);
		return out;
	}

	// =====================================================================
	// Setup
	// =====================================================================

	override function create()
	{
		EditorSettings.load();
		UI.reset();
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		// The game's 0 / - / + volume keys would fire while typing numbers
		savedSoundKeys = [FlxG.sound.muteKeys, FlxG.sound.volumeDownKeys, FlxG.sound.volumeUpKeys];
		FlxG.sound.muteKeys = [];
		FlxG.sound.volumeDownKeys = [];
		FlxG.sound.volumeUpKeys = [];
		FlxG.mouse.visible = true;
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();

		if (session == null)
			session = newEmptySession("Untitled", 100);
		s = session;

		var bg = UI.rect(0, 0, FlxG.width, FlxG.height, UI.BG);
		add(bg);

		canvas = new FlxSprite(GX, GY);
		canvas.makeGraphic(GW, GH, UI.BG, true);
		add(canvas);

		noteFrames = NoteLayout.frames(4);
		noteLayer = new FlxTypedGroup<FlxSprite>();
		add(noteLayer);
		ghost = makeNoteSprite();
		ghost.alpha = 0.45;
		add(ghost);

		overlay = new FlxSprite(GX, GY);
		overlay.makeGraphic(GW, GH, 0x00000000, true);
		add(overlay);

		textLayer = new FlxTypedGroup<FlxText>();
		add(textLayer);

		overview = new FlxSprite(OV_X, GY);
		overview.makeGraphic(OV_W, GH, UI.PANEL, true);
		add(overview);

		uiLayer = new FlxGroup();
		add(uiLayer);
		buildChrome();
		buildPanels();
		buildPreview();

		hitsound = FlxG.sound.load('assets/sounds/editor/hitsound.ogg');
		hitsoundOpp = FlxG.sound.load('assets/sounds/editor/hitsound_opp.ogg');
		metroHi = FlxG.sound.load('assets/sounds/editor/metronome_hi.ogg');
		metroLo = FlxG.sound.load('assets/sounds/editor/metronome_lo.ogg');

		toast = new UIToast();
		add(toast);
		tooltip = new UITooltip();
		add(tooltip);

		audio = new EditorAudio();
		loadAudio();

		songTime = s.time;
		test = null;
		prepareCameraTriggers();
		refreshAll();

		super.create();

		if (lastLoadErrors.length > 0)
		{
			UIDialog.message("Some charts could not be opened", lastLoadErrors.join("\n"));
			lastLoadErrors = [];
		}
		if (!PlaytestResults.isEmpty())
			toast.show("Playtest finished: timing heatmap updated (View → Timing heatmap)", UI.GOOD, 3.5);
	}

	public static function newEmptySession(name:String, bpm:Float):EditorSession
	{
		var sess = new EditorSession();
		sess.songId = name.toLowerCase().replace(" ", "-");
		var c = new Chart();
		c.meta.song = name;
		c.meta.bpm = bpm;
		for (i in 0...16)
			c.sections.push(new ChartSection(4, i % 2 == 1));
		c.rebuildTiming();
		sess.diffs = ["normal"];
		sess.curDiff = "normal";
		sess.charts.set("normal", c);
		var h = new ChartHistory(c);
		sess.histories.set("normal", h);
		sess.savedVersions.set("normal", h.version);
		return sess;
	}

	function loadAudio():Void
	{
		audio.load(s.instPath, s.vocalFiles);
		audio.instVolume = EditorSettings.instVolume;
		audio.vocalVolume = EditorSettings.vocalVolume;
		audio.applyVolumes();
		waveInst = null;
		waveVocals = [];
		if (true)
		{
			if (s.instPath != null)
				waveInst = WaveformData.fromFile(s.instPath);
			for (v in s.vocalFiles)
				waveVocals.push(WaveformData.fromFile(v.path));
		}
		if (audio.hasInst())
			chart.ensureSectionsUntil(audio.length);
	}

	function makeNoteSprite():FlxSprite
	{
		var n = new FlxSprite();
		n.frames = noteFrames;
		for (i in 0...gridKeys)
			n.animation.addByPrefix(Std.string(i), 'L$i note');
		n.animation.play('0');
		n.setGraphicSize(NOTE);
		n.updateHitbox();
		n.antialiasing = true;
		return n;
	}

	// ---------------------------------------------------------------------
	// Top bar, transport, hints, status
	// ---------------------------------------------------------------------

	function buildChrome():Void
	{
		uiLayer.add(UI.rect(0, 0, FlxG.width, 26, UI.PANEL));
		uiLayer.add(UI.rect(0, 26, FlxG.width, 1, UI.BORDER));
		var menus:Array<{name:String, items:Void->Array<UIMenuItem>}> = [
			{name: "File", items: fileMenu},
			{name: "Edit", items: editMenu},
			{name: "View", items: viewMenu},
			{name: "Audio", items: audioMenu},
			{name: "Test", items: testMenu},
			{name: "Tools", items: toolsMenu},
			{name: "Help", items: helpMenu}
		];
		var mx = 6;
		for (m in menus)
		{
			var w = m.name.length * 9 + 22;
			var make = m.items;
			var bx = mx;
			var b = new UIButton(bx, 2, w, 22, m.name, function() new UIMenuPopup(bx, 26, make()).open());
			uiLayer.add(b);
			mx += w + 2;
		}
		titleText = UI.text(400, 5, FlxG.width - 410, "", 12, UI.TEXT_QUIET);
		titleText.alignment = RIGHT;
		uiLayer.add(titleText);

		// Panel and timeline frames
		uiLayer.add(UI.box(8, GY, 302, GH, UI.PANEL, UI.BORDER));

		// Transport bar
		var ty = GY + GH + 8;
		uiLayer.add(UI.box(8, ty, FlxG.width - 16, 34, UI.PANEL, UI.BORDER));
		playButton = new UIButton(14, ty + 5, 40, 24, "▶", togglePlay, "Play / pause (" + EditorSettings.label("play") + ")");
		uiLayer.add(playButton);
		timeText = UI.text(62, ty + 8, 210, "", 13);
		uiLayer.add(timeText);
		posText = UI.text(270, ty + 9, 220, "", 12, UI.TEXT_QUIET);
		uiLayer.add(posText);
		uiLayer.add(UI.text(486, ty + 9, 50, "Speed", 12, UI.TEXT_QUIET));
		uiLayer.add(new UIButton(530, ty + 5, 24, 24, "−", function() changeRate(-0.05), "Slower (" + EditorSettings.label("speed_down") + ")"));
		speedText = UI.text(556, ty + 9, 50, "", 12);
		speedText.alignment = CENTER;
		uiLayer.add(speedText);
		uiLayer.add(new UIButton(608, ty + 5, 24, 24, "+", function() changeRate(0.05), "Faster (" + EditorSettings.label("speed_up") + ")"));
		uiLayer.add(UI.text(644, ty + 9, 40, "Snap", 12, UI.TEXT_QUIET));
		snapDrop = new UIDropdown(682, ty + 6, 86, [for (i in 0...EditorSettings.SNAPS.length) EditorSettings.snapLabel(i)],
			EditorSettings.snapLabel(EditorSettings.snapIndex), function(v)
		{
			for (i in 0...EditorSettings.SNAPS.length)
				if (EditorSettings.snapLabel(i) == v)
					EditorSettings.snapIndex = i;
			EditorSettings.flush();
		}, "Grid snap. Notes are placed on these lines. Hold Alt to place freely. (" + EditorSettings.label("snap_down") + " / "
			+ EditorSettings.label("snap_up") + ")");
		uiLayer.add(snapDrop);
		uiLayer.add(UI.text(778, ty + 9, 40, "Zoom", 12, UI.TEXT_QUIET));
		uiLayer.add(new UIButton(818, ty + 5, 24, 24, "−", function() zoom(-1), "Zoom out (" + EditorSettings.label("zoom_out") + ", or Ctrl + mouse wheel)"));
		uiLayer.add(new UIButton(844, ty + 5, 24, 24, "+", function() zoom(1), "Zoom in (" + EditorSettings.label("zoom_in") + ", or Ctrl + mouse wheel)"));
		brushDrop = new UIDropdown(874, ty + 6, 110, [for (p in BRUSHES) "Brush: " + p], "Brush: " + brushPattern, function(v)
		{
			brushPattern = v.substr(7);
		}, "Pattern brush: hold B and drag over lanes to fill that stretch with this pattern (taps, in the snap you picked).");
		uiLayer.add(brushDrop);
		hsOppBtn = new UIButton(990, ty + 5, 90, 24, "Opp. clicks", function()
		{
			EditorSettings.hitsoundsOpponent = !EditorSettings.hitsoundsOpponent;
			EditorSettings.flush();
		}, "Hitsound when an opponent note passes the playhead");
		uiLayer.add(hsOppBtn);
		hsPlayerBtn = new UIButton(1084, ty + 5, 90, 24, "Player clicks", function()
		{
			EditorSettings.hitsoundsPlayer = !EditorSettings.hitsoundsPlayer;
			EditorSettings.flush();
		}, "Hitsound when a player note passes the playhead (" + EditorSettings.label("hitsounds") + " toggles both)");
		uiLayer.add(hsPlayerBtn);
		metroBtn = new UIButton(1178, ty + 5, 92, 24, "Metronome", function()
		{
			EditorSettings.metronome = !EditorSettings.metronome;
			EditorSettings.flush();
		}, "Tick on every beat (" + EditorSettings.label("metronome") + ")");
		uiLayer.add(metroBtn);

		// Hints and status
		hintText = UI.text(12, ty + 40, FlxG.width - 24, "", 12, UI.TEXT);
		uiLayer.add(hintText);
		statusText = UI.text(12, ty + 60, 760, "", 11, UI.TEXT_QUIET);
		uiLayer.add(statusText);
		statusRight = UI.text(640, ty + 60, FlxG.width - 652, "", 11, UI.TEXT_QUIET);
		statusRight.alignment = RIGHT;
		uiLayer.add(statusRight);
	}

	// ---------------------------------------------------------------------
	// Left panel: Song / Section / Note / Event tabs
	// ---------------------------------------------------------------------

	function buildPanels():Void
	{
		var names = ["Song", "Section", "Note", "Event", "Camera"];
		var tw = 56;
		for (i in 0...names.length)
		{
			var idx = i;
			var b = new UIButton(14 + i * (tw + 2), GY + 6, tw, 24, names[i], function() selectTab(idx));
			tabButtons.push(b);
			uiLayer.add(b);
			var g = new FlxSpriteGroup();
			tabGroups.push(g);
			uiLayer.add(g);
		}
		buildSongTab(tabGroups[0]);
		buildSectionTab(tabGroups[1]);
		buildNoteTab(tabGroups[2]);
		buildEventTab(tabGroups[3]);
		buildCameraTab(tabGroups[4]);

		// History list under the tabs
		historyLine = UI.rect(16, GY + GH - 118, 286, 1, UI.BORDER);
		uiLayer.add(historyLine);
		historyTitle = UI.text(16, GY + GH - 112, 280, "Recent changes", 12, UI.TEXT, true);
		uiLayer.add(historyTitle);
		historyText = UI.text(16, GY + GH - 92, 286, "", 11, UI.TEXT_QUIET);
		uiLayer.add(historyText);
		selectTab(0);
	}

	function selectTab(i:Int):Void
	{
		curTab = i;
		for (k in 0...tabGroups.length)
		{
			tabGroups[k].visible = tabGroups[k].active = (k == i);
			tabButtons[k].toggled = (k == i);
		}
		// The Event tab's menus need the whole panel height
		historyLine.visible = historyTitle.visible = historyText.visible = i != 3;
		refreshPanels();
	}

	/** label + text box + "…" search button; the label turns red with "missing" when the name isn't found. **/
	var assetLabels:Array<{l:FlxText, f:UITextField, kind:String, base:String}> = [];

	function assetField(g:FlxSpriteGroup, x:Float, y:Float, name:String, kind:String, tip:String, onSet:String->Void):UITextField
	{
		var l = label(g, x, y, name, true, 108);
		var f = new UITextField(x + 110, y - 2, 142, "", function(v) onSet(v.trim()), tip);
		g.add(f);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() openAssetPicker(kind, f.text, function(v) onSet(v)), "Search the list of " + AssetLists.kindName(kind) + "s (base game and mods)"));
		assetLabels.push({l: l, f: f, kind: kind, base: name});
		return f;
	}

	function refreshAssetLabels():Void
	{
		for (a in assetLabels)
		{
			var ok = AssetLists.exists(a.kind, a.f.text);
			a.l.text = ok ? a.base : a.base + " (missing!)";
			a.l.color = ok ? UI.TEXT_QUIET : 0xFFFF6A6A;
		}
	}

	/** Searchable list for an asset field. For animations, lists the chart's characters' animations. **/
	function openAssetPicker(kind:String, current:String, pick:String->Void):Void
	{
		var items = AssetLists.forKind(kind, [chart.meta.player1, chart.meta.player2, chart.meta.gfVersion]);
		AssetPickerPopup.show(kind, current, items, pick, FlxG.mouse.screenX - 170, FlxG.mouse.screenY - 40);
	}

	inline function label(g:FlxSpriteGroup, x:Float, y:Float, t:String, ?quiet:Bool = true, w:Float = 280):FlxText
	{
		var l = UI.text(x, y, w, t, 12, quiet ? UI.TEXT_QUIET : UI.TEXT);
		g.add(l);
		return l;
	}

	function buildSongTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = GY + 40;
		label(g, x, y, "Song name");
		songNameField = new UITextField(x + 110, y - 2, 172, "", function(v) setMeta("Rename song", function(m) m.song = v), "Name shown in game. Also used to find base-game audio files.");
		g.add(songNameField);
		y += 30;
		label(g, x, y, "Difficulty");
		diffDrop = new UIDropdown(x + 110, y - 2, 110, [], "", function(v) switchDiff(v), "Each difficulty is its own chart file.");
		g.add(diffDrop);
		g.add(new UIButton(x + 224, y - 2, 58, 22, "+ New", addDifficultyPrompt, "Add a difficulty (copy of the current one or empty)"));
		y += 30;
		label(g, x, y, "Starting BPM");
		bpmStepper = new UIStepper(x + 110, y - 2, 120, 100, 1, 1, 999, 3, function(v) changeBaseBpm(v), "Beats per minute at the start of the song. Use the Section tab for tempo changes.");
		g.add(bpmStepper);
		g.add(new UIButton(x + 234, y - 2, 48, 22, "Tap", openTapTempo, "Tap tempo: tap along with the song to find its BPM"));
		y += 30;
		label(g, x, y, "Scroll speed");
		speedStepper = new UIStepper(x + 110, y - 2, 172, 1, 0.1, 0.1, 10, 2, function(v) setMeta("Scroll speed", function(m) m.speed = v), "How fast notes move in game.");
		g.add(speedStepper);
		y += 30;
		label(g, x, y, "Audio offset (ms)");
		offsetStepper = new UIStepper(x + 110, y - 2, 120, 0, 1, -2000, 2000, 0, function(v) setMeta("Audio offset", function(m) m.offset = v),
			"Moves the audio against the beat lines (same as Psych's Audio Offset). Use a negative number when the song has extra silence at the start. Shift+click = 10 ms.");
		g.add(offsetStepper);
		g.add(new UIButton(x + 234, y - 2, 48, 22, "Find", findFirstBeat,
			"Line up the first beat: finds where the music starts and moves the audio so it sits on a beat line. Check it with the metronome (M)."));
		y += 30;
		label(g, x, y, "Keys");
		keysStepper = new UIStepper(x + 110, y - 2, 172, 4, 1, NoteLayout.MIN_KEYS, NoteLayout.MAX_KEYS, 0, function(v) changeKeyCount(Std.int(v)),
			"Lanes per side, 1 to 9. 4 is normal FNF. Saved in a small <chart>.claude.json file next to the chart.");
		g.add(keysStepper);
		y += 30;
		p1Field = assetField(g, x, y, "Player", "char", "Character name for the player (BF) side", function(v) setMeta("Player character", function(m) m.player1 = v));
		y += 28;
		p2Field = assetField(g, x, y, "Opponent", "char", "Character name for the opponent side", function(v) setMeta("Opponent character", function(m) m.player2 = v));
		y += 28;
		gfField = assetField(g, x, y, "Girlfriend", "char", "Girlfriend's character (gf, gf-car, gf-christmas, gf-pixel…)", function(v) setMeta("Girlfriend character", function(m) m.gfVersion = v));
		y += 28;
		stageField = assetField(g, x, y, "Stage", "stage", "Stage name. Blank = the base game's stage for this song.", function(v) setMeta("Stage", function(m) m.stage = v));
		y += 30;
		voicesCheck = new UICheckbox(x, y, "Song has vocals", true, function(v) setMeta("Vocals on/off", function(m) m.needsVoices = v), "Off = only the instrumental plays (like Tutorial)");
		g.add(voicesCheck);
		countdownCheck = new UICheckbox(x + 146, y, "Countdown at start", true, function(v) setMeta("Countdown on/off", function(m)
		{
			if (v)
				m.extraFields.remove("countdown");
			else
				m.extraFields.set("countdown", false);
		}), "Off = no 3-2-1-Go when the song starts, just a short silent wait. (The Countdown event can still play one later.)");
		g.add(countdownCheck);
		y += 28;
		label(g, x, y + 3, "Countdown style");
		countdownStyleDrop = new UIDropdown(x + 130, y, 152, [""].concat(hud.Countdowns.list()), "", function(v) setMeta("Countdown style", function(m)
		{
			if (v == "")
				m.extraFields.remove("countdownStyle");
			else
				m.extraFields.set("countdownStyle", v);
		}), "The 3-2-1-Go look (empty = automatic: pixel on pixel stages). Make styles in the Countdown Editor.");
		g.add(countdownStyleDrop);
		y += 28;
		startCoverCheck = new UICheckbox(x, y, "Start covered", false, function(v) setMeta("Start cover", function(m)
		{
			if (v)
				m.extraFields.set("startCover", m.extraFields.exists("startCover") ? m.extraFields.get("startCover") : "000000");
			else
				m.extraFields.remove("startCover");
		}), "The song starts behind a solid colour (Screen Flash layer 1) until the first flash on layer 1, e.g. in the pre-song lane.");
		g.add(startCoverCheck);
		g.add(new UIButton(x + 146, y - 2, 136, 22, "Cover colour…", function()
		{
			var cur = chart.meta.extraFields.exists("startCover") ? Std.string(chart.meta.extraFields.get("startCover")) : "000000";
			new editors.notes.NoteTypeEditorState.ColorPopup(FlxColor.fromString("#" + cur), function(c) setMeta("Start cover", function(m)
				m.extraFields.set("startCover", c.toHexString(false, false)))).open();
		}));
		y += 26;
		audioInfo = label(g, x, y, "", true, 284);
		y += 48;
		g.add(new UIButton(x, y, 136, 24, "Choose audio…", chooseAudio, "Pick the instrumental (Inst) file. Vocals next to it are found automatically."));
		g.add(new UIButton(x + 146, y, 136, 24, "Reload audio", function()
		{
			findAudio(s, chart.meta.song);
			loadAudio();
			toast.show("Audio reloaded");
		}, "Look for the song's audio files again"));
	}

	/**
		Camera tab: the Character Camera triggers. One sits at every turn change (added for you);
		each one says who the camera looks at and how it gets there (its own settings).
	**/
	var camStatus:FlxText;
	var camForm:EventFormView;

	function cameraTriggers():Array<ChartEvent>
		return [for (ev in chart.events) if (ev.name == CC) ev];

	/** The trigger in charge at a time (the last one at or before it). **/
	function activeTrigger(t:Float):ChartEvent
	{
		var cur:ChartEvent = null;
		for (ev in cameraTriggers())
			if (ev.time <= t + 1)
				cur = ev;
		return cur;
	}

	function selectTrigger(ev:ChartEvent):Void
	{
		if (ev == null)
			return;
		clearSelection();
		selectedEvent = ev;
		setTime(ev.time);
		refreshAll();
	}

	function buildCameraTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = GY + 40;
		label(g, x, y, "Character Camera triggers", false);
		y += 22;
		label(g, x, y, "One sits at every turn change. Each sets who the camera looks at and how it gets there. Untouched = the original camera.", true, 284);
		y += 56;
		g.add(new UIButton(x, y, 90, 24, "◀ Previous", function()
		{
			var prev:ChartEvent = null;
			var ref = selectedEvent != null && selectedEvent.name == CC ? selectedEvent.time : songTime;
			for (ev in cameraTriggers())
				if (ev.time < ref - 1)
					prev = ev;
			selectTrigger(prev);
		}, "Select the camera trigger before this one"));
		g.add(new UIButton(x + 96, y, 90, 24, "At playhead", function() selectTrigger(activeTrigger(songTime)), "Select the camera trigger in charge at the playhead"));
		g.add(new UIButton(x + 192, y, 90, 24, "Next ▶", function()
		{
			var ref = selectedEvent != null && selectedEvent.name == CC ? selectedEvent.time : songTime;
			for (ev in cameraTriggers())
				if (ev.time > ref + 1)
				{
					selectTrigger(ev);
					return;
				}
		}, "Select the next camera trigger"));
		y += 32;
		camStatus = label(g, x, y, "", false, 284);
		y += 38;
		camForm = new EventFormView(x, y, 282, function() return selectedEvent != null && selectedEvent.name == CC ? selectedEvent : null, editEvent);
		g.add(camForm);
		y += 6 * 27 + 2;
		g.add(new UIButton(x, y, 282, 24, "Reset this trigger to default", function()
		{
			if (selectedEvent != null && selectedEvent.name == CC && selectedEvent.value2 != "")
				editEvent("Camera trigger: reset", function(ev) ev.value2 = "");
		}, "Back to the original camera movement for this trigger only"));
		y += 34;
		label(g, x, y, "Also editable in the Event tab. The beat zoom is a repeating Scale Group on camera and hud.", true, 284);
	}

	function refreshCameraTab():Void
	{
		var n = cameraTriggers().length;
		if (selectedEvent != null && selectedEvent.name == CC)
			camStatus.text = "Selected: camera → " + camWho(selectedEvent.value1) + " at " + ChartChecker.fmt(selectedEvent.time)
				+ "\n(" + n + " camera triggers in this chart)";
		else
			camStatus.text = "None selected: use the buttons above or click one in the events lane. (" + n + " in this chart)";
		camForm.refresh();
	}

	function buildSectionTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = GY + 40;
		secTitle = label(g, x, y, "", false);
		y += 28;
		label(g, x, y, "Name");
		secName = new UITextField(x + 60, y - 2, 130, "", function(v)
		{
			var i = curSection();
			chart.ensureSectionsUntil(chart.sectionStartTime(i + 1) + 1);
			if (chart.sections[i].name == v.trim())
				return;
			var e = history.begin("Section name");
			e.modifySections();
			chart.sections[i].name = v.trim();
			history.commit(e);
			refreshAll();
		}, "A name for this section (e.g. Chorus, Drop 2). Shown on the grid; use Jump to go to it.");
		g.add(secName);
		secJump = new UIDropdown(x + 196, y - 2, 86, ["Jump…"], "Jump…", function(v)
		{
			secJump.setSelected("Jump…");
			for (i in 0...chart.sections.length)
				if (chart.sections[i].name != "" && (i + 1) + ". " + chart.sections[i].name == v)
				{
					setTime(chart.sectionStartTime(i));
					refreshAll();
				}
		}, "Go to a named section");
		g.add(secJump);
		y += 30;
		label(g, x, y, "Length (beats)");
		secBeats = new UIStepper(x + 130, y - 2, 152, 4, 1, 0.25, 64, 2, function(v) editSection("Section length", function(sec) sec.beats = v), "Beats in this section. Usually 4. Shift+click changes by 10.");
		g.add(secBeats);
		y += 32;
		secCamera = new UICheckbox(x, y, "Camera on player (must hit)", true, function(v) editSection("Camera side", function(sec) sec.mustHit = v), "On: the camera looks at BF during this section. Off: at the opponent.");
		g.add(secCamera);
		y += 26;
		secGF = new UICheckbox(x, y, "Girlfriend sings opponent notes", false, function(v) editSection("GF section", function(sec) sec.gfSection = v), "Girlfriend sings this section's opponent notes (Psych 'GF Section')");
		g.add(secGF);
		y += 26;
		secAlt = new UICheckbox(x, y, "Opponent alt animations", false, function(v) editSection("Alt animation", function(sec) sec.altAnim = v), "Opponent uses '-alt' sing animations in this section");
		g.add(secAlt);
		y += 32;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		secChangeBpm = new UICheckbox(x, y, "Change BPM here", false, function(v) editSection("Tempo change", function(sec)
		{
			sec.changeBPM = v;
			if (v && sec.bpm <= 0)
				sec.bpm = chart.sectionBpm(curSection());
		}, true), "Start a new tempo at the beginning of this section");
		g.add(secChangeBpm);
		y += 26;
		label(g, x + 22, y, "New BPM");
		secBpm = new UIStepper(x + 130, y - 2, 152, 100, 1, 1, 999, 3, function(v) editSection("Tempo change", function(sec)
		{
			sec.changeBPM = true;
			sec.bpm = v;
		}, true), "Tempo from this section on");
		g.add(secBpm);
		y += 28;
		keepOnBeats = new UICheckbox(x, y, "Keep notes on their beats", true, null, "When a tempo or section length changes, notes after it move so they stay on the same beat (recommended). Off = notes keep their exact times.");
		g.add(keepOnBeats);
		y += 34;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		g.add(new UIButton(x, y, 136, 24, "Copy section", copySection, "Copy this section's notes"));
		g.add(new UIButton(x + 146, y, 136, 24, "Paste section", pasteSection, "Paste copied section notes into this section"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Clear section", clearSection, "Delete all notes in this section"));
		g.add(new UIButton(x + 146, y, 136, 24, "Select section", function()
		{
			selectSectionThen(null);
		}, "Select every note in this section"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Copy last", function() copyFromSection(curSection() - Std.int(copyBackStep.value)),
			"Replace this section's notes with the ones from that many sections back (1 = the one before)"));
		copyBackStep = new UIStepper(x + 146, y + 1, 88, 1, 1, 1, 999, 0, null, "How many sections back to copy from (1 = the section just before)");
		g.add(copyBackStep);
		label(g, x + 240, y + 4, "back");
		y += 30;
		copySideDrop = new UIDropdown(x, y, 136, ["Both sides", "Opponent only", "Player only"], "Both sides", null,
			"Which side's notes Copy last copies (and replaces)");
		g.add(copySideDrop);
		copyEventsCheck = new UICheckbox(x + 146, y + 2, "Include events", false, null, "Copy last also copies that section's events (and replaces this section's events)");
		g.add(copyEventsCheck);
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Swap sides", function() selectSectionThen(swapSides), "Player notes become opponent notes and the other way round"));
		g.add(new UIButton(x + 146, y, 136, 24, "Duet", function() selectSectionThen(duet), "Copy each side's notes to the other side"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Mirror", function() selectSectionThen(mirror), "Flip left ↔ right within each side"));
	}

	/** Note types for the dropdowns: normal, built-in, custom files, then "Custom…" to type a name. **/
	function typeChoices():Array<String>
	{
		var out = [""].concat(notes.NoteTypes.NoteTypes.list());
		// one for each character the song adds (Add Character): only that character sings these notes
		for (e in chart.events)
			if (e.name == "Add Character")
			{
				var p = triggers.TriggerSystem.params(e.value2);
				var id = p.exists("id") && p.get("id") != "" ? p.get("id") : StringTools.trim(e.value1);
				if (id != "" && out.indexOf("Sing: " + id) < 0)
					out.push("Sing: " + id);
			}
		out.push("Custom…");
		return out;
	}

	function typeInfo(t:String):String
	{
		if (t == "")
			return "Normal note.";
		var d = notes.NoteTypes.NoteTypes.get(t);
		if (d == null)
			return "Unknown type: no file in custom_notetypes/, so it plays as a normal note (kept in the chart).";
		var kind = notes.NoteTypes.NoteTypes.kindOf(d);
		return (d.description != null && d.description != "" ? d.description : "Custom note type.")
			+ (kind == "avoid" ? " (must avoid)" : (kind == "optional" ? " (optional)" : ""));
	}

	function buildNoteTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = GY + 40;
		label(g, x, y, "Place new notes as");
		placeTypeDrop = new UIDropdown(x + 130, y - 2, 152, typeChoices(), s.placeType, function(v)
		{
			if (v == "Custom…")
			{
				UIDialog.prompt("Custom note type", "Type the note type name (as used by Psych Engine or your scripts).", "", function(t)
				{
					s.placeType = t.trim();
					placeTypeDrop.setSelected(s.placeType);
				});
				return;
			}
			s.placeType = v;
		}, "Type given to notes you place from now on");
		g.add(placeTypeDrop);
		y += 36;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		noteTitle = label(g, x, y, "", false);
		y += 28;
		label(g, x, y, "Time (ms)");
		noteTime = new UITextField(x + 130, y - 2, 152, "", function(v)
		{
			var t = Std.parseFloat(v);
			var sel = selectedNotes();
			if (sel.length != 1 || Math.isNaN(t))
				return;
			var e = history.begin("Note time");
			e.modifyNote(sel[0]);
			sel[0].time = t;
			history.commit(e);
			refreshAll();
		}, "Exact time of the selected note, in milliseconds", true);
		g.add(noteTime);
		y += 30;
		label(g, x, y, "Hold length (ms)");
		noteHold = new UIStepper(x + 130, y - 2, 152, 0, 10, 0, 600000, 1, function(v)
		{
			var sel = selectedNotes();
			if (sel.length == 0)
				return;
			var e = history.begin("Hold length");
			for (n in sel)
			{
				e.modifyNote(n);
				n.length = v;
			}
			history.commit(e);
			refreshAll();
		}, "0 = tap note. Also: drag down when placing, or " + EditorSettings.label("hold_longer") + " / " + EditorSettings.label("hold_shorter"));
		g.add(noteHold);
		y += 30;
		label(g, x, y, "Note type");
		noteTypeDrop = new UIDropdown(x + 130, y - 2, 152, typeChoices(), "", function(v)
		{
			if (v == "Custom…")
			{
				UIDialog.prompt("Custom note type", "Type the note type name.", "", function(t) setSelectedType(t.trim()));
				return;
			}
			setSelectedType(v);
		}, "Type of the selected notes");
		g.add(noteTypeDrop);
		y += 30;
		noteTypeInfo = label(g, x, y, "", true, 284);
		y += 48;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Selection tools", false);
		y += 24;
		g.add(new UIButton(x, y, 136, 24, "Mirror", mirror, "Flip left ↔ right (" + EditorSettings.label("mirror") + ")"));
		g.add(new UIButton(x + 146, y, 136, 24, "Swap sides", swapSides, "Player ↔ opponent (" + EditorSettings.label("swap_sides") + ")"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Duet", duet, "Copy to the other side (" + EditorSettings.label("duet") + ")"));
		g.add(new UIButton(x + 146, y, 136, 24, "Snap to grid", quantize, "Move selected notes onto the nearest snap line (" + EditorSettings.label("quantize") + ")"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Half time", function() stretch(2), "Stretch the selection to twice as long"));
		g.add(new UIButton(x + 146, y, 136, 24, "Double time", function() stretch(0.5), "Squeeze the selection to half as long"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Select player", function() selectWhere(function(n) return n.strum == Chart.PLAYER), "Select all player notes"));
		g.add(new UIButton(x + 146, y, 136, 24, "Select opponent", function() selectWhere(function(n) return n.strum == Chart.OPPONENT), "Select all opponent notes"));
		y += 30;
		g.add(new UIButton(x, y, 136, 24, "Select after here", function() selectWhere(function(n) return n.time >= songTime - 1), "Select every note from the playhead to the end"));
		g.add(new UIButton(x + 146, y, 136, 24, "Same type", function()
		{
			var sel = selectedNotes();
			if (sel.length == 0)
				return;
			var t = sel[0].type;
			selectWhere(function(n) return n.type == t);
		}, "Select all notes with the same type as the selected one"));
	}

	function buildEventTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = GY + 40;
		label(g, x, y, "Place new events as");
		var names = ChartDefs.mainEventNames();
		names.push(ChartDefs.PSYCH_ENTRY);
		names.push("Custom…");
		evPlaceDrop = new UIDropdown(x + 130, y - 2, 152, names, s.lastEventName, function(v)
		{
			if (v == ChartDefs.PSYCH_ENTRY)
			{
				evPlaceDrop.setSelected(s.lastEventName);
				pickPsychEvent(function(n)
				{
					s.lastEventName = n;
					evPlaceDrop.setSelected(n);
					refreshPanels();
				});
				return;
			}
			if (v == "Custom…")
			{
				UIDialog.prompt("Custom event", "Type the event name.", "", function(t)
				{
					s.lastEventName = t.trim();
					evPlaceDrop.setSelected(s.lastEventName);
					refreshPanels();
				});
				return;
			}
			s.lastEventName = v;
			refreshPanels();
		}, "Click in the events lane to place this event");
		g.add(evPlaceDrop);
		y += 26;
		evInfo = label(g, x, y, "", true, 284);
		y += 62;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		evTitle = label(g, x, y, "", false);
		y += 26;
		label(g, x, y, "Event");
		evName = new UIDropdown(x + 70, y - 2, 212, names, "", function(v)
		{
			if (selectedEvent == null)
				return;
			if (v == ChartDefs.PSYCH_ENTRY)
			{
				evName.setSelected(selectedEvent.name);
				pickPsychEvent(function(n) editEvent("Event name", function(ev) ev.name = n));
				return;
			}
			if (v == "Custom…")
			{
				UIDialog.prompt("Custom event", "Type the event name.", selectedEvent.name, function(t) editEvent("Event name", function(ev) ev.name = t.trim()));
				return;
			}
			editEvent("Event name", function(ev) ev.name = v);
		});
		g.add(evName);
		y += 28;
		label(g, x, y, "Time (ms)");
		evTime = new UITextField(x + 110, y - 2, 172, "", function(v)
		{
			var t = Std.parseFloat(v);
			if (!Math.isNaN(t))
				editEvent("Event time", function(ev) ev.time = t);
		}, null, true);
		g.add(evTime);
		y += 28;
		evShared = new UICheckbox(x, y, "Use in every difficulty (events.json)", false, function(v) editEvent("Event: all difficulties", function(ev)
		{
			ev.shared = v;
			ev.local = !v;
		}), "On: saved once in events.json and played on every difficulty. Off: saved only in this difficulty's chart.");
		g.add(evShared);
		y += 26;
		g.add(new UIButton(x, y, 88, 24, "Delete", function()
		{
			if (selectedEvent == null)
				return;
			var e = history.begin("Delete event");
			e.removeEvent(selectedEvent);
			history.commit(e);
			selectedEvent = null;
			refreshAll();
		}));
		g.add(new UIButton(x + 194, y, 88, 24, "Copy last", function()
		{
			if (selectedEvent == null)
				return;
			// the same kind of event just before this one (else the nearest one)
			var best:ChartEvent = null;
			for (o in chart.events)
				if (o != selectedEvent && o.name == selectedEvent.name)
					if (best == null || (o.time <= selectedEvent.time && (best.time > selectedEvent.time || o.time > best.time))
						|| (best.time > selectedEvent.time && o.time > selectedEvent.time && o.time < best.time))
						best = o;
			if (best == null)
			{
				toast.show("No other " + selectedEvent.name + " to copy from", UI.DANGER);
				return;
			}
			var b = best;
			editEvent("Copy settings", function(ev)
			{
				ev.value1 = b.value1;
				ev.value2 = b.value2;
			});
		}, "Copy the settings of the last event of the same kind"));
		g.add(new UIButton(x + 92, y, 98, 24, "Duplicate here", function()
		{
			if (selectedEvent == null)
				return;
			var e = history.begin("Duplicate event");
			var c = selectedEvent.clone();
			c.time = songTime;
			e.addEvent(c);
			history.commit(e);
			selectedEvent = c;
			refreshAll();
		}, "Copy the selected event to the playhead"));
		y += 34;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Settings", false);
		y += 22;
		evForm = new EventFormView(x, y, 282, function() return selectedEvent, editEvent);
		evForm.openPicker = openAssetPicker;
		evForm.onRebuilt = layoutEventRaw;
		g.add(evForm);
		evRawY = y;
		evRaw = new UICheckbox(x, y, "Show raw values", false, function(v) refreshPanels(), "The event's two values as plain text (what gets saved)");
		g.add(evRaw);
		evV1Hint = label(g, x, y, "Value 1");
		evV1 = new UITextField(x, y, 282, "", function(v) editEvent("Event value", function(ev) ev.value1 = v));
		g.add(evV1);
		evV2Hint = label(g, x, y, "Value 2");
		evV2 = new UITextField(x, y, 282, "", function(v) editEvent("Event value", function(ev) ev.value2 = v));
		g.add(evV2);
	}

	/** The folded "Psych events" list (only the stage events that fit this chart's stage). **/
	function pickPsychEvent(then:String->Void):Void
	{
		var list = ChartDefs.psychEventNames(chart.meta.stage);
		new UIListPopup(FlxG.mouse.screenX - 100, FlxG.mouse.screenY, 220, list, "", then).open();
	}

	/** Place the raw value boxes under the event's menu (its height changes with the event type). **/
	function layoutEventRaw():Void
	{
		var custom = selectedEvent != null && EventForms.formFor(selectedEvent.name) == null;
		var y = evRawY + evForm.formHeight + 8;
		evRaw.visible = selectedEvent != null && !custom;
		evRaw.y = y;
		if (evRaw.visible)
			y += 26;
		var show = selectedEvent != null && (custom || evRaw.checked);
		for (o in [evV1Hint, evV2Hint])
			o.visible = show;
		evV1.visible = evV1.active = show;
		evV2.visible = evV2.active = show;
		evV1Hint.y = y;
		evV1.y = y + 18;
		evV2Hint.y = y + 48;
		evV2.y = y + 66;
	}

	// =====================================================================
	// Main loop
	// =====================================================================

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		midiHook();
		// A text box that was focused at the start of the frame owns this frame's keys
		// (so Enter that confirms a value doesn't also start a playtest).
		var wasTyping = UI.typing;
		// A key that closes a list or menu (Esc, Enter) must not also act in the editor
		var hadPopup = UI.popup != null;
		super.update(elapsed);

		updatePlayback(elapsed);
		updatePreview(elapsed);

		if (helpOverlay != null)
		{
			if (FlxG.keys.justPressed.ANY || FlxG.mouse.justPressed)
				closeHelp();
		}
		else
		{
			if (UI.popup == null && !hadPopup && !UI.typing && !wasTyping)
				handleKeys(elapsed);
			handleMouse(elapsed);
			handleAutosave(elapsed);
		}

		// The audio offset moves the audio against the chart (Psych style): keep playback in step.
		if (audio.offset != chart.meta.offset)
		{
			audio.offset = chart.meta.offset;
			if (playing)
				audio.play(songTime);
		}
		// Undo/redo, switching difficulty or a Change Key Amount event can change the lanes: follow it.
		if (chart.strideKeys() != gridKeys)
		{
			finishLiveInput();
			relayout(chart.strideKeys());
			refreshPanels();
		}
		draw_timeline();
		refreshChromeTexts();
	}

	// ---------------------------------------------------------------------
	// Playback
	// ---------------------------------------------------------------------

	function updatePlayback(elapsed:Float):Void
	{
		if (!playing)
			return;
		var prev = songTime;
		if (audio.hasInst())
		{
			audio.sync();
			if (!audio.playing)
			{
				stopPlayback();
				songTime = audio.length;
				return;
			}
			// Smooth between audio position updates
			var t = audio.time;
			var predicted = songTime + elapsed * 1000 * audio.rate;
			songTime = Math.abs(predicted - t) > 30 ? t : predicted;
		}
		else
		{
			songTime += elapsed * 1000 * audio.rate;
		}

		// A–B loop
		if (s.loopA >= 0 && s.loopB > s.loopA && songTime >= s.loopB)
		{
			songTime = s.loopA;
			audio.play(songTime);
			prev = songTime - 1;
		}

		// Hitsounds
		if (prev < songTime)
		{
			var hitP = false, hitO = false;
			for (n in chart.notes)
			{
				if (n.time > songTime)
					break;
				if (n.time > prev)
				{
					if (n.strum == Chart.PLAYER)
						hitP = true;
					else
						hitO = true;
				}
			}
			if (hitP && EditorSettings.hitsoundsPlayer)
				hitsound.play(true).volume = EditorSettings.hitsoundVolume;
			if (hitO && EditorSettings.hitsoundsOpponent)
				hitsoundOpp.play(true).volume = EditorSettings.hitsoundVolume;
			if (EditorSettings.metronome)
			{
				var b0 = Math.floor(chart.timeToBeat(prev) + 0.0001);
				var b1 = Math.floor(chart.timeToBeat(songTime) + 0.0001);
				if (b1 > b0)
				{
					var secStart = chart.sectionStartBeat(chart.sectionAtBeat(b1));
					var snd = Math.abs(b1 - secStart) < 0.001 ? metroHi : metroLo;
					snd.play(true).volume = EditorSettings.metronomeVolume;
				}
			}
		}
	}

	// =====================================================================
	// Live preview
	// =====================================================================

	var preview:ChartPreview;
	var previewBar:FlxSpriteGroup;
	var previewPlayBtn:UIButton;
	var previewMsg:FlxText;
	static inline var PREVIEW_BAR:Int = 24;

	function previewX():Float
		return GX + GW - ChartPreview.W - 4;

	function previewY():Float
		return EditorSettings.previewTop ? GY + PREVIEW_BAR + 4 : GY + GH - ChartPreview.H - 4;

	/** The preview's window is made when first shown (building a stage costs memory on small PCs). **/
	function buildPreview():Void
	{
		previewBar = new FlxSpriteGroup();
		uiLayer.add(previewBar);
		if (EditorSettings.showPreview)
			setPreviewShown(true);
	}

	function layoutPreviewBar():Void
	{
		previewBar.forEach(function(m) m.destroy());
		previewBar.clear();
		var x = previewX(), y = previewY() - PREVIEW_BAR;
		previewBar.add(UI.box(Std.int(x - 2), Std.int(y), ChartPreview.W + 4, PREVIEW_BAR + ChartPreview.H + 2, UI.PANEL_LIGHT, UI.ACCENT));
		previewBar.add(UI.text(x + 6, y + 4, 120, "Live preview", 12, UI.TEXT, true));
		previewPlayBtn = new UIButton(x + 122, y + 2, 64, 20, playing ? "Pause" : "Play", togglePlay, "Play / pause the song (Space)", 11);
		previewBar.add(previewPlayBtn);
		previewBar.add(new UIButton(x + 190, y + 2, 64, 20, "Restart", function()
		{
			setTime(0);
			if (!playing)
				startPlayback();
			preview.invalidate();
		}, "Play from the start of the song", 11));
		previewBar.add(new UIButton(x + 258, y + 2, 64, 20, EditorSettings.previewTop ? "Bottom" : "Top", function()
		{
			EditorSettings.previewTop = !EditorSettings.previewTop;
			EditorSettings.flush();
			preview.setPosition(previewX(), previewY());
			layoutPreviewBar();
		}, "Move the preview to the other corner", 11));
		previewBar.add(new UIButton(x + 326, y + 2, 56, 20, "Hide", function() setPreviewShown(false), "Hide the preview (View → Live preview shows it again)", 11));
		previewMsg = UI.text(x + 10, previewY() + 10, ChartPreview.W - 20, "", 11, 0xFFFF8080);
		previewBar.add(previewMsg);
	}

	function setPreviewShown(v:Bool):Void
	{
		EditorSettings.showPreview = v;
		EditorSettings.flush();
		if (v)
		{
			if (preview == null)
			{
				preview = new ChartPreview(previewX(), previewY());
				add(preview);
			}
			preview.setShown(true);
			preview.invalidate();
			layoutPreviewBar();
			previewBar.visible = true;
		}
		else
		{
			// Free the stage and characters
			if (preview != null)
			{
				remove(preview, true);
				preview.destroy();
				preview = null;
			}
			previewBar.visible = false;
		}
	}

	function updatePreview(elapsed:Float):Void
	{
		if (preview == null)
			return;
		// Menus and lists are drawn under the preview's window: hide it while one is open
		var popupOpen = UI.popup != null;
		preview.cam.visible = !popupOpen;
		previewBar.visible = !popupOpen;
		if (popupOpen)
			return;
		preview.sync(chart, songTime, playing, audio.rate, elapsed);
		previewPlayBtn.setText(playing ? "Pause" : "Play");
		previewMsg.text = preview.problem == null ? "" : preview.problem;
		// Clicks on the preview don't place notes underneath it
		if (UI.mouseIn(previewX() - 2, previewY() - PREVIEW_BAR, ChartPreview.W + 4, ChartPreview.H + PREVIEW_BAR + 2))
			UI.mouseOverUI = true;
	}

	function togglePlay():Void
	{
		if (playing)
			stopPlayback();
		else
			startPlayback();
	}

	function startPlayback():Void
	{
		if (audio.hasInst() && songTime >= audio.length - 5)
			songTime = 0;
		playing = true;
		audio.setRate(audio.rate);
		audio.play(songTime);
	}

	function stopPlayback():Void
	{
		playing = false;
		audio.pause();
		finishLiveInput();
	}

	/** Pre-song events lane: 5 beats of countdown above the song, plus an "at load" row above that. **/
	static inline var PRE_BEATS:Float = 6;

	inline function preStart():Float
		return chart.beatToTime(-PRE_BEATS);

	/** Events earlier than this run while the song loads (before cutscenes, dialogue and the countdown). **/
	inline function loadLine():Float
		return chart.beatToTime(-5);

	function setTime(t:Float, ?snapToGrid:Bool = false):Void
	{
		var lo = playing ? 0 : preStart();
		if (t < lo)
			t = lo;
		var maxT = Math.max(audio.length, chart.sectionsEndTime());
		if (t > maxT)
			t = maxT;
		if (snapToGrid)
			t = snapTime(t, 0);
		songTime = t;
		if (playing)
			audio.play(songTime);
	}

	function changeRate(d:Float):Void
	{
		audio.setRate(audio.rate + d);
		toast.show("Playback speed " + Std.string(audio.rate) + "×", null, 1.2);
	}

	// ---------------------------------------------------------------------
	// Time / position helpers
	// ---------------------------------------------------------------------

	inline function dir():Int
		return EditorSettings.downscroll ? 1 : -1;

	inline function playheadY():Float
		return EditorSettings.downscroll ? Math.round(GH * 0.3) : Math.round(GH * 0.7);

	inline function viewBeat():Float
		return chart.timeToBeat(songTime);

	/** Screen-relative (canvas) y of a time. **/
	inline function yOfTime(t:Float):Float
		return playheadY() + dir() * (chart.timeToBeat(t) - viewBeat()) * EditorSettings.pxPerBeat;

	inline function yOfBeat(b:Float, cb:Float):Float
		return playheadY() + dir() * (b - cb) * EditorSettings.pxPerBeat;

	inline function beatOfY(y:Float):Float
		return viewBeat() + dir() * (y - playheadY()) / EditorSettings.pxPerBeat;

	inline function snapDiv():Int
		return EditorSettings.SNAPS[EditorSettings.snapIndex];

	/** Snap a time to the grid. mode: 0 = nearest line, 1 = line at or before (cell start). **/
	function snapTime(t:Float, mode:Int):Float
	{
		var b = chart.timeToBeat(t);
		var div = snapDiv();
		var sb = mode == 0 ? Math.round(b * div) / div : Math.floor(b * div + 0.0001) / div;
		return chart.beatToTime(sb);
	}

	function snapStepMs(atTime:Float):Float
		return 60000 / chart.bpmAtTime(atTime) / snapDiv();

	function curSection():Int
		return chart.sectionAtTime(songTime + 0.5);

	/** Lane under a canvas x: 0..K-1 opponent, K..2K-1 player, -1 events, -2 none. **/
	function laneAt(cx:Float):Int
	{
		if (cx >= OPP_X && cx < OPP_X + LANE * gridKeys)
			return Std.int((cx - OPP_X) / LANE);
		if (cx >= PLR_X && cx < PLR_X + LANE * gridKeys)
			return gridKeys + Std.int((cx - PLR_X) / LANE);
		if (cx >= EV_X && cx < EV_X + EV_W)
			return -1;
		return -2;
	}

	inline function laneX(strum:Int, column:Int):Float
		return (strum == Chart.PLAYER ? PLR_X : OPP_X) + column * LANE;

	inline function laneStrum(lane:Int):Int
		return lane >= gridKeys ? Chart.PLAYER : Chart.OPPONENT;

	inline function laneColumn(lane:Int):Int
		return lane % gridKeys;

	/** Note y on the canvas (top of the note in downscroll, bottom in upscroll). **/
	function noteTop(n:ChartNote):Float
	{
		var y = yOfTime(n.time);
		return EditorSettings.downscroll ? y : y - NOTE;
	}

	function noteAt(cx:Float, cy:Float):ChartNote
	{
		var lane = laneAt(cx);
		if (lane < 0)
			return null;
		var strum = laneStrum(lane), col = laneColumn(lane);
		var best:ChartNote = null;
		var i = chart.notes.length - 1;
		while (i >= 0)
		{
			var n = chart.notes[i];
			i--;
			if (n.strum != strum || n.column != col)
				continue;
			var top = noteTop(n);
			if (cy >= top && cy < top + NOTE)
			{
				best = n;
				break;
			}
		}
		return best;
	}

	function eventAt(cy:Float):ChartEvent
	{
		var i = chart.events.length - 1;
		while (i >= 0)
		{
			var e = chart.events[i];
			i--;
			var y = yOfTime(e.time);
			if (cy >= y - 10 && cy <= y + 10)
				return e;
		}
		return null;
	}

	// =====================================================================
	// Mouse
	// =====================================================================

	function handleMouse(elapsed:Float):Void
	{
		var mx = FlxG.mouse.screenX, my = FlxG.mouse.screenY;
		var cx = mx - GX, cy = my - GY;
		var inGrid = cx >= 0 && cx < GW && cy >= 0 && cy < GH && UI.popup == null && !UI.mouseOverUI;
		var inOverview = mx >= OV_X && mx < OV_X + OV_W && my >= GY && my < GY + GH && UI.popup == null;

		hoverLane = inGrid ? laneAt(cx) : -2;
		var rawTime = chart.beatToTime(beatOfY(cy));
		var alt = FlxG.keys.pressed.ALT;
		var cellTime = alt ? rawTime : snapTime(EditorSettings.downscroll ? rawTime : rawTime, EditorSettings.downscroll ? 1 : 0);
		if (!EditorSettings.downscroll && !alt)
		{
			// In upscroll the cell is above the line
			var b = chart.timeToBeat(rawTime);
			var div = snapDiv();
			cellTime = chart.beatToTime(Math.ceil(b * div - 0.0001) / div);
		}
		hoverTime = cellTime;

		// Wheel: scroll / zoom
		if ((inGrid || inOverview) && FlxG.mouse.wheel != 0 && dragMode == 0)
		{
			if (FlxG.keys.pressed.CONTROL)
				zoom(FlxG.mouse.wheel > 0 ? 1 : -1);
			else
			{
				var steps = FlxG.keys.pressed.SHIFT ? 4 : 1;
				var d = -FlxG.mouse.wheel * steps * snapStepMs(songTime) * dir();
				if (!playing)
					setTime(snapTime(songTime + d, 0));
				else
					setTime(songTime + d);
			}
		}

		// Ongoing drags
		if (dragMode != 0)
		{
			continueDrag(cx, cy, rawTime);
			if (FlxG.mouse.justReleased)
				endDrag(cx, cy);
			return;
		}

		if (inOverview && FlxG.mouse.justPressed)
		{
			dragMode = 5;
			overviewSeek(my);
			return;
		}

		if (!inGrid)
			return;

		if (hoverLane >= 0)
			UI.hoverTip = null;

		// Right click: delete
		if (FlxG.mouse.justPressedRight)
		{
			if (hoverLane == -1)
			{
				var ev = eventAt(cy);
				if (ev != null)
				{
					var e = history.begin("Delete event");
					e.removeEvent(ev);
					history.commit(e);
					if (selectedEvent == ev)
						selectedEvent = null;
					refreshAll();
				}
			}
			else if (hoverLane >= 0)
			{
				var n = noteAt(cx, cy);
				if (n != null)
				{
					var e = history.begin(n.selected && selectedNotes().length > 1 ? "Delete notes" : "Delete note");
					if (n.selected)
						for (o in selectedNotes())
							e.removeNote(o);
					else
						e.removeNote(n);
					history.commit(e);
					refreshAll();
				}
			}
			return;
		}

		if (!FlxG.mouse.justPressed)
			return;

		mouseDownX = cx;
		mouseDownY = cy;
		dragMoved = false;

		// Ruler: scrub
		if (cx < RULER_W + 6)
		{
			dragMode = 4;
			if (playing)
				stopPlayback();
			setTime(rawTime);
			return;
		}

		// Ctrl + drag: box select
		if (FlxG.keys.pressed.CONTROL)
		{
			dragMode = 3;
			boxX0 = cx;
			boxY0 = cy;
			boxTime0 = rawTime;
			if (!FlxG.keys.pressed.SHIFT)
				clearSelection();
			return;
		}

		if (hoverLane == -1)
		{
			var ev = eventAt(cy);
			if (ev != null)
			{
				// Clicking an already selected event picks the next one at the same time
				if (ev == selectedEvent || (selectedEvent != null && Math.abs(selectedEvent.time - ev.time) < 0.5))
				{
					var same = [for (o in chart.events) if (Math.abs(o.time - ev.time) < 0.5) o];
					var i = same.indexOf(selectedEvent);
					ev = same[(i + 1) % same.length];
				}
				selectedEvent = ev;
				dragMode = 6;
				dragEvent = ev;
				dragEventStart = ev.time;
				dragStartTime = rawTime;
				selectTab(3);
			}
			else
			{
				var e = history.begin("Add event");
				var at = Math.max(hoverTime, preStart());
				if (at < loadLine() - 0.5)
					at = preStart(); // the "at load" row
				var ne = new ChartEvent(at, s.lastEventName, "", "");
				if (ne.name == Chart.KEY_CHANGE)
					ne.value1 = Std.string(Std.int(Math.min(NoteLayout.MAX_KEYS, chart.keysAt(at, Chart.PLAYER) + 1)));
				e.addEvent(ne);
				history.commit(e);
				warnBusyKeyChange(ne);
				selectedEvent = ne;
				selectTab(3);
			}
			refreshAll();
			return;
		}

		if (hoverLane < 0)
			return;

		if (FlxG.keys.pressed.B)
		{
			if (hoverTime < -0.5)
				return;
			brushing = true;
			brushT0 = brushT1 = hoverTime;
			brushLane0 = brushLane1 = hoverLane;
			dragMode = 7;
			return;
		}

		var n = noteAt(cx, cy);
		if (n != null)
		{
			if (FlxG.keys.pressed.SHIFT)
			{
				n.selected = !n.selected;
				refreshPanels();
				return;
			}
			if (!n.selected)
			{
				clearSelection();
				n.selected = true;
			}
			// Start moving the selection
			dragMode = 2;
			dragStartTime = rawTime;
			dragStartLane = hoverLane;
			dragOriginals = [for (o in selectedNotes()) {n: o, time: o.time, strum: o.strum, column: o.column}];
			dragEdit = history.begin(dragOriginals.length > 1 ? "Move notes" : "Move note");
			for (o in dragOriginals)
				dragEdit.modifyNote(o.n);
			selectTab(2);
			refreshPanels();
			return;
		}

		// Place a new note; dragging afterwards draws a hold
		if (hoverTime < -0.5)
		{
			toast.show("The pre-song lane only takes events (the song starts at 0)", UI.DANGER);
			return;
		}
		if (laneColumn(hoverLane) >= chart.keysAt(hoverTime, laneStrum(hoverLane)))
		{
			toast.show("This lane isn't used here (Change Key Amount: " + chart.keysAt(hoverTime, laneStrum(hoverLane)) + " keys)", UI.DANGER);
			return;
		}
		clearSelection();
		var strum = laneStrum(hoverLane), col = laneColumn(hoverLane);
		var note = new ChartNote(hoverTime, strum, col, 0, s.placeType);
		note.selected = true;
		dragEdit = history.begin("Place note");
		dragEdit.addNote(note);
		dragNote = note;
		dragMode = 1;
		dragStartTime = hoverTime;
		chart.sortNotes();
		refreshPanels();
	}

	function continueDrag(cx:Float, cy:Float, rawTime:Float):Void
	{
		if (Math.abs(cx - mouseDownX) > 3 || Math.abs(cy - mouseDownY) > 3)
			dragMoved = true;
		// Auto-scroll when dragging near the top/bottom edge
		if (dragMode != 4 && dragMode != 5 && !playing)
		{
			if (cy < 16)
				setTime(songTime - dir() * snapStepMs(songTime) * 0.5);
			else if (cy > GH - 16)
				setTime(songTime + dir() * snapStepMs(songTime) * 0.5);
		}
		var alt = FlxG.keys.pressed.ALT;
		switch (dragMode)
		{
			case 1: // hold length
				var endT = alt ? rawTime : snapTime(rawTime, 0);
				var len = endT - dragNote.time;
				if (dragMoved && len > snapStepMs(dragNote.time) * 0.5)
					dragNote.length = len;
				else
					dragNote.length = 0;
			case 2: // move notes
				if (!dragMoved)
					return;
				var dt = rawTime - dragStartTime;
				var laneShift = 0;
				var lane = laneAt(cx);
				if (lane >= 0)
					laneShift = lane - dragStartLane;
				for (o in dragOriginals)
				{
					var t = o.time + dt;
					o.n.time = alt ? t : snapTime(t, 0);
					var lane0 = (o.strum == Chart.PLAYER ? 4 : 0) + o.column;
					var nl = lane0 + laneShift;
					if (nl < 0)
						nl = 0;
					if (nl > 7)
						nl = 7;
					o.n.strum = laneStrum(nl);
					o.n.column = laneColumn(nl);
				}
			case 4: // scrub
				setTime(rawTime);
			case 7: // pattern brush
				brushT1 = Math.max(0, rawTime);
				var l = laneAt(cx);
				if (l >= 0)
					brushLane1 = l;
			case 5:
				overviewSeek(FlxG.mouse.screenY);
			case 6: // move event
				if (!dragMoved)
					return;
				var t = dragEventStart + (rawTime - dragStartTime);
				t = alt ? t : snapTime(t, 0);
				if (t < loadLine() - 0.5)
					t = preStart();
				dragEvent.time = t;
			default:
		}
	}

	function endDrag(cx:Float, cy:Float):Void
	{
		switch (dragMode)
		{
			case 7:
				finishBrush();
			case 1:
				history.commit(dragEdit);
			case 2:
				if (dragMoved)
					history.commit(dragEdit);
			case 3:
				var t0 = boxTime0, t1 = chart.beatToTime(beatOfY(cy));
				var a = Math.min(t0, t1), b = Math.max(t0, t1);
				var x0 = Math.min(boxX0, cx), x1 = Math.max(boxX0, cx);
				for (n in chart.notes)
				{
					var nx = laneX(n.strum, n.column) + LANE / 2;
					if (nx >= x0 && nx <= x1 && n.time >= a - 1 && n.time <= b + 1)
						n.selected = true;
				}
			case 6:
				if (dragMoved && dragEvent.time != dragEventStart)
				{
					var moved = dragEvent.time;
					dragEvent.time = dragEventStart;
					var e = history.begin("Move event");
					e.modifyEvent(dragEvent);
					dragEvent.time = moved;
					history.commit(e);
				}
			default:
		}
		dragMode = 0;
		dragEdit = null;
		dragNote = null;
		dragEvent = null;
		refreshAll();
	}

	function overviewSeek(my:Float):Void
	{
		var len = Math.max(audio.length, chart.sectionsEndTime());
		if (len <= 0)
			return;
		var f = (my - GY) / GH;
		if (f < 0)
			f = 0;
		if (f > 1)
			f = 1;
		setTime(len * f);
	}

	// =====================================================================
	// Keyboard
	// =====================================================================

	function handleKeys(elapsed:Float):Void
	{
		inline function jp(id:String)
			return EditorSettings.justPressed(id);

		// Live recording: while the song plays, the gameplay keys place notes and the
		// editor's own shortcuts pause (many of them use the same letters).
		if (jp("live_record"))
			toggleLiveRecord();
		if (jp("live_side"))
			toggleLiveSide();
		if (EditorSettings.liveInputEnabled && playing)
		{
			handleLiveInput();
			var playIsLane = false;
			for (c in EditorSettings.binds.get("play"))
				if (!c.ctrl && !c.shift && !c.alt && options.NoteKeybinds.isLaneKey(gridKeys, c.key))
					playIsLane = true;
			if (FlxG.keys.justPressed.ESCAPE || (!playIsLane && jp("play")))
			{
				togglePlay();
				finishLiveInput();
			}
			return;
		}
		finishLiveInput();

		if (jp("play"))
			togglePlay();
		if (jp("test_here"))
			playtest(true);
		if (jp("test_full"))
			playtest(false);
		if (jp("speed_down"))
			changeRate(-0.05);
		if (jp("speed_up"))
			changeRate(0.05);
		if (jp("speed_reset"))
		{
			audio.setRate(1);
			toast.show("Playback speed 1×", null, 1.2);
		}
		if (jp("hitsounds"))
		{
			var on = !(EditorSettings.hitsoundsPlayer || EditorSettings.hitsoundsOpponent);
			EditorSettings.hitsoundsPlayer = EditorSettings.hitsoundsOpponent = on;
			EditorSettings.flush();
			toast.show(on ? "Hitsounds on" : "Hitsounds off", null, 1.2);
		}
		if (jp("metronome"))
		{
			EditorSettings.metronome = !EditorSettings.metronome;
			EditorSettings.flush();
			toast.show(EditorSettings.metronome ? "Metronome on" : "Metronome off", null, 1.2);
		}
		if (jp("loop"))
			setLoopPoint();
		if (jp("loop_clear"))
		{
			s.loopA = s.loopB = -1;
			toast.show("Loop cleared", null, 1.2);
		}

		// Navigation
		var step = snapStepMs(songTime);
		if (jp("scroll_up"))
			setTime(playing ? songTime - step * dir() : snapTime(songTime - step * dir(), 0));
		if (jp("scroll_down"))
			setTime(playing ? songTime + step * dir() : snapTime(songTime + step * dir(), 0));
		if (jp("prev_section"))
		{
			var i = curSection();
			var st = chart.sectionStartTime(i);
			setTime(songTime - st > 5 ? st : chart.sectionStartTime(i - 1));
		}
		if (jp("next_section"))
			setTime(chart.sectionStartTime(curSection() + 1));
		if (jp("song_start"))
			setTime(0);
		if (jp("song_end"))
			setTime(Math.max(audio.length, chart.sectionsEndTime()));
		if (jp("go_to"))
			goToPrompt();
		if (jp("zoom_in"))
			zoom(1);
		if (jp("zoom_out"))
			zoom(-1);
		if (jp("snap_down"))
			changeSnap(-1);
		if (jp("snap_up"))
			changeSnap(1);

		// Editing
		if (jp("undo"))
			undo();
		if (jp("redo"))
			redo();
		if (jp("select_all"))
			selectWhere(function(n) return true);
		if (jp("deselect"))
		{
			clearSelection();
			selectedEvent = null;
			refreshPanels();
		}
		if (jp("copy"))
			copy(false);
		if (jp("cut"))
			copy(true);
		if (jp("paste"))
			paste();
		if (jp("delete"))
			deleteSelection();
		if (jp("hold_longer"))
			changeHold(1);
		if (jp("hold_shorter"))
			changeHold(-1);
		if (jp("move_up"))
			nudgeSelection(-1);
		if (jp("move_down"))
			nudgeSelection(1);
		if (jp("mirror"))
			mirror();
		if (jp("swap_sides"))
			swapSides();
		if (jp("duet"))
			duet();
		if (jp("quantize"))
			quantize();

		// File
		if (jp("save"))
			save();
		if (jp("save_as"))
			saveAsPrompt();
		if (jp("open"))
			openPrompt();
		if (jp("new"))
			newChartPrompt();
		if (jp("check"))
			showChartCheck();
		if (jp("help"))
			showHelp();
		if (jp("exit"))
			exitEditor();
	}

	function toggleLiveRecord():Void
	{
		finishLiveInput();
		EditorSettings.liveInputEnabled = !EditorSettings.liveInputEnabled;
		EditorSettings.flush();
		toast.show(EditorSettings.liveInputEnabled ? "Live recording on: press play, then use your game keys ("
			+ liveKeysLabel() + "). Esc stops." : "Live recording off", null, 2.5);
	}

	function toggleLiveSide():Void
	{
		finishLiveInput();
		EditorSettings.livePlayerSide = !EditorSettings.livePlayerSide;
		EditorSettings.flush();
		toast.show("Live input records to the " + (EditorSettings.livePlayerSide ? "player" : "opponent") + " side", null, 1.5);
	}

	function liveKeysLabel():String
		return [for (i in 0...gridKeys) options.NoteKeybinds.prettyKey(options.NoteKeybinds.get(gridKeys, i, 0))].join(" ");

	/** Record notes with the same keys as gameplay (Options > Controls). **/
	function handleLiveInput():Void
	{
		var k = gridKeys;
		var strum = EditorSettings.livePlayerSide ? Chart.PLAYER : Chart.OPPONENT;
		for (i in 0...k)
		{
			if (options.NoteKeybinds.justPressed(k, i) && liveHeld[i] == null)
			{
				var t = snapTime(songTime, 0);
				var existing:ChartNote = null;
				for (n in chart.notes)
					if (n.strum == strum && n.column == i && Math.abs(n.time - t) < 2)
						existing = n;
				if (existing != null)
					continue; // already a note there (second pass over the same part)
				var e = history.begin("Live input");
				var n = new ChartNote(t, strum, i, 0, s.placeType);
				e.addNote(n);
				liveHeld[i] = n;
				liveEdit[i] = e;
				liveStart[i] = songTime;
				chart.sortNotes();
			}
			if (liveHeld[i] != null)
			{
				var n = liveHeld[i];
				if (options.NoteKeybinds.pressed(k, i))
				{
					var endT = snapTime(songTime, 0);
					var len = endT - n.time;
					n.length = len >= snapStepMs(n.time) * 2 ? len : 0;
				}
				else
				{
					history.commit(liveEdit[i]);
					liveHeld[i] = null;
					liveEdit[i] = null;
					refreshAll();
				}
			}
		}
	}

	function finishLiveInput():Void
	{
		var any = false;
		for (i in 0...liveHeld.length)
			if (liveHeld[i] != null)
			{
				history.commit(liveEdit[i]);
				liveHeld[i] = null;
				liveEdit[i] = null;
				any = true;
			}
		if (any)
			refreshAll();
	}

	function zoom(d:Int):Void
	{
		var levels = [40.0, 60, 80, 120, 160, 220, 320, 480, 640, 960];
		var cur = 0;
		for (i in 0...levels.length)
			if (Math.abs(levels[i] - EditorSettings.pxPerBeat) < Math.abs(levels[cur] - EditorSettings.pxPerBeat))
				cur = i;
		cur += d;
		if (cur < 0)
			cur = 0;
		if (cur >= levels.length)
			cur = levels.length - 1;
		EditorSettings.pxPerBeat = levels[cur];
		EditorSettings.flush();
	}

	function changeSnap(d:Int):Void
	{
		var i = EditorSettings.snapIndex + d;
		if (i < 0)
			i = 0;
		if (i >= EditorSettings.SNAPS.length)
			i = EditorSettings.SNAPS.length - 1;
		EditorSettings.snapIndex = i;
		snapDrop.setSelected(EditorSettings.snapLabel(i));
		EditorSettings.flush();
	}

	function setLoopPoint():Void
	{
		var t = snapTime(songTime, 0);
		if (s.loopA < 0 || (s.loopA >= 0 && s.loopB >= 0))
		{
			s.loopA = t;
			s.loopB = -1;
			toast.show("Loop start set. Press " + EditorSettings.label("loop") + " again at the end point.", null, 2.5);
		}
		else
		{
			if (t <= s.loopA)
			{
				s.loopB = s.loopA;
				s.loopA = t;
			}
			else
				s.loopB = t;
			toast.show("Looping " + ChartChecker.fmt(s.loopA) + " – " + ChartChecker.fmt(s.loopB), UI.GOOD, 2.5);
		}
	}

	// =====================================================================
	// Editing operations
	// =====================================================================

	function selectedNotes():Array<ChartNote>
		return [for (n in chart.notes) if (n.selected) n];

	function clearSelection():Void
	{
		for (n in chart.notes)
			n.selected = false;
	}

	function selectWhere(f:ChartNote->Bool):Void
	{
		var count = 0;
		for (n in chart.notes)
		{
			n.selected = f(n);
			if (n.selected)
				count++;
		}
		selectTab(2);
		toast.show(count + " note" + (count == 1 ? "" : "s") + " selected", null, 1.3);
	}

	function selectSectionThen(?action:Void->Void):Void
	{
		var i = curSection();
		var a = chart.sectionStartTime(i), b = chart.sectionStartTime(i + 1);
		for (n in chart.notes)
			n.selected = n.time >= a - 0.5 && n.time < b - 0.5;
		if (action != null)
			action();
		refreshAll();
	}

	function undo():Void
	{
		var l = history.undo();
		if (l != null)
			toast.show("Undo: " + l, null, 1.3);
		refreshAll();
	}

	function redo():Void
	{
		var l = history.redo();
		if (l != null)
			toast.show("Redo: " + l, null, 1.3);
		refreshAll();
	}

	function copy(cut:Bool):Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
		{
			toast.show("Nothing selected", UI.WARN, 1.2);
			return;
		}
		var first = sel[0].time;
		clipboard = [];
		for (n in sel)
		{
			var c = n.clone();
			c.time -= first;
			clipboard.push(c);
		}
		if (cut)
		{
			var e = history.begin("Cut notes");
			for (n in sel)
				e.removeNote(n);
			history.commit(e);
		}
		toast.show((cut ? "Cut " : "Copied ") + sel.length + " note" + (sel.length == 1 ? "" : "s"), null, 1.3);
		refreshAll();
	}

	function paste():Void
	{
		if (clipboard.length == 0)
		{
			toast.show("Clipboard is empty", UI.WARN, 1.2);
			return;
		}
		clearSelection();
		var at = snapTime(songTime, 0);
		var e = history.begin("Paste notes");
		for (c in clipboard)
		{
			var n = c.clone();
			n.time += at;
			n.selected = true;
			e.addNote(n);
		}
		history.commit(e);
		toast.show("Pasted " + clipboard.length + " notes at the playhead", null, 1.3);
		refreshAll();
	}

	function deleteSelection():Void
	{
		var sel = selectedNotes();
		if (sel.length == 0 && selectedEvent != null)
		{
			var e = history.begin("Delete event");
			e.removeEvent(selectedEvent);
			history.commit(e);
			selectedEvent = null;
			refreshAll();
			return;
		}
		if (sel.length == 0)
			return;
		var e = history.begin(sel.length > 1 ? "Delete notes" : "Delete note");
		for (n in sel)
			e.removeNote(n);
		history.commit(e);
		refreshAll();
	}

	function changeHold(d:Int):Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
			return;
		var e = history.begin(d > 0 ? "Longer hold" : "Shorter hold");
		for (n in sel)
		{
			e.modifyNote(n);
			var step = snapStepMs(n.time);
			n.length = Math.max(0, n.length + d * step);
			if (n.length < step * 0.5)
				n.length = 0;
		}
		history.commit(e);
		refreshAll();
	}

	function nudgeSelection(d:Int):Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
			return;
		var e = history.begin("Nudge notes");
		for (n in sel)
		{
			e.modifyNote(n);
			n.time = snapTime(n.time + d * snapStepMs(n.time), 0);
		}
		history.commit(e);
		refreshAll();
	}

	function mirror():Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
			return;
		var e = history.begin("Mirror");
		for (n in sel)
		{
			e.modifyNote(n);
			n.column = NoteLayout.mirrorLane(gridKeys, n.column);
		}
		history.commit(e);
		refreshAll();
	}

	function swapSides():Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
			return;
		var e = history.begin("Swap sides");
		for (n in sel)
		{
			e.modifyNote(n);
			n.strum = n.strum == Chart.PLAYER ? Chart.OPPONENT : Chart.PLAYER;
		}
		history.commit(e);
		refreshAll();
	}

	function duet():Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
			return;
		var e = history.begin("Duet");
		var added = 0;
		for (n in sel)
		{
			var other = n.strum == Chart.PLAYER ? Chart.OPPONENT : Chart.PLAYER;
			var exists = false;
			for (o in chart.notes)
				if (o.strum == other && o.column == n.column && Math.abs(o.time - n.time) < 2)
					exists = true;
			if (!exists)
			{
				var c = n.clone();
				c.strum = other;
				e.addNote(c);
				added++;
			}
		}
		history.commit(e);
		toast.show("Duet: added " + added + " notes", null, 1.5);
		refreshAll();
	}

	function quantize():Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
			return;
		var e = history.begin("Snap to grid");
		for (n in sel)
		{
			e.modifyNote(n);
			n.time = snapTime(n.time, 0);
			if (n.length > 0)
				n.length = Math.max(0, snapTime(n.time + n.length, 0) - n.time);
		}
		history.commit(e);
		refreshAll();
	}

	function stretch(f:Float):Void
	{
		var sel = selectedNotes();
		if (sel.length < 2)
		{
			toast.show("Select at least two notes", UI.WARN, 1.3);
			return;
		}
		var b0 = chart.timeToBeat(sel[0].time);
		var e = history.begin(f > 1 ? "Half time" : "Double time");
		for (n in sel)
		{
			e.modifyNote(n);
			var b = chart.timeToBeat(n.time);
			var endB = chart.timeToBeat(n.time + n.length);
			var nb = b0 + (b - b0) * f;
			n.time = chart.beatToTime(nb);
			if (n.length > 0)
				n.length = chart.beatToTime(b0 + (endB - b0) * f) - n.time;
		}
		history.commit(e);
		refreshAll();
	}

	function setSelectedType(t:String):Void
	{
		var sel = selectedNotes();
		if (sel.length == 0)
		{
			s.placeType = t;
			placeTypeDrop.setSelected(t);
			return;
		}
		var e = history.begin("Note type");
		for (n in sel)
		{
			e.modifyNote(n);
			n.type = t;
		}
		history.commit(e);
		refreshAll();
	}

	function openTapTempo():Void
	{
		new TapTempoPopup(function() return songTime, function() return playing, togglePlay, function(b:Float)
		{
			changeBaseBpm(b);
			refreshAll();
			toast.show("BPM set to " + b, null, 2);
		}).open();
	}

	/**
		Line up the first beat: find where the instrumental first makes a sound, then set the
		audio offset so that sound lands on the nearest beat line (usually beat 1).
	**/
	function findFirstBeat():Void
	{
		if (waveInst == null || !waveInst.ok || waveInst.maxs.length == 0)
		{
			UIDialog.message("No instrumental", "Load the song's instrumental first (Song tab → Choose audio…).");
			return;
		}
		var peak = 0.0;
		for (i in 0...waveInst.maxs.length)
			peak = Math.max(peak, Math.max(waveInst.maxs[i], -waveInst.mins[i]));
		if (peak <= 0)
			return;
		var first = -1;
		for (i in 0...waveInst.maxs.length)
			if (Math.max(waveInst.maxs[i], -waveInst.mins[i]) > peak * 0.12)
			{
				first = i;
				break;
			}
		if (first < 0)
			return;
		var soundAt = first * WaveformData.BUCKET_MS;
		var beatMs = 60000 / chart.meta.bpm;
		var off = Math.round(Math.round(soundAt / beatMs) * beatMs - soundAt);
		setMeta("Line up first beat", function(m) m.offset = off);
		toast.show('Music starts at ${Math.round(soundAt)} ms → audio offset $off ms. Play with the metronome (M) to check.', null, 4);
	}

	/** Change the number of lanes. Notes in lanes that would disappear are removed (after asking). **/
	function changeKeyCount(k:Int):Void
	{
		k = NoteLayout.clampKeys(k);
		if (k == chart.meta.keys)
			return;
		// notes in lanes the new starting count doesn't have (before any Change Key Amount for their side)
		var lost = [for (n in chart.notes) if (n.column >= k && !keyChangedBefore(n.time, n.strum)) n];
		function apply()
		{
			finishLiveInput();
			var e = history.begin('$k keys');
			for (n in lost)
				e.removeNote(n);
			e.modifyMeta();
			chart.meta.keys = k;
			history.commit(e);
			relayout(chart.strideKeys());
			refreshAll();
			toast.show('$k keys' + (lost.length > 0 ? ' (${lost.length} notes removed)' : ''), null, 1.5);
		}
		if (lost.length > 0)
			UIDialog.confirm("Change to " + k + " keys?",
				lost.length + " notes are in lanes that " + k + "-key charts don't have. They will be removed (Undo brings them back).", "Change", apply,
				"Cancel").onClose = function() refreshPanels();
		else
			apply();
	}

	function keyChangedBefore(time:Float, strum:Int):Bool
	{
		var side = strum == Chart.PLAYER ? 1 : 0;
		for (e in chart.events)
			if (e.name == Chart.KEY_CHANGE && e.time <= time + 0.5 && Chart.keyChange(e)[side] > 0)
				return true;
		return false;
	}

	/** A Change Key Amount right next to notes is hard to play: say so. **/
	function warnBusyKeyChange(ev:ChartEvent):Void
	{
		if (ev == null || ev.name != Chart.KEY_CHANGE)
			return;
		var beat = 60000 / chart.bpmAtTime(ev.time);
		var near = [for (n in chart.notes) if (Math.abs(n.time - ev.time) < beat) n].length;
		if (near > 0)
			toast.show("Busy spot: " + near + " note" + (near == 1 ? "" : "s") + " within a beat of this key change. Leave the player a moment to adjust.", UI.WARN, 4);
	}

	function setMeta(label:String, f:ChartMeta->Void):Void
	{
		var e = history.begin(label);
		e.modifyMeta();
		f(chart.meta);
		history.commit(e);
		refreshAll();
	}

	/** Change the starting BPM, keeping notes on their beats if that option is on. **/
	function changeBaseBpm(v:Float):Void
	{
		if (v == chart.meta.bpm)
			return;
		var e = history.begin("Starting BPM");
		var beats = keepOnBeats.checked ? notesToBeats(e) : null;
		var headBeat = chart.timeToBeat(songTime);
		e.modifyMeta();
		chart.meta.bpm = v;
		chart.rebuildTiming();
		songTime = Math.max(0, chart.beatToTime(headBeat));
		if (beats != null)
			notesFromBeats(beats);
		history.commit(e);
		refreshAll();
	}

	/** Record note/event positions in beats (and mark them modified) before a timing change. **/
	function notesToBeats(e:ChartEdit):{notes:Array<Float>, lens:Array<Float>, events:Array<Float>}
	{
		var out = {notes: [], lens: [], events: []};
		for (n in chart.notes)
		{
			e.modifyNote(n);
			var b = chart.timeToBeat(n.time);
			out.notes.push(b);
			out.lens.push(chart.timeToBeat(n.time + n.length) - b);
		}
		for (ev in chart.events)
		{
			e.modifyEvent(ev);
			out.events.push(chart.timeToBeat(ev.time));
		}
		return out;
	}

	function notesFromBeats(b:{notes:Array<Float>, lens:Array<Float>, events:Array<Float>}):Void
	{
		for (i in 0...chart.notes.length)
		{
			var n = chart.notes[i];
			n.time = chart.beatToTime(b.notes[i]);
			if (n.length > 0)
				n.length = chart.beatToTime(b.notes[i] + b.lens[i]) - n.time;
		}
		for (i in 0...chart.events.length)
			chart.events[i].time = chart.beatToTime(b.events[i]);
	}

	function editSection(label:String, f:ChartSection->Void, ?timing:Bool = false):Void
	{
		var i = curSection();
		chart.ensureSectionsUntil(chart.sectionStartTime(i + 1) + 1);
		var e = history.begin(label);
		var beats = (timing || label == "Section length") && keepOnBeats.checked ? notesToBeats(e) : null;
		var headBeat = chart.timeToBeat(songTime);
		e.modifySections();
		f(chart.sections[i]);
		chart.rebuildTiming();
		songTime = Math.max(0, chart.beatToTime(headBeat));
		if (audio.hasInst())
			chart.ensureSectionsUntil(audio.length);
		if (beats != null)
			notesFromBeats(beats);
		syncCameraTriggers(e);
		history.commit(e);
		refreshAll();
	}

	function copySection():Void
	{
		var i = curSection();
		var a = chart.sectionStartTime(i), b = chart.sectionStartTime(i + 1);
		var ba = chart.timeToBeat(a);
		sectionClipboard = [];
		for (n in chart.notes)
			if (n.time >= a - 0.5 && n.time < b - 0.5)
			{
				var c = n.clone();
				c.time = chart.timeToBeat(n.time) - ba; // stored in beats
				c.length = chart.timeToBeat(n.time + n.length) - chart.timeToBeat(n.time);
				sectionClipboard.push(c);
			}
		toast.show("Copied section " + (i + 1) + " (" + sectionClipboard.length + " notes)", null, 1.5);
	}

	function pasteSection():Void
	{
		if (sectionClipboard == null)
		{
			toast.show("Copy a section first", UI.WARN, 1.3);
			return;
		}
		var i = curSection();
		var ba = chart.sectionStartBeat(i);
		var e = history.begin("Paste section");
		for (c in sectionClipboard)
		{
			var n = c.clone();
			n.time = chart.beatToTime(ba + c.time);
			n.length = c.length > 0 ? chart.beatToTime(ba + c.time + c.length) - n.time : 0;
			e.addNote(n);
		}
		history.commit(e);
		refreshAll();
	}

	/**
		Copy last section: replace this section's notes with those of section `src` (some sections back).
		Side and events follow the Section tab's choices; notes keep their beats inside the section.
	**/
	function copyFromSection(src:Int):Void
	{
		if (src < 0)
		{
			toast.show("There is no section that far back", UI.DANGER);
			return;
		}
		var i = curSection();
		if (src == i)
			return;
		var side = copySideDrop == null ? "Both sides" : copySideDrop.selected;
		var withEvents = copyEventsCheck != null && copyEventsCheck.checked;
		inline function sideOk(n:ChartNote):Bool
			return side == "Both sides" || (side == "Player only" ? n.strum == 0 : n.strum == 1);
		var a = chart.sectionStartTime(src), b = chart.sectionStartTime(src + 1);
		var ta = chart.sectionStartTime(i), tb = chart.sectionStartTime(i + 1);
		var e = history.begin(i - src == 1 ? "Copy previous section" : "Copy section from " + (i - src) + " back");
		for (n in chart.notes.copy())
			if (n.time >= ta - 0.5 && n.time < tb - 0.5 && sideOk(n))
				e.removeNote(n);
		var srcBeat = chart.sectionStartBeat(src), dstBeat = chart.sectionStartBeat(i);
		if (withEvents)
		{
			for (ev in chart.events.copy())
				if (ev.time >= ta - 0.5 && ev.time < tb - 0.5)
					e.removeEvent(ev);
			for (ev in chart.events.copy())
				if (ev.time >= a - 0.5 && ev.time < b - 0.5)
				{
					var c = ev.clone();
					c.selected = false;
					c.time = chart.beatToTime(chart.timeToBeat(ev.time) - srcBeat + dstBeat);
					e.addEvent(c);
				}
		}
		for (n in chart.notes.copy())
			if (n.time >= a - 0.5 && n.time < b - 0.5 && sideOk(n))
			{
				var c = n.clone();
				var nb = chart.timeToBeat(n.time) - srcBeat + dstBeat;
				c.time = chart.beatToTime(nb);
				if (n.length > 0)
					c.length = chart.beatToTime(nb + chart.timeToBeat(n.time + n.length) - chart.timeToBeat(n.time)) - c.time;
				e.addNote(c);
			}
		history.commit(e);
		refreshAll();
	}

	function clearSection():Void
	{
		var i = curSection();
		var a = chart.sectionStartTime(i), b = chart.sectionStartTime(i + 1);
		var e = history.begin("Clear section");
		for (n in chart.notes.copy())
			if (n.time >= a - 0.5 && n.time < b - 0.5)
				e.removeNote(n);
		history.commit(e);
		refreshAll();
	}

	// =====================================================================
	// Character Camera triggers
	// =====================================================================

	static inline var CC:String = "Character Camera";

	/** Where the camera's character changes: the first section, and every section whose Must hit differs from the one before. **/
	function turnPoints():Array<{time:Float, bf:Bool}>
	{
		var out:Array<{time:Float, bf:Bool}> = [];
		var prev:Null<Bool> = null;
		for (i in 0...chart.sections.length)
		{
			var bf = chart.sections[i].mustHit;
			if (prev == null || bf != prev)
				out.push({time: chart.sectionStartTime(i), bf: bf});
			prev = bf;
		}
		return out;
	}

	function triggerAt(time:Float):ChartEvent
	{
		for (ev in chart.events)
			if (ev.name == CC && Math.abs(ev.time - time) < 1)
				return ev;
		return null;
	}

	/**
		Give every turn change a Character Camera trigger (new ones get default settings), and keep the
		character of a trigger that sits on a turn change in step with that section's Must hit.
		Triggers placed anywhere else are left alone.
	**/
	static function camWho(v:String):String
		return SongScene.isGf(v) ? "Girlfriend" : (SongScene.isBf(v) ? "Boyfriend" : "Opponent");

	function syncCameraTriggers(e:ChartEdit, ?old:Map<String, CameraSide>):Int
	{
		var added = 0;
		for (p in turnPoints())
		{
			var ex = triggerAt(p.time);
			var who = p.bf ? "BF" : "Dad";
			if (ex == null)
			{
				e.addEvent(new ChartEvent(p.time, CC, who, old != null ? initialSettings(old, p.bf, p.time) : ""));
				added++;
			}
			else if (!SongScene.isGf(ex.value1) && SongScene.isBf(ex.value1) != p.bf) // Girlfriend triggers are yours: left alone
			{
				e.modifyEvent(ex);
				ex.value1 = who;
			}
		}
		return added;
	}

	/** Old song-wide camera settings (+ Camera Settings events) as a new trigger's starting settings. **/
	function initialSettings(old:Map<String, CameraSide>, bf:Bool, time:Float):String
	{
		var side = (bf ? old.get("bf") : old.get("dad")).clone();
		for (ev in chart.events)
			if (ev.name == "Camera Settings" && ev.time <= time + 1 && SongScene.isBf(ev.value1) == bf)
				side.applyText(ev.value2);
		return side.toText();
	}

	/**
		When a chart opens: turn older song-wide camera settings and "Camera Settings" events into
		per-trigger settings, then add any missing triggers. One undoable step. Older charts get
		default triggers, which behave exactly like the original camera.
	**/
	function prepareCameraTriggers():Void
	{
		var hadOld = !chart.meta.camera.isDefault() || Lambda.exists(chart.events, function(ev) return ev.name == "Camera Settings");
		var e = history.begin(hadOld ? "Camera settings → triggers" : "Add Character Camera triggers");
		var old:Map<String, CameraSide> = hadOld ? ["bf" => chart.meta.camera.bf.clone(), "dad" => chart.meta.camera.dad.clone()] : null;
		var added = syncCameraTriggers(e, old);
		// The beat bumps as a trigger you can edit (the original game's values; nothing changes until you do)
		var addedZoom = false;
		if (!ChartIO.hasBeatBumps(chart))
		{
			for (be in ChartIO.defaultBeatBumps(chart))
				e.addEvent(be);
			addedZoom = true;
		}
		if (hadOld)
		{
			// A "Camera Settings" event that changed the camera of the character who had it at that
			// moment took effect at once: keep that with an extra trigger at the same time.
			for (ev in chart.events.copy())
				if (ev.name == "Camera Settings" && triggerAt(ev.time) == null)
				{
					var bf = SongScene.isBf(ev.value1);
					var turn:Null<Bool> = null;
					for (p in turnPoints())
						if (p.time <= ev.time + 1)
							turn = p.bf;
					if (turn == bf)
					{
						e.addEvent(new ChartEvent(ev.time, CC, bf ? "BF" : "Dad", initialSettings(old, bf, ev.time)));
						added++;
					}
				}
			for (ev in chart.events.copy())
				if (ev.name == "Camera Settings")
					e.removeEvent(ev);
			e.modifyMeta();
			chart.meta.camera = new CameraSettings();
		}
		history.commit(e);
		if (hadOld)
			toast.show("Old camera settings moved into Character Camera triggers (" + added + " added). Save to keep them.", null, 4);
		else if (added > 0 || addedZoom)
			toast.show((added > 0 ? added + " Character Camera trigger" + (added == 1 ? "" : "s") : "")
				+ (added > 0 && addedZoom ? " and the " : (addedZoom ? "The " : ""))
				+ (addedZoom ? "beat bumps (two Scale Group triggers on camera and hud)" : "") + " added. Save to keep them.", null, 3);
	}

	function editEvent(label:String, f:ChartEvent->Void):Void
	{
		if (selectedEvent == null)
			return;
		var e = history.begin(label);
		e.modifyEvent(selectedEvent);
		f(selectedEvent);
		history.commit(e);
		refreshAll();
	}

	// =====================================================================
	// Difficulties
	// =====================================================================

	/** Copy the current difficulty's shared (events.json) events into every other difficulty. **/
	function syncSharedEvents():Void
	{
		var src = [for (e in chart.events) if (e.shared) e];
		for (d in s.diffs)
		{
			if (d == s.curDiff)
				continue;
			var c = s.charts.get(d);
			var keep = [for (e in c.events) if (!e.shared) e];
			for (e in src)
			{
				var copy = e.clone();
				copy.selected = false;
				copy.local = false;
				keep.push(copy);
			}
			c.events = keep;
			c.sortEvents();
		}
	}

	function switchDiff(d:String):Void
	{
		if (d == s.curDiff || !s.charts.exists(d))
			return;
		syncSharedEvents();
		clearSelection();
		selectedEvent = null;
		s.curDiff = d;
		if (audio.hasInst())
			chart.ensureSectionsUntil(audio.length);
		prepareCameraTriggers();
		refreshAll();
		toast.show("Editing " + d.toUpperCase(), null, 1.3);
	}

	function addDifficultyPrompt():Void
	{
		UIDialog.prompt("New difficulty", "Name of the new difficulty (for example: easy, hard, erect).\nIt starts as a copy of the current chart; use Edit → Select all + Delete to start empty.", "", function(name)
		{
			name = name.trim().toLowerCase().replace(" ", "-");
			if (name == "")
				return;
			if (s.charts.exists(name))
			{
				UIDialog.message("Already exists", 'This song already has a "$name" difficulty.');
				return;
			}
			var c = chart.clone();
			c.sourcePath = s.chartDir != null ? s.chartDir + "/" + chartFileName(s.songId, name) : null;
			for (n in c.notes)
				n.selected = false;
			s.charts.set(name, c);
			var h = new ChartHistory(c);
			s.histories.set(name, h);
			s.savedVersions.set(name, -1); // unsaved
			s.diffs.push(name);
			switchDiff(name);
		});
	}

	// =====================================================================
	// Files
	// =====================================================================

	function save():Void
	{
		if (s.chartDir == null)
		{
			saveAsPrompt();
			return;
		}
		var problems = ChartChecker.run(chart, audio.length).filter(function(i) return i.level == ERROR);
		if (problems.length > 0)
		{
			UIDialog.confirm("Chart has errors", [for (p in problems) "• " + p.message].join("\n") + "\n\nSave anyway?", "Save anyway", doSave);
			return;
		}
		doSave();
	}

	function doSave():Void
	{
		#if sys
		// The game's own files are never changed: a song from the game (or another mod) is saved into the mod you
		// are working on, every difficulty, so the copy is complete
		var target = Paths.saveTarget(s.chartDir + "/" + chartFileName(s.songId, s.curDiff), "data/" + s.songId + "/x");
		var targetDir = target.substr(0, target.lastIndexOf("/"));
		if (targetDir != s.chartDir)
		{
			var oldEvents = s.chartDir + "/events.json";
			s.chartDir = targetDir;
			for (d in s.diffs)
				s.savedVersions.set(d, -1);
			if (!sys.FileSystem.exists(targetDir))
				sys.FileSystem.createDirectory(targetDir);
			if (sys.FileSystem.exists(oldEvents) && !sys.FileSystem.exists(targetDir + "/events.json"))
				sys.io.File.copy(oldEvents, targetDir + "/events.json");
			toast.show("Saved as a copy in " + targetDir + " (the original is not changed)", UI.TEXT, 4);
		}
		var saved = 0;
		for (d in s.diffs)
		{
			if (!s.isDirty(d))
				continue;
			var c = s.charts.get(d);
			var path = s.chartDir + "/" + chartFileName(s.songId, d);
			try
			{
				if (!sys.FileSystem.exists(s.chartDir))
					sys.FileSystem.createDirectory(s.chartDir);
				// Keep a copy of the original file the first time we overwrite it
				if (sys.FileSystem.exists(path) && !s.backedUp.exists(path))
				{
					writeBackup(d, sys.io.File.getContent(path), "original", ChartIO.readExtras(path));
					s.backedUp.set(path, true);
				}
				// Each event goes back to the file it came from: the chart itself, or the shared events.json
				var toSave = c.clone();
				toSave.events = [for (e in toSave.events) if (e.local) e];
				sys.io.File.saveContent(path, ChartIO.toPsychJson(toSave));
				ChartIO.writeExtras(path, toSave);
				c.sourcePath = path;
				s.savedVersions.set(d, s.histories.get(d).version);
				saved++;
			}
			catch (err:Dynamic)
			{
				UIDialog.message("Could not save", 'Saving $path failed:\n$err\n\nYour work is still open. Try File → Save as… to save somewhere else.');
				return;
			}
		}
		// Shared events (events.json): written from the difficulty you're looking at, then copied to the others
		var shared = [for (e in chart.events) if (e.shared) e];
		var evPath = s.chartDir + "/events.json";
		if (saved > 0 && (shared.length > 0 || sys.FileSystem.exists(evPath)))
		{
			try
			{
				if (sys.FileSystem.exists(evPath) && !s.backedUp.exists(evPath))
				{
					writeBackup("events", sys.io.File.getContent(evPath), "original");
					s.backedUp.set(evPath, true);
				}
				sys.io.File.saveContent(evPath, ChartIO.eventsToPsychJson(shared));
				syncSharedEvents();
			}
			catch (err:Dynamic)
			{
				UIDialog.message("Could not save events.json", Std.string(err));
			}
		}
		EditorSettings.addRecent(s.chartDir + "|" + s.songId);
		toast.show(saved > 0 ? "Saved " + saved + " chart" + (saved == 1 ? "" : "s") : "Nothing to save", UI.GOOD);
		#else
		UIDialog.message("Not available", "Saving needs the desktop version.");
		#end
	}

	function saveAsPrompt():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var slash = path.lastIndexOf("/");
			var dirPath = slash >= 0 ? path.substr(0, slash) : ".";
			var file = slash >= 0 ? path.substr(slash + 1) : path;
			if (!file.toLowerCase().endsWith(".json"))
				file += ".json";
			var base = file.substr(0, file.length - 5).toLowerCase();
			// "song-hard.json" -> id "song" (if current diff is hard)
			var id = base;
			if (s.curDiff != "normal" && base.endsWith("-" + s.curDiff))
				id = base.substr(0, base.length - s.curDiff.length - 1);
			s.chartDir = dirPath;
			s.songId = id;
			for (d in s.diffs)
				s.savedVersions.set(d, -1);
			doSave();
		});
		var def = (s.chartDir != null ? s.chartDir + "/" : "") + chartFileName(s.songId, s.curDiff);
		fd.browse(lime.ui.FileDialogType.SAVE, "json", def, "Save chart as");
		#end
	}

	function writeBackup(diff:String, content:String, tag:String, ?extras:Dynamic):Void
	{
		#if sys
		try
		{
			var dirPath = "backups/" + s.songId;
			if (!sys.FileSystem.exists(dirPath))
				sys.FileSystem.createDirectory(dirPath);
			var stamp = DateTools.format(Date.now(), "%Y%m%d-%H%M%S");
			var file = dirPath + "/" + diff + "_" + stamp + "_" + tag + ".json";
			sys.io.File.saveContent(file, content);
			// Key count and camera settings live next to the backup, like next to the real chart
			if (extras != null)
				sys.io.File.saveContent(ChartIO.extrasPath(file), haxe.Json.stringify(extras, "\t"));
			// Keep only the newest N backups (originals are always kept)
			var files = [
				for (f in sys.FileSystem.readDirectory(dirPath))
					if (f.startsWith(diff + "_") && f.indexOf("_original") < 0 && !f.endsWith(".claude.json")) f
			];
			files.sort(function(a, b) return a < b ? -1 : 1);
			while (files.length > EditorSettings.backupsToKeep)
			{
				var old = dirPath + "/" + files.shift();
				sys.FileSystem.deleteFile(old);
				if (sys.FileSystem.exists(ChartIO.extrasPath(old)))
					sys.FileSystem.deleteFile(ChartIO.extrasPath(old));
			}
		}
		catch (e:Dynamic)
		{
			trace("Backup failed: " + e);
		}
		#end
	}

	function handleAutosave(elapsed:Float):Void
	{
		if (EditorSettings.autosaveMinutes <= 0)
			return;
		autosaveTimer += elapsed;
		if (autosaveTimer < EditorSettings.autosaveMinutes * 60)
			return;
		autosaveTimer = 0;
		var any = false;
		for (d in s.diffs)
			if (s.isDirty(d))
			{
				writeBackup(d, ChartIO.toPsychJson(s.charts.get(d).clone()), "autosave", ChartIO.extrasFor(s.charts.get(d)));
				any = true;
			}
		if (any)
			toast.show("Autosaved a backup (backups/" + s.songId + ")", null, 1.6);
	}

	function openPrompt():Void
	{
		var songs = listGameSongs();
		var items = songs.copy();
		items.unshift("Browse for a chart file…");
		var list = new UIListPopup(GX + 200, GY + 40, 320, items, "", function(choice)
		{
			if (choice == "Browse for a chart file…")
			{
				browseChart();
				return;
			}
			confirmDiscard(function() openSession(loadSession(songDataDir(choice), choice)));
		});
		list.open();
	}

	function browseChart():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var slash = path.lastIndexOf("/");
			var dirPath = path.substr(0, slash);
			var folderName = dirPath.substr(dirPath.lastIndexOf("/") + 1);
			var file = path.substr(slash + 1).toLowerCase();
			var base = file.endsWith(".json") ? file.substr(0, file.length - 5) : file;
			// Song id = folder name if the file belongs to it, else the file name
			var id = (base == folderName.toLowerCase() || base.startsWith(folderName.toLowerCase() + "-")) ? folderName.toLowerCase() : base;
			var diff = base == id ? "normal" : base.substr(id.length + 1);
			confirmDiscard(function() openSession(loadSession(dirPath, id, diff)));
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "json", null, "Open a chart (.json)");
		#end
	}

	function openSession(sess:EditorSession):Void
	{
		if (sess == null)
		{
			UIDialog.message("Could not open", "No readable chart files were found.\n" + lastLoadErrors.join("\n"));
			lastLoadErrors = [];
			return;
		}
		stopPlayback();
		audio.destroy();
		session = sess;
		PlaytestResults.clear();
		FlxG.switchState(new ChartEditorState());
	}

	function newChartPrompt():Void
	{
		confirmDiscard(function()
		{
			UIDialog.prompt("New chart", "Song name:", "", function(name)
			{
				name = name.trim();
				if (name == "")
					return;
				UIDialog.prompt("New chart", "Starting BPM (you can change it later):", "100", function(b)
				{
					var bpm = Std.parseFloat(b);
					if (Math.isNaN(bpm) || bpm <= 0)
						bpm = 100;
					var sess = newEmptySession(name, bpm);
					stopPlayback();
					audio.destroy();
					session = sess;
					PlaytestResults.clear();
					FlxG.switchState(new ChartEditorState());
				});
			});
		});
	}

	function chooseAudio():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var dirPath = path.substr(0, path.lastIndexOf("/"));
			s.instPath = path;
			s.vocalFiles = [for (v in vocalsIn(dirPath)) if (v.owner >= 0) v];
			if (s.vocalFiles.length == 0)
			{
				var candidates = [dirPath + "/Voices.ogg", path.replace("_Inst", "_Voices"), path.replace("Inst", "Voices")];
				for (c in candidates)
					if (c != path && fileExists(c))
					{
						s.vocalFiles.push({path: c, owner: -1});
						break;
					}
			}
			loadAudio();
			toast.show("Audio loaded", UI.GOOD);
			refreshAll();
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "ogg", null, "Choose the instrumental (.ogg)");
		#end
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!s.anyDirty())
		{
			then();
			return;
		}
		UIDialog.confirm("Unsaved changes", "You have unsaved changes in " + [for (d in s.diffs) if (s.isDirty(d)) d].join(", ")
			+ ".\nThey will be lost. (A backup is still autosaved every few minutes.)", "Discard changes", then);
	}

	function exitEditor():Void
	{
		confirmDiscard(function()
		{
			stopPlayback();
			audio.destroy();
			EditorSettings.flush();
			session = null;
			PlaytestResults.clear();
			editors.EditorHubState.back();
		});
	}

	// =====================================================================
	// Playtest
	// =====================================================================

	function playtest(quick:Bool):Void
	{
		if (!audio.hasInst())
		{
			UIDialog.message("No audio", "This chart has no instrumental loaded, so it can't be played yet.\nUse Song → Choose audio… first.");
			return;
		}
		stopPlayback();
		s.time = songTime;
		var c = chart.clone();
		for (n in c.notes)
			n.selected = false;
		Song.lastChart = c;
		PlayState.SONG = ChartIO.toSwagSong(c);
		PlayState.SONG.validScore = false;
		PlayState.isStoryMode = false;
		PlayState.storyDifficulty = s.curDiff == "easy" ? 0 : (s.curDiff == "hard" ? 2 : 1);
		test = {
			startTime: quick ? songTime : 0,
			quick: quick,
			instPath: s.instPath,
			vocals: s.vocalFiles.copy()
		};
		PlaytestResults.runs++;
		audio.destroy();
		FlxG.mouse.visible = false;
		LoadingState.go();
	}

	// =====================================================================
	// Dialogs: go to, chart check, help, keybinds
	// =====================================================================

	function goToPrompt():Void
	{
		UIDialog.prompt("Go to", "Type a section number (e.g. 12), a time (e.g. 1:23.5 or 83.5s), or a beat (e.g. b64).", "", function(v)
		{
			v = v.trim().toLowerCase();
			if (v == "")
				return;
			var t:Float = Math.NaN;
			if (v.startsWith("b"))
			{
				var b = Std.parseFloat(v.substr(1));
				if (!Math.isNaN(b))
					t = chart.beatToTime(b);
			}
			else if (v.indexOf(":") >= 0)
			{
				var p = v.split(":");
				t = (Std.parseFloat(p[0]) * 60 + Std.parseFloat(p[1])) * 1000;
			}
			else if (v.endsWith("s"))
				t = Std.parseFloat(v.substr(0, v.length - 1)) * 1000;
			else if (v.endsWith("ms"))
				t = Std.parseFloat(v.substr(0, v.length - 2));
			else
			{
				var sec = Std.parseInt(v);
				if (sec != null)
					t = chart.sectionStartTime(sec - 1);
			}
			if (Math.isNaN(t))
				toast.show("Could not understand \"" + v + "\"", UI.WARN);
			else
				setTime(t);
		});
	}

	function showChartCheck():Void
	{
		checkIssues = ChartChecker.run(chart, audio.length);
		var popup = new ChartCheckPopup(checkIssues, function(issue)
		{
			if (issue.time >= 0)
				setTime(issue.time - 200);
			if (issue.notes.length > 0)
			{
				clearSelection();
				for (n in issue.notes)
					n.selected = true;
			}
			refreshAll();
		}, function(issue)
		{
			var e = history.begin("Fix: " + issue.fixLabel);
			issue.fix(e);
			history.commit(e);
			refreshAll();
			showChartCheck();
		});
		popup.open();
	}

	function showHelp():Void
	{
		helpOverlay = new FlxSpriteGroup();
		helpOverlay.add(UI.rect(0, 0, FlxG.width, FlxG.height, 0xEE0E0F12));
		helpOverlay.add(UI.text(40, 24, 800, "Chart editor shortcuts", 20, UI.TEXT, true));
		helpOverlay.add(UI.text(40, 54, 1200,
			"Mouse: left-click places a note (drag down for a hold) · right-click deletes · click a note to select, drag to move · Shift+click adds to selection · Ctrl+drag box-selects · Alt = no snap · drag the ruler (left edge) to scrub · wheel scrolls, Ctrl+wheel zooms",
			12, UI.TEXT_QUIET));
		var groups = ["Playback", "Navigation", "Editing", "Live input", "File"];
		var col = 0;
		var x = 40.0, y = 96.0;
		for (g in groups)
		{
			if (y > 600)
			{
				col++;
				x = 40 + col * 410;
				y = 96;
			}
			helpOverlay.add(UI.text(x, y, 380, g, 14, UI.ACCENT, true));
			y += 22;
			for (a in EditorSettings.ACTIONS)
			{
				if (a.group != g)
					continue;
				if (y > 680)
				{
					col++;
					x = 40 + col * 410;
					y = 96;
				}
				helpOverlay.add(UI.text(x, y, 250, a.name, 12, UI.TEXT));
				helpOverlay.add(UI.text(x + 250, y, 150, EditorSettings.label(a.id), 12, UI.ACCENT_2));
				y += 18;
			}
			y += 10;
		}
		helpOverlay.add(UI.text(40, 694, 1200, "Press any key to close. Change shortcuts in Help → Keybinds…", 12, UI.TEXT_QUIET));
		add(helpOverlay);
	}

	function closeHelp():Void
	{
		remove(helpOverlay, true);
		helpOverlay.destroy();
		helpOverlay = null;
	}

	function restoreBackupPrompt():Void
	{
		#if sys
		var dirPath = "backups/" + s.songId;
		if (!sys.FileSystem.exists(dirPath))
		{
			UIDialog.message("No backups", "There are no backups for this song yet.");
			return;
		}
		var files = [for (f in sys.FileSystem.readDirectory(dirPath)) if (f.endsWith(".json") && !f.endsWith(".claude.json")) f];
		files.sort(function(a, b) return a > b ? -1 : 1);
		new UIListPopup(GX + 200, GY + 40, 420, files, "", function(f)
		{
			var raw = sys.io.File.getContent(dirPath + "/" + f);
			try
			{
				var c = ChartIO.parse(raw, dirPath + "/" + f);
				var e = history.begin("Restore backup");
				e.modifySections();
				e.modifyMeta();
				for (n in chart.notes.copy())
					e.removeNote(n);
				for (ev in chart.events.copy())
					e.removeEvent(ev);
				chart.meta = c.meta;
				chart.sections = c.sections;
				for (n in c.notes)
					e.addNote(n);
				for (ev in c.events)
					e.addEvent(ev);
				history.commit(e);
				toast.show("Restored " + f + " (undo with " + EditorSettings.label("undo") + ")", UI.GOOD, 2.5);
				refreshAll();
			}
			catch (err:Dynamic)
			{
				UIDialog.message("Could not restore", Std.string(err));
			}
		}).open();
		#end
	}

	// ---------------------------------------------------------------------
	// Menus
	// ---------------------------------------------------------------------

	function fileMenu():Array<UIMenuItem>
	{
		var items:Array<UIMenuItem> = [
			{label: "New chart…", shortcut: EditorSettings.label("new"), action: newChartPrompt},
			{label: "Open chart…", shortcut: EditorSettings.label("open"), action: openPrompt},
			{label: "Save", shortcut: EditorSettings.label("save"), action: save},
			{label: "Save as…", shortcut: EditorSettings.label("save_as"), action: saveAsPrompt},
			{label: "", separator: true},
			{label: "Restore a backup…", action: restoreBackupPrompt},
			{label: "Chart check…", shortcut: EditorSettings.label("check"), action: showChartCheck},
			{label: "Export mod as ZIP…", action: exportModPrompt},
			{label: "Import MIDI…", action: importMidiPrompt},
			{label: "", separator: true}
		];
		for (r in EditorSettings.recentFiles.slice(0, 4))
		{
			var p = r.split("|");
			if (p.length < 2)
				continue;
			items.push({
				label: "Recent: " + p[1],
				action: function() confirmDiscard(function() openSession(loadSession(p[0], p[1])))
			});
		}
		items.push({label: "", separator: true});
		items.push({label: "Exit editor", shortcut: EditorSettings.label("exit"), action: exitEditor});
		return items;
	}

	// =====================================================================
	// MIDI import (Phase 3.7)
	// =====================================================================

	/** Test hook: CLAUDE_MIDI=<file.mid> opens the importer when the editor opens. **/
	static var midiHookDone:Bool = false;

	function midiHook():Void
	{
		#if sys
		if (midiHookDone)
			return;
		midiHookDone = true;
		var p = Sys.getEnv("CLAUDE_MIDI");
		if (p != null && p != "")
			openMidiImporter(p);
		#end
	}

	public function currentKeys():Int
		return chart.meta.keys;

	public function playAudioAt(ms:Float):Void
		if (audio.hasInst())
			audio.play(ms);

	public function pauseAudio():Void
		audio.pause();

	static var presetsLoaded:Bool = false;

	static function loadMidiPresets():Void
	{
		if (presetsLoaded)
			return;
		presetsLoaded = true;
		var sv = new flixel.util.FlxSave();
		sv.bind("midi_presets", "ClaudeEngine");
		var d:Dynamic = sv.data.presets;
		if (d != null)
			for (k in Reflect.fields(d))
				MidiImportPopup.presets.set(k, Reflect.field(d, k));
	}

	public static function saveMidiPresets():Void
	{
		var sv = new flixel.util.FlxSave();
		sv.bind("midi_presets", "ClaudeEngine");
		var o:Dynamic = {};
		for (k in MidiImportPopup.presets.keys())
			Reflect.setField(o, k, MidiImportPopup.presets.get(k));
		sv.data.presets = o;
		sv.flush();
	}

	function importMidiPrompt():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String) openMidiImporter(path.replace("\\", "/")));
		fd.browse(lime.ui.FileDialogType.OPEN, "mid", null, "Choose a MIDI file (.mid)");
		#end
	}

	public function openMidiImporter(path:String):Void
	{
		loadMidiPresets();
		var m:MidiFile;
		try
		{
			m = MidiFile.fromFile(path);
		}
		catch (err:Dynamic)
		{
			UIDialog.message("Could not read the MIDI", Std.string(err));
			return;
		}
		var noteCount = 0;
		for (t in m.tracks)
			noteCount += t.notes.length;
		if (noteCount == 0)
		{
			UIDialog.message("No notes", "This MIDI file has no notes.");
			return;
		}
		audio.pause();
		new MidiImportPopup(m, path.substr(path.lastIndexOf("/") + 1), this, chart.meta.keys, chart.sections.length, applyMidi).open();
	}

	/** Put the importer's notes into the chart (one undo step), then camera triggers and easier difficulties. **/
	function applyMidi(r:MidiImportPopup.MidiImportResult):Void
	{
		var e = history.begin("Import MIDI");
		var added = fillFromMidi(chart, e, r, r.notes);
		if (r.camera)
		{
			// camera triggers for who sings, and the beat bumps trigger, in the same undo step
			syncCameraTriggers(e, null);
			if (!ChartIO.hasBeatBumps(chart))
				for (be in ChartIO.defaultBeatBumps(chart))
					e.addEvent(be);
		}
		history.commit(e);
		var made:Array<String> = [];
		if (r.easier)
			made = makeEasierCharts(r);
		refreshAll();
		toast.show("Imported " + added + " notes from the MIDI" + (made.length > 0 ? " · also made " + made.join(" and ") : "") + ". Save to keep them.", UI.GOOD, 4);
	}

	function fillFromMidi(c:Chart, e:ChartEdit, r:MidiImportPopup.MidiImportResult, list:Array<ImportedNote>):Int
	{
		var m = r.midi;
		inline function sideOk(strum:Int):Bool
			return r.sides == "both" || (r.sides == "player" ? strum == 0 : strum == 1);
		var added = 0;
		if (r.into == "fresh")
		{
			for (n in c.notes.copy())
				e.removeNote(n);
			for (ev in c.events.copy())
				e.removeEvent(ev);
			e.modifyMeta();
			e.modifySections();
			c.meta.bpm = m.bpmAt(0);
			c.meta.keys = r.settings.keys;
			c.meta.offset = r.offset;
			// Sections from the MIDI's bars and tempo changes
			var last = m.beatOf(m.lengthTicks());
			for (n in list)
				last = Math.max(last, n.beat + n.lengthBeats);
			var secs:Array<ChartSection> = [];
			var beat = 0.0, bpm = m.bpmAt(0);
			while (beat < last + 0.001 || secs.length == 0)
			{
				var num = 4, den = 4;
				for (sg in m.signatures)
					if (m.beatOf(sg.tick) <= beat + 0.001)
					{
						num = sg.num;
						den = sg.den;
					}
				var sec = new ChartSection(num * 4 / den, true);
				var nowBpm = bpm;
				for (i in 0...m.tempos.length)
					if (m.beatOf(m.tempos[i].tick) <= beat + 0.001)
						nowBpm = m.bpmAt(i);
				if (Math.abs(nowBpm - bpm) > 0.001)
				{
					sec.changeBPM = true;
					sec.bpm = nowBpm;
					bpm = nowBpm;
				}
				secs.push(sec);
				beat += sec.beats;
			}
			c.sections = secs;
			c.rebuildTiming();
			for (n in list)
				if (sideOk(n.strum))
				{
					var t = c.beatToTime(n.beat);
					var len = n.lengthBeats > 0 ? c.beatToTime(n.beat + n.lengthBeats) - t : 0;
					e.addNote(new ChartNote(t, n.strum, n.lane, len, n.type != null ? n.type : ""));
					added++;
				}
			// Who sings each section decides its camera (Must hit)
			for (i in 0...c.sections.length)
			{
				var a = c.sectionStartTime(i), b = c.sectionStartTime(i + 1);
				var pl = 0, op = 0;
				for (n in c.notes)
					if (n.time >= a - 0.5 && n.time < b - 0.5)
						if (n.strum == 0)
							pl++;
						else
							op++;
				c.sections[i].mustHit = pl + op == 0 ? (i > 0 ? c.sections[i - 1].mustHit : true) : pl >= op;
			}
		}
		else
		{
			var to = Std.int(Math.min(r.toSection, c.sections.length));
			var a = c.sectionStartTime(Std.int(Math.max(0, r.fromSection)));
			var b = to >= c.sections.length ? Math.POSITIVE_INFINITY : c.sectionStartTime(to);
			if (r.into == "replace")
				for (n in c.notes.copy())
					if (n.time >= a - 0.5 && n.time < b - 0.5 && sideOk(n.strum))
						e.removeNote(n);
			var lastEnd = 0.0;
			for (n in list)
				if (sideOk(n.strum) && n.lane < c.meta.keys)
				{
					var t = m.msOf(n.beat * m.division) + r.offset;
					if (t < a - 0.5 || t >= b - 0.5)
						continue;
					var len = n.lengthBeats > 0 ? m.msOf((n.beat + n.lengthBeats) * m.division) + r.offset - t : 0;
					e.addNote(new ChartNote(t, n.strum, n.lane, len, n.type != null ? n.type : ""));
					lastEnd = Math.max(lastEnd, t + len);
					added++;
				}
			if (lastEnd > c.sectionsEndTime())
			{
				e.modifySections();
				c.ensureSectionsUntil(lastEnd + 1);
			}
		}
		c.sortNotes();
		return added;
	}

	/** Normal (~70% of the notes) and Easy (~45%, no holds under a beat) from the same MIDI. **/
	function makeEasierCharts(r:MidiImportPopup.MidiImportResult):Array<String>
	{
		var cur = s.curDiff.toLowerCase();
		var targets = cur == "easy" ? [] : (cur == "normal" ? ["easy"] : ["normal", "easy"]);
		var made:Array<String> = [];
		for (d in targets)
		{
			var keep = d == "normal" ? 0.7 : 0.45;
			var list = MidiImport.thin(r.notes, keep, d == "normal" ? 0.25 : 0.5, d == "normal" ? r.settings.minHold : 1, d == "normal" ? 2 : 1);
			var c = s.charts.get(d);
			if (c == null || r.into == "fresh")
			{
				// a copy of this chart (same tempo, triggers…) with the easier notes
				var nc = chart.clone();
				nc.sourcePath = s.chartDir != null ? s.chartDir + "/" + chartFileName(s.songId, d) : null;
				var tmp = new ChartEdit(nc, "Import MIDI");
				for (n in nc.notes.copy())
					tmp.removeNote(n);
				var rr = Reflect.copy(r);
				rr.into = "add";
				rr.fromSection = 0;
				rr.toSection = 99999;
				for (n in list)
					if (rr.sides == "both" || (rr.sides == "player" ? n.strum == 0 : n.strum == 1))
					{
						var t = nc.beatToTime(n.beat) + 0;
						var len = n.lengthBeats > 0 ? nc.beatToTime(n.beat + n.lengthBeats) - t : 0;
						if (r.into != "fresh")
						{
							t = r.midi.msOf(n.beat * r.midi.division) + r.offset;
							len = n.lengthBeats > 0 ? r.midi.msOf((n.beat + n.lengthBeats) * r.midi.division) + r.offset - t : 0;
						}
						nc.notes.push(new ChartNote(t, n.strum, n.lane, len, n.type != null ? n.type : ""));
					}
				nc.sortNotes();
				if (c != null && r.into != "fresh")
				{
					// keep the existing difficulty's other notes: only replace what the import covers
					var h = s.histories.get(d);
					var e2 = h.begin("Import MIDI (easier)");
					fillFromMidi(c, e2, r, list);
					h.commit(e2);
				}
				else
				{
					var existed = s.charts.exists(d);
					s.charts.set(d, nc);
					s.histories.set(d, new ChartHistory(nc));
					s.savedVersions.set(d, -1);
					if (!existed)
						s.diffs.push(d);
				}
			}
			else
			{
				var h = s.histories.get(d);
				var e2 = h.begin("Import MIDI (easier)");
				fillFromMidi(c, e2, r, list);
				h.commit(e2);
			}
			made.push(d.charAt(0).toUpperCase() + d.substr(1));
		}
		return made;
	}

	/** Pick a mod folder and pack it (with everything its songs use) into exports/<mod>.zip. **/
	function exportModPrompt():Void
	{
		var mods = ModExport.listMods();
		if (mods.length == 0)
		{
			UIDialog.message("No mods to export", "Put your mod in the mods folder first (mods/<Your mod>/ with data, songs, characters…).");
			return;
		}
		new UIListPopup(GX + 200, GY + 40, 320, mods, "", function(choice)
		{
			if (choice == null || choice == "")
				return;
			var r = ModExport.export(choice);
			var msg = 'Saved ${r.zip} (${r.count} files).\nUnzip it into another SylenEngine\'s mods folder to play it.';
			if (r.missing.length > 0)
				msg += "\n\nThese are used by the songs but couldn't be found anywhere:\n• " + r.missing.slice(0, 10).join("\n• ")
					+ (r.missing.length > 10 ? '\n…and ${r.missing.length - 10} more' : "");
			UIDialog.message("Mod exported", msg);
		}).open();
	}

	function editMenu():Array<UIMenuItem>
	{
		var hasSel = function() return selectedNotes().length > 0;
		return [
			{
				label: "Undo" + (history.undoLabel() != null ? ": " + history.undoLabel() : ""),
				shortcut: EditorSettings.label("undo"),
				action: undo,
				enabled: history.canUndo
			},
			{
				label: "Redo" + (history.redoLabel() != null ? ": " + history.redoLabel() : ""),
				shortcut: EditorSettings.label("redo"),
				action: redo,
				enabled: history.canRedo
			},
			{label: "", separator: true},
			{label: "Cut", shortcut: EditorSettings.label("cut"), action: function() copy(true), enabled: hasSel},
			{label: "Copy", shortcut: EditorSettings.label("copy"), action: function() copy(false), enabled: hasSel},
			{label: "Paste at playhead", shortcut: EditorSettings.label("paste"), action: paste},
			{label: "Delete", shortcut: EditorSettings.label("delete"), action: deleteSelection},
			{label: "", separator: true},
			{label: "Select all", shortcut: EditorSettings.label("select_all"), action: function() selectWhere(function(n) return true)},
			{label: "Select this section", action: function() selectSectionThen(null)},
			{label: "Invert selection", action: function() selectWhere(function(n) return !n.selected)},
			{label: "", separator: true},
			{label: "Mirror left ↔ right", shortcut: EditorSettings.label("mirror"), action: mirror, enabled: hasSel},
			{label: "Swap player ↔ opponent", shortcut: EditorSettings.label("swap_sides"), action: swapSides, enabled: hasSel},
			{label: "Duet (copy to other side)", shortcut: EditorSettings.label("duet"), action: duet, enabled: hasSel},
			{label: "Snap selection to grid", shortcut: EditorSettings.label("quantize"), action: quantize, enabled: hasSel},
			{label: "Half time (stretch ×2)", action: function() stretch(2), enabled: hasSel},
			{label: "Double time (squeeze ÷2)", action: function() stretch(0.5), enabled: hasSel}
		];
	}

	function viewMenu():Array<UIMenuItem>
	{
		return [
			{
				label: "Song moves downward",
				action: function()
				{
					EditorSettings.downscroll = !EditorSettings.downscroll;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.downscroll
			},
			{label: "Zoom in", shortcut: EditorSettings.label("zoom_in"), action: function() zoom(1)},
			{label: "Zoom out", shortcut: EditorSettings.label("zoom_out"), action: function() zoom(-1)},
			{label: "", separator: true},
			{
				label: "Instrumental waveform",
				action: function()
				{
					EditorSettings.waveformInst = !EditorSettings.waveformInst;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.waveformInst
			},
			{
				label: "Vocal waveforms",
				action: function()
				{
					EditorSettings.waveformVocals = !EditorSettings.waveformVocals;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.waveformVocals
			},
			{
				label: "Note type labels",
				action: function()
				{
					EditorSettings.showNoteTypeLabels = !EditorSettings.showNoteTypeLabels;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.showNoteTypeLabels
			},
			{
				label: "Live preview",
				action: function() setPreviewShown(!EditorSettings.showPreview),
				checked: function() return EditorSettings.showPreview
			},
			{
				label: "Timing heatmap (after playtests)",
				action: function()
				{
					EditorSettings.showHeatmap = !EditorSettings.showHeatmap;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.showHeatmap
			},
			{label: "Clear timing heatmap", action: PlaytestResults.clear},
			{label: "", separator: true},
			{
				label: "Low-end mode (lighter drawing)",
				action: function()
				{
					EditorSettings.lowEnd = !EditorSettings.lowEnd;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.lowEnd
			}
		];
	}

	function audioMenu():Array<UIMenuItem>
	{
		var items:Array<UIMenuItem> = [
			{
				label: "Player hitsounds",
				action: function()
				{
					EditorSettings.hitsoundsPlayer = !EditorSettings.hitsoundsPlayer;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.hitsoundsPlayer
			},
			{
				label: "Opponent hitsounds",
				action: function()
				{
					EditorSettings.hitsoundsOpponent = !EditorSettings.hitsoundsOpponent;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.hitsoundsOpponent
			},
			{
				label: "Metronome",
				shortcut: EditorSettings.label("metronome"),
				action: function()
				{
					EditorSettings.metronome = !EditorSettings.metronome;
					EditorSettings.flush();
				},
				checked: function() return EditorSettings.metronome
			},
			{label: "", separator: true},
			{
				label: "Mute instrumental",
				action: function()
				{
					audio.instMuted = !audio.instMuted;
					audio.applyVolumes();
				},
				checked: function() return audio.instMuted
			}
		];
		for (i in 0...audio.vocals.length)
		{
			var o = audio.vocalOwners[i];
			var idx = o < 0 ? 2 : o;
			var name = o == 0 ? "player vocals" : (o == 1 ? "opponent vocals" : "vocals");
			items.push({
				label: "Mute " + name,
				action: function()
				{
					audio.vocalsMuted[idx] = !audio.vocalsMuted[idx];
					audio.applyVolumes();
				},
				checked: function() return audio.vocalsMuted[idx]
			});
		}
		items.push({label: "", separator: true});
		for (r in [0.25, 0.5, 0.75, 1.0, 1.25, 1.5])
			items.push({
				label: "Playback speed " + r + "×",
				action: function() audio.setRate(r),
				checked: function() return Math.abs(audio.rate - r) < 0.001
			});
		items.push({label: "", separator: true});
		items.push({label: "Set loop start / end at playhead", shortcut: EditorSettings.label("loop"), action: setLoopPoint});
		items.push({
			label: "Clear loop",
			shortcut: EditorSettings.label("loop_clear"),
			action: function() s.loopA = s.loopB = -1,
			enabled: function() return s.loopA >= 0
		});
		return items;
	}

	function testMenu():Array<UIMenuItem>
	{
		return [
			{label: "Quick test from playhead", shortcut: EditorSettings.label("test_here"), action: function() playtest(true)},
			{label: "Full playtest from the start", shortcut: EditorSettings.label("test_full"), action: function() playtest(false)},
			{label: "", separator: true},
			{
				label: "Record live input (game keys, while playing)",
				shortcut: EditorSettings.label("live_record"),
				action: toggleLiveRecord,
				checked: function() return EditorSettings.liveInputEnabled
			},
			{
				label: "Live input goes to the player side",
				shortcut: EditorSettings.label("live_side"),
				action: toggleLiveSide,
				checked: function() return EditorSettings.livePlayerSide
			}
		];
	}

	/** The song's folder name in data/ (its dialogue files live there). **/
	function dialogueSongId():String
	{
		if (s.chartDir == null)
			return s.songId;
		var d = s.chartDir.replace("\\", "/");
		while (d.endsWith("/"))
			d = d.substr(0, d.length - 1);
		return d.substr(d.lastIndexOf("/") + 1);
	}

	function toolsMenu():Array<UIMenuItem>
	{
		return [
			{
				label: "Character editor…",
				action: function()
				{
					// The chart stays open in the background (unsaved changes included)
					stopPlayback();
					s.time = songTime;
					editors.character.CharacterEditorState.returnTo = "chart";
					FlxG.switchState(new editors.character.CharacterEditorState(chart.meta.player2));
				}
			},
			{
				label: "Dialogue editor…",
				action: function()
				{
					// This song's dialogue; the chart stays open in the background
					stopPlayback();
					s.time = songTime;
					editors.dialogue.DialogueEditorState.returnTo = "chart";
					FlxG.switchState(new editors.dialogue.DialogueEditorState(dialogueSongId()));
				}
			},
			{
				label: "Game keys (note keybinds)…",
				action: function()
				{
					// Same screen as Options > Controls; the chart stays open meanwhile
					finishLiveInput();
					stopPlayback();
					s.time = songTime;
					options.ControlsState.returnTo = "chart";
					FlxG.switchState(new options.ControlsState(gridKeys));
				}
			}
		];
	}

	function helpMenu():Array<UIMenuItem>
	{
		return [
			{label: "All shortcuts", shortcut: EditorSettings.label("help"), action: showHelp},
			{label: "Keybinds…", action: function() new KeybindPopup().open()},
			{label: "Editor settings…", action: function() new EditorSettingsPopup().open()}
		];
	}

	// =====================================================================
	// Refreshing UI text from data
	// =====================================================================

	function refreshAll():Void
	{
		chart.rebuildTiming();
		if (preview != null)
			preview.invalidate(); // show edits at once
		if (selectedEvent != null && chart.events.indexOf(selectedEvent) < 0)
			selectedEvent = null;
		refreshPanels();
	}

	function refreshPanels():Void
	{
		var m = chart.meta;
		refreshCameraTab();
		// Song tab
		songNameField.text = m.song;
		diffDrop.setOptions(s.diffs);
		diffDrop.setSelected(s.curDiff);
		bpmStepper.setValue(m.bpm);
		speedStepper.setValue(m.speed);
		offsetStepper.setValue(m.offset);
		keysStepper.setValue(m.keys);
		p1Field.text = m.player1;
		p2Field.text = m.player2;
		gfField.text = m.gfVersion;
		stageField.text = m.stage;
		refreshAssetLabels();
		voicesCheck.checked = m.needsVoices;
		countdownCheck.checked = m.extraFields.get("countdown") != false;
		countdownStyleDrop.setSelected(m.extraFields.exists("countdownStyle") ? Std.string(m.extraFields.get("countdownStyle")) : "");
		startCoverCheck.checked = m.extraFields.exists("startCover");
		var info = "Instrumental: " + shortPath(s.instPath);
		if (s.vocalFiles.length == 0)
			info += "\nVocals: none found";
		for (v in s.vocalFiles)
			info += "\n" + (v.owner == 0 ? "Player vocals: " : (v.owner == 1 ? "Opponent vocals: " : "Vocals: ")) + shortPath(v.path);
		audioInfo.text = info;

		// Section tab
		var i = curSection();
		var sec = i < chart.sections.length ? chart.sections[i] : null;
		secTitle.text = "Section " + (i + 1) + " of " + chart.sections.length + "  ·  starts " + ChartChecker.fmt(chart.sectionStartTime(i));
		secName.text = i < chart.sections.length ? chart.sections[i].name : "";
		var named = [for (k in 0...chart.sections.length) if (chart.sections[k].name != "") (k + 1) + ". " + chart.sections[k].name];
		secJump.setOptions(named.length == 0 ? ["(no named sections yet)"] : named);
		if (sec != null)
		{
			secBeats.setValue(sec.beats);
			secCamera.checked = sec.mustHit;
			secGF.checked = sec.gfSection;
			secAlt.checked = sec.altAnim;
			secChangeBpm.checked = sec.changeBPM;
			secBpm.setValue(chart.sectionBpm(i));
		}

		// Note tab
		var sel = selectedNotes();
		placeTypeDrop.setSelected(s.placeType);
		if (sel.length == 0)
		{
			noteTitle.text = "No note selected (click a note)";
			noteTime.text = "";
			noteHold.setValue(0);
			noteTypeDrop.setSelected("");
			noteTypeInfo.text = "";
		}
		else
		{
			var n = sel[0];
			if (sel.length == 1)
				noteTitle.text = (n.strum == Chart.PLAYER ? "Player " : "Opponent ") + ["left", "down", "up", "right"][n.column] + " note · beat "
					+ (Math.round(chart.timeToBeat(n.time) * 1000) / 1000);
			else
				noteTitle.text = sel.length + " notes selected";
			noteTime.text = sel.length == 1 ? ChartIO.num(n.time) : "";
			noteHold.setValue(n.length);
			noteTypeDrop.setSelected(n.type);
			noteTypeInfo.text = typeInfo(n.type);
		}

		// Event tab
		evPlaceDrop.setSelected(s.lastEventName);
		var info = ChartDefs.eventInfo(s.lastEventName);
		evInfo.text = info.info + (ChartDefs.SUPPORTED_IN_GAME.indexOf(info.name) < 0 ? "\n(Saved for Psych; no effect in SylenEngine yet.)" : "");
		if (selectedEvent == null)
		{
			evTitle.text = "No event selected (click one in the events lane)";
			evName.setSelected("");
			evV1.text = "";
			evV2.text = "";
			evTime.text = "";
			evShared.checked = false;
			evV1Hint.text = "Value 1";
			evV2Hint.text = "Value 2";
		}
		else
		{
			var ei = ChartDefs.eventInfo(selectedEvent.name);
			evTitle.text = "Selected event at " + ChartChecker.fmt(selectedEvent.time);
			evName.setSelected(selectedEvent.name);
			evV1.text = selectedEvent.value1;
			evV2.text = selectedEvent.value2;
			evTime.text = ChartIO.num(selectedEvent.time);
			evShared.checked = selectedEvent.shared;
			evV1Hint.text = "Value 1: " + ei.v1;
			evV2Hint.text = "Value 2: " + ei.v2;
		}
		evForm.refresh();
		layoutEventRaw();

		historyText.text = [for (l in history.recentLabels(6)) "• " + l].join("\n");
	}

	static function shortPath(p:String):String
	{
		if (p == null)
			return "not found";
		var parts = p.replace("\\", "/").split("/");
		return parts.length > 2 ? ".../" + parts.slice(parts.length - 2).join("/") : p;
	}

	var lastSection:Int = -1;

	function refreshChromeTexts():Void
	{
		var dirty = s.isDirty(s.curDiff);
		titleText.text = chart.meta.song + "  ·  " + s.curDiff.toUpperCase() + (dirty ? "  ·  ● unsaved" : "  ·  saved") + "   ";
		titleText.color = dirty ? UI.WARN : UI.TEXT_QUIET;
		playButton.setText(playing ? "❚❚" : "▶");
		var len = Math.max(audio.length, chart.sectionsEndTime());
		timeText.text = ChartChecker.fmt(songTime) + " / " + ChartChecker.fmt(len);
		var b = viewBeat();
		var sec = curSection();
		posText.text = "Section " + (sec + 1) + " · Beat " + (Math.floor(b * 100) / 100) + " · " + (Math.round(chart.bpmAtTime(songTime) * 100) / 100)
			+ " BPM";
		speedText.text = audio.rate + "×";
		hsPlayerBtn.toggled = EditorSettings.hitsoundsPlayer;
		hsOppBtn.toggled = EditorSettings.hitsoundsOpponent;
		metroBtn.toggled = EditorSettings.metronome;

		if (sec != lastSection)
		{
			lastSection = sec;
			if (curTab == 1)
				refreshPanels();
		}

		// Context hints
		var hint:String;
		if (UI.typing)
			hint = "Typing… press Enter to apply.";
		else if (dragMode == 1)
			hint = "Drag down to make a hold note · release to finish · Alt = no snap";
		else if (dragMode == 2)
			hint = "Moving notes · drag sideways to change lane · Alt = no snap · " + EditorSettings.label("undo") + " undoes";
		else if (dragMode == 3)
			hint = "Box select · release to select · hold Shift when starting to add to the selection";
		else if (hoverLane == -1)
			hint = "Events lane: click to place \"" + s.lastEventName + "\" (choose in Event tab) · click an event to edit · drag to move · right-click deletes";
		else if (hoverLane >= 0)
			hint = "Click: place note · drag down: hold · right-click: delete · Shift+click: select · Ctrl+drag: box select · "
				+ EditorSettings.label("play") + ": play · " + EditorSettings.label("test_here") + ": test here · F1: all keys";
		else
			hint = EditorSettings.label("play") + ": play/pause · wheel: scroll · Ctrl+wheel: zoom · " + EditorSettings.label("test_here")
				+ ": test from here · " + EditorSettings.label("undo") + ": undo · " + EditorSettings.label("save") + ": save · F1: all shortcuts";
		hintText.text = hint;

		var p = 0, o = 0;
		for (n in chart.notes)
			if (n.strum == Chart.PLAYER)
				p++;
			else
				o++;
		var selCount = 0;
		for (n in chart.notes)
			if (n.selected)
				selCount++;
		statusText.text = "Notes: " + chart.notes.length + " (player " + p + ", opponent " + o + ")  ·  Events: " + chart.events.length + "  ·  Selected: "
			+ selCount + (s.loopA >= 0 ? "  ·  Loop: " + ChartChecker.fmt(s.loopA) + (s.loopB >= 0 ? " – " + ChartChecker.fmt(s.loopB) : " – (set end)") : "");
		statusRight.text = heatmapSummary();
	}

	function heatmapSummary():String
	{
		if (PlaytestResults.isEmpty() || !EditorSettings.showHeatmap)
			return "Heatmap: play a test (" + EditorSettings.label("test_here") + ") to see how each note was hit";
		var early = 0, late = 0, ok = 0, missed = 0, sum = 0.0, count = 0;
		for (n in chart.notes)
		{
			var r = PlaytestResults.summary(n.time, n.strum, n.column);
			if (r == null)
				continue;
			missed += r.misses;
			if (r.hits == 0)
				continue;
			sum += r.avg;
			count++;
			if (r.avg > 25)
				early++;
			else if (r.avg < -25)
				late++;
			else
				ok++;
		}
		if (count == 0)
			return "Heatmap: no notes hit yet · missed " + missed;
		var avg = Math.round(sum / count);
		return "Heatmap: avg " + (avg > 0 ? "+" : "") + avg + " ms (" + (avg >= 0 ? "early" : "late") + ") · on time " + ok + " · early " + early
			+ " · late " + late + " · missed " + missed;
	}

	// =====================================================================
	// Drawing
	// =====================================================================

	inline function fill(px:openfl.display.BitmapData, x:Float, y:Float, w:Float, h:Float, c:FlxColor):Void
	{
		rect.setTo(Std.int(x), Std.int(y), Std.int(w), Std.int(h));
		px.fillRect(rect, c);
	}

	function takeText():FlxText
	{
		var t:FlxText;
		if (textsUsed < textPool.length)
			t = textPool[textsUsed];
		else
		{
			t = UI.text(0, 0, 0, "", 11);
			textPool.push(t);
			textLayer.add(t);
		}
		textsUsed++;
		t.visible = true;
		return t;
	}

	function takeNote():FlxSprite
	{
		var n:FlxSprite;
		if (notesUsed < notePool.length)
			n = notePool[notesUsed];
		else
		{
			n = makeNoteSprite();
			notePool.push(n);
			noteLayer.add(n);
		}
		notesUsed++;
		n.visible = true;
		return n;
	}

	function draw_timeline():Void
	{
		var px = canvas.pixels;
		var ov = overlay.pixels;
		textsUsed = 0;
		notesUsed = 0;
		var cb = viewBeat();
		var ppb = EditorSettings.pxPerBeat;
		var d = dir();

		// Background areas
		fill(px, 0, 0, GW, GH, UI.BG);
		fill(px, OPP_X, 0, LANE * gridKeys, GH, 0xFF1F2128);
		fill(px, PLR_X, 0, LANE * gridKeys, GH, 0xFF1F2128);
		for (i in 0...gridKeys)
		{
			if (i % 2 == 1)
			{
				fill(px, OPP_X + i * LANE, 0, LANE, GH, 0xFF22252C);
				fill(px, PLR_X + i * LANE, 0, LANE, GH, 0xFF22252C);
			}
		}
		fill(px, EV_X, 0, EV_W, GH, 0xFF1C1E23);
		fill(px, 0, 0, RULER_W, GH, 0xFF15161A);

		// Visible beat range
		var bTop = beatOfY(0), bBot = beatOfY(GH);
		var b0 = Math.min(bTop, bBot), b1 = Math.max(bTop, bBot);
		var tStart = chart.beatToTime(b0), tEnd = chart.beatToTime(b1);
		var songLen = Math.max(audio.length, chart.sectionsEndTime());

		// Pre-song events lane: a tinted strip above the song (events only), its top row runs at load
		if (b0 < 0)
		{
			var ya = yOfBeat(-PRE_BEATS, cb), yb = yOfBeat(0, cb), yl = yOfBeat(-5, cb);
			var top = Math.min(ya, yb), h = Math.abs(yb - ya);
			fill(px, OPP_X, top, EV_X + EV_W - OPP_X, h, 0xFF2A2238);
			var ltop = Math.min(ya, yl);
			fill(px, EV_X, ltop, EV_W, Math.abs(yl - ya), 0xFF3A2C4C);
			fill(px, OPP_X, yl, EV_X + EV_W - OPP_X, 1, 0xFF8A6BB8);
			var lt = takeText();
			lt.text = "Pre-song events (countdown) · events only";
			lt.color = 0xFFCDB8F0;
			lt.x = GX + OPP_X + 6;
			lt.y = GY + Math.min(yl, yb) + Math.abs(yb - yl) / 2 - 8;
			var la = takeText();
			la.text = "At load (before cutscenes and dialogue)";
			la.color = 0xFFCDB8F0;
			la.x = GX + OPP_X + 6;
			la.y = GY + ltop + Math.abs(yl - ya) / 2 - 8;
		}

		// Lanes a side doesn't have at that time (Change Key Amount) are greyed out
		if (gridKeys > chart.meta.keys || Lambda.exists(chart.events, function(ev) return ev.name == Chart.KEY_CHANGE))
		{
			var cuts = [tStart];
			for (ev in chart.events)
				if (ev.name == Chart.KEY_CHANGE && ev.time > tStart && ev.time < tEnd)
					cuts.push(ev.time);
			cuts.push(tEnd);
			for (ci in 0...cuts.length - 1)
			{
				var ya = yOfTime(cuts[ci]), yb = yOfTime(cuts[ci + 1]);
				var top = Math.min(ya, yb), h = Math.abs(yb - ya);
				for (strum in [Chart.OPPONENT, Chart.PLAYER])
				{
					var k = chart.keysAt(cuts[ci] + 0.6, strum);
					if (k < gridKeys)
						fill(px, laneX(strum, k), top, (gridKeys - k) * LANE, h, 0xFF101114);
				}
			}
			for (ev in chart.events)
				if (ev.name == Chart.KEY_CHANGE && ev.time >= tStart && ev.time <= tEnd)
				{
					var y = yOfTime(ev.time);
					fill(px, OPP_X, y, PLR_X + gridKeys * LANE - OPP_X, 2, UI.WARN);
				}
		}

		// Sections: shade, camera stripe, labels
		var si = chart.sectionAtBeat(Math.max(0, b0));
		while (true)
		{
			var sb = chart.sectionStartBeat(si);
			if (sb > b1)
				break;
			var eb = chart.sectionStartBeat(si + 1);
			var ya = yOfBeat(sb, cb), yb = yOfBeat(eb, cb);
			var top = Math.min(ya, yb), h = Math.abs(yb - ya);
			var sec = si < chart.sections.length ? chart.sections[si] : null;
			if (si % 2 == 1)
			{
				fill(px, OPP_X, top, LANE * gridKeys, h, 0x10FFFFFF & 0xFF26292F);
				fill(px, PLR_X, top, LANE * gridKeys, h, 0xFF26292F);
				fill(px, OPP_X, top, LANE * gridKeys, h, 0xFF26292F);
			}
			var mustHit = sec != null ? sec.mustHit : false;
			fill(px, STRIPE_X, top, 4, h, sec == null ? UI.BORDER : (mustHit ? PLAYER_COLOR : OPP_COLOR));
			if (sec != null && sec.changeBPM)
			{
				var lt = takeText();
				lt.text = "♩=" + (Math.round(sec.bpm * 100) / 100);
				lt.color = UI.WARN;
				lt.x = GX + 2;
				lt.y = GY + ya + (d > 0 ? 18 : -32);
			}
			var l = takeText();
			l.text = Std.string(si + 1) + (sec != null && sec.name != "" ? "  " + sec.name : "");
			l.color = UI.TEXT;
			l.x = GX + 4;
			l.y = GY + ya + (d > 0 ? 2 : -16);
			if (sb >= 0 && sec == null && sb * 1 >= chart.timeToBeat(songLen))
				break;
			si++;
			if (si > 100000)
				break;
		}

		// Grid lines (snap / beat / section)
		var div = snapDiv();
		var k0 = Math.floor(b0 * div), k1 = Math.ceil(b1 * div);
		var lineStep = 1;
		if (ppb / div < 6)
			lineStep = Std.int(Math.ceil(6 / (ppb / div)));
		var k = k0;
		while (k <= k1)
		{
			var b = k / div;
			var y = yOfBeat(b, cb);
			var isBeat = Math.abs(b - Math.round(b)) < 0.0001;
			var secIdx = chart.sectionAtBeat(b + 0.0001);
			var isSec = Math.abs(chart.sectionStartBeat(secIdx) - b) < 0.0001;
			var c:FlxColor = isSec ? 0xFF7A8196 : (isBeat ? 0xFF454B58 : 0xFF2E323B);
			var h = isSec ? 2 : 1;
			if (isSec || isBeat || k % lineStep == 0)
			{
				fill(px, OPP_X, y, LANE * gridKeys, h, c);
				fill(px, PLR_X, y, LANE * gridKeys, h, c);
				fill(px, EV_X, y, EV_W, h, isSec ? c : 0xFF2A2D34);
				if (isBeat)
					fill(px, RULER_W - 8, y, 8, 1, 0xFF5A6070);
			}
			k++;
		}

		// Song end marker
		if (audio.hasInst())
		{
			var ye = yOfTime(audio.length);
			if (ye >= 0 && ye < GH)
				fill(px, OPP_X, ye, PLR_X + LANE * gridKeys - OPP_X, 3, UI.DANGER);
		}

		// Loop region
		if (s.loopA >= 0)
		{
			var ya = yOfTime(s.loopA);
			var yb = s.loopB >= 0 ? yOfTime(s.loopB) : ya + 2;
			fill(px, RULER_W - 4, Math.min(ya, yb), 4, Math.max(2, Math.abs(yb - ya)), UI.GOOD);
		}

		// Waveforms
		var step = EditorSettings.lowEnd ? 3 : 2;
		if (EditorSettings.waveformInst && waveInst != null && waveInst.ok)
			drawWave(px, waveInst, INST_WAVE_X, 0xFF5B6475, step);
		if (EditorSettings.waveformVocals)
			for (i in 0...waveVocals.length)
			{
				var w = waveVocals[i];
				if (w == null || !w.ok)
					continue;
				var owner = s.vocalFiles[i].owner;
				if (owner == 1 || owner == -1)
					drawWave(px, w, OPP_WAVE_X, owner == 1 ? 0xFF7E5A92 : 0xFF6B6F86, step);
				if (owner == 0 || owner == -1)
					drawWave(px, w, PLR_WAVE_X, owner == 0 ? 0xFF3E7F92 : 0xFF6B6F86, step);
			}

		// Hold tails and selection frames under notes
		var lo = tStart - 60000, hi = tEnd;
		for (n in chart.notes)
		{
			if (n.time > hi + 1)
				break;
			if (n.time + n.length < tStart - 1000 || n.time < lo)
				continue;
			var x = laneX(n.strum, n.column);
			if (n.length > 0)
			{
				var ya = yOfTime(n.time) + (d > 0 ? NOTE / 2 : -NOTE / 2);
				var yb = yOfTime(n.time + n.length);
				var top = Math.min(ya, yb), h = Math.abs(yb - ya);
				var tc = n.type == "" ? null : notes.NoteTypes.NoteTypes.chartColor(notes.NoteTypes.NoteTypes.get(n.type));
				var tailC = n.type == "Hurt Note" ? 0xFF551018 : (tc != null ? tc : laneTail(n.column));
				fill(px, x + LANE / 2 - 6, top, 12, h, n.selected ? UI.ACCENT : tailC);
				fill(px, x + LANE / 2 - 4, top, 8, h, tailC);
			}
		}

		// Overlay: cleared every frame
		ov.fillRect(ov.rect, 0x00000000);

		// Notes
		for (n in chart.notes)
		{
			if (n.time > hi + 1)
				break;
			if (n.time < tStart - 200)
				continue;
			var top = noteTop(n);
			if (top > GH || top + NOTE < 0)
				continue;
			var x = laneX(n.strum, n.column);
			var spr = takeNote();
			spr.animation.play(Std.string(n.column));
			spr.x = GX + x + 2;
			spr.y = GY + top;
			spr.color = n.type == "Hurt Note" ? 0xFF4A1015 : 0xFFFFFFFF;
			spr.alpha = (top < 0 || top + NOTE > GH) ? 0.5 : 1;
			if (n.selected)
			{
				fill(ov, x, top, LANE, 2, UI.ACCENT);
				fill(ov, x, top + NOTE - 2, LANE, 2, UI.ACCENT);
				fill(ov, x, top, 2, NOTE, UI.ACCENT);
				fill(ov, x + LANE - 2, top, 2, NOTE, UI.ACCENT);
			}
			if (n.type != "" && n.type != "Hurt Note")
			{
				// A strip in the type's colour (grey with a ? when the type has no file)
				var td = notes.NoteTypes.NoteTypes.get(n.type);
				var tc = td == null ? 0xFF8A8F99 : notes.NoteTypes.NoteTypes.chartColor(td);
				if (tc != null || td == null)
					fill(ov, x + 3, top + NOTE - 14, LANE - 6, 12, tc);
			}
			if (EditorSettings.showNoteTypeLabels && n.type != "")
			{
				var tag = takeText();
				tag.text = (notes.NoteTypes.NoteTypes.exists(n.type) ? "" : "?") + notes.NoteTypes.NoteTypes.tagOf(n.type);
				tag.color = 0xFFFFFFFF;
				tag.size = 9;
				tag.x = GX + x + 3;
				tag.y = GY + top + NOTE - 14;
			}
			if (EditorSettings.showHeatmap)
			{
				var r = PlaytestResults.summary(n.time, n.strum, n.column);
				if (r != null)
				{
					var c:FlxColor = r.hits == 0 ? 0xFF8A8F99 : (r.avg > 25 ? 0xFF4F8CFF : (r.avg < -25 ? 0xFFFF5A4F : 0xFF35E06B));
					fill(ov, x + LANE - 14, top + 2, 12, 12, 0xFF0E0F12);
					fill(ov, x + LANE - 13, top + 3, 10, 10, c);
				}
			}
		}

		// Pattern brush preview
		if (brushing)
			for (m in brushNotes())
			{
				var top = yOfTime(m.time) - (EditorSettings.downscroll ? 0 : NOTE);
				var x = laneX(m.strum, m.column);
				fill(ov, x + 4, top + 4, LANE - 8, NOTE - 8, 0x8835E06B);
			}

		// Events (several at the same time are stacked)
		var lastEvTime = -99999.0;
		var stack = 0;
		for (e in chart.events)
		{
			if (e.time > tEnd + 1)
				break;
			stack = Math.abs(e.time - lastEvTime) < 0.5 ? stack + 1 : 0;
			lastEvTime = e.time;
			if (e.time < tStart - 1)
				continue;
			var y = yOfTime(e.time);
			var sel = e == selectedEvent;
			var c:FlxColor = ChartDefs.SUPPORTED_IN_GAME.indexOf(e.name) >= 0 ? UI.ACCENT_2 : 0xFFB08AD6;
			if (e.name == CC)
				c = SongScene.isGf(e.value1) ? 0xFFFF5C8A : (SongScene.isBf(e.value1) ? 0xFF31A2FD : 0xFFC46BFF);
			else if (e.name == "Scale Group" && e.value2.indexOf("every") >= 0)
				c = 0xFFFFC94D;
			for (r in 0...7)
				fill(px, EV_X + 10 - r, y - 6 + r, r * 2 + 1, 1, sel ? UI.ACCENT : c);
			for (r in 0...6)
				fill(px, EV_X + 10 - (5 - r), y + 1 + r, (5 - r) * 2 + 1, 1, sel ? UI.ACCENT : c);
			fill(px, EV_X + 20, y, EV_W - 24, 1, sel ? UI.ACCENT : 0xFF4A3F58);
			var t = takeText();
			var txt = e.name;
			if (e.name == CC)
				txt = "Camera → " + camWho(e.value1) + (e.value2.trim() != "" ? "  (custom: " + e.value2 + ")" : "  (default)");
			else if (e.value1 != "" || e.value2 != "")
				txt += "  (" + [for (v in [e.value1, e.value2]) if (v.trim() != "") v].join(", ") + ")";
			if (txt.length > 40)
				txt = txt.substr(0, 39) + "…";
			if (e.shared)
				txt += "  · all difficulties";
			t.text = txt;
			t.size = 11;
			t.color = sel ? UI.ACCENT : UI.TEXT;
			t.x = GX + EV_X + 22;
			t.y = GY + y - 15 + stack * 14 * (EditorSettings.downscroll ? 1 : -1);
		}

		// Hover ghost
		ghost.visible = false;
		if (dragMode == 0 && hoverLane >= 0 && UI.popup == null)
		{
			var top = EditorSettings.downscroll ? yOfTime(hoverTime) : yOfTime(hoverTime) - NOTE;
			ghost.animation.play(Std.string(laneColumn(hoverLane)));
			ghost.x = GX + laneX(laneStrum(hoverLane), laneColumn(hoverLane)) + 2;
			ghost.y = GY + top;
			ghost.visible = noteAt(FlxG.mouse.screenX - GX, FlxG.mouse.screenY - GY) == null;
		}
		if (dragMode == 0 && hoverLane == -1)
		{
			var y = yOfTime(hoverTime);
			fill(ov, EV_X, y, EV_W, 1, 0x88FFFFFF);
		}

		// Box selection
		if (dragMode == 3)
		{
			var mx = FlxG.mouse.screenX - GX, my = FlxG.mouse.screenY - GY;
			var x0 = Math.min(boxX0, mx), x1 = Math.max(boxX0, mx);
			var y0 = yOfTime(boxTime0), y1 = my;
			var ya = Math.min(y0, y1), yb = Math.max(y0, y1);
			fill(ov, x0, ya, x1 - x0, 1, UI.ACCENT);
			fill(ov, x0, yb, x1 - x0, 1, UI.ACCENT);
			fill(ov, x0, ya, 1, yb - ya, UI.ACCENT);
			fill(ov, x1, ya, 1, yb - ya, UI.ACCENT);
			fill(ov, x0 + 1, ya + 1, x1 - x0 - 1, yb - ya - 1, 0x2231A2FD);
		}

		// Playhead
		var ph = playheadY();
		fill(ov, 0, ph - 1, GW, 3, 0xFFFF3B4F);
		fill(ov, 0, ph - 7, 8, 15, 0xFFFF3B4F);

		canvas.dirty = true;
		overlay.dirty = true;
		for (i in notesUsed...notePool.length)
			notePool[i].visible = false;
		for (i in textsUsed...textPool.length)
			textPool[i].visible = false;

		drawOverview(songLen);
	}

	function drawWave(px:openfl.display.BitmapData, w:WaveformData, x0:Int, c:FlxColor, step:Int):Void
	{
		var half = WAVE_W / 2;
		var cx = x0 + half;
		var y = 0;
		while (y < GH)
		{
			var ta = chart.beatToTime(beatOfY(y));
			var tb = chart.beatToTime(beatOfY(y + step));
			var a = Math.min(ta, tb), b = Math.max(ta, tb);
			if (b - chart.meta.offset >= 0 && a - chart.meta.offset <= w.lengthMs)
			{
				var p = w.peakBetween(a - chart.meta.offset, b - chart.meta.offset); // waveforms follow the audio offset
				var len = p * half;
				if (len >= 0.5)
					fill(px, cx - len, y, len * 2, step, c);
			}
			y += step;
		}
	}

	function drawOverview(songLen:Float):Void
	{
		var px = overview.pixels;
		fill(px, 0, 0, OV_W, GH, UI.PANEL);
		fill(px, 0, 0, OV_W, 1, UI.BORDER);
		if (songLen <= 0)
		{
			overview.dirty = true;
			return;
		}
		// Density per row, player right half / opponent left half
		var rows = GH;
		var buckets = 118;
		var opp = [for (i in 0...buckets) 0], plr = [for (i in 0...buckets) 0];
		for (n in chart.notes)
		{
			var bi = Std.int(n.time / songLen * buckets);
			if (bi < 0 || bi >= buckets)
				continue;
			if (n.strum == Chart.PLAYER)
				plr[bi]++;
			else
				opp[bi]++;
		}
		var maxv = 1;
		for (i in 0...buckets)
		{
			if (opp[i] > maxv)
				maxv = opp[i];
			if (plr[i] > maxv)
				maxv = plr[i];
		}
		var rh = rows / buckets;
		var mid = OV_W / 2;
		for (i in 0...buckets)
		{
			var y = i * rh;
			var wo = opp[i] / maxv * (mid - 6);
			var wp = plr[i] / maxv * (mid - 6);
			if (wo > 0)
				fill(px, mid - 2 - wo, y, wo, Math.max(1, rh - 1), OPP_COLOR);
			if (wp > 0)
				fill(px, mid + 2, y, wp, Math.max(1, rh - 1), PLAYER_COLOR);
		}
		// Events ticks
		for (e in chart.events)
			fill(px, OV_W - 6, e.time / songLen * GH, 6, 2, UI.ACCENT_2);
		// Heatmap problems
		// Current view box
		var tTop = chart.beatToTime(beatOfY(0)), tBot = chart.beatToTime(beatOfY(GH));
		var ya = Math.min(tTop, tBot) / songLen * GH, yb = Math.max(tTop, tBot) / songLen * GH;
		fill(px, 0, ya, OV_W, 2, 0xFFFF3B4F);
		fill(px, 0, yb, OV_W, 2, 0xFFFF3B4F);
		fill(px, 0, ya, 2, yb - ya, 0xFFFF3B4F);
		fill(px, OV_W - 2, ya, 2, yb - ya, 0xFFFF3B4F);
		fill(px, 0, songTime / songLen * GH, OV_W, 1, 0xFFFFFFFF);
		overview.dirty = true;
	}

	override function destroy()
	{
		if (audio != null)
			audio.destroy();
		EditorSettings.flush();
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = true;
		if (savedSoundKeys != null)
		{
			FlxG.sound.muteKeys = savedSoundKeys[0];
			FlxG.sound.volumeDownKeys = savedSoundKeys[1];
			FlxG.sound.volumeUpKeys = savedSoundKeys[2];
		}
		super.destroy();
	}
}

/** Chart check results: list of problems with "Go" and "Fix" buttons. **/
class ChartCheckPopup extends UIPopup
{
	public function new(issues:Array<CheckIssue>, onGo:CheckIssue->Void, onFix:CheckIssue->Void)
	{
		super();
		closeOnOutsideClick = false;
		var w = 760, h = 520;
		var x = Std.int((FlxG.width - w) / 2), y = Std.int((FlxG.height - h) / 2);
		px = 0;
		py = 0;
		pw = FlxG.width;
		ph = FlxG.height;
		add(UI.rect(0, 0, FlxG.width, FlxG.height, 0x99000000));
		add(UI.box(x, y, w, h, UI.PANEL, UI.ACCENT));
		var errors = issues.filter(function(i) return i.level == ERROR).length;
		var warns = issues.filter(function(i) return i.level == WARNING).length;
		var infos = issues.length - errors - warns;
		add(UI.text(x + 16, y + 12, w - 32, "Chart check", 15, UI.TEXT, true));
		add(UI.text(x + 16, y + 34, w - 32,
			issues.length == 0 ? "No problems found." : errors + " error(s), " + warns + " warning(s), " + infos + " note(s). Errors should be fixed before sharing the chart.",
			12, UI.TEXT_QUIET));
		var cy = y + 60;
		var shown = 0;
		for (issue in issues)
		{
			if (cy > y + h - 70)
			{
				add(UI.text(x + 16, cy, w - 32, "…and " + (issues.length - shown) + " more. Fix these first, then run the check again.", 12, UI.TEXT_QUIET));
				break;
			}
			var col = switch (issue.level)
			{
				case ERROR: UI.DANGER;
				case WARNING: UI.WARN;
				case INFO: UI.ACCENT;
			};
			var tag = switch (issue.level)
			{
				case ERROR: "ERROR";
				case WARNING: "WARNING";
				case INFO: "NOTE";
			};
			add(UI.text(x + 16, cy + 3, 80, tag, 11, col, true));
			var msg = UI.text(x + 96, cy + 2, w - 300, issue.message, 12, UI.TEXT);
			add(msg);
			var bx = x + w - 196;
			if (issue.time >= 0 || issue.notes.length > 0)
			{
				var i2 = issue;
				var b = new UIButton(bx, cy, 60, 22, "Go", function()
				{
					close();
					onGo(i2);
				});
				b.setPopupOwner(this);
				add(b);
			}
			if (issue.fix != null)
			{
				var i3 = issue;
				var b = new UIButton(bx + 66, cy, 114, 22, issue.fixLabel, function()
				{
					close();
					onFix(i3);
				});
				b.setPopupOwner(this);
				add(b);
			}
			cy += Std.int(Math.max(28, msg.height + 8));
			shown++;
		}
		var closeBtn = new UIButton(x + w - 106, y + h - 38, 90, 26, "Close", close);
		closeBtn.setPopupOwner(this);
		add(closeBtn);
	}

	override function update(elapsed:Float)
	{
		UI.mouseOverUI = true;
		super.update(elapsed);
		if (!closed && FlxG.keys.justPressed.ESCAPE)
			close();
	}
}

/** Rebind any editor shortcut. Click an action, then press the new key combination. **/
class KeybindPopup extends UIPopup
{
	var rows:Array<{a:ActionInfo, text:FlxText}> = [];
	var waiting:ActionInfo = null;
	var waitText:FlxText;
	var page:Int = 0;
	var perPage:Int = 18;
	var x0:Int;
	var y0:Int;
	var rowButtons:Array<UIButton> = [];
	/** The keybinds as they were when the window opened, restored by Cancel. **/
	var snapshot:Map<String, Array<KeyCombo>> = new Map();

	public function new()
	{
		super();
		closeOnOutsideClick = false;
		for (id in EditorSettings.binds.keys())
			snapshot.set(id, EditorSettings.binds.get(id).copy());
		var w = 640, h = 560;
		x0 = Std.int((FlxG.width - w) / 2);
		y0 = Std.int((FlxG.height - h) / 2);
		px = 0;
		py = 0;
		pw = FlxG.width;
		ph = FlxG.height;
		add(UI.rect(0, 0, FlxG.width, FlxG.height, 0x99000000));
		add(UI.box(x0, y0, w, h, UI.PANEL, UI.ACCENT));
		add(UI.text(x0 + 16, y0 + 12, w - 32, "Chart editor keybinds", 15, UI.TEXT, true));
		waitText = UI.text(x0 + 16, y0 + 34, w - 32, "Click an action, then press a key. Done saves; Cancel or Esc undoes.", 12, UI.TEXT_QUIET);
		add(waitText);
		buildPage();
		var prev = new UIButton(x0 + 16, y0 + h - 38, 90, 26, "◀ Prev", function()
		{
			if (page > 0)
			{
				page--;
				buildPage();
			}
		});
		prev.setPopupOwner(this);
		add(prev);
		var next = new UIButton(x0 + 112, y0 + h - 38, 90, 26, "Next ▶", function()
		{
			if ((page + 1) * perPage < EditorSettings.ACTIONS.length)
			{
				page++;
				buildPage();
			}
		});
		next.setPopupOwner(this);
		add(next);
		var reset = new UIButton(x0 + w - 408, y0 + h - 38, 190, 26, "Reset all to defaults", function()
		{
			EditorSettings.resetBinds();
			waitText.text = "All keys reset to defaults. Press Done to keep this, or Cancel to undo.";
			waitText.color = UI.WARN;
			buildPage();
		});
		reset.setPopupOwner(this);
		add(reset);
		var cancel = new UIButton(x0 + w - 202, y0 + h - 38, 90, 26, "Cancel", cancelChanges);
		cancel.setPopupOwner(this);
		add(cancel);
		var done = new UIButton(x0 + w - 106, y0 + h - 38, 90, 26, "Done", function()
		{
			// Keep the changes and save them
			EditorSettings.flush();
			close();
		});
		done.setPopupOwner(this);
		add(done);
	}

	/** Put back the keys from when the window opened, and close without saving. **/
	function cancelChanges():Void
	{
		for (id in snapshot.keys())
			EditorSettings.binds.set(id, snapshot.get(id).copy());
		close();
	}

	function buildPage():Void
	{
		for (b in rowButtons)
		{
			remove(b, true);
			b.destroy();
		}
		rowButtons = [];
		for (r in rows)
		{
			remove(r.text, true);
			r.text.destroy();
		}
		rows = [];
		var start = page * perPage;
		var cy = y0 + 60;
		for (i in start...Std.int(Math.min(start + perPage, EditorSettings.ACTIONS.length)))
		{
			var a = EditorSettings.ACTIONS[i];
			var b = new UIButton(x0 + 16, cy, 300, 22, a.name, function() startWait(a));
			b.label.alignment = LEFT;
			b.setPopupOwner(this);
			add(b);
			rowButtons.push(b);
			var t = UI.text(x0 + 330, cy + 3, 290, EditorSettings.label(a.id), 12, UI.ACCENT_2);
			add(t);
			rows.push({a: a, text: t});
			cy += 25;
		}
	}

	function startWait(a:ActionInfo):Void
	{
		waiting = a;
		waitText.text = "Press the new key for \"" + a.name + "\"… (Esc cancels)";
		waitText.color = UI.WARN;
	}

	override function update(elapsed:Float)
	{
		UI.mouseOverUI = true;
		super.update(elapsed);
		if (closed)
			return;
		if (waiting != null)
		{
			var k:Int = FlxG.keys.firstJustPressed();
			if (k != -1)
			{
				var key:FlxKey = k;
				if (key == FlxKey.ESCAPE)
				{
					waiting = null;
					waitText.text = "Cancelled.";
					waitText.color = UI.TEXT_QUIET;
					return;
				}
				if (key == FlxKey.CONTROL || key == FlxKey.SHIFT || key == FlxKey.ALT)
					return;
				var combo = new KeyCombo(key, FlxG.keys.pressed.CONTROL, FlxG.keys.pressed.SHIFT, FlxG.keys.pressed.ALT);
				// Warn about conflicts
				var clash:String = null;
				for (a in EditorSettings.ACTIONS)
					if (a.id != waiting.id)
						for (c in EditorSettings.binds.get(a.id))
							if (c.toString() == combo.toString())
								clash = a.name;
				EditorSettings.binds.set(waiting.id, [combo]);
				waitText.text = "\"" + waiting.name + "\" is now " + combo.label() + (clash != null ? "  (also used by \"" + clash + "\"!)" : "");
				waitText.color = clash != null ? UI.WARN : UI.GOOD;
				waiting = null;
				buildPage();
			}
			return;
		}
		if (FlxG.keys.justPressed.ESCAPE)
			cancelChanges();
	}
}

/** Simple settings dialog for things without their own menu entry. **/
class EditorSettingsPopup extends UIPopup
{
	public function new()
	{
		super();
		closeOnOutsideClick = false;
		var w = 480, h = 330;
		var x = Std.int((FlxG.width - w) / 2), y = Std.int((FlxG.height - h) / 2);
		px = 0;
		py = 0;
		pw = FlxG.width;
		ph = FlxG.height;
		add(UI.rect(0, 0, FlxG.width, FlxG.height, 0x99000000));
		add(UI.box(x, y, w, h, UI.PANEL, UI.ACCENT));
		add(UI.text(x + 16, y + 12, w - 32, "Chart editor settings", 15, UI.TEXT, true));
		var cy = y + 50;
		add(UI.text(x + 16, cy + 2, 220, "Autosave backup every (minutes)", 12, UI.TEXT_QUIET));
		add(new UIStepper(x + 280, cy, 180, EditorSettings.autosaveMinutes, 1, 0, 60, 0, function(v) EditorSettings.autosaveMinutes = v,
			"0 = off. Backups go to the backups folder next to the game."));
		cy += 32;
		add(UI.text(x + 16, cy + 2, 220, "Backups to keep per difficulty", 12, UI.TEXT_QUIET));
		add(new UIStepper(x + 280, cy, 180, EditorSettings.backupsToKeep, 1, 1, 100, 0, function(v) EditorSettings.backupsToKeep = Std.int(v)));
		cy += 32;
		add(UI.text(x + 16, cy + 2, 220, "Hitsound volume", 12, UI.TEXT_QUIET));
		add(new UIStepper(x + 280, cy, 180, EditorSettings.hitsoundVolume, 0.1, 0, 1, 2, function(v) EditorSettings.hitsoundVolume = v));
		cy += 32;
		add(UI.text(x + 16, cy + 2, 220, "Metronome volume", 12, UI.TEXT_QUIET));
		add(new UIStepper(x + 280, cy, 180, EditorSettings.metronomeVolume, 0.1, 0, 1, 2, function(v) EditorSettings.metronomeVolume = v));
		cy += 32;
		add(UI.text(x + 16, cy + 2, 220, "Instrumental volume", 12, UI.TEXT_QUIET));
		add(new UIStepper(x + 280, cy, 180, EditorSettings.instVolume, 0.1, 0, 1, 2, function(v) EditorSettings.instVolume = v));
		cy += 32;
		add(UI.text(x + 16, cy + 2, 220, "Vocal volume", 12, UI.TEXT_QUIET));
		add(new UIStepper(x + 280, cy, 180, EditorSettings.vocalVolume, 0.1, 0, 1, 2, function(v) EditorSettings.vocalVolume = v));
		cy += 40;
		add(UI.text(x + 16, cy, w - 32, "Volume changes apply the next time audio loads (Song → Reload audio).", 11, UI.TEXT_QUIET));
		var done = new UIButton(x + w - 106, y + h - 38, 90, 26, "Done", function()
		{
			EditorSettings.flush();
			close();
		});
		done.setPopupOwner(this);
		add(done);
	}

	override function update(elapsed:Float)
	{
		UI.mouseOverUI = true;
		super.update(elapsed);
		if (!closed && FlxG.keys.justPressed.ESCAPE)
		{
			EditorSettings.flush();
			close();
		}
	}
}
