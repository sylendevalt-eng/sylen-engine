package hud;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import haxe.Json;

using StringTools;

/**
	Song credit card (Phase 3.9): song name, artist, charter and an extra line, shown when a song starts.

	Song info: data/<song>/songinfo.json {"artist", "charter", "extra", "cardStyle"} (artist / charter from the
	chart file are used when there is no info file).
	Card styles: data/songcards/<name>.json; "Slide in", "Top banner" and "Centre fade" are built in.
**/
typedef SongInfo =
{
	@:optional var artist:String;
	@:optional var charter:String;
	@:optional var extra:String;
	@:optional var cardStyle:String;
}

typedef CardStyle =
{
	/** "slide" (a box sliding in from the left), "banner" (a strip at the top), "fade" (centred, fades). **/
	var kind:String;
	@:optional var bgColor:String;
	@:optional var textColor:String;
	@:optional var accentColor:String;
	@:optional var scale:Null<Float>;
	@:optional var x:Null<Float>;
	@:optional var y:Null<Float>;
	/** Seconds on screen (not counting coming in and going out). **/
	@:optional var time:Null<Float>;
	@:optional var builtIn:Null<Bool>;
	@:optional var file:String;
}

class SongCard extends FlxSpriteGroup
{
	public static var BUILT_IN = ["Slide in", "Top banner", "Centre fade"];
	public static var KINDS = ["slide", "banner", "fade"];
	public static var KIND_NAMES = ["Slide in from the left", "Top banner", "Centre fade"];

	public static function builtIn(name:String):CardStyle
	{
		return switch (name)
		{
			case "Slide in": {kind: "slide", bgColor: "#CC000000", textColor: "#FFFFFF", accentColor: "#FFD24A", builtIn: true};
			case "Top banner": {kind: "banner", bgColor: "#B0101018", textColor: "#FFFFFF", accentColor: "#7FD6FF", builtIn: true};
			case "Centre fade": {kind: "fade", bgColor: "#00000000", textColor: "#FFFFFF", accentColor: "#FFFFFF", builtIn: true};
			default: null;
		};
	}

	public static function style(name:String):CardStyle
	{
		if (name == null || name == "")
			return null;
		var raw = Paths.getText('data/songcards/' + name + '.json');
		if (raw != null)
		{
			try
			{
				var c:CardStyle = Json.parse(chart.ChartIO.cleanJson(raw));
				c.builtIn = false;
				c.file = Paths.resolve('data/songcards/' + name + '.json');
				if (c.kind == null)
					c.kind = "slide";
				return c;
			}
			catch (e:Dynamic) {}
		}
		return builtIn(name);
	}

	public static function styles():Array<String>
	{
		var out = BUILT_IN.copy();
		for (f in editors.AssetPicker.AssetLists.files("data/songcards", ".json"))
			if (out.indexOf(f.name) < 0)
				out.push(f.name);
		return out;
	}

	public static function infoPath(song:String):String
		return 'data/' + Paths.formatSong(song) + '/songinfo.json';

	/** A song's info (null fields when unknown). **/
	public static function info(song:String, ?chartArtist:String, ?chartCharter:String):SongInfo
	{
		var raw = Paths.getText(infoPath(song));
		var i:SongInfo = {};
		if (raw != null)
		{
			try
				i = Json.parse(chart.ChartIO.cleanJson(raw))
			catch (e:Dynamic) {}
		}
		if ((i.artist == null || i.artist == "") && chartArtist != null)
			i.artist = chartArtist;
		if ((i.charter == null || i.charter == "") && chartCharter != null)
			i.charter = chartCharter;
		return i;
	}

