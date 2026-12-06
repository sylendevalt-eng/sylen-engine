package;

import haxe.Json;

using StringTools;

/** One main menu button: which menu it opens and whether it is shown. **/
typedef MenuButton =
{
	var id:String;
	@:optional var hidden:Bool;
}

typedef MainMenuData =
{
	var buttons:Array<MenuButton>;
	/** Background picture (images/<name>.png). **/
	@:optional var background:String;
	/** Tint for the background ("" = none), e.g. "#FFD15E". **/
	@:optional var backgroundColor:String;
	/** The colour the background flashes when a button is picked. **/
	@:optional var flashColor:String;
	/** Bottom-left text. {engine} and {fnf} become the version numbers. **/
	@:optional var versionText:String;
}

/** One step of the title screen intro, on a beat of the music. **/
typedef IntroStep =
{
	var beat:Int;
	/** "show" (clear and show lines), "add" (add a line), "clear", "picture" (show the Newgrounds-style picture), "hidepicture", "end". **/
	var action:String;
	@:optional var text:String;
}

typedef TitleData =
{
	@:optional var logo:String;
	@:optional var logoX:Float;
	@:optional var logoY:Float;
	@:optional var logoScale:Float;
	/** Logo animation prefix in its sheet (a plain picture when the sheet has none). **/
	@:optional var logoAnim:String;
	/** Logo grows a little on every beat (for a plain picture). **/
	@:optional var logoBump:Bool;
	/** "gf" (the game's dancing GF), "own" (your picture or sheet) or "none". **/
	@:optional var dancer:String;
	@:optional var dancerImage:String;
	@:optional var dancerAnim:String;
	@:optional var dancerX:Float;
	@:optional var dancerY:Float;
	@:optional var dancerScale:Float;
	@:optional var enterImage:String;
	@:optional var enterX:Float;
	@:optional var enterY:Float;
	@:optional var backgroundColor:String;
	@:optional var background:String;
	@:optional var music:String;
	@:optional var bpm:Float;
	/** Picture shown by "picture" intro steps. **/
	@:optional var introPicture:String;
	@:optional var intro:Array<IntroStep>;
}

typedef CreditLine =
{
	var name:String;
	/** Empty for section titles. **/
	@:optional var icon:String;
	@:optional var role:String;
	@:optional var link:String;
	@:optional var color:String;
}

/** What happens when the player dies. **/
typedef GameOverStyle =
{
	/** The dying character (a character file with firstDeath / deathLoop / deathConfirm animations). **/
	var character:String;
	@:optional var deathSound:String;
	@:optional var loopMusic:String;
	@:optional var retrySound:String;
	@:optional var bpm:Float;
	@:optional var zoom:Float;
	/** Used for these songs (song folder names). **/
	@:optional var songs:Array<String>;
	/** Used when the player is one of these characters. **/
	@:optional var characters:Array<String>;
}

/**
	Settings for the menus, made with the Menus editor:
	data/mainmenu.json, data/titlescreen.json, data/credits.txt (Psych Engine format), data/gameover/<style>.json.
	A mod's file replaces the game's (credits from every mod are shown together).
**/
class MenuData
{
	public static var BUTTONS = ["story mode", "freeplay", "options", "credits"];

	public static function mainMenu():MainMenuData
	{
		var d:MainMenuData = read("data/mainmenu.json");
		if (d == null)
			d = {buttons: null};
		var list:Array<MenuButton> = [];
		if (d.buttons != null)
			for (b in d.buttons)
				if (b != null && BUTTONS.indexOf(b.id) >= 0 && list.filter(function(x) return x.id == b.id).length == 0)
					list.push(b);
		for (id in BUTTONS)
			if (list.filter(function(x) return x.id == id).length == 0)
				list.push({id: id});
		d.buttons = list;
		if (d.background == null || d.background == "")
			d.background = "menuBG";
		if (d.flashColor == null || d.flashColor == "")
			d.flashColor = "#FD719B";
		if (d.versionText == null)
			d.versionText = "SylenEngine v{engine}  (FNF v{fnf})";
		return d;
	}

