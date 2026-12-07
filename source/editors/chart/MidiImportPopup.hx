package editors.chart;

import notes.NoteTypes;
import chart.MidiFile;
import chart.MidiImport;
import notes.NoteArt.NoteColors;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.geom.Rectangle;

using StringTools;

/** What the importer hands to the chart editor. **/
typedef MidiImportResult =
{
	midi:MidiFile,
	settings:MidiImportSettings,
	notes:Array<ImportedNote>,
	/** "fresh" (start the chart over), "replace" (notes in the range), "add" (keep what's there) **/
	into:String,
	/** "both", "opponent", "player" **/
	sides:String,
	fromSection:Int,
	toSection:Int,
	offset:Float,
	camera:Bool,
	easier:Bool
}

/**
	The smart MIDI importer (Phase 3.7), over the chart editor. Left: tracks (what each one is), the split
	point for the top (opponent) / bottom (player) layout, how arrows are picked, chords, jacks, holds, snap,
	key count, timing timeShift, where it goes in the chart, presets. Right: the MIDI's piano roll next to the
	arrows it makes, beeps with the instrumental, problems with "go to", stats. Import puts it in the chart
	as one undoable step.
**/
class MidiImportPopup extends UIPopup
{
	var loudStep:UIStepper;
	var quietStep:UIStepper;
	var loudDrop:UIDropdown;
	var quietDrop:UIDropdown;
	static var USES = ["split", "opponent", "player", "both", "ignore"];
	static var USE_LABELS = ["Top / bottom split", "Opponent", "Player", "Both sides", "Ignore"];
	static var MODES = ["melody", "random", "fixed", "loop"];
	static var MODE_LABELS = ["Melody shape", "Random", "Fixed keys (C D E F…)", "Pitch loop"];
	static var CHORDS = ["top", "two", "spread"];
	static var CHORD_LABELS = ["Top note only", "At most 2", "Spread across lanes"];
	static var SNAPS = [0, 4, 8, 12, 16, 24, 32, 48, 64];
	static var INTO = ["fresh", "replace", "add"];
	static var INTO_LABELS = ["Fresh chart (start over)", "Replace notes", "Add to the notes"];
	static var SIDES = ["both", "opponent", "player"];
	static var SIDE_LABELS = ["Both sides", "Opponent only", "Player only"];

	/** Saved mapping presets (name -> settings), kept in the editor settings file. **/
	public static var presets:Map<String, Dynamic> = new Map();

	var midi:MidiFile;
	var fileName:String;
	var settings:MidiImportSettings;
	var notes:Array<ImportedNote> = [];
	var editor:ChartEditorState;
	var onImport:MidiImportResult->Void;
	var into:String = "fresh";
	var sides:String = "both";
	var fromSec:Int = 0;
	var toSec:Int = 9999;
	var timeShift:Float = 0;
	var addCamera:Bool = true;
	var easier:Bool = false;

	// widgets
	var trackDrops:Array<UIDropdown> = [];
	var splitStep:UIStepper;
	var splitName:FlxText;
	var keysStep:UIStepper;
	var statsTxt:FlxText;
	var probTxt:Array<FlxText> = [];
	var probBtns:Array<UIButton> = [];
	var problemsList:Array<{beat:Float, text:String}> = [];
	var playBtn:UIButton;
	var repeatBox:UICheckbox;
	var fromStep:UIStepper;
	var toStep:UIStepper;

	// preview
	static inline var GX = 440;
	static inline var GY = 70;
	static inline var GW = 820;
	static inline var GH = 460;
	var canvas:FlxSprite;
	var viewBeat:Float = 0;
	var viewBeats:Float = 8;
	var redraw:Bool = true;
	var playing:Bool = false;
	var playStartMs:Float = 0;
	var playStartWall:Float = 0;
	var beepNext:Int = 0;
	var playheadBeat:Float = -1;
	var lowP:Int = 36;
	var highP:Int = 96;