	public static function saveInfo(song:String, i:SongInfo):String
	{
		#if sys
		var src = Paths.resolve(infoPath(song));
		var p = src != null && src.startsWith("mods/") ? src : "mods/" + infoPath(song);
		var d:Dynamic = {};
		for (f in ["artist", "charter", "extra", "cardStyle"])
		{
			var v:Dynamic = Reflect.field(i, f);
			if (v != null && v != "")
				Reflect.setField(d, f, v);
		}
		var dir = haxe.io.Path.directory(p);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/songinfo"))
				sys.FileSystem.createDirectory("backups/songinfo");
			sys.io.File.copy(p, "backups/songinfo/" + Paths.formatSong(song) + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".json");
		}
		sys.io.File.saveContent(p, Json.stringify(d, null, "\t"));
		return p;
		#else
		return null;
		#end
	}

	public static function saveStyle(c:CardStyle, path:String):Void
	{
		#if sys
		var copy:Dynamic = Json.parse(Json.stringify(c));
		Reflect.deleteField(copy, "builtIn");
		Reflect.deleteField(copy, "file");
		var dir = haxe.io.Path.directory(path);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(path, Json.stringify(copy, null, "\t"));
		#end
	}

	// ------------------------------------------------------------------ the card

	var st:CardStyle;
	var shown:Float = 0;
	var phase:Int = 0;
	var restX:Float = 0;
	var restY:Float = 0;
	var simple:Bool;

	public var finished:Bool = false;

	/** simple = low-end mode: a fade instead of a slide. **/
	public function new(songName:String, i:SongInfo, st:CardStyle, simple:Bool = false)
	{
		super();
		this.st = st;
		this.simple = simple;
		scrollFactor.set();
		var k = st.scale != null ? st.scale : 1;
		var col = notes.NoteTypes.NoteTypes.colorOf;
		var lines:Array<{t:String, size:Int, c:FlxColor}> = [{t: songName, size: Std.int(34 * k), c: col(st.textColor, 0xFFFFFFFF)}];
		if (i.artist != null && i.artist != "")
			lines.push({t: "by " + i.artist, size: Std.int(22 * k), c: col(st.accentColor, 0xFFFFD24A)});
		if (i.charter != null && i.charter != "")
			lines.push({t: "Chart: " + i.charter, size: Std.int(17 * k), c: col(st.textColor, 0xFFFFFFFF)});
		if (i.extra != null && i.extra != "")
			lines.push({t: i.extra, size: Std.int(17 * k), c: col(st.textColor, 0xFFFFFFFF)});

		var align:FlxTextAlign = st.kind == "slide" ? LEFT : CENTER;
		var pad = 18 * k;
		var texts:Array<FlxText> = [];
		var w = 0.0, h = pad;
		for (l in lines)
		{
			var t = new FlxText(0, 0, 0, l.t, l.size);
			t.setFormat("assets/fonts/vcr.ttf", l.size, l.c, align, OUTLINE, FlxColor.BLACK);
			t.borderSize = Math.max(1, l.size / 14);
			texts.push(t);
			w = Math.max(w, t.width);
			h += t.height + 2;
		}
		h += pad - 2;
		var boxW = st.kind == "banner" ? FlxG.width : w + pad * 2 + (st.kind == "slide" ? 8 * k : 0);
		var bg = new FlxSprite().makeGraphic(Std.int(Math.max(4, boxW)), Std.int(h), FlxColor.WHITE);
		var bgc = col(st.bgColor, 0xCC000000);
		bg.color = bgc.to24Bit();
		bg.alpha = bgc.alphaFloat;
		add(bg);
		if (st.kind == "slide")
		{
			var bar = new FlxSprite().makeGraphic(Std.int(Math.max(2, 8 * k)), Std.int(h), FlxColor.WHITE);
			bar.color = col(st.accentColor, 0xFFFFD24A);
			bar.x = boxW - 8 * k;
			add(bar);
		}
		var y = pad;
		for (t in texts)
		{
			t.y = y;
			t.x = st.kind == "slide" ? pad : (boxW - t.width) / 2;
			add(t);
			y += t.height + 2;
		}
		var ox = st.x != null ? st.x : 0, oy = st.y != null ? st.y : 0;
		switch (st.kind)
		{
			case "banner":
				restX = 0;
				restY = 0;
			case "fade":
				restX = (FlxG.width - boxW) / 2;
				restY = FlxG.height * 0.3 - h / 2;
			default:
				restX = 0;
				restY = FlxG.height * 0.22;
		}
		restX += ox;
		restY += oy;
		// starting place
		if (simple || st.kind == "fade")
		{
			setPosition(restX, restY);
			alpha = 0;
		}
		else if (st.kind == "banner")
			setPosition(restX, restY - h - 10);
		else
			setPosition(restX - boxW - 20, restY);
		bringIn();
	}

	function bringIn():Void
	{
		var hold = st.time != null ? st.time : 2.5;
		var inT = 0.45, outT = 0.45;
		var out = function()
		{
			var done = function(_) finished = true;
			if (simple || st.kind == "fade")
				FlxTween.tween(this, {alpha: 0}, outT, {startDelay: hold, onComplete: done});
			else if (st.kind == "banner")
				FlxTween.tween(this, {y: restY - height - 10}, outT, {startDelay: hold, ease: FlxEase.quadIn, onComplete: done});
			else
				FlxTween.tween(this, {x: restX - width - 20}, outT, {startDelay: hold, ease: FlxEase.quadIn, onComplete: done});
		};
		if (simple || st.kind == "fade")
			FlxTween.tween(this, {alpha: 1}, inT, {onComplete: function(_) out()});
		else if (st.kind == "banner")
			FlxTween.tween(this, {y: restY}, inT, {ease: FlxEase.quadOut, onComplete: function(_) out()});
		else
			FlxTween.tween(this, {x: restX}, inT, {ease: FlxEase.backOut, onComplete: function(_) out()});
	}
}