	public static function defaultIntro():Array<IntroStep>
	{
		return [
			{beat: 1, action: "show", text: "ninjamuffin99\nphantomArcade\nkawaisprite\nevilsk8er"},
			{beat: 3, action: "add", text: "present"},
			{beat: 4, action: "clear"},
			{beat: 5, action: "show", text: "In association\nwith"},
			{beat: 7, action: "add", text: "newgrounds"},
			{beat: 7, action: "picture"},
			{beat: 8, action: "clear"},
			{beat: 8, action: "hidepicture"},
			{beat: 9, action: "show", text: "{random1}"},
			{beat: 11, action: "add", text: "{random2}"},
			{beat: 12, action: "clear"},
			{beat: 13, action: "add", text: "Friday"},
			{beat: 14, action: "add", text: "Night"},
			{beat: 15, action: "add", text: "Funkin"},
			{beat: 16, action: "end"}
		];
	}

	public static function title():TitleData
	{
		var d:TitleData = read("data/titlescreen.json");
		if (d == null)
			d = {};
		inline function str(v:String, def:String):String
			return v == null || v == "" ? def : v;
		inline function num(v:Null<Float>, def:Float):Float
			return v == null || Math.isNaN(v) ? def : v;
		d.logo = str(d.logo, "logoBumpin");
		d.logoAnim = d.logoAnim == null ? "logo bumpin" : d.logoAnim;
		d.logoX = num(d.logoX, -150);
		d.logoY = num(d.logoY, -100);
		d.logoScale = num(d.logoScale, 1);
		d.logoBump = d.logoBump == true;
		d.dancer = str(d.dancer, "gf");
		d.dancerImage = str(d.dancerImage, "gfDanceTitle");
		d.dancerAnim = d.dancerAnim == null ? "gfDance" : d.dancerAnim;
		d.dancerX = num(d.dancerX, 512);
		d.dancerY = num(d.dancerY, 50.4);
		d.dancerScale = num(d.dancerScale, 1);
		d.enterImage = str(d.enterImage, "titleEnter");
		d.enterX = num(d.enterX, 100);
		d.enterY = num(d.enterY, 576);
		d.backgroundColor = str(d.backgroundColor, "#000000");
		d.background = d.background == null ? "" : d.background;
		d.music = str(d.music, "freakyMenu");
		d.bpm = num(d.bpm, 102);
		d.introPicture = str(d.introPicture, "newgrounds_logo");
		if (d.intro == null || d.intro.length == 0)
			d.intro = defaultIntro();
		return d;
	}

	/** Lines of data/introText.txt: each is "first part--second part". **/
	public static function introLines():Array<Array<String>>
	{
		var raw = Paths.getText('data/introText.txt');
		var out:Array<Array<String>> = [];
		if (raw != null)
			for (l in raw.replace("\r", "").split("\n"))
				if (l.trim() != "")
					out.push(l.split("--"));
		if (out.length == 0)
			out.push(["", ""]);
		return out;
	}

	// ------------------------------------------------------------------ credits

	/** Psych format: "Name::icon::Description::Link::Colour" per line; a line with only a name is a section title. **/
	public static function parseCredits(raw:String):Array<CreditLine>
	{
		var out:Array<CreditLine> = [];
		if (raw == null)
			return out;
		for (l in raw.replace("\r", "").split("\n"))
		{
			if (l.trim() == "")
				continue;
			var p = l.split("::");
			if (p.length == 1)
				out.push({name: p[0].trim()});
			else
				out.push({
					name: p[0].trim(),
					icon: p.length > 1 ? p[1].trim() : "",
					role: p.length > 2 ? p[2].trim() : "",
					link: p.length > 3 ? p[3].trim() : "",
					color: p.length > 4 ? p[4].trim() : ""
				});
		}
		return out;
	}

	public static function creditsText(list:Array<CreditLine>):String
	{
		var lines = [];
		for (c in list)
		{
			if (isSection(c))
				lines.push(c.name);
			else
				lines.push([c.name, s(c.icon), s(c.role), s(c.link), s(c.color)].join("::"));
		}
		return lines.join("\n") + "\n";
	}

	static inline function s(v:String):String
		return v == null ? "" : v;

	public static function isSection(c:CreditLine):Bool
		return c.icon == null && c.role == null;

	/** Every enabled mod's credits (first), then the game's. **/
	public static function allCredits():Array<CreditLine>
	{
		var out:Array<CreditLine> = [];
		#if sys
		for (d in Paths.modDirs)
			if (sys.FileSystem.exists(d + "data/credits.txt"))
				out = out.concat(parseCredits(sys.io.File.getContent(d + "data/credits.txt")));
		#end
		var base = Paths.getText("assets/data/credits.txt");
		#if sys
		if (base == null && sys.FileSystem.exists("assets/data/credits.txt"))
			base = sys.io.File.getContent("assets/data/credits.txt");
		#end
		return out.concat(parseCredits(base));
	}