	public function new(midi:MidiFile, fileName:String, editor:ChartEditorState, keys:Int, sectionCount:Int, onImport:MidiImportResult->Void)
	{
		super();
		this.midi = midi;
		this.fileName = fileName;
		this.editor = editor;
		this.onImport = onImport;
		closeOnOutsideClick = false;
		keepUnderChildren = true;
		px = 0;
		py = 0;
		pw = FlxG.width;
		ph = FlxG.height;
		settings = MidiImport.defaults(keys);
		settings.uses = MidiImport.guessUses(midi);
		var sp = MidiImport.guessSplit(midi, settings.uses);
		if (sp > 0)
			settings.splitPitch = sp;
		toSec = sectionCount;
		pitchRange();

		add(UI.rect(0, 0, FlxG.width, FlxG.height, 0xFF141518));
		add(UI.text(16, 10, 700, "Import MIDI  ·  " + fileName, 15, UI.TEXT, true));
		add(UI.text(16, 32, 410, "Tip: put the opponent's notes at the top of the piano roll and Boyfriend's at the bottom, with a gap between them: the importer splits them by itself.",
			10, UI.TEXT_QUIET));

		var x = 16, y = 74;
		add(UI.text(x, y, 300, "Tracks", 12, UI.TEXT, true));
		y += 20;
		var shown = Std.int(Math.min(midi.tracks.length, 7));
		for (i in 0...shown)
		{
			var t = midi.tracks[i];
			var ii = i;
			add(UI.text(x, y + 3, 200, (t.name.length > 22 ? t.name.substr(0, 21) + "…" : t.name) + "  (" + t.notes.length + ")", 11));
			var d = new UIDropdown(x + 210, y, 196, USE_LABELS, USE_LABELS[USES.indexOf(settings.uses[i])], function(v)
			{
				settings.uses[ii] = USES[USE_LABELS.indexOf(v)];
				changed();
			}, "What this track's notes are. Top / bottom split = opponent above the split point, player below.");
			add(d);
			trackDrops.push(d);
			y += 26;
		}
		if (midi.tracks.length > shown)
		{
			add(UI.text(x, y, 400, "+ " + (midi.tracks.length - shown) + " more tracks (split top / bottom)", 10, UI.TEXT_QUIET));
			y += 16;
		}
		y += 6;
		add(UI.text(x, y + 3, 110, "Split point", 11, UI.TEXT_QUIET));
		splitStep = new UIStepper(x + 110, y, 120, settings.splitPitch, 1, 0, 127, 0, function(v)
		{
			settings.splitPitch = Std.int(v);
			changed();
		}, "Notes at this pitch and above go to the opponent, below to the player (for top / bottom split tracks)");
		add(splitStep);
		splitName = UI.text(x + 236, y + 3, 60, "", 11);
		add(splitName);
		add(new UIButton(x + 300, y, 106, 22, "Find the gap", function()
		{
			var g = MidiImport.guessSplit(midi, settings.uses);
			if (g > 0)
			{
				settings.splitPitch = g;
				splitStep.setValue(g);
				changed();
			}
		}, "Put the split point in the biggest empty space between notes"));
		y += 34;

		add(UI.rect(x, y - 8, 400, 1, UI.BORDER));
		row(x, y, "Arrows", new UIDropdown(x + 110, y, 200, MODE_LABELS, MODE_LABELS[0], function(v)
		{
			settings.mode = MODES[MODE_LABELS.indexOf(v)];
			changed();
		}, "Melody shape: each phrase spreads over the lanes by pitch, and the arrows move the way the melody moves (up = right, down = left). Random: varied. Fixed: C D E F… = left down up right. Pitch loop: pitch goes round the lanes."));
		add(new UIButton(x + 316, y, 90, 22, "Reshuffle", function()
		{
			settings.seed++;
			changed();
		}, "Random mode: other arrows"));
		y += 28;
		var jack = new UICheckbox(x + 110, y + 2, "Avoid jacks", true, function(v)
		{
			settings.avoidJacks = v;
			changed();
		}, "On: the same arrow never comes twice in a row within a beat (untick when you want jacks)");
		add(jack);
		repeatBox = new UICheckbox(x + 230, y + 2, "Repeat phrases", settings.repeatPhrases != false, function(v)
		{
			settings.repeatPhrases = v;
			changed();
		}, "On: a melody that comes back (a second chorus, a repeated hook, even moved up or down) gets the same arrows again (Melody / Random)");
		add(repeatBox);
		y += 26;
		row(x, y, "Chords", new UIDropdown(x + 110, y, 200, CHORD_LABELS, CHORD_LABELS[0], function(v)
		{
			settings.chords = CHORDS[CHORD_LABELS.indexOf(v)];
			changed();
		}, "Several notes at once: keep the highest, at most 2, or all spread over the lanes"));
		y += 28;
		keysStep = new UIStepper(x + 110, y, 120, keys, 1, 1, 9, 0, function(v)
		{
			settings.keys = Std.int(v);
			changed();
		}, "Lanes per side (only for a fresh chart; otherwise the chart's own)");
		row(x, y, "Keys", keysStep);
		y += 28;
		row(x, y, "Shortest hold", new UIStepper(x + 110, y, 120, settings.minHold, 0.25, 0, 16, 2, function(v)
		{
			settings.minHold = v;
			changed();
		}, "In beats. Shorter notes become taps (0.5 = half a beat)"));
		y += 28;
		var snapLabels = [for (s in SNAPS) s == 0 ? "Off" : "1/" + s];
		row(x, y, "Snap to grid", new UIDropdown(x + 110, y, 90, snapLabels, "Off", function(v)
		{
			settings.snap = SNAPS[snapLabels.indexOf(v)];
			changed();
		}, "Move notes onto the grid (FL MIDIs usually already are)"));
		add(UI.text(x + 208, y + 3, 60, "strength", 11, UI.TEXT_QUIET));
		add(new UIStepper(x + 266, y, 140, 100, 10, 0, 100, 0, function(v)
		{
			settings.snapStrength = v / 100;
			changed();
		}, "100 = exactly on the grid, 50 = halfway"));
		y += 28;
		row(x, y, "Offset (ms)", new UIStepper(x + 110, y, 140, 0, 5, -5000, 5000, 0, function(v)
		{
			timeShift = v;
			redraw = true;
		}, "Moves the notes against the song (check it with Play: the beeps and the music). Positive = later."));
		y += 34;

		add(UI.rect(x, y - 8, 400, 1, UI.BORDER));
		row(x, y, "Into the chart", new UIDropdown(x + 110, y, 200, INTO_LABELS, INTO_LABELS[0], function(v)
		{
			into = INTO[INTO_LABELS.indexOf(v)];
			refreshWidgets();
		}, "Fresh: the chart starts over with the MIDI's tempo. Replace / Add: notes go in by time and the chart keeps its own tempo."));
		y += 28;
		row(x, y, "Sides", new UIDropdown(x + 110, y, 200, SIDE_LABELS, SIDE_LABELS[0], function(v) sides = SIDES[SIDE_LABELS.indexOf(v)],
			"Import only one side's notes (the other side stays as it is)"));
		y += 28;
		add(UI.text(x, y + 3, 110, "Sections", 11, UI.TEXT_QUIET));
		fromStep = new UIStepper(x + 110, y, 140, 1, 1, 1, 9999, 0, function(v) fromSec = Std.int(v) - 1, "First section to fill (Replace / Add)");
		toStep = new UIStepper(x + 266, y, 140, sectionCount, 1, 1, 9999, 0, function(v) toSec = Std.int(v), "Last section to fill (Replace / Add)");
		add(fromStep);
		add(toStep);
		y += 28;
		add(new UICheckbox(x, y + 2, "Camera triggers", true, function(v) addCamera = v, "Add Character Camera triggers for who sings"));
		add(new UICheckbox(x + 150, y + 2, "Also make Normal / Easy", false, function(v) easier = v,
			"Easier difficulties from the same MIDI: Normal keeps ~70% of the notes (at most 2 at once), Easy ~45% (one at a time, no holds under a beat). Strong beats, the first note after a rest and the melody's high and low points stay"));
		y += 28;
		// Velocity (how hard a note is played) to note types
		var typeNames = ["(off)"].concat(NoteTypes.list());
		add(UI.text(x, y + 3, 110, "Loud notes ≥", 11, UI.TEXT_QUIET));
		loudStep = new UIStepper(x + 110, y, 110, settings.loudVel != null ? settings.loudVel : 100, 5, 1, 127, 0, function(v)
		{
			settings.loudVel = Std.int(v);
			changed();
		}, "Velocity (1-127) from which a note counts as loud");
		add(loudStep);
		loudDrop = new UIDropdown(x + 226, y, 180, typeNames, "(off)", function(v)
		{
			settings.loudType = v == "(off)" ? "" : v;
			changed();
		}, "Loud notes become this note type (off = normal notes)");
		add(loudDrop);
		y += 28;
		add(UI.text(x, y + 3, 110, "Quiet notes ≤", 11, UI.TEXT_QUIET));
		quietStep = new UIStepper(x + 110, y, 110, settings.quietVel != null ? settings.quietVel : 40, 5, 1, 127, 0, function(v)
		{
			settings.quietVel = Std.int(v);
			changed();
		}, "Velocity (1-127) up to which a note counts as quiet");
		add(quietStep);
		quietDrop = new UIDropdown(x + 226, y, 180, typeNames, "(off)", function(v)
		{
			settings.quietType = v == "(off)" ? "" : v;
			changed();
		}, "Quiet notes become this note type (off = normal notes)");
		add(quietDrop);
		y += 28;
		add(UI.text(x, y + 3, 110, "Preset", 11, UI.TEXT_QUIET));
		var names = [for (k in presets.keys()) k];
		names.sort(function(a, b) return a < b ? -1 : 1);
		add(new UIDropdown(x + 110, y, 180, names.length == 0 ? ["(none yet)"] : names, names.length == 0 ? "(none yet)" : names[0], function(v)
		{
			if (presets.exists(v))
				loadPreset(presets.get(v));
		}, "Use saved importer settings"));
		add(new UIButton(x + 296, y, 110, 22, "Save preset…", function() UIDialog.prompt("Save preset", "Name for these importer settings (e.g. my FL Studio setup).", "my setup", function(n)
		{
			n = n.trim();
			if (n == "")
				return;
			presets.set(n, haxe.Json.parse(haxe.Json.stringify({settings: settings, offset: timeShift})));
			ChartEditorState.saveMidiPresets();
			editor.toast.show("Preset \"" + n + "\" saved", UI.GOOD);
		})));

		// Preview
		add(UI.text(GX, GY - 22, 400, "MIDI notes (piano roll)", 11, UI.TEXT_QUIET));
		add(UI.text(GX + GW / 2 + 10, GY - 22, 400, "Arrows (opponent | player)", 11, UI.TEXT_QUIET));
		canvas = new FlxSprite(GX, GY).makeGraphic(GW, GH, UI.INPUT_BG, true);
		add(canvas);
		add(UI.text(GX, GY + GH + 4, 600, "Mouse wheel: scroll · Ctrl+wheel: zoom", 10, UI.TEXT_QUIET));
		playBtn = new UIButton(GX + GW - 220, GY + GH + 4, 100, 22, "▶ Play", togglePlay, "Play the music from here with a beep for every note");
		add(playBtn);
		add(new UIButton(GX + GW - 116, GY + GH + 4, 116, 22, "◀◀ To start", function()
		{
			viewBeat = 0;
			redraw = true;
		}));
		statsTxt = UI.text(GX, GY + GH + 30, GW, "", 11, UI.TEXT);
		add(statsTxt);
		for (i in 0...3)
		{
			var ii = i;
			var b = new UIButton(GX, GY + GH + 50 + i * 24, 50, 20, "Go to", function() goToProblem(ii), "Show this place in the preview");
			add(b);
			probBtns.push(b);
			var t = UI.text(GX + 56, GY + GH + 52 + i * 24, GW - 60, "", 11, UI.WARN);
			add(t);
			probTxt.push(t);
		}

		add(new UIButton(FlxG.width - 260, FlxG.height - 34, 110, 26, "Cancel", function()
		{
			stopPlay();
			close();
		}));
		add(new UIButton(FlxG.width - 140, FlxG.height - 34, 124, 26, "Import", doImport, "Put the notes into the chart (one undo step)"));

		if (midi.warnings.length > 0)
			editor.toast.show(midi.warnings[0], UI.WARN, 4);
		changed();
	}

