package;

import haxe.Json;

using StringTools;

typedef WeekSong =
{
	var name:String;
	var icon:String;
	var color:Int;
	/** Week file name (e.g. "week1") **/
	var week:String;
	/** Mod folder name, "" for the base game. **/
	var mod:String;
	var difficulties:Array<String>;
}

/**
	Psych Engine-style week files (`weeks/<name>.json`) from the game and every mod.
	Order: the game's weeks (by `weeks/weekList.txt`), then each mod's weeks (its weekList.txt,
	or alphabetical). A mod week with the same file name as a game week replaces it.

	Fields used: songs ([name, icon, [r, g, b]]), weekName, storyName, weekCharacters,
	difficulties ("Easy, Normal, Hard"), hideFreeplay, hideStoryMode.
**/
class WeekData
{
	public static var DEFAULT_DIFFS:Array<String> = ["Easy", "Normal", "Hard"];

	public var file:String;
	public var mod:String;
	public var data:Dynamic;

	public function new(file:String, mod:String, data:Dynamic)
	{
		this.file = file;
		this.mod = mod;
		this.data = data;
	}

	public function difficulties():Array<String>
	{
		var d:String = Reflect.field(data, "difficulties");
		if (d == null || d.trim() == "")
			return DEFAULT_DIFFS.copy();
		var list = [for (p in d.split(",")) if (p.trim() != "") p.trim()];
		return list.length > 0 ? list : DEFAULT_DIFFS.copy();
	}

	public function songs():Array<WeekSong>
	{
		var out:Array<WeekSong> = [];
		var list:Array<Dynamic> = Reflect.field(data, "songs");
		if (list == null)
			return out;
		for (s in list)
		{
			if (!Std.is(s, Array))
				continue;
			var a:Array<Dynamic> = s;
			var c:Int = 0xFF9271FD;
			if (a.length > 2 && Std.is(a[2], Array))
			{
				var rgb:Array<Dynamic> = a[2];
				if (rgb.length >= 3)
					c = flixel.util.FlxColor.fromRGB(Std.int(rgb[0]), Std.int(rgb[1]), Std.int(rgb[2]));
			}
			out.push({
				name: Std.string(a[0]),
				icon: a.length > 1 && a[1] != null ? Std.string(a[1]) : "face",
				color: c,
				week: file,
				mod: mod,
				difficulties: difficulties()
			});
		}
		return out;
	}

	/** Locked: not "startUnlocked" and the week before it (weekBefore) is not beaten yet. **/
	public function locked():Bool
	{
		if (Reflect.field(data, "startUnlocked") != false)
			return false;
		var before:Dynamic = Reflect.field(data, "weekBefore");
		return before == null || before == "" || !isDone(Std.string(before));
	}

	public static function isDone(file:String):Bool
	{
		var done:Dynamic = flixel.FlxG.save.data.weeksDone;
		return done != null && Reflect.field(done, file) == true;
	}

	public static function markDone(file:String):Void
	{
		var done:Dynamic = flixel.FlxG.save.data.weeksDone;
		if (done == null)
			done = {};
		Reflect.setField(done, file, true);
		flixel.FlxG.save.data.weeksDone = done;
		flixel.FlxG.save.flush();
	}

	public inline function hiddenInFreeplay():Bool
		return Reflect.field(data, "hideFreeplay") == true;

	/** All weeks in menu order. **/
	public static function load():Array<WeekData>
	{
		var weeks:Array<WeekData> = [];
		var byFile:Map<String, Int> = new Map();
		function addFrom(dir:String, mod:String)
		{
			var names = listWeeks(dir);
			for (n in names)
			{
				var raw = readText(dir + n + ".json");
				if (raw == null)
					continue;
				var d:Dynamic;
				try
				{
					d = Json.parse(chart.ChartIO.cleanJson(raw));
				}
				catch (e:Dynamic)
				{
					ModNotices.problem('Week file $n.json has a mistake (' + ModNotices.why(e) + '): it is not in the menus');
					continue;
				}
				var w = new WeekData(n, mod, d);
				if (byFile.exists(n))
					weeks[byFile.get(n)] = w;
				else
				{
					byFile.set(n, weeks.length);
					weeks.push(w);
				}
			}
		}
		addFrom("assets/weeks/", "");
		// Mods: lowest priority first, so higher-priority mods replace their weeks
		var dirs = Paths.modDirs.copy();
		dirs.reverse();
		for (d in dirs)
		{
			var mod = d == "mods/" ? "" : d.substr(5, d.length - 6);
			addFrom(d + "weeks/", mod == "" ? "mods" : mod);
		}
		return weeks;
	}

	/** Week file names in a folder: its weekList.txt order first, then any others alphabetically. **/
	static function listWeeks(dir:String):Array<String>
	{
		var out:Array<String> = [];
		var listRaw = readText(dir + "weekList.txt");
		if (listRaw != null)
			for (l in listRaw.split("\n"))
				if (l.trim() != "" && readText(dir + l.trim() + ".json") != null)
					out.push(l.trim());
		#if sys
		if (sys.FileSystem.exists(dir) && sys.FileSystem.isDirectory(dir))
		{
			var others = [
				for (f in sys.FileSystem.readDirectory(dir))
					if (f.toLowerCase().endsWith(".json") && out.indexOf(f.substr(0, f.length - 5)) < 0) f.substr(0, f.length - 5)
			];
			others.sort(function(a, b) return a.toLowerCase() < b.toLowerCase() ? -1 : 1);
			out = out.concat(others);
		}
		#end
		return out;
	}

	static function readText(path:String):String
	{
		#if sys
		if (sys.FileSystem.exists(path))
			return sys.io.File.getContent(path);
		#end
		if (lime.utils.Assets.exists(path))
			return lime.utils.Assets.getText(path);
		return null;
	}

	/** Chart file name for a song and difficulty: "bopeebo" (Normal), "bopeebo-hard"… **/
	public static function chartName(song:String, diff:String):String
	{
		var s = Paths.formatSong(song);
		return diff.toLowerCase() == "normal" ? s : s + "-" + Paths.formatSong(diff);
	}
}
