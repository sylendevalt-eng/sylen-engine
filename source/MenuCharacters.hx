package;

import flixel.FlxSprite;
import haxe.Json;

using StringTools;

/**
	Story menu characters (Psych Engine format): images/menucharacters/<name>.json
	  {"image": "Menu_Dad", "scale": 1, "position": [0, 0], "idle_anim": "...", "confirm_anim": "...", "flipX": false}
	"image" is looked up in images/menucharacters/, or used as an images/ key when it has a "/" in it
	(so a menu character can use a game character's own spritesheet, e.g. "characters/DADDY_DEAREST").
	The game's outlined characters (bf, gf, dad, spooky, pico, mom, parents-christmas, senpai) are built in.
**/
typedef MenuCharFile =
{
	var image:String;
	@:optional var scale:Null<Float>;
	@:optional var position:Array<Float>;
	var idle_anim:String;
	@:optional var confirm_anim:String;
	@:optional var flipX:Null<Bool>;
}

class MenuCharacters
{
	public static var BUILT_IN = ["bf", "gf", "dad", "spooky", "pico", "mom", "parents-christmas", "senpai"];

	public static function load(name:String):MenuCharFile
	{
		if (name == null || name == "")
			return null;
		var raw = Paths.getText('images/menucharacters/' + name + '.json');
		if (raw == null)
			return null;
		try
		{
			var d:MenuCharFile = Json.parse(chart.ChartIO.cleanJson(raw));
			if (d.image == null || d.idle_anim == null)
				return null;
			return d;
		}
		catch (e:Dynamic)
			return null;
	}

	public static function imageKey(d:MenuCharFile):String
		return d.image.indexOf("/") >= 0 ? d.image : 'menucharacters/' + d.image;

	/** Every menu character: built-in ones and images/menucharacters/*.json from the game and mods. **/
	public static function list():Array<String>
	{
		var out = BUILT_IN.copy();
		for (f in editors.AssetPicker.AssetLists.files("images/menucharacters", ".json"))
			if (out.indexOf(f.name) < 0)
				out.push(f.name);
		return out;
	}

	/** A sprite for a file-based menu character (null when the file or its picture is missing). **/
	public static function make(d:MenuCharFile):FlxSprite
	{
		var frames = NoteLayout.sheetFrames(imageKey(d));
		if (frames == null)
			return null;
		var spr = new FlxSprite();
		spr.frames = frames;
		spr.animation.addByPrefix('idle', d.idle_anim, 24);
		spr.animation.addByPrefix('confirm', d.confirm_anim != null && d.confirm_anim != "" ? d.confirm_anim : d.idle_anim, 24, false);
		spr.animation.play('idle');
		var k = d.scale != null ? d.scale : 1;
		if (k != 1)
			spr.setGraphicSize(Std.int(spr.width * k));
		spr.updateHitbox();
		spr.flipX = d.flipX == true;
		spr.antialiasing = true;
		return spr;
	}

	public static function save(name:String, d:MenuCharFile):String
	{
		#if sys
		var p = Paths.saveTarget(Paths.resolve('images/menucharacters/' + name + '.json'), 'images/menucharacters/' + name + '.json');
		var dir = haxe.io.Path.directory(p);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(p, Json.stringify(d, null, "\t"));
		return p;
		#else
		return null;
		#end
	}
}
