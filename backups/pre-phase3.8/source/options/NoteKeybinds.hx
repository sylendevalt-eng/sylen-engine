package options;

import flixel.FlxG;
import flixel.input.FlxInput.FlxInputState;
import flixel.input.gamepad.FlxGamepad;
import flixel.input.gamepad.FlxGamepadInputID;
import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSave;

/**
	Keys used to hit notes, for every key count (1-9). Each lane has two slots
	(main key and an optional second key). Used by gameplay AND by the chart
	editor's live input, so both always agree.

	Saved in the "keybinds" save of Claude Engine, so changes stay between sessions.
**/
class NoteKeybinds
{
	public static inline var SLOTS:Int = 2;

	/** binds[keys][lane][slot] **/
	public static var binds:Array<Array<Array<FlxKey>>> = [];

	static var save:FlxSave;

	/** Default keys (Shaggy-style for the extra key counts). **/
	public static function defaults(keys:Int):Array<Array<FlxKey>>
	{
		var main:Array<String> = switch (keys)
		{
			case 1: ["SPACE"];
			case 2: ["F", "J"];
			case 3: ["F", "SPACE", "J"];
			case 4: ["A", "S", "W", "D"];
			case 5: ["D", "F", "SPACE", "J", "K"];
			case 6: ["S", "D", "F", "J", "K", "L"];
			case 7: ["S", "D", "F", "SPACE", "J", "K", "L"];
			case 8: ["A", "S", "D", "F", "H", "J", "K", "L"];
			default: ["A", "S", "D", "F", "SPACE", "H", "J", "K", "L"];
		};
		var alt:Array<String> = keys == 4 ? ["LEFT", "DOWN", "UP", "RIGHT"] : [];
		return [
			for (i in 0...keys)
				[FlxKey.fromString(main[i]), i < alt.length ? FlxKey.fromString(alt[i]) : FlxKey.NONE]
		];
	}

	public static function load():Void
	{
		save = new FlxSave();
		save.bind("keybinds", "ClaudeEngine");
		binds = [];
		for (k in 0...NoteLayout.MAX_KEYS + 1)
			binds.push(k == 0 ? [] : defaults(k));
		var stored:Dynamic = save.data.binds;
		if (stored != null)
		{
			for (k in 1...NoteLayout.MAX_KEYS + 1)
			{
				var lanes:Array<Dynamic> = Reflect.field(stored, Std.string(k));
				if (lanes == null || lanes.length != k)
					continue;
				for (l in 0...k)
				{
					var slots:Array<Dynamic> = lanes[l];
					if (slots == null)
						continue;
					for (s in 0...SLOTS)
						if (s < slots.length && slots[s] != null)
							binds[k][l][s] = FlxKey.fromString(Std.string(slots[s]));
				}
			}
		}
	}

	public static function flush():Void
	{
		if (save == null)
			load();
		var out:Dynamic = {};
		for (k in 1...NoteLayout.MAX_KEYS + 1)
			Reflect.setField(out, Std.string(k), [for (lane in binds[k]) [for (key in lane) keyName(key)]]);
		save.data.binds = out;
		save.flush();
	}

	static inline function ensure():Void
		if (binds.length == 0)
			load();

	public static function get(keys:Int, lane:Int, slot:Int):FlxKey
	{
		ensure();
		return binds[NoteLayout.clampKeys(keys)][lane][slot];
	}

	public static function set(keys:Int, lane:Int, slot:Int, key:FlxKey):Void
	{
		ensure();
		binds[NoteLayout.clampKeys(keys)][lane][slot] = key;
	}

	/** Copy of one key count's binds (for "Cancel"). **/
	public static function snapshot():Array<Array<Array<FlxKey>>>
	{
		ensure();
		return [for (k in binds) [for (lane in k) lane.copy()]];
	}

	public static function restore(snap:Array<Array<Array<FlxKey>>>):Void
		binds = [for (k in snap) [for (lane in k) lane.copy()]];

	public static function resetToDefaults(keys:Int):Void
	{
		ensure();
		binds[keys] = defaults(keys);
	}

