package;

import flixel.FlxG;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flixel.system.FlxAssets.FlxSoundAsset;
import openfl.display.BitmapData;
import openfl.media.Sound;
import openfl.utils.Assets;

using StringTools;

/**
	One place that knows where every file lives.

	Files are looked up by a "key" relative to the content root, for example
	`images/characters/BOYFRIEND.png` or `songs/bopeebo/Inst.ogg`.
	The search order is:
	  1. each enabled mod folder:  mods/<ModName>/<key>
	  2. the mods folder itself:   mods/<key>
	  3. the game's own files:     assets/<key>
	So a mod can replace any base file just by having the same path.

	Folder layout (same idea as Psych Engine):
	  characters/  character .json files
	  stages/      stage .json files
	  data/<song>/ charts (song.json, song-hard.json, events.json)
	  songs/<song>/Inst.ogg, Voices.ogg (or Voices-bf.ogg + Voices-dad.ogg)
	  images/      sprites; images/characters, images/icons, images/<stage folder>
	  music/, sounds/, fonts/
**/
class Paths
{
	public static inline var SOUND_EXT:String = ".ogg";

	/** Mod folders searched before the base game, in priority order (with trailing slash). **/
	public static var modDirs:Array<String> = [];

	static var diskSounds:Map<String, Sound> = new Map();

	/** Find mod folders. A folder in mods/ is a mod unless mods/modsList.txt marks it "Name|0". **/
	public static function refreshMods():Void
	{
		modDirs = [];
		#if sys
		if (!sys.FileSystem.exists("mods") || !sys.FileSystem.isDirectory("mods"))
			return;
		var disabled:Map<String, Bool> = new Map();
		var order:Array<String> = [];
		if (sys.FileSystem.exists("mods/modsList.txt"))
			for (line in sys.io.File.getContent("mods/modsList.txt").split("\n"))
			{
				var p = line.trim().split("|");
				if (p[0] == "")
					continue;
				order.push(p[0]);
				if (p.length > 1 && p[1].trim() == "0")
					disabled.set(p[0], true);
			}
		var found = [for (d in sys.FileSystem.readDirectory("mods")) if (sys.FileSystem.isDirectory("mods/" + d) && !isContentFolder(d)) d];
		found.sort(function(a, b)
		{
			var ia = order.indexOf(a), ib = order.indexOf(b);
			if (ia < 0)
				ia = 9999;
			if (ib < 0)
				ib = 9999;
			return ia != ib ? ia - ib : (a.toLowerCase() < b.toLowerCase() ? -1 : 1);
		});
		for (d in found)
			if (!disabled.exists(d))
				modDirs.push("mods/" + d + "/");
		modDirs.push("mods/");
		#end
	}

	/** Folders that belong to the shared mods/ root rather than being a mod themselves. **/
	public static function isContentFolder(name:String):Bool
		return ["characters", "stages", "data", "songs", "images", "music", "sounds", "fonts", "weeks", "scripts", "shaders", "videos", "custom_events",
			"custom_notetypes", "objects", "triggers"].indexOf(name.toLowerCase()) >= 0;

	// ------------------------------------------------------------------ saving (the final phase)

	/** The mod folder editors save into ("" = the mods folder itself). Set in the editor list ("Working on"). **/
	public static function workingMod():String
	{
		var m = options.Settings.workingMod;
		#if sys
		if (m != null && m != "" && !sys.FileSystem.exists("mods/" + m))
			return "";
		#end
		return m == null ? "" : m;
	}

	/** Where editors save: mods/<working mod>/ (or mods/). The game's own files are never changed. **/
	public static function saveRoot():String
	{
		var m = workingMod();
		return m == "" ? "mods/" : "mods/" + m + "/";
	}

	/** Where to save a file by key, e.g. savePath("stages/stage.json") -> mods/MyMod/stages/stage.json. **/
	public static inline function savePath(key:String):String
		return saveRoot() + key;

	/**
		Where to save a file that was opened from `path`: the same place when it is already in the working mod (or
		in a folder outside the game, picked with "Save as"), otherwise a copy in the working mod under `key`.
	**/
	public static function saveTarget(path:String, key:String):String
	{
		if (path != null)
		{
			path = path.replace("\\", "/");
			var inGame = path.startsWith("assets/") || path.startsWith("mods/");
			if (!inGame && path.indexOf("/assets/") < 0)
				return path;
			if (path.startsWith(saveRoot()) && (saveRoot() != "mods/" || !isInNamedMod(path)))
				return path;
		}
		return savePath(key);
	}

