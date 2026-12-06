package dialogue;

import haxe.Json;

using StringTools;

/**
	One line of dialogue. Same fields as Psych Engine's dialogue JSON:
	- portrait: who speaks (a portrait file in images/dialogue/<name>.json)
	- expression: which of that portrait's expressions to show
	- text: what they say (\n = new line)
	- boxState: "normal" or "angry"
	- speed: seconds per letter (0.04 = the original Week 6 speed)
	- sound: typing sound (a file in sounds/, blank = the box's usual sound)
**/
class DialogueLine
{
	public var portrait:String = "bf";
	public var expression:String = "talk";
	public var text:String = "";
	public var boxState:String = "normal";
	public var speed:Float = 0.04;
	public var sound:String = "";

	public function new() {}

	public function clone():DialogueLine
	{
		var l = new DialogueLine();
		l.portrait = portrait;
		l.expression = expression;
		l.text = text;
		l.boxState = boxState;
		l.speed = speed;
		l.sound = sound;
		return l;
	}
}

/**
	A song's dialogue. Saved as Psych Engine's dialogue JSON ({"dialogue": [lines]}) with two extra
	keys Psych ignores: "box" (the box style) and "music" (played during the dialogue).
**/
class DialogueFile
{
	/** Box styles: the three Week 6 pixel boxes and a normal (non-pixel) box. **/
	public static var BOXES:Array<String> = ["pixel", "pixel-angry", "pixel-evil", "normal"];

	public var lines:Array<DialogueLine> = [];
	public var box:String = "normal";
	/** Music during the dialogue (a file in music/), "" = none. **/
	public var music:String = "";
	/** Where it was read from ("" = new). **/
	public var path:String = "";
	/** Read from an original <song>Dialogue.txt (only the original box plays these as-is). **/
	public var fromTxt:Bool = false;

	public function new() {}

	public function clone():DialogueFile
	{
		var f = new DialogueFile();
		f.lines = [for (l in lines) l.clone()];
		f.box = box;
		f.music = music;
		f.path = path;
		f.fromTxt = fromTxt;
		return f;
	}

	public function toJsonText():String
	{
		var o:Dynamic = {
			dialogue: [
				for (l in lines)
					{
						portrait: l.portrait,
						expression: l.expression,
						text: l.text.replace("\\n", "\n"), // real line breaks, as Psych expects
						boxState: l.boxState,
						speed: l.speed,
						sound: l.sound
					}
			],
			box: box,
			music: music
		};
		return Json.stringify(o, null, "\t");
	}

	/** Psych dialogue JSON (extra keys optional). Throws a readable message when broken. **/
	public static function fromJsonText(raw:String):DialogueFile
	{
		var d:Dynamic;
		try
		{
			d = Json.parse(raw);
		}
		catch (e:Dynamic)
		{
			throw "The dialogue file isn't valid JSON (" + Std.string(e) + ")";
		}
		var arr:Array<Dynamic> = d == null || !Reflect.isObject(d) ? null : Reflect.field(d, "dialogue");
		if (arr == null || !Std.is(arr, Array))
			throw "The dialogue file has no \"dialogue\" list";
		var f = new DialogueFile();
		for (o in arr)
		{
			if (o == null || !Reflect.isObject(o) || Std.is(o, String) || Std.is(o, Array))
			{
				trace("Dialogue: skipped a line that isn't {portrait, text, ...}: " + o);
				continue;
			}
			var l = new DialogueLine();
			if (o.portrait != null)
				l.portrait = Std.string(o.portrait);
			if (o.expression != null)
				l.expression = Std.string(o.expression);
			if (o.text != null)
				l.text = Std.string(o.text);
			if (o.boxState != null)
				l.boxState = Std.string(o.boxState);
			var sp:Null<Float> = o.speed == null ? null : Std.parseFloat(Std.string(o.speed));
			if (sp != null && !Math.isNaN(sp) && sp > 0)
				l.speed = sp;
			if (o.sound != null)
				l.sound = Std.string(o.sound);
			f.lines.push(l);
		}
		if (d.box != null && BOXES.indexOf(Std.string(d.box)) >= 0)
			f.box = Std.string(d.box);
		if (d.music != null)
			f.music = Std.string(d.music);
		return f;
	}

	/**
		The base game's text format: one line each, ":dad:text" or ":bf:text". Becomes pixel-box
		lines with the Week 6 portraits (senpai-pixel / bf-pixel).
	**/
	public static function parseTxt(raw:String, songId:String):DialogueFile
	{
		var f = new DialogueFile();
		f.fromTxt = true;
		var id = songId.toLowerCase();
		f.box = id == "roses" ? "pixel-angry" : (id == "thorns" ? "pixel-evil" : "pixel");
		f.music = id == "senpai" ? "Lunchbox" : (id == "thorns" ? "LunchboxScary" : "");
		for (rawLine in raw.replace("\r", "").split("\n"))
		{
			var t = rawLine.trim();
			if (t == "")
				continue;
			var l = new DialogueLine();
			if (t.startsWith(":"))
			{
				var end = t.indexOf(":", 1);
				if (end > 0)
				{
					var who = t.substring(1, end).toLowerCase();
					l.portrait = who == "bf" ? "bf-pixel" : "senpai-pixel";
					t = t.substr(end + 1).trim();
				}
			}
			l.expression = "talk";
			l.text = t;
			l.speed = 0.04;
			f.lines.push(l);
		}
		return f;
	}

	/** Back to the base game's text format (only who speaks and the text are kept). **/
	public function toTxt():String
		return [for (l in lines) ":" + (l.portrait.startsWith("bf") ? "bf" : "dad") + ":" + l.text].join("\n");

