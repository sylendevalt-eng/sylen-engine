package options;

import flixel.FlxG;
import flixel.util.FlxSave;

/**
	Player settings shared by the whole game (menus, gameplay, HUD).
	Every setting is a static field; `load()` runs at startup and `save()` after any change.
	To add a setting: add a field here, read/write it in load()/save(), and list it in OptionsState.
**/
class Settings
{
	public static var showFPS:Bool = true;
	public static var playerSplashes:Bool = true;

	/** Milliseconds notes arrive later (positive) or earlier (negative), to match your speakers/headphones. **/
	public static var noteOffset:Int = 0;

	static var save:FlxSave;

	public static function load():Void
	{
		save = new FlxSave();
		save.bind("settings", "ClaudeEngine");
		var d:Dynamic = save.data;
		if (d.showFPS != null)
			showFPS = d.showFPS;
		if (d.playerSplashes != null)
			playerSplashes = d.playerSplashes;
		if (d.noteOffset != null)
			noteOffset = d.noteOffset;
		apply();
	}

	public static function flush():Void
	{
		if (save == null)
			return;
		save.data.showFPS = showFPS;
		save.data.playerSplashes = playerSplashes;
		save.data.noteOffset = noteOffset;
		save.flush();
		apply();
	}

	/** Push settings into the running game. **/
	public static function apply():Void
	{
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = showFPS;
	}
}
