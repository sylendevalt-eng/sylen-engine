package;

import flixel.FlxGame;
import openfl.display.FPS;
import openfl.display.Sprite;

class Main extends Sprite
{
	/**
		The engine was called Claude Engine before it became SylenEngine: the first time SylenEngine starts,
		your old saves (settings, scores, keybinds, editor settings) are copied over. The old folder is kept.
	**/
	static function moveOldSaves():Void
	{
		#if sys
		try
		{
			var dir = lime.system.System.applicationStorageDirectory;
			if (dir == null)
				return;
			dir = StringTools.replace(dir, "\\", "/");
			var i = dir.lastIndexOf("SylenEngine");
			if (i < 0)
				return;
			var old = dir.substr(0, i) + "ClaudeEngine" + dir.substr(i + "SylenEngine".length);
			if (!sys.FileSystem.exists(old) || (sys.FileSystem.exists(dir) && sys.FileSystem.readDirectory(dir).length > 0))
				return;
			copyDir(old, dir);
			trace("Copied your saves from Claude Engine (" + old + ")");
		}
		catch (e:Dynamic)
			trace("Could not copy the old saves: " + e);
		#end
	}

	#if sys
	static function copyDir(from:String, to:String):Void
	{
		if (!sys.FileSystem.exists(to))
			sys.FileSystem.createDirectory(to);
		for (f in sys.FileSystem.readDirectory(from))
		{
			var a = from + "/" + f, b = to + "/" + f;
			if (sys.FileSystem.isDirectory(a))
				copyDir(a, b);
			else
				sys.io.File.copy(a, b);
		}
	}
	#end

	public static var fpsCounter:FPS;

	public function new()
	{
		super();
		moveOldSaves();
		BugReport.init();
		addChild(new FlxGame(0, 0, TitleState));

		#if !mobile
		fpsCounter = new FPS(10, 3, 0xFFFFFF);
		addChild(fpsCounter);
		#end
		addChild(new ModNotices());
		DevTools.init();
	}
}