	// ------------------------------------------------------------------
	// Finding a song's dialogue
	// ------------------------------------------------------------------

	/** data/<song>/dialogue.json (before the song) or dialogueEnd.json (after). **/
	public static inline function fileName(end:Bool):String
		return end ? "dialogueEnd.json" : "dialogue.json";

	/**
		The dialogue for a song, or null. JSON first (mods before the base game); for the start of a
		song, the original <song>Dialogue.txt when there is no JSON.
	**/
	public static function forSong(songId:String, end:Bool):DialogueFile
	{
		var id = Paths.formatSong(songId);
		var key = "data/" + id + "/" + fileName(end);
		var raw = Paths.getText(key);
		if (raw != null)
		{
			try
			{
				var f = fromJsonText(raw);
				f.path = Paths.resolve(key);
				return f.lines.length > 0 ? f : null;
			}
			catch (e:Dynamic)
			{
				ModNotices.problem(key + " can't be used (" + ModNotices.why(e) + "): the song starts without it");
				return null;
			}
		}
		if (!end)
		{
			var txtKey = "data/" + id + "/" + id + "Dialogue.txt";
			var txt = Paths.getText(txtKey);
			if (txt != null)
			{
				var f = parseTxt(txt, id);
				f.path = Paths.resolve(txtKey);
				return f.lines.length > 0 ? f : null;
			}
		}
		return null;
	}
}

typedef PortraitAnim =
{
	/** Expression name used by dialogue lines. **/
	var anim:String;
	/** Animation prefix in the sheet played while talking. **/
	var loop_name:String;
	var loop_offsets:Array<Int>;
	/** Animation prefix played when the line has finished typing. **/
	var idle_name:String;
	var idle_offsets:Array<Int>;
	/** SylenEngine: play the talking animation once and hold its last frame (Week 6 portraits). **/
	@:optional var once:Bool;
}

/**
	A dialogue portrait: images/dialogue/<name>.json, the same format as Psych Engine's dialogue
	characters. "image" is a spritesheet in images/dialogue/ (or a path from images/, like weeb/bfPortrait).
**/
class PortraitFile
{
	public static var POSITIONS:Array<String> = ["left", "center", "right"];

	public var name:String = "";
	public var image:String = "";
	public var dialogue_pos:String = "left";
	public var no_antialiasing:Bool = false;
	public var position:Array<Float> = [0, 0];
	public var scale:Float = 0.7;
	public var animations:Array<PortraitAnim> = [];

	public function new() {}

	public function clone():PortraitFile
		return fromJsonText(name, toJsonText());

	public function anim(expression:String):PortraitAnim
	{
		for (a in animations)
			if (a.anim == expression)
				return a;
		return animations.length > 0 ? animations[0] : null;
	}

	public function expressions():Array<String>
		return [for (a in animations) a.anim];

	public function toJsonText():String
	{
		return Json.stringify({
			image: image,
			dialogue_pos: dialogue_pos,
			no_antialiasing: no_antialiasing,
			position: position,
			scale: scale,
			animations: animations
		}, null, "\t");
	}

	public static function fromJsonText(name:String, raw:String):PortraitFile
	{
		var d:Dynamic = Json.parse(raw);
		var p = new PortraitFile();
		p.name = name;
		p.image = d.image == null ? "" : Std.string(d.image);
		if (d.dialogue_pos != null && POSITIONS.indexOf(Std.string(d.dialogue_pos)) >= 0)
			p.dialogue_pos = Std.string(d.dialogue_pos);
		p.no_antialiasing = d.no_antialiasing == true;
		if (d.position != null && d.position.length >= 2)
			p.position = [Std.parseFloat(Std.string(d.position[0])), Std.parseFloat(Std.string(d.position[1]))];
		if (d.scale != null)
		{
			var s = Std.parseFloat(Std.string(d.scale));
			if (!Math.isNaN(s) && s > 0)
				p.scale = s;
		}
		var arr:Array<Dynamic> = d.animations;
		if (arr != null && Std.is(arr, Array))
			for (a in arr)
				if (a != null && Reflect.isObject(a) && !Std.is(a, String))
					p.animations.push({
					anim: Std.string(a.anim),
					loop_name: a.loop_name == null ? "" : Std.string(a.loop_name),
					loop_offsets: offsets(a.loop_offsets),
					idle_name: a.idle_name == null ? "" : Std.string(a.idle_name),
					idle_offsets: offsets(a.idle_offsets),
					once: a.once == true
				});
		return p;
	}

	static function offsets(v:Dynamic):Array<Int>
	{
		if (v == null || v.length < 2)
			return [0, 0];
		return [Std.int(Std.parseFloat(Std.string(v[0]))), Std.int(Std.parseFloat(Std.string(v[1])))];
	}

	/** The dialogue editor's unsaved portraits: used instead of the files while editing. **/
	public static var overrides:Map<String, PortraitFile> = new Map();

	/** images/dialogue/<name>.json (mods first), or null. **/
	public static function load(name:String):PortraitFile
	{
		if (overrides.exists(name))
			return overrides.get(name);
		var raw = Paths.getText("images/dialogue/" + name + ".json");
		if (raw == null)
			return null;
		try
		{
			return fromJsonText(name, raw);
		}
		catch (e:Dynamic)
		{
			trace("Portrait " + name + ": " + e);
			return null;
		}
	}

	/** Sheet key for Paths.getSparrowAtlas: images/dialogue/<image>, or <image> from images/. **/
	public function sheetKey():String
	{
		if (Paths.exists("images/dialogue/" + image + ".png"))
			return "dialogue/" + image;
		return image;
	}
}