	function row(x:Float, y:Float, label:String, w:flixel.FlxSprite):Void
	{
		add(UI.text(x, y + 3, 110, label, 11, UI.TEXT_QUIET));
		add(w);
	}

	function pitchRange():Void
	{
		var lo = 127, hi = 0;
		for (t in midi.tracks)
			for (n in t.notes)
			{
				lo = Std.int(Math.min(lo, n.pitch));
				hi = Std.int(Math.max(hi, n.pitch));
			}
		if (hi < lo)
		{
			lo = 48;
			hi = 84;
		}
		lowP = lo - 2;
		highP = hi + 2;
	}

	function loadPreset(p:Dynamic):Void
	{
		var keep = settings.uses;
		var k = settings.keys;
		settings = p.settings;
		settings.uses = keep; // tracks are this file's own
		if (into != "fresh")
			settings.keys = k;
		timeShift = p.offset;
		loudStep.setValue(settings.loudVel != null ? settings.loudVel : 100);
		quietStep.setValue(settings.quietVel != null ? settings.quietVel : 40);
		loudDrop.setSelected(settings.loudType != null && settings.loudType != "" ? settings.loudType : "(off)");
		quietDrop.setSelected(settings.quietType != null && settings.quietType != "" ? settings.quietType : "(off)");
		repeatBox.checked = settings.repeatPhrases != false;
		editor.toast.show("Preset loaded");
		changed();
	}