	public static function keyName(key:FlxKey):String
		return key == FlxKey.NONE ? "NONE" : key.toString();

	/** Short readable label: "Space", "Left arrow", "A"… **/
	public static function prettyKey(key:FlxKey):String
	{
		if (key == FlxKey.NONE)
			return "—";
		var n = key.toString();
		return switch (n)
		{
			case "LEFT": "Left arrow";
			case "RIGHT": "Right arrow";
			case "UP": "Up arrow";
			case "DOWN": "Down arrow";
			case "SPACE": "Space";
			case "SEMICOLON": ";";
			case "COMMA": ",";
			case "PERIOD": ".";
			case "SLASH": "/";
			case "QUOTE": "'";
			case "LBRACKET": "[";
			case "RBRACKET": "]";
			case "BACKSLASH": "\\";
			case "MINUS": "-";
			case "PLUS": "=";
			case "GRAVEACCENT": "`";
			case "ZERO": "0";
			case "ONE": "1";
			case "TWO": "2";
			case "THREE": "3";
			case "FOUR": "4";
			case "FIVE": "5";
			case "SIX": "6";
			case "SEVEN": "7";
			case "EIGHT": "8";
			case "NINE": "9";
			default: n.charAt(0) + n.substr(1).toLowerCase();
		};
	}

	/**
		Lanes that share a key inside one key count. Returns pairs [laneA, laneB]
		(a lane using the same key in both of its slots is not a conflict).
	**/
	public static function conflicts(keys:Int):Array<Array<Int>>
	{
		ensure();
		var out:Array<Array<Int>> = [];
		var b = binds[keys];
		for (a in 0...keys)
			for (c in a + 1...keys)
			{
				var clash = false;
				for (ka in b[a])
					if (ka != FlxKey.NONE && b[c].indexOf(ka) >= 0)
						clash = true;
				if (clash)
					out.push([a, c]);
			}
		return out;
	}

	/** Keys that can't be used for notes (they open menus during a song). **/
	public static function isReserved(key:FlxKey):Bool
		return key == FlxKey.ESCAPE || key == FlxKey.ENTER || key == FlxKey.BACKSPACE || key == FlxKey.NONE;

	// ---------------------------------------------------------------- input

	static function check(keys:Int, lane:Int, state:FlxInputState):Bool
	{
		ensure();
		var b = binds[NoteLayout.clampKeys(keys)];
		if (lane >= b.length)
			return false;
		for (key in b[lane])
			if (key != FlxKey.NONE && FlxG.keys.checkStatus(key, state))
				return true;
		if (keys == 4)
			return padCheck(lane, state);
		return false;
	}

	public static inline function pressed(keys:Int, lane:Int):Bool
		return check(keys, lane, PRESSED);

	public static inline function justPressed(keys:Int, lane:Int):Bool
		return check(keys, lane, JUST_PRESSED);

	public static inline function justReleased(keys:Int, lane:Int):Bool
		return check(keys, lane, JUST_RELEASED);

	/** Is this key used by any lane of this key count? **/
	public static function isLaneKey(keys:Int, key:FlxKey):Bool
	{
		ensure();
		for (lane in binds[NoteLayout.clampKeys(keys)])
			if (lane.indexOf(key) >= 0)
				return true;
		return false;
	}

	/** Gamepads keep working for 4 keys, same buttons as the base game. **/
	static function padCheck(lane:Int, state:FlxInputState):Bool
	{
		var pad:FlxGamepad = FlxG.gamepads.lastActive;
		if (pad == null)
			return false;
		var ids:Array<FlxGamepadInputID> = switch (lane)
		{
			case 0: [DPAD_LEFT, LEFT_STICK_DIGITAL_LEFT];
			case 1: [DPAD_DOWN, LEFT_STICK_DIGITAL_DOWN];
			case 2: [DPAD_UP, LEFT_STICK_DIGITAL_UP];
			default: [DPAD_RIGHT, LEFT_STICK_DIGITAL_RIGHT];
		};
		for (id in ids)
			if (pad.checkStatus(id, state))
				return true;
		return false;
	}
}