	// ------------------------------------------------------------------ game over

	public static var BUILT_IN_STYLES = ["default", "pixel"];

	public static function builtInStyle(name:String):GameOverStyle
	{
		return name == "pixel" ? {
			character: "bf-pixel-dead",
			deathSound: "fnf_loss_sfx-pixel",
			loopMusic: "gameOver-pixel",
			retrySound: "gameOverEnd-pixel",
			bpm: 100,
			zoom: 1
		} : {
			character: "bf",
			deathSound: "fnf_loss_sfx",
			loopMusic: "gameOver",
			retrySound: "gameOverEnd",
			bpm: 100,
			zoom: 1
		};
	}

	public static function styleNames():Array<String>
	{
		var out = BUILT_IN_STYLES.copy();
		#if sys
		var dirs = Paths.modDirs.concat(["assets/"]);
		for (d in dirs)
		{
			var dir = d + "data/gameover/";
			if (sys.FileSystem.exists(dir) && sys.FileSystem.isDirectory(dir))
				for (f in sys.FileSystem.readDirectory(dir))
					if (f.endsWith(".json") && out.indexOf(f.substr(0, f.length - 5)) < 0)
						out.push(f.substr(0, f.length - 5));
		}
		#end
		return out;
	}

	public static function style(name:String):GameOverStyle
	{
		var d:GameOverStyle = read("data/gameover/" + name + ".json");
		var base = builtInStyle(name);
		if (d == null)
			return base;
		if (d.character == null || d.character == "")
			d.character = base.character;
		if (d.deathSound == null)
			d.deathSound = base.deathSound;
		if (d.loopMusic == null)
			d.loopMusic = base.loopMusic;
		if (d.retrySound == null)
			d.retrySound = base.retrySound;
		if (d.bpm == null)
			d.bpm = 100;
		if (d.zoom == null)
			d.zoom = 1;
		return d;
	}

	/**
		The style for a death: a style listing the song, else one listing the player's character,
		else "pixel" on pixel stages, else "default". Psych chart fields (gameOverChar, gameOverSound,
		gameOverLoop, gameOverEnd) change single parts on top.
	**/
	public static function pickStyle(song:String, player:String, pixel:Bool, ?chart:Dynamic):GameOverStyle
	{
		var picked:GameOverStyle = null;
		song = song == null ? "" : Paths.formatSong(song);
		var names = styleNames();
		for (n in names)
		{
			var st = style(n);
			if (st.songs != null && st.songs.map(function(x) return Paths.formatSong(x)).indexOf(song) >= 0)
			{
				picked = st;
				break;
			}
		}
		if (picked == null)
			for (n in names)
			{
				var st = style(n);
				if (st.characters != null && st.characters.indexOf(player) >= 0)
				{
					picked = st;
					break;
				}
			}
		if (picked == null)
			picked = style(pixel ? "pixel" : "default");
		if (chart != null)
		{
			inline function f(k:String):String
			{
				var v:Dynamic = Reflect.field(chart, k);
				return v == null || Std.string(v).trim() == "" ? null : Std.string(v);
			}
			if (f("gameOverChar") != null)
				picked.character = f("gameOverChar");
			if (f("gameOverSound") != null)
				picked.deathSound = f("gameOverSound");
			if (f("gameOverLoop") != null)
				picked.loopMusic = f("gameOverLoop");
			if (f("gameOverEnd") != null)
				picked.retrySound = f("gameOverEnd");
		}
		return picked;
	}

	// ------------------------------------------------------------------ helpers

	static function read(key:String):Dynamic
	{
		var raw = Paths.getText(key);
		if (raw == null || raw.trim() == "")
			return null;
		try
		{
			return Json.parse(raw);
		}
		catch (e:Dynamic)
		{
			ModNotices.problem('$key has a mistake (' + ModNotices.why(e) + '): the normal menu is used');
			return null;
		}
	}

	public static function colorOf(v:String, def:Int):Int
	{
		if (v == null || v.trim() == "")
			return def;
		var c = flixel.util.FlxColor.fromString(v.trim().startsWith("#") || v.trim().startsWith("0x") ? v.trim() : "#" + v.trim());
		return c == null ? def : c;
	}
}
