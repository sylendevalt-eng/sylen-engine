package editors.chart;

import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSave;

using StringTools;

/** One keyboard shortcut: a key plus optional Ctrl / Shift / Alt. **/
class KeyCombo
{
	public var key:FlxKey;
	public var ctrl:Bool;
	public var shift:Bool;
	public var alt:Bool;

	public function new(key:FlxKey, ctrl = false, shift = false, alt = false)
	{
		this.key = key;
		this.ctrl = ctrl;
		this.shift = shift;
		this.alt = alt;
	}

	/** "CTRL+SHIFT+S" -> combo. Returns null for invalid text. **/
	public static function parse(s:String):KeyCombo
	{
		if (s == null || s.trim() == "")
			return null;
		var parts = s.toUpperCase().split("+");
		var c = new KeyCombo(FlxKey.NONE);
		for (p in parts)
		{
			p = p.trim();
			switch (p)
			{
				case "CTRL" | "CONTROL":
					c.ctrl = true;
				case "SHIFT":
					c.shift = true;
				case "ALT":
					c.alt = true;
				default:
					var k:FlxKey = FlxKey.fromString(p);
					if (k == FlxKey.NONE)
						return null;
					c.key = k;
			}
		}
		return c.key == FlxKey.NONE ? null : c;
	}

	public function toString():String
	{
		var s = "";
		if (ctrl)
			s += "CTRL+";
		if (shift)
			s += "SHIFT+";
		if (alt)
			s += "ALT+";
		return s + key.toString();
	}

	/** Friendly label for the help bar: "Ctrl+Shift+S", "Space", "1". **/
	public function label():String
	{
		var s = "";
		if (ctrl)
			s += "Ctrl+";
		if (shift)
			s += "Shift+";
		if (alt)
			s += "Alt+";
		return s + keyLabel(key);
	}

	public static function keyLabel(k:FlxKey):String
	{
		return switch (k)
		{
			case ONE: "1";
			case TWO: "2";
			case THREE: "3";
			case FOUR: "4";
			case FIVE: "5";
			case SIX: "6";
			case SEVEN: "7";
			case EIGHT: "8";
			case NINE: "9";
			case ZERO: "0";
			case LBRACKET: "[";
			case RBRACKET: "]";
			case PAGEUP: "PgUp";
			case PAGEDOWN: "PgDn";
			case BACKSPACE: "Backspace";
			case DELETE: "Delete";
			case SPACE: "Space";
			case ENTER: "Enter";
			case ESCAPE: "Esc";
			case LEFT: "←";
			case RIGHT: "→";
			case UP: "↑";
			case DOWN: "↓";
			default:
				var n = k.toString();
				n.length > 1 ? n.charAt(0) + n.substr(1).toLowerCase() : n;
		};
	}

	/** Pressed this frame, with exactly these modifiers. **/
	public function justPressed():Bool
	{
		if (!FlxG.keys.checkStatus(key, JUST_PRESSED))
			return false;
		return modsMatch();
	}

	/** Held, with exactly these modifiers. **/
	public function pressed():Bool
	{
		if (!FlxG.keys.checkStatus(key, PRESSED))
			return false;
		return modsMatch();
	}

	inline function modsMatch():Bool
	{
		return FlxG.keys.pressed.CONTROL == ctrl && FlxG.keys.pressed.SHIFT == shift && FlxG.keys.pressed.ALT == alt;
	}
}

typedef ActionInfo =
{
	var id:String;
	var name:String;
	var keys:String; // default combos, comma separated
	var group:String;
}