	function refreshWidgets():Void
	{
		if (into != "fresh")
		{
			settings.keys = editor.currentKeys();
			keysStep.setValue(settings.keys);
		}
		changed();
	}

	function changed():Void
	{
		notes = MidiImport.convert(midi, settings);
		problemsList = MidiImport.problems(notes, midi);
		splitName.text = MidiImport.pitchName(settings.splitPitch);
		var opp = 0, pl = 0;
		for (n in notes)
			if (n.strum == 1)
				opp++;
			else
				pl++;
		var lenBeats = midi.beatOf(midi.lengthTicks());
		var secs = midi.msOf(midi.lengthTicks()) / 1000;
		var tempos = midi.tempos.length;
		statsTxt.text = "Opponent: " + opp + " notes · Player: " + pl + " notes · " + (secs > 0 ? Math.round((opp + pl) / secs * 10) / 10 + " notes per second · " : "")
			+ Math.round(midi.bpmAt(0) * 10) / 10 + " BPM" + (tempos > 1 ? " (" + (tempos - 1) + " tempo changes)" : "") + " · " + Math.round(lenBeats) + " beats";
		for (i in 0...3)
		{
			var p = problemsList[i];
			probTxt[i].text = p == null ? (i == 0 ? "No problems found." : "") : "Beat " + Math.round(p.beat * 100) / 100 + ": " + p.text
				+ (i == 2 && problemsList.length > 3 ? "   (+" + (problemsList.length - 3) + " more)" : "");
			probTxt[i].color = p == null ? UI.GOOD : UI.WARN;
			probBtns[i].visible = p != null;
		}
		redraw = true;
	}