	static function isInNamedMod(path:String):Bool
	{
		var rest = path.substr(5);
		var slash = rest.indexOf("/");
		return slash > 0 && !isContentFolder(rest.substr(0, slash));
	}

	/** Make a new mod folder (enabled) and return its name. **/
	public static function createMod(name:String):String
	{
		#if sys
		name = name.trim();
		for (bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"])
			name = name.replace(bad, "");
		if (name == "" || isContentFolder(name))
			return null;
		if (!sys.FileSystem.exists("mods/" + name))
			sys.FileSystem.createDirectory("mods/" + name);
		var list = sys.FileSystem.exists("mods/modsList.txt") ? sys.io.File.getContent("mods/modsList.txt") : "";
		var has = false;
		for (line in list.split("\n"))
			if (line.trim().split("|")[0] == name)
				has = true;
		if (!has)
			sys.io.File.saveContent("mods/modsList.txt", (list.trim() == "" ? "" : list.trim() + "\n") + name + "|1\n");
		refreshMods();
		#end
		return name;
	}

	/** Is this mod folder turned off in mods/modsList.txt? **/
	public static function modDisabled(name:String):Bool
	{
		#if sys
		if (name == "" || !sys.FileSystem.exists("mods/modsList.txt"))
			return false;
		for (line in sys.io.File.getContent("mods/modsList.txt").split("\n"))
		{
			var p = line.trim().split("|");
			if (p[0] == name && p.length > 1 && p[1].trim() == "0")
				return true;
		}
		#end
		return false;
	}

	/** Full path of a file by key, or null if it doesn't exist anywhere. **/
	public static function resolve(key:String):String
	{
		key = key.replace("\\", "/");
		#if sys
		// Already a full path inside a mod folder
		if (key.startsWith("mods/") && sys.FileSystem.exists(key))
			return key;
		#end
		if (key.startsWith("assets/"))
			key = key.substr(7);
		#if sys
		for (d in modDirs)
			if (sys.FileSystem.exists(d + key))
				return d + key;
		#end
		var base = "assets/" + key;
		if (Assets.exists(base))
			return base;
		#if sys
		if (sys.FileSystem.exists(base))
			return base;
		#end
		return null;
	}

	public static inline function exists(key:String):Bool
		return resolve(key) != null;

	/** Path to use for a key even if it doesn't exist (for error messages and saving). **/
	public static function pathOf(key:String):String
	{
		var r = resolve(key);
		return r != null ? r : "assets/" + (key.startsWith("assets/") ? key.substr(7) : key);
	}

	/** Text file contents, or null. Accepts keys ("data/x.txt") or full "assets/..." paths. **/
	public static function getText(key:String):String
	{
		var p = resolve(key);
		if (p == null)
			return null;
		#if sys
		if (sys.FileSystem.exists(p))
			return sys.io.File.getContent(p);
		#end
		return Assets.getText(p);
	}

	// ------------------------------------------------------------------ images

	static function imageKey(key:String):String
	{
		if (key.startsWith("assets/images/"))
			key = key.substr(14);
		if (key.endsWith(".png"))
			key = key.substr(0, key.length - 4);
		return "images/" + key + ".png";
	}

	/** A picture for loadGraphic(). key is relative to images/, ".png" optional. **/
	public static function image(key:String):FlxGraphicAsset
	{
		var p = resolve(imageKey(key));
		if (p == null)
		{
			trace('Missing image: ' + imageKey(key));
			return "assets/" + imageKey(key);
		}
		if (Assets.exists(p, IMAGE))
			return p;
		return diskGraphic(p);
	}

	static function diskGraphic(p:String):FlxGraphic
	{
		var g = FlxG.bitmap.get(p);
		if (g != null)
			return g;
		#if sys
		var bmp = BitmapData.fromFile(p);
		if (bmp != null)
		{
			g = FlxG.bitmap.add(bmp, false, p);
			g.persist = false;
			return g;
		}
		#end
		return null;
	}

	/** Sparrow atlas (png + xml), the usual format for animated sprites. **/
	public static function getSparrowAtlas(key:String):FlxAtlasFrames
	{
		if (!exists(imageKey(key)))
			return null;
		var g = image(key);
		var xml = getText(imageKey(key).substr(0, imageKey(key).length - 4) + ".xml");
		if (xml == null)
			trace('Missing atlas xml for ' + key);
		return FlxAtlasFrames.fromSparrow(g, xml);
	}

	/** Sprite-sheet-packer atlas (png + txt), used by a few pixel sprites. **/
	public static function getPackerAtlas(key:String):FlxAtlasFrames
	{
		if (!exists(imageKey(key)))
			return null;
		var g = image(key);
		var txt = getText(imageKey(key).substr(0, imageKey(key).length - 4) + ".txt");
		return FlxAtlasFrames.fromSpriteSheetPacker(g, txt);
	}

	/**
		Any supported animation atlas, picked by which data file exists next to the picture:
		.xml (Sparrow / Adobe Animate "sprite sheet"), .txt (sprite sheet packer) or
		.json (TexturePacker / Aseprite "hash" or "array" export).
	**/
	public static function getAtlas(key:String):FlxAtlasFrames
	{
		var base = imageKey(key);
		base = base.substr(0, base.length - 4);
		if (exists(base + ".xml"))
			return getSparrowAtlas(key);
		if (exists(base + ".txt"))
			return getPackerAtlas(key);
		if (exists(base + ".json") && exists(imageKey(key)))
			return FlxAtlasFrames.fromTexturePackerJson(image(key), getText(base + ".json"));
		return getSparrowAtlas(key);
	}

	/** Which data format an atlas uses: "xml", "txt", "json" or "" if none. **/
	public static function atlasFormat(key:String):String
	{
		var base = imageKey(key);
		base = base.substr(0, base.length - 4);
		for (ext in ["xml", "txt", "json"])
			if (exists(base + "." + ext))
				return ext;
		return "";
	}

	// ------------------------------------------------------------------ audio

	static function audio(key:String):FlxSoundAsset
	{
		var p = resolve(key);
		if (p == null)
		{
			trace('Missing sound: ' + key);
			return "assets/" + key;
		}
		if (Assets.exists(p, SOUND) || Assets.exists(p, MUSIC))
			return p;
		#if sys
		var s = diskSounds.get(p);
		if (s == null)
		{
			s = Sound.fromFile(p);
			diskSounds.set(p, s);
		}
		return s;
		#else
		return p;
		#end
	}

	public static inline function sound(key:String):FlxSoundAsset
		return audio("sounds/" + key + SOUND_EXT);

	public static inline function music(key:String):FlxSoundAsset
		return audio("music/" + key + SOUND_EXT);

	/** Folder name of a song: lower case, spaces become dashes ("Satin Panties" → "satin-panties"). **/
	public static function formatSong(song:String):String
		return song.toLowerCase().trim().replace(" ", "-");

	public static function inst(song:String):FlxSoundAsset
		return audio("songs/" + formatSong(song) + "/Inst" + SOUND_EXT);

	/**
		Vocal files of a song. Separate tracks win over a single Voices file:
		Voices-bf / Voices-dad (also Voices-Player / Voices-Opponent).
		Returns owner 0 = player, 1 = opponent, -1 = both.
	**/
	public static function vocalFiles(song:String):Array<{path:String, owner:Int}>
	{
		var dir = "songs/" + formatSong(song) + "/";
		var out:Array<{path:String, owner:Int}> = [];
		for (pair in [["Voices-bf", "Voices-Player"], ["Voices-dad", "Voices-Opponent"]])
			for (name in pair)
			{
				var p = resolve(dir + name + SOUND_EXT);
				if (p != null)
				{
					out.push({path: p, owner: pair[0] == "Voices-bf" ? 0 : 1});
					break;
				}
			}
		if (out.length == 0)
		{
			var p = resolve(dir + "Voices" + SOUND_EXT);
			if (p != null)
				out.push({path: p, owner: -1});
		}
		return out;
	}

	public static function voices(song:String):FlxSoundAsset
	{
		var v = vocalFiles(song);
		return v.length > 0 ? audio(v[0].path) : null;
	}

	/** A sound asset for any resolved path (used for vocal files). **/
	public static inline function audioFile(path:String):FlxSoundAsset
		return audio(path);
}