/**
	Chart editor settings and keybinds, saved between sessions.
	Every shortcut can be changed in Editor Settings (Help → Keybinds…).
**/
class EditorSettings
{
	public static var ACTIONS:Array<ActionInfo> = [
		// Playback
		{id: "play", name: "Play / pause", keys: "SPACE", group: "Playback"},
		{id: "test_here", name: "Quick test from playhead", keys: "F12", group: "Playback"},
		{id: "test_full", name: "Full playtest", keys: "ENTER", group: "Playback"},
		{id: "speed_down", name: "Slower playback", keys: "LBRACKET", group: "Playback"},
		{id: "speed_up", name: "Faster playback", keys: "RBRACKET", group: "Playback"},
		{id: "speed_reset", name: "Normal playback speed", keys: "ALT+LBRACKET,ALT+RBRACKET", group: "Playback"},
		{id: "hitsounds", name: "Toggle hitsounds", keys: "H", group: "Playback"},
		{id: "metronome", name: "Toggle metronome", keys: "M", group: "Playback"},
		{id: "loop", name: "Set loop start/end at playhead", keys: "L", group: "Playback"},
		{id: "loop_clear", name: "Clear loop", keys: "SHIFT+L", group: "Playback"},
		// Navigation
		{id: "scroll_up", name: "Scroll up", keys: "W,UP", group: "Navigation"},
		{id: "scroll_down", name: "Scroll down", keys: "S,DOWN", group: "Navigation"},
		{id: "prev_section", name: "Previous section", keys: "A,PAGEUP", group: "Navigation"},
		{id: "next_section", name: "Next section", keys: "D,PAGEDOWN", group: "Navigation"},
		{id: "song_start", name: "Go to song start", keys: "HOME", group: "Navigation"},
		{id: "song_end", name: "Go to song end", keys: "END", group: "Navigation"},
		{id: "go_to", name: "Go to time / section…", keys: "CTRL+G", group: "Navigation"},
		{id: "zoom_in", name: "Zoom in", keys: "X", group: "Navigation"},
		{id: "zoom_out", name: "Zoom out", keys: "Z", group: "Navigation"},
		{id: "snap_down", name: "Coarser snap", keys: "LEFT", group: "Navigation"},
		{id: "snap_up", name: "Finer snap", keys: "RIGHT", group: "Navigation"},
		// Editing
		{id: "undo", name: "Undo", keys: "CTRL+Z", group: "Editing"},
		{id: "redo", name: "Redo", keys: "CTRL+Y,CTRL+SHIFT+Z", group: "Editing"},
		{id: "select_all", name: "Select all notes", keys: "CTRL+A", group: "Editing"},
		{id: "deselect", name: "Deselect", keys: "ESCAPE", group: "Editing"},
		{id: "copy", name: "Copy", keys: "CTRL+C", group: "Editing"},
		{id: "cut", name: "Cut", keys: "CTRL+X", group: "Editing"},
		{id: "paste", name: "Paste at playhead", keys: "CTRL+V", group: "Editing"},
		{id: "delete", name: "Delete selection", keys: "DELETE,BACKSPACE", group: "Editing"},
		{id: "hold_longer", name: "Longer hold (selected)", keys: "E", group: "Editing"},
		{id: "hold_shorter", name: "Shorter hold (selected)", keys: "Q", group: "Editing"},
		{id: "move_up", name: "Move selection earlier", keys: "CTRL+UP", group: "Editing"},
		{id: "move_down", name: "Move selection later", keys: "CTRL+DOWN", group: "Editing"},
		{id: "mirror", name: "Mirror selection (left ↔ right)", keys: "CTRL+M", group: "Editing"},
		{id: "swap_sides", name: "Swap selection player ↔ opponent", keys: "CTRL+F", group: "Editing"},
		{id: "duet", name: "Duet: copy selection to other side", keys: "CTRL+SHIFT+D", group: "Editing"},
		{id: "quantize", name: "Snap selection to grid", keys: "CTRL+Q", group: "Editing"},
		{id: "live_record", name: "Live input: record on/off", keys: "CTRL+R", group: "Live input"},
		{id: "live_side", name: "Live input: switch side (player / opponent)", keys: "CTRL+SHIFT+R", group: "Live input"},
		// File
		{id: "save", name: "Save", keys: "CTRL+S", group: "File"},
		{id: "save_as", name: "Save as…", keys: "CTRL+SHIFT+S", group: "File"},
		{id: "open", name: "Open chart…", keys: "CTRL+O", group: "File"},
		{id: "new", name: "New chart…", keys: "CTRL+N", group: "File"},
		{id: "check", name: "Chart check", keys: "F9", group: "File"},
		{id: "help", name: "Show all shortcuts", keys: "F1", group: "File"},
		{id: "exit", name: "Exit editor", keys: "CTRL+ESCAPE", group: "File"}
	];

	static var save:FlxSave;

	public static var binds:Map<String, Array<KeyCombo>> = new Map();

	// ---- Settings (defaults) ----
	public static var downscroll:Bool = true; // time increases downward (like Psych)
	public static var hitsoundsPlayer:Bool = true;
	public static var hitsoundsOpponent:Bool = true;
	public static var hitsoundVolume:Float = 0.6;
	public static var metronome:Bool = false;
	public static var metronomeVolume:Float = 0.5;
	public static var waveformInst:Bool = true;
	public static var waveformVocals:Bool = true;
	public static var instVolume:Float = 0.8;
	public static var vocalVolume:Float = 1;
	public static var autosaveMinutes:Float = 3;
	public static var backupsToKeep:Int = 10;
	public static var showHeatmap:Bool = true;
	/** Chart editor: small live preview of the game (stage, characters, camera). **/
	public static var showPreview:Bool = false;
	public static var previewTop:Bool = false;
	public static var lowEnd:Bool = false;
	public static var pxPerBeat:Float = 160;
	public static var snapIndex:Int = 3; // 1/16 by default
	/** Record notes with the gameplay keys while the song plays (editor shortcuts pause meanwhile). **/
	public static var liveInputEnabled:Bool = false;

	/** Side live input records to: true = player, false = opponent. **/
	public static var livePlayerSide:Bool = true;
	public static var showNoteTypeLabels:Bool = true;
	public static var recentFiles:Array<String> = [];

	static var loaded = false;