	function goToProblem(i:Int):Void
	{
		var p = problemsList[i];
		if (p == null)
			return;
		viewBeat = Math.max(0, p.beat - 1);
		redraw = true;
	}

	// ---- preview drawing ----

	function drawPreview():Void
	{
		var bmp = canvas.pixels;
		bmp.fillRect(bmp.rect, UI.INPUT_BG);
		var half = Std.int(GW / 2);
		// beat lines
		var b0 = Math.floor(viewBeat);
		for (b in b0...Std.int(viewBeat + viewBeats + 1))
		{
			var y = Std.int((b - viewBeat) / viewBeats * GH);
			if (y < 0 || y >= GH)
				continue;
			bmp.fillRect(new Rectangle(0, y, GW, 1), b % 4 == 0 ? 0xFF4A4E5A : 0xFF2A2D35);
		}
		bmp.fillRect(new Rectangle(half, 0, 2, GH), UI.BORDER);
		// piano roll: x = pitch, split line
		var pw = (half - 10) / (highP - lowP + 1);
		var sx = Std.int((settings.splitPitch - lowP) * pw);
		bmp.fillRect(new Rectangle(sx, 0, 1, GH), 0xFFFFC94D);
		for (ti in 0...midi.tracks.length)
		{
			var use = settings.uses[ti];
			if (use == "ignore")
				continue;
			for (n in midi.tracks[ti].notes)
			{
				var nb = midi.beatOf(n.tick), ne = midi.beatOf(n.endTick);
				if (ne < viewBeat || nb > viewBeat + viewBeats)
					continue;
				var y = Std.int((nb - viewBeat) / viewBeats * GH);
				var h = Std.int(Math.max(2, (ne - nb) / viewBeats * GH));
				var x = Std.int((n.pitch - lowP) * pw);
				var opp = use == "opponent" || (use == "split" && n.pitch >= settings.splitPitch);
				var c:FlxColor = use == "both" ? 0xFFB0B0B0 : (opp ? 0xFFC46BFF : 0xFF31A2FD);
				bmp.fillRect(new Rectangle(x, Math.max(0, y), Math.max(2, pw - 1), h), c);
			}
		}
		// arrows: opponent lanes then player lanes
		var k = settings.keys;
		var lw = (half - 30) / (k * 2);
		for (n in notes)
		{
			if (n.beat + n.lengthBeats < viewBeat || n.beat > viewBeat + viewBeats)
				continue;
			var lx = half + 10 + (n.strum == 1 ? 0 : k * lw + 10) + n.lane * lw;
			var y = Std.int((n.beat - viewBeat) / viewBeats * GH);
			var col:FlxColor = NoteColors.color(k, n.lane);
			if (n.type != null && n.type != "")
			{
				var tc = NoteTypes.chartColor(NoteTypes.get(n.type));
				col = tc != null ? tc : 0xFFFFFFFF;
			}
			if (n.lengthBeats > 0)
				bmp.fillRect(new Rectangle(lx + lw / 2 - 3, Math.max(0, y), 6, n.lengthBeats / viewBeats * GH), (col & 0x00FFFFFF) | 0x99000000);
			bmp.fillRect(new Rectangle(lx + 2, Math.max(0, y - 5), lw - 4, 10), col);
		}
		if (playheadBeat >= viewBeat && playheadBeat <= viewBeat + viewBeats)
			bmp.fillRect(new Rectangle(0, Std.int((playheadBeat - viewBeat) / viewBeats * GH), GW, 2), 0xFFFF4FA3);
		canvas.dirty = true;
		redraw = false;
	}

