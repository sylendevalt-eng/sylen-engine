package options;

import flixel.FlxG;
import flixel.util.FlxSave;

/**
	Player settings shared by the whole game (menus, gameplay, HUD).
	Every setting is a static field, saved under the same name. `load()` runs at startup and
	`flush()` after any change. To add a setting: add a field here, add its name to FIELDS,
	and list it in OptionsState.
**/
class Settings
{
	// Graphics
	public static var showFPS:Bool = true;
	public static var playerSplashes:Bool = true;
	/** Off = no lightning flashes and other bright flashing effects. **/
	public static var flashingLights:Bool = true;
	/** The camera bump on every 4th beat and "Add Camera Zoom" events. **/
	public static var camZooms:Bool = true;
	/** The camera leans slightly toward the direction of the note being sung. **/
	public static var cameraOnNote:Bool = true;
	/** Low-end mode: no stage animations, no note splashes, no smoothing, no camera zoom bumps. **/
	public static var lowEnd:Bool = false;

	// HUD
	/** true (default) = Boyfriend's icon stays at the right end of the health bar and the opponent's at the left end.
		false = legacy: both icons slide along the bar with the health. **/
	public static var stationaryIcons:Bool = true;
	/** true (default) = the health bar uses each character's colour. false = legacy red and green bar. **/
	public static var modernHealthBar:Bool = true;

	// Gameplay
	/** Milliseconds notes arrive later (positive) or earlier (negative), to match your speakers/headphones. **/
	public static var noteOffset:Int = 0;
	public static var downscroll:Bool = false;
	public static var middlescroll:Bool = false;
	/** Song dialogue also plays in Freeplay (it always plays in story mode). **/
	public static var freeplayDialogue:Bool = false;
	// ---- Gameplay changers (Freeplay: Ctrl, pause menu) ----
	/** Chart's note speed times this (when "Scroll speed" isn't set to a fixed number). **/
	public static var scrollMult:Float = 1;
	/** Song speed (0.5 - 2). **/
	public static var playbackRate:Float = 1;
	public static var healthGain:Float = 1;
	public static var healthLoss:Float = 1;
	/** One miss = game over. **/
	public static var instakill:Bool = false;

	/** Which changers are on, in words ("" = none). **/
	public static function changersText():String
	{
		var l = [];
		if (scrollSpeed > 0)
			l.push("scroll speed " + scrollSpeed);
		else if (scrollMult != 1)
			l.push("scroll speed x" + scrollMult);
		if (playbackRate != 1)
			l.push("song speed x" + playbackRate);
		if (healthGain != 1)
			l.push("health gain x" + healthGain);
		if (healthLoss != 1)
			l.push("health loss x" + healthLoss);
		if (instakill)
			l.push("instakill");
		return l.join(", ");
	}

	/** Show which keys play your arrows when a song changes the key amount. **/
	public static var keyHints:Bool = true;
	/** Songs' modcharts (moving / spinning arrows and effects) play. **/
	public static var modcharts:Bool = true;
	/** Show the Sick / Good / Bad / Shit / Misses counter on the left during songs. **/
	public static var judgementCounter:Bool = false;

	// Notes (Phase 3.6)
	/** Your note skin ("default", "pixel", "circles", "bars" or one from images/noteskins). **/
	public static var noteSkin:String = "default";
	/** Use your skin even when a song or mod sets its own. **/
	public static var alwaysMySkin:Bool = false;
	/** Your note colours recolour custom skins too (normally only the default skin). **/
	public static var recolorAllSkins:Bool = false;
	/**
		Your note colours: {letters: [9 colours for lanes A-I, null = original], lanes: {"6:2": colour}}.
		Lanes of every key count follow their direction's (letter's) colour unless set separately.
	**/
	public static var noteColors:Dynamic = null;
	/** Last colour preset picked (shown in Options). **/
	public static var colorPreset:String = "Default";
	/** Pressing a key with no note to hit is not a miss. **/
	public static var ghostTapping:Bool = false;
	/** Your own scroll speed; 0 = use each chart's speed. **/
	public static var scrollSpeed:Float = 0;
	/** How far from a note's time (ms) a press still counts. 166 = the original game. **/
	public static var hitWindow:Int = 166;

	/** Your HUD layout (Phase 3.9; null = the normal one). **/
	public static var hudLayout:Dynamic = null;
	/** Ignore mods' and songs' HUD files. **/
	public static var alwaysMyHud:Bool = false;
	/** Icon bop: "psych", "classic", "none", "custom". **/
	public static var iconBop:String = "psych";
	/** Custom bop: how much bigger (%), every how many beats, how fast it shrinks back (1-20), tilt (degrees). **/
	public static var bopSize:Int = 20;
	public static var bopEvery:Int = 1;
	public static var bopSpeed:Int = 9;
	public static var bopTilt:Int = 0;
	/** The mod folder the editors save into ("" = the mods folder itself). **/
	public static var workingMod:String = "";
	/** The song credit card at the start of songs. **/
	public static var songCard:Bool = true;

	static var FIELDS:Array<String> = [
		"showFPS", "playerSplashes", "flashingLights", "camZooms", "cameraOnNote", "lowEnd", "noteOffset", "downscroll", "middlescroll", "ghostTapping",
		"scrollSpeed", "hitWindow", "stationaryIcons", "modernHealthBar", "freeplayDialogue", "judgementCounter", "noteSkin", "alwaysMySkin",
		"recolorAllSkins", "noteColors", "colorPreset", "hudLayout", "alwaysMyHud", "iconBop", "bopSize", "bopEvery", "bopSpeed", "bopTilt", "songCard", "workingMod", "modcharts", "keyHints", "scrollMult", "playbackRate",
		"healthGain", "healthLoss", "instakill"
	];

	static var save:FlxSave;

	/** Every setting as JSON (for bug reports). **/
	public static function toJson():String
	{
		var o = {};
		for (f in FIELDS)
			Reflect.setField(o, f, Reflect.field(Settings, f));
		return haxe.Json.stringify(o, null, "  ");
	}

	public static function load():Void
	{
		save = new FlxSave();
		save.bind("settings", "ClaudeEngine");
		var d:Dynamic = save.data;
		for (f in FIELDS)
		{
			var v:Dynamic = Reflect.field(d, f);
			if (v != null)
				Reflect.setField(Settings, f, v);
		}
		apply();
	}

	public static function flush():Void
	{
		if (save == null)
			return;
		for (f in FIELDS)
			Reflect.setField(save.data, f, Reflect.field(Settings, f));
		save.flush();
		apply();
	}

	/** Push settings into the running game. **/
	public static function apply():Void
	{
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = showFPS;
	}

	/** Splashes are shown (off in low-end mode). **/
	public static inline function splashesOn():Bool
		return playerSplashes && !lowEnd;

	/** Camera zoom bumps are shown (off in low-end mode). **/
	public static inline function zoomsOn():Bool
		return camZooms && !lowEnd;
}