	public static function load():Void
	{
		if (loaded)
			return;
		loaded = true;
		save = new FlxSave();
		save.bind("chart_editor", "ClaudeEngine");
		var d:Dynamic = save.data;
		inline function get(name:String, def:Dynamic):Dynamic
		{
			var v = Reflect.field(d, name);
			return v == null ? def : v;
		}
		downscroll = get("downscroll", downscroll);
		hitsoundsPlayer = get("hitsoundsPlayer", hitsoundsPlayer);
		hitsoundsOpponent = get("hitsoundsOpponent", hitsoundsOpponent);
		hitsoundVolume = get("hitsoundVolume", hitsoundVolume);
		metronome = get("metronome", metronome);
		metronomeVolume = get("metronomeVolume", metronomeVolume);
		waveformInst = get("waveformInst", waveformInst);
		waveformVocals = get("waveformVocals", waveformVocals);
		instVolume = get("instVolume", instVolume);
		vocalVolume = get("vocalVolume", vocalVolume);
		autosaveMinutes = get("autosaveMinutes", autosaveMinutes);
		backupsToKeep = get("backupsToKeep", backupsToKeep);
		showHeatmap = get("showHeatmap", showHeatmap);
		showPreview = get("showPreview", showPreview);
		previewTop = get("previewTop", previewTop);
		lowEnd = get("lowEnd", lowEnd);
		pxPerBeat = get("pxPerBeat", pxPerBeat);
		snapIndex = get("snapIndex", snapIndex);
		liveInputEnabled = get("liveRecord", liveInputEnabled);
		livePlayerSide = get("livePlayerSide", livePlayerSide);
		showNoteTypeLabels = get("showNoteTypeLabels", showNoteTypeLabels);
		recentFiles = get("recentFiles", []);
		var savedBinds:Dynamic = get("binds", null);
		resetBinds();
		if (savedBinds != null)
			for (a in ACTIONS)
			{
				var s:String = Reflect.field(savedBinds, a.id);
				if (s != null)
					binds.set(a.id, parseList(s));
			}
	}

	public static function flush():Void
	{
		if (save == null)
			return;
		var d:Dynamic = save.data;
		d.downscroll = downscroll;
		d.hitsoundsPlayer = hitsoundsPlayer;
		d.hitsoundsOpponent = hitsoundsOpponent;
		d.hitsoundVolume = hitsoundVolume;
		d.metronome = metronome;
		d.metronomeVolume = metronomeVolume;
		d.waveformInst = waveformInst;
		d.waveformVocals = waveformVocals;
		d.instVolume = instVolume;
		d.vocalVolume = vocalVolume;
		d.autosaveMinutes = autosaveMinutes;
		d.backupsToKeep = backupsToKeep;
		d.showHeatmap = showHeatmap;
		d.showPreview = showPreview;
		d.previewTop = previewTop;
		d.lowEnd = lowEnd;
		d.pxPerBeat = pxPerBeat;
		d.snapIndex = snapIndex;
		d.liveRecord = liveInputEnabled;
		d.livePlayerSide = livePlayerSide;
		d.showNoteTypeLabels = showNoteTypeLabels;
		d.recentFiles = recentFiles;
		var b:Dynamic = {};
		for (a in ACTIONS)
			Reflect.setField(b, a.id, comboListString(a.id));
		d.binds = b;
		save.flush();
	}

	public static function resetBinds():Void
	{
		binds = new Map();
		for (a in ACTIONS)
			binds.set(a.id, parseList(a.keys));
	}

	static function parseList(s:String):Array<KeyCombo>
	{
		var out:Array<KeyCombo> = [];
		for (p in s.split(","))
		{
			var c = KeyCombo.parse(p);
			if (c != null)
				out.push(c);
		}
		return out;
	}

	public static function comboListString(id:String):String
	{
		var l = binds.get(id);
		if (l == null)
			return "";
		return [for (c in l) c.toString()].join(",");
	}

	/** Friendly label of the first shortcut for an action, for hints and menus. **/
	public static function label(id:String):String
	{
		var l = binds.get(id);
		if (l == null || l.length == 0)
			return "";
		return [for (c in l) c.label()].join(" / ");
	}

	public static function justPressed(id:String):Bool
	{
		var l = binds.get(id);
		if (l == null)
			return false;
		for (c in l)
			if (c.justPressed())
				return true;
		return false;
	}

	public static function pressed(id:String):Bool
	{
		var l = binds.get(id);
		if (l == null)
			return false;
		for (c in l)
			if (c.pressed())
				return true;
		return false;
	}

	public static function addRecent(path:String):Void
	{
		recentFiles.remove(path);
		recentFiles.unshift(path);
		while (recentFiles.length > 8)
			recentFiles.pop();
		flush();
	}

	/** Snap divisions per beat, shown as 1/4, 1/8, 1/12 ... 1/192 notes. **/
	public static var SNAPS:Array<Int> = [1, 2, 3, 4, 6, 8, 12, 16, 24, 48];

	public static function snapLabel(i:Int):String
	{
		var div = SNAPS[i];
		return "1/" + (div * 4);
	}
}
