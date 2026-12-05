package;

import flixel.FlxG;
import haxe.CallStack;
import openfl.Lib;
import openfl.events.UncaughtErrorEvent;

using StringTools;

/**
	Finding bugs nobody has reported yet:
	- every message the game writes goes to logs/latest.log (the run before is kept as logs/previous.log);
	  warnings and errors also go to logs/warnings.log
	- a crash writes crashes/crash-<date>.txt (what happened, where, and what was going on) and says so
	  in a message box before the game closes
	- F10 ("Report a bug") makes bug-reports/report-<date>.zip: a screenshot, the logs, your settings and
	  what was playing, ready to send
**/
class BugReport
{
	static var started:Bool = false;
	static var lines:Array<String> = [];

	public static function init():Void
	{
		if (started)
			return;
		started = true;
		#if sys
		try
		{
			if (!sys.FileSystem.exists("logs"))
				sys.FileSystem.createDirectory("logs");
			if (sys.FileSystem.exists("logs/latest.log"))
				sys.io.File.copy("logs/latest.log", "logs/previous.log");
			sys.io.File.saveContent("logs/latest.log", "SylenEngine v" + CoolUtil.ENGINE_VERSION + " — started " + Date.now().toString() + "\n");
			sys.io.File.saveContent("logs/warnings.log", "");
		}
		catch (e:Dynamic) {}
		var old = haxe.Log.trace;
		haxe.Log.trace = function(v:Dynamic, ?infos:haxe.PosInfos)
		{
			old(v, infos);
			var msg = (infos != null ? infos.fileName + ":" + infos.lineNumber + ": " : "") + Std.string(v);
			write(msg);
		};
		#end
		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, function(e:UncaughtErrorEvent)
		{
			crash(Std.string(e.error), CallStack.exceptionStack(true));
		});
		#if cpp
		untyped __global__.__hxcpp_set_critical_error_handler(function(msg:Dynamic)
		{
			crash(Std.string(msg), CallStack.callStack());
			throw msg;
		});
		#end
	}

	static function write(msg:String):Void
	{
		lines.push(msg);
		if (lines.length > 400)
			lines.shift();
		#if sys
		try
		{
			var f = sys.io.File.append("logs/latest.log");
			f.writeString(msg + "\n");
			f.close();
			var low = msg.toLowerCase();
			if (low.indexOf("warn") >= 0 || low.indexOf("error") >= 0 || low.indexOf("fail") >= 0 || low.indexOf("could not") >= 0
				|| low.indexOf("missing") >= 0 || low.indexOf("not found") >= 0)
			{
				var w = sys.io.File.append("logs/warnings.log");
				w.writeString(DateTools.format(Date.now(), "%H:%M:%S") + "  " + msg + "\n");
				w.close();
			}
		}
		catch (e:Dynamic) {}
		#end
	}

	/** What was going on (screen, song, time, mod). **/
	public static function context():String
	{
		var out = [];
		out.push("Engine: SylenEngine v" + CoolUtil.ENGINE_VERSION);
		out.push("Screen: " + (FlxG.state != null ? Type.getClassName(Type.getClass(FlxG.state)) : "?"));
		if (PlayState.SONG != null)
		{
			out.push("Song: " + PlayState.SONG.song + " (" + (PlayState.difficultyName != null ? PlayState.difficultyName : "difficulty "
				+ PlayState.storyDifficulty) + ")" + (PlayState.isStoryMode ? ", story mode" : ""));
			out.push("Song time: " + Math.round(Conductor.songPosition) + " ms");
			out.push("Stage: " + PlayState.curStage + ", player " + PlayState.SONG.player1 + ", opponent " + PlayState.SONG.player2);
		}
		out.push("Mod being edited: " + (Paths.workingMod() == "" ? "(none)" : Paths.workingMod()));
		out.push("Mods on: " + Paths.modDirs.join(", "));
		out.push("Low-end mode: " + options.Settings.lowEnd + ", downscroll: " + options.Settings.downscroll + ", modcharts: " + options.Settings.modcharts);
		#if sys
		out.push("System: " + Sys.systemName());
		#end
		return out.join("\n");
	}

	static var crashing:Bool = false;

	static function crash(message:String, stack:Array<StackItem>):Void
	{
		if (crashing)
			return;
		crashing = true;
		var where = [];
		for (s in stack)
			switch (s)
			{
				case FilePos(_, file, line, _):
					where.push(file + " line " + line);
				case Method(cls, m):
					where.push(cls + "." + m);
				default:
			}
		var text = "SylenEngine crashed.\n\nWhat happened: " + message + "\n\nWhere:\n" + where.join("\n") + "\n\nWhat was going on:\n" + context()
			+ "\n\nLast messages:\n" + lines.slice(-40).join("\n") + "\n";
		var path = "crashes/crash-" + DateTools.format(Date.now(), "%Y-%m-%d_%H-%M-%S") + ".txt";
		#if sys
		try
		{
			if (!sys.FileSystem.exists("crashes"))
				sys.FileSystem.createDirectory("crashes");
			sys.io.File.saveContent(path, text);
		}
		catch (e:Dynamic) {}
		Sys.println(text);
		#end
		try
		{
			lime.app.Application.current.window.alert("The game crashed: " + message + "\n\nA report was saved to " + path
				+ "\nPlease send it with a description of what you were doing.", "SylenEngine crashed");
		}
		catch (e:Dynamic) {}
		#if sys
		Sys.exit(1);
		#end
	}

	/** F10: make a bug report zip. Returns its path (or null). **/
	public static function makeReport():String
	{
		#if sys
		try
		{
			var stamp = DateTools.format(Date.now(), "%Y-%m-%d_%H-%M-%S");
			if (!sys.FileSystem.exists("bug-reports"))
				sys.FileSystem.createDirectory("bug-reports");
			var entries = new List<haxe.zip.Entry>();
			function addFile(name:String, bytes:haxe.io.Bytes)
			{
				entries.add({
					fileName: name,
					fileSize: bytes.length,
					fileTime: Date.now(),
					compressed: false,
					dataSize: bytes.length,
					data: bytes,
					crc32: haxe.crypto.Crc32.make(bytes)
				});
			}
			// screenshot of the game as it is now
			try
			{
				var bmp = new openfl.display.BitmapData(Std.int(FlxG.stage.stageWidth), Std.int(FlxG.stage.stageHeight), false, 0);
				bmp.draw(FlxG.stage);
				var png:openfl.utils.ByteArray = bmp.encode(bmp.rect, new openfl.display.PNGEncoderOptions());
				addFile("screenshot.png", png);
			}
			catch (e:Dynamic) {}
			addFile("what-was-going-on.txt", haxe.io.Bytes.ofString(context() + "\n\nLast messages:\n" + lines.slice(-80).join("\n") + "\n"));
			for (f in ["logs/latest.log", "logs/warnings.log", "logs/previous.log"])
				if (sys.FileSystem.exists(f))
					addFile(f, sys.io.File.getBytes(f));
			addFile("settings.json", haxe.io.Bytes.ofString(options.Settings.toJson()));
			var path = "bug-reports/report-" + stamp + ".zip";
			var out = sys.io.File.write(path, true);
			new haxe.zip.Writer(out).write(entries);
			out.close();
			return path;
		}
		catch (e:Dynamic)
		{
			trace("Could not make the bug report: " + e);
		}
		#end
		return null;
	}
}