	// ---- play with beeps ----

	inline function noteMs(n:ImportedNote):Float
		return midi.msOf(n.beat * midi.division) + timeShift;

	function togglePlay():Void
	{
		if (playing)
			stopPlay();
		else
		{
			playing = true;
			playStartMs = midi.msOf(viewBeat * midi.division);
			playStartWall = haxe.Timer.stamp();
			editor.playAudioAt(playStartMs);
			beepNext = 0;
			while (beepNext < notes.length && noteMs(notes[beepNext]) < playStartMs)
				beepNext++;
			playBtn.setText("■ Stop");
		}
	}

	function stopPlay():Void
	{
		if (!playing)
			return;
		playing = false;
		editor.pauseAudio();
		playBtn.setText("▶ Play");
		playheadBeat = -1;
		redraw = true;
	}

	/** Beat of a time in ms (inverse of msOf, by stepping the tempo map). **/
	function beatAtMs(ms:Float):Float
	{
		var lo = 0.0, hi = Math.max(1, midi.beatOf(midi.lengthTicks()) + 64);
		for (i in 0...40)
		{
			var mid = (lo + hi) / 2;
			if (midi.msOf(mid * midi.division) < ms)
				lo = mid;
			else
				hi = mid;
		}
		return lo;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (closed)
			return;
		if (UI.mouseIn(GX, GY, GW, GH) && FlxG.mouse.wheel != 0)
		{
			if (FlxG.keys.pressed.CONTROL)
				viewBeats = Math.max(2, Math.min(64, viewBeats * (FlxG.mouse.wheel > 0 ? 0.8 : 1.25)));
			else
				viewBeat = Math.max(0, viewBeat - FlxG.mouse.wheel * viewBeats / 8);
			redraw = true;
		}
		if (playing)
		{
			var now = playStartMs + (haxe.Timer.stamp() - playStartWall) * 1000;
			while (beepNext < notes.length && noteMs(notes[beepNext]) <= now)
			{
				var n = notes[beepNext++];
				// the same beep files the chart editor uses (they live in assets/sounds/editor, not in music)
				FlxG.sound.play(n.strum == 0 ? 'assets/sounds/editor/hitsound.ogg' : 'assets/sounds/editor/hitsound_opp.ogg', 0.5);
			}
			playheadBeat = beatAtMs(now - timeShift);
			if (playheadBeat > viewBeat + viewBeats * 0.75)
				viewBeat = playheadBeat - viewBeats * 0.25;
			redraw = true;
			if (beepNext >= notes.length && now > midi.msOf(midi.lengthTicks()) + timeShift + 1000)
				stopPlay();
		}
		if (redraw)
			drawPreview();
		if (UI.popup == this && FlxG.keys.justPressed.ESCAPE && !UI.typing)
		{
			stopPlay();
			close();
		}
	}

	function doImport():Void
	{
		stopPlay();
		if (notes.length == 0)
		{
			UIDialog.message("Nothing to import", "No notes come out of these settings (are all tracks set to Ignore?).");
			return;
		}
		var r:MidiImportResult = {
			midi: midi,
			settings: settings,
			notes: notes,
			into: into,
			sides: sides,
			fromSection: fromSec,
			toSection: toSec,
			offset: timeShift,
			camera: addCamera,
			easier: easier
		};
		close();
		onImport(r);
	}
}
