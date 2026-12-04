package;

import haxe.io.Bytes;
import haxe.zip.Entry;

using StringTools;

/**
	Stage 1.5 Phase 8: export one mod as a .zip that works when unpacked into another
	Claude Engine's mods/ folder.

	A mod folder (mods/<Name>/) is packed whole. Files its songs use that sit in the shared
	mods/ folder instead (characters, pictures, stages, audio…) are added too, so the zip is
	complete. Files that come with the game itself are left out. Choosing "mods (loose files)"
	packs everything in mods/ that isn't inside a mod folder, as a new mod.

	The zip goes to exports/<Name>.zip. Anything a song needs that can't be found anywhere is
	listed in the result so it can be fixed before sharing.
**/
class ModExport
{
	public static inline var LOOSE:String = "mods (loose files)";

	/** Mod folder names, plus LOOSE when mods/ has loose content. **/
	public static function listMods():Array<String>
	{
		var out:Array<String> = [];
		#if sys
		if (!sys.FileSystem.exists("mods"))
			return out;
		var loose = false;
		for (d in sys.FileSystem.readDirectory("mods"))
		{
			if (!sys.FileSystem.isDirectory("mods/" + d))
				continue;
			if (["characters", "stages", "data", "songs", "images", "music", "sounds", "weeks"].indexOf(d.toLowerCase()) >= 0)
			{
				if (hasFiles("mods/" + d))
					loose = true;
			}
			else
				out.push(d);
		}
		out.sort(function(a, b) return a.toLowerCase() < b.toLowerCase() ? -1 : 1);
		if (loose)
			out.push(LOOSE);
		#end
		return out;
	}

	static function hasFiles(dir:String):Bool
	{
		#if sys
		for (f in sys.FileSystem.readDirectory(dir))
		{
			var p = dir + "/" + f;
			if (sys.FileSystem.isDirectory(p))
			{
				if (hasFiles(p))
					return true;
			}
			else if (!f.toLowerCase().endsWith("readme.txt"))
				return true;
		}
		#end
		return false;
	}

	/** Export a mod. Returns {path of the zip, files packed, missing files}. **/
	public static function export(mod:String):{zip:String, count:Int, missing:Array<String>}
	{
		#if sys
		var root = mod == LOOSE ? "mods/" : "mods/" + mod + "/";
		var name = mod == LOOSE ? "my-mod" : mod;
		var files:Map<String, String> = new Map(); // path in zip -> file on disk
		var missing:Array<String> = [];

		// 1. Everything in the mod (loose: the content folders of mods/)
		function addDir(diskDir:String, zipDir:String)
		{
			for (f in sys.FileSystem.readDirectory(diskDir))
			{
				var dp = diskDir + f;
				if (sys.FileSystem.isDirectory(dp))
				{
					if (mod == LOOSE && zipDir == "" && ["characters", "stages", "data", "songs", "images", "music", "sounds", "weeks", "fonts", "videos"]
						.indexOf(f.toLowerCase()) < 0)
						continue; // a mod folder of its own
					addDir(dp + "/", zipDir + f + "/");
				}
				else if (!(mod == LOOSE && zipDir == "" && f == "modsList.txt"))
					files.set(zipDir + f, dp);
			}
		}
		addDir(root, "");

		// 2. Files the mod's songs need that live in the shared mods/ folder
		function need(key:String, what:String)
		{
			if (files.exists(key))
				return;
			if (mod != LOOSE && sys.FileSystem.exists("mods/" + key))
			{
				files.set(key, "mods/" + key);
				return;
			}
			if (sys.FileSystem.exists("assets/" + key) || openfl.utils.Assets.exists("assets/" + key))
				return; // comes with the game
			for (d in Paths.modDirs)
				if (sys.FileSystem.exists(d + key))
				{
					files.set(key, d + key); // borrowed from another mod: include it
					return;
				}
			if (missing.indexOf(what) < 0)
				missing.push(what);
		}
		function needCharacter(c:String)
		{
			if (c == null || c == "")
				return;
			need('characters/$c.json', 'character "$c" (characters/$c.json)');
			var raw = readAny('characters/$c.json', root);
			if (raw == null)
				return;
			try
			{
				var d:Dynamic = haxe.Json.parse(raw);
				var img:String = d.image;
				if (img != null)
				{
					need('images/$img.png', 'picture images/$img.png (character "$c")');
					for (ext in [".xml", ".txt", ".json"])
						if (existsAny('images/$img$ext', root))
							need('images/$img$ext', "");
				}
				var icon:String = d.healthicon;
				if (icon != null && existsAny('images/icons/icon-$icon.png', root))
					need('images/icons/icon-$icon.png', "");
			}
			catch (e:Dynamic) {}
		}

		var charts = [for (k in files.keys()) if (k.startsWith("data/") && k.endsWith(".json") && !k.endsWith(".claude.json") && !k.endsWith("events.json") && !k.endsWith("songinfo.json") && !k.endsWith("hud.json")) k];
		for (k in charts)
		{
			try
			{
				var c = chart.ChartIO.parse(sys.io.File.getContent(files.get(k)), files.get(k));
				needCharacter(c.meta.player1);
				needCharacter(c.meta.player2);
				needCharacter(c.meta.gfVersion);
				if (c.meta.stage != null && c.meta.stage != "")
				{
					need('stages/${c.meta.stage}.json', 'stage "${c.meta.stage}"');
					var sraw = readAny('stages/${c.meta.stage}.json', root);
					if (sraw != null)
						try
						{
							var sd:Dynamic = haxe.Json.parse(sraw);
							var objs:Array<Dynamic> = sd.objects;
							if (objs != null)
								for (o in objs)
									if (o.image != null)
									{
										need('images/${o.image}.png', 'picture images/${o.image}.png (stage "${c.meta.stage}")');
										if (existsAny('images/${o.image}.xml', root))
											need('images/${o.image}.xml', "");
									}
						}
						catch (e:Dynamic) {}
				}
				var song = Paths.formatSong(c.meta.song);
				need('songs/$song/Inst.ogg', 'instrumental songs/$song/Inst.ogg');
				for (v in ["Voices.ogg", "Voices-Player.ogg", "Voices-Opponent.ogg", "Voices-bf.ogg", "Voices-dad.ogg"])
					if (existsAny('songs/$song/$v', root))
						need('songs/$song/$v', "");
			}
			catch (e:Dynamic)
			{
				missing.push('chart $k can\'t be read');
			}
		}
		missing = missing.filter(function(m) return m != "");

		// 3. Write the zip
		if (!sys.FileSystem.exists("exports"))
			sys.FileSystem.createDirectory("exports");
		var zipPath = "exports/" + name + ".zip";
		var entries = new haxe.ds.List<Entry>();
		var keys = [for (k in files.keys()) k];
		keys.sort(function(a, b) return a < b ? -1 : 1);
		for (k in keys)
		{
			var data = sys.io.File.getBytes(files.get(k));
			var e:Entry = {
				fileName: name + "/" + k,
				fileSize: data.length,
				fileTime: Date.now(),
				compressed: false,
				dataSize: data.length,
				data: data,
				crc32: haxe.crypto.Crc32.make(data)
			};
			if (!k.toLowerCase().endsWith(".ogg") && !k.toLowerCase().endsWith(".png"))
				haxe.zip.Tools.compress(e, 6); // text compresses well; audio and pictures already are
			entries.add(e);
		}
		var out = sys.io.File.write(zipPath, true);
		new haxe.zip.Writer(out).write(entries);
		out.close();
		return {zip: zipPath, count: keys.length, missing: missing};
		#else
		return {zip: null, count: 0, missing: ["Export needs the desktop version"]};
		#end
	}

	static function existsAny(key:String, root:String):Bool
	{
		#if sys
		if (sys.FileSystem.exists(root + key) || sys.FileSystem.exists("mods/" + key))
			return true;
		for (d in Paths.modDirs)
			if (sys.FileSystem.exists(d + key))
				return true;
		#end
		return false;
	}

	static function readAny(key:String, root:String):String
	{
		#if sys
		for (p in [root + key, "mods/" + key].concat([for (d in Paths.modDirs) d + key]).concat(["assets/" + key]))
			if (sys.FileSystem.exists(p))
				return sys.io.File.getContent(p);
		#end
		return null;
	}
}
