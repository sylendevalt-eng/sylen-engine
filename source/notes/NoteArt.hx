package notes;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.util.FlxColor;
import haxe.Json;
import openfl.display.BitmapData;
import openfl.geom.Point;
import openfl.geom.Rectangle;

using StringTools;

/**
	Note looks (Phase 3.6): note skins, your note colours and the pictures made from them.

	Every note picture the game uses (strums, notes, holds, the chart editor's notes) comes from
	`NoteArt.frames(keys)` (or `pixelArrows` / `pixelEnds` on pixel stages). Those are built once per key
	count, skin and set of colours and then reused, so colours cost nothing while playing. Animation names
	in the built pictures are the same for every skin: "L<lane> static", "L<lane> press", "L<lane> confirm",
	"L<lane> note", "L<lane> hold", "L<lane> end".
**/
typedef NoteSkinData =
{
	var name:String;
	/** Sparrow sheet (images/ key) with the 4 directions; null = the pixel skin. **/
	@:optional var image:String;
	/** The skin is pixel-style everywhere (like Week 6). **/
	@:optional var pixel:Bool;
	/** The art is drawn in the normal FNF colours, so your note colours apply to it (like the default skin). **/
	@:optional var recolor:Bool;
	/** Pixel version for pixel stages: 4 columns x 5 rows of 17 px (static, note, pressed, confirm 1, confirm 2). **/
	@:optional var pixelImage:String;
	/** Pixel holds: 4 columns x 2 rows of 7 x 6 px (hold, end). **/
	@:optional var pixelEnds:String;
	/** Splash picture (images/ key, same anim names as noteSplashes). **/
	@:optional var splash:String;
	/** Size compared to the default arrows (1 = same). **/
	@:optional var scale:Float;
	/** Per direction (left, down, up, right, space): {static, press, confirm, note, hold, end} animation names. **/
	@:optional var anims:Dynamic;
	/** Extra offsets per part: {static: [x, y], press: [x, y], confirm: [x, y], note: [x, y]}. **/
	@:optional var offsets:Dynamic;
}

class NoteSkins
{
	public static var BUILTIN:Array<String> = ["default", "pixel", "circles", "bars"];
	static var DIRS:Array<String> = ["left", "down", "up", "right", "space"];

	/** Skin being edited in the Note Skin Editor (shown instead of the chosen one while set). **/
	public static var previewSkin:NoteSkinData = null;

	/** The song's own skin (Psych "arrowSkin"), set when a song or the chart editor opens. **/
	public static var songSkin:String = null;
	public static var songSplash:String = null;

	static var cache:Map<String, NoteSkinData> = new Map();

	public static function clearCache():Void
		cache = new Map();

	/** A skin by name: built-in, images/noteskins/<name>.json, or any Psych note sheet (images/<name>.png). **/
	public static function load(name:String):NoteSkinData
	{
		if (name == null || name.trim() == "" || name == "NOTE_assets" || name == "normal")
			name = "default";
		var c = cache.get(name);
		if (c != null)
			return c;
		var s:NoteSkinData = null;
		if (name == "default")
			s = {name: "default", image: "NOTE_assets"};
		else if (name == "pixel")
			s = {name: "pixel", pixel: true};
		else
		{
			var raw = Paths.getText('images/noteskins/' + name + '.json');
			if (raw != null)
			{
				try
				{
					s = cast Json.parse(chart.ChartIO.cleanJson(raw));
					s.name = name;
				}
				catch (e:Dynamic)
				{
					ModNotices.problem('Note skin $name.json has a mistake (' + ModNotices.why(e) + ')');
				}
			}
			if (s == null && Paths.exists('images/' + name + '.png'))
				s = {name: name, image: name}; // a Psych skin: a sheet with the usual names
			if (s == null && Paths.exists('images/noteskins/' + name + '.png'))
				s = {name: name, image: 'noteskins/' + name};
		}
		if (s == null)
			s = {name: "default", image: "NOTE_assets"};
		cache.set(name, s);
		return s;
	}

	/** Skins to choose from: the built-in ones and every images/noteskins/*.json (base game and mods). **/
	public static function list():Array<String>
	{
		var out = BUILTIN.copy();
		#if sys
		for (dir in ["assets/images/noteskins/"].concat([for (d in Paths.modDirs) d + "images/noteskins/"]))
			if (sys.FileSystem.exists(dir))
				for (f in sys.FileSystem.readDirectory(dir))
					if (f.toLowerCase().endsWith(".json"))
					{
						var n = f.substr(0, f.length - 5);
						if (out.indexOf(n) < 0)
							out.push(n);
					}
		#end
		return out;
	}

	/** The skin in use: the song's own unless "Always use my skin" is on or it has none. **/
	public static function current():NoteSkinData
	{
		if (previewSkin != null)
			return previewSkin;
		var useSong = songSkin != null && songSkin.trim() != "" && songSkin != "NOTE_assets" && !options.Settings.alwaysMySkin;
		return load(useSong ? songSkin : options.Settings.noteSkin);
	}

	public static inline function isDefault(s:NoteSkinData):Bool
		return s.name == "default" || s.image == "NOTE_assets";

	/** Notes are drawn pixel-style (pixel stages, or the pixel skin). **/
	public static function usePixel():Bool
		return PlayState.isPixelStage || current().pixel == true;

	/** Your colours apply to this skin's arrows (always for the default / pixel skins). **/
	public static function recolors(s:NoteSkinData):Bool
		return isDefault(s) || s.pixel == true || s.recolor == true || options.Settings.recolorAllSkins;

	public static function scale(s:NoteSkinData):Float
		return s.scale != null && s.scale > 0 ? s.scale : 1;

	/** Extra offset for a part ("static", "press", "confirm", "note"), or null. **/
	public static function offset(s:NoteSkinData, part:String):Array<Float>
	{
		if (s.offsets == null)
			return null;
		var o:Array<Float> = Reflect.field(s.offsets, part);
		return o != null && o.length >= 2 ? o : null;
	}

	/** Animation names of one direction (0 left … 3 right, 4 space) in a skin's sheet. **/
	public static function partNames(s:NoteSkinData, dir:Int):Dynamic
	{
		var d = DIRS[dir];
		var custom:Dynamic = s.anims != null ? Reflect.field(s.anims, d) : null;
		if (dir == 4 && custom == null)
			return null; // no middle note in this skin: the Up arrow is used
		var colour = ["purple", "blue", "green", "red", "white"][dir];
		var def = {
			"static": "arrow" + d.toUpperCase(),
			press: d + " press",
			confirm: d + " confirm",
			note: colour + "0",
			hold: colour + " hold piece",
			end: dir == 0 ? "pruple end hold" : colour + " hold end"
		};
		if (custom != null)
			for (k in Reflect.fields(custom))
				if (Reflect.field(custom, k) != null && Std.string(Reflect.field(custom, k)) != "")
					Reflect.setField(def, k, Reflect.field(custom, k));
		return def;
	}
}

/** Your note colours, colourblind presets. **/
class NoteColors
{
	public static var LETTERS:String = "ABCDEFGHI";

	/** The original colour of each lane letter (the art's own colours). **/
	public static inline function original(letter:String):FlxColor
		return NoteLayout.LETTER_COLORS.get(letter);

	static function data():Dynamic
	{
		var d:Dynamic = options.Settings.noteColors;
		if (d == null)
		{
			d = {letters: [for (i in 0...9) null], lanes: {}};
			options.Settings.noteColors = d;
		}
		if (d.letters == null)
			d.letters = [for (i in 0...9) null];
		if (d.lanes == null)
			d.lanes = {};
		return d;
	}

	/** Colour of a lane: its own (set for this key count), else its direction's, else the original. **/
	public static function color(keys:Int, lane:Int):FlxColor
	{
		var d = data();
		var own:Dynamic = Reflect.field(d.lanes, keys + ":" + lane);
		if (own != null)
			return Std.int(own);
		var l = NoteLayout.letter(keys, lane);
		var v:Dynamic = (d.letters : Array<Dynamic>)[LETTERS.indexOf(l)];
		return v != null ? Std.int(v) : original(l);
	}

	/** The lane has its own colour (not linked to its direction any more). **/
	public static function isSeparate(keys:Int, lane:Int):Bool
		return Reflect.field(data().lanes, keys + ":" + lane) != null;

	/** Set a direction's colour (every key count follows unless a lane was set separately). **/
	public static function setLetter(letter:String, c:FlxColor):Void
		(data().letters : Array<Dynamic>)[LETTERS.indexOf(letter)] = c == original(letter) ? null : (c : Int);

	public static function setLane(keys:Int, lane:Int, c:FlxColor):Void
		Reflect.setField(data().lanes, keys + ":" + lane, (c : Int));

	/** Back to the original colour (and linked to its direction again). **/
	public static function resetLane(keys:Int, lane:Int):Void
	{
		var d = data();
		Reflect.deleteField(d.lanes, keys + ":" + lane);
		(d.letters : Array<Dynamic>)[LETTERS.indexOf(NoteLayout.letter(keys, lane))] = null;
	}

	public static function resetAll():Void
		options.Settings.noteColors = {letters: [for (i in 0...9) null], lanes: {}};

	/** Colours of every lane of a key count, as text (for caching built pictures). **/
	public static function signature(keys:Int):String
		return [for (l in 0...keys) StringTools.hex(color(keys, l), 8)].join(",");

	/** Presets: colours for lanes A-I (left, down, up, right, middle, then the second set). **/
	public static var PRESETS:Array<{name:String, colors:Array<Int>}> = [
		{name: "Default", colors: null},
		// Okabe-Ito colours: told apart with red-blind and green-blind eyes
		{name: "Protanopia", colors: [0xFFE69F00, 0xFF56B4E9, 0xFFF0E442, 0xFF0072B2, 0xFFEEEEEE, 0xFFB07000, 0xFF2F86B8, 0xFFB8AD2A, 0xFF00447A]},
		{name: "Deuteranopia", colors: [0xFFCC79A7, 0xFF56B4E9, 0xFFF0E442, 0xFFD55E00, 0xFFEEEEEE, 0xFF9C4C7E, 0xFF2F86B8, 0xFFB8AD2A, 0xFF9C4400]},
		// Blue-yellow blindness: magenta, teal, red, dark grey
		{name: "Tritanopia", colors: [0xFFE6007E, 0xFF00A0B0, 0xFFFF2020, 0xFF505050, 0xFFEEEEEE, 0xFFA8005C, 0xFF00707C, 0xFFB01010, 0xFF2E2E2E]},
		{name: "High contrast", colors: [0xFFFF00FF, 0xFF00E5FF, 0xFFFFFF00, 0xFFFF2A00, 0xFFFFFFFF, 0xFFB000B0, 0xFF0090A0, 0xFFB0B000, 0xFFA01A00]},
		// Greys told apart by brightness
		{name: "Monochrome", colors: [0xFF5A5A5A, 0xFFA8A8A8, 0xFFFFFFFF, 0xFF7E7E7E, 0xFFD0D0D0, 0xFF3C3C3C, 0xFF8C8C8C, 0xFFE4E4E4, 0xFF646464]}
	];

	public static function applyPreset(name:String):Void
	{
		for (p in PRESETS)
			if (p.name == name)
			{
				resetAll();
				if (p.colors != null)
					for (i in 0...9)
						setLetter(LETTERS.charAt(i), p.colors[i]);
				options.Settings.colorPreset = name;
				NoteArt.clearCache();
				return;
			}
	}
}

/** The pictures built from a skin and your colours. **/
class NoteArt
{
	static var cache:Map<String, FlxAtlasFrames> = new Map();
	static var pixelCache:Map<String, FlxGraphic> = new Map();
	public static var PARTS:Array<String> = ["static", "press", "confirm", "note", "hold", "end"];
	/** Bumped when a skin is edited, so pictures are built again. **/
	public static var version:Int = 0;

	public static function clearCache():Void
	{
		for (f in cache)
			if (f != null && f.parent != null && f.parent.useCount <= 0)
			{
				f.parent.persist = false;
				f.parent.destroyOnNoUse = true;
			}
		cache = new Map();
		pixelCache = new Map();
	}

	/** Colour a lane is shown in, or null when it keeps its picture's own colour. **/
	public static function shownColor(keys:Int, lane:Int):Null<FlxColor>
	{
		var s = NoteSkins.current();
		if (NoteSkins.recolors(s))
			return NoteColors.color(keys, lane);
		// Custom skins keep their colours, but lanes beyond the first four still need their own
		return NoteLayout.letter(keys, lane) > "D" ? NoteColors.color(keys, lane) : null;
	}

	/** Sheet + names a lane's art comes from, and the colour the art already has. **/
	static function source(s:NoteSkinData, keys:Int, lane:Int):{frames:FlxAtlasFrames, names:Dynamic, from:Null<FlxColor>}
	{
		if (NoteSkins.isDefault(s) && keys != 4)
		{
			// The default skin's own art for 1-3 / 5-9 keys (letters A-I, middle diamond)
			var l = NoteLayout.letter(keys, lane);
			var d = NoteLayout.dir(keys, lane);
			return {
				frames: NoteLayout.sheetFrames(NoteLayout.sheetFor(keys)),
				names: {
					"static": ["arrowLEFT", "arrowDOWN", "arrowUP", "arrowRIGHT", "arrowSPACE"][d],
					press: l + " press",
					confirm: l + " confirm",
					note: l + "0",
					hold: l + " hold",
					end: l + " tail"
				},
				from: NoteColors.original(l)
			};
		}
		var img = s.image != null ? s.image : "NOTE_assets";
		var f = NoteLayout.sheetFrames(img);
		if (f == null)
		{
			img = "NOTE_assets";
			f = NoteLayout.sheetFrames(img);
		}
		var d = NoteLayout.dir(keys, lane);
		var names:Dynamic = NoteSkins.partNames(s, d);
		var dirUsed = d;
		if (names == null)
		{
			dirUsed = 2; // no middle note: the Up arrow, recoloured
			names = NoteSkins.partNames(s, 2);
		}
		var from:Null<FlxColor> = img == "NOTE_assets" ? NoteColors.original("ABCD".charAt(dirUsed)) : dominant(f, names.note);
		return {frames: f, names: names, from: from};
	}

	/** Strums, notes and holds for a key count, in the current skin and colours. **/
	public static function frames(keys:Int):FlxAtlasFrames
	{
		var s = NoteSkins.current();
		var key = s.name + "|" + keys + "|" + NoteColors.signature(keys) + "|" + NoteSkins.recolors(s) + "|" + version;
		var c = cache.get(key);
		if (c != null && !NoteLayout.deadGraphic(c.parent))
			return c;
		try
		{
			c = build(s, keys);
		}
		catch (e:Dynamic)
		{
			// a picture it was made from had been thrown away: load everything again once
			trace("Note art: loading the pictures again (" + e + ")");
			NoteLayout.forgetAllSheets();
			clearCache();
			c = build(s, keys);
		}
		cache.set(key, c);
		return c;
	}

	static function framesWith(f:FlxAtlasFrames, prefix:String):Array<FlxFrame>
	{
		var out = [for (fr in f.frames) if (fr.name != null && fr.name.startsWith(prefix)) fr];
		out.sort(function(a, b) return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0));
		return out;
	}

	static function build(s:NoteSkinData, keys:Int):FlxAtlasFrames
	{
		var lanes = [for (l in 0...keys) source(s, keys, l)];
		var targets:Array<Null<FlxColor>> = [];
		var needCopy = false;
		var single = lanes[0].frames;
		for (l in 0...keys)
		{
			var want = shownColor(keys, l);
			var src = lanes[l];
			var t:Null<FlxColor> = (want != null && src.from != null && want != src.from) ? want : null;
			targets.push(t);
			if (t != null || src.frames != single)
				needCopy = true;
		}

		if (!needCopy)
		{
			// Nothing to recolour: new names for the same picture (no copy at all)
			var out = new FlxAtlasFrames(single.parent);
			for (l in 0...keys)
				for (p in PARTS)
				{
					var list = framesWith(single, Reflect.field(lanes[l].names, p));
					for (i in 0...list.length)
						addCopy(out, list[i], list[i].frame, 'L$l $p' + pad(i));
				}
			return out;
		}

		// Copy the frames each lane needs into one new picture, recolouring where needed
		var jobs:Array<{lane:Int, part:String, idx:Int, fr:FlxFrame, target:Null<FlxColor>, srcBmp:BitmapData}> = [];
		for (l in 0...keys)
			for (p in PARTS)
			{
				var list = framesWith(lanes[l].frames, Reflect.field(lanes[l].names, p));
				for (i in 0...list.length)
					jobs.push({lane: l, part: p, idx: i, fr: list[i], target: p == "static" ? null : targets[l], srcBmp: lanes[l].frames.parent.bitmap});
			}
		// Shelf packing; the same source frame with the same colour is stored once
		var W = 2048, x = 0, y = 0, rowH = 0;
		var placed:Map<String, Rectangle> = new Map();
		var spots:Array<Rectangle> = [];
		for (j in jobs)
		{
			var k = j.fr.name + "#" + (j.target == null ? "-" : StringTools.hex(j.target, 8)) + "#" + j.srcBmp.width;
			var r = placed.get(k);
			if (r == null)
			{
				var w = Math.ceil(j.fr.frame.width) + 2, h = Math.ceil(j.fr.frame.height) + 2;
				if (x + w > W)
				{
					x = 0;
					y += rowH;
					rowH = 0;
				}
				r = new Rectangle(x + 1, y + 1, w - 2, h - 2);
				x += w;
				rowH = Std.int(Math.max(rowH, h));
				placed.set(k, r);
			}
			spots.push(r);
		}
		var H = y + rowH + 2;
		var bmp = new BitmapData(W, Std.int(Math.max(4, H)), true, 0);
		var done:Map<Rectangle, Bool> = new Map();
		for (n in 0...jobs.length)
		{
			var j = jobs[n], r = spots[n];
			if (done.exists(r))
				continue;
			done.set(r, true);
			var src = j.fr.frame;
			bmp.copyPixels(j.srcBmp, new Rectangle(src.x, src.y, r.width, r.height), new Point(r.x, r.y));
			if (j.target != null)
			{
				var from = lanes[j.lane].from;
				NoteLayout.recolor(bmp, r, from, j.target);
			}
		}
		var g = FlxGraphic.fromBitmapData(bmp, false, "noteart-" + Std.random(1000000));
		g.persist = true;
		g.destroyOnNoUse = false;
		var out = new FlxAtlasFrames(g);
		for (n in 0...jobs.length)
		{
			var j = jobs[n], r = spots[n];
			addCopy(out, j.fr, FlxRect.get(r.x, r.y, r.width, r.height), 'L${j.lane} ${j.part}' + pad(j.idx));
		}
		return out;
	}

	static inline function pad(i:Int):String
		return StringTools.lpad(Std.string(i), "0", 4);

	static function addCopy(out:FlxAtlasFrames, fr:FlxFrame, rect:FlxRect, name:String):Void
		out.addAtlasFrame(FlxRect.get(rect.x, rect.y, rect.width, rect.height), FlxPoint.get(fr.sourceSize.x, fr.sourceSize.y),
			FlxPoint.get(fr.offset.x, fr.offset.y), name, fr.angle, fr.flipX, fr.flipY);

	/** The main colour of a frame (average of its colourful pixels). **/
	public static function dominant(f:FlxAtlasFrames, prefix:String):Null<FlxColor>
	{
		var list = framesWith(f, prefix);
		if (list.length == 0)
			return null;
		var r = list[0].frame;
		var b = f.parent.bitmap;
		var hx = 0.0, hy = 0.0, sat = 0.0, bri = 0.0, n = 0;
		var step = Std.int(Math.max(1, Math.min(r.width, r.height) / 40));
		var yy = Std.int(r.y);
		while (yy < r.y + r.height)
		{
			var xx = Std.int(r.x);
			while (xx < r.x + r.width)
			{
				var c:FlxColor = b.getPixel32(xx, yy);
				if (c.alpha > 128 && c.saturation > 0.3 && c.brightness > 0.25)
				{
					var a = c.hue * Math.PI / 180;
					hx += Math.cos(a);
					hy += Math.sin(a);
					sat += c.saturation;
					bri += c.brightness;
					n++;
				}
				xx += step;
			}
			yy += step;
		}
		if (n == 0)
			return null;
		var hue = Math.atan2(hy, hx) * 180 / Math.PI;
		if (hue < 0)
			hue += 360;
		return FlxColor.fromHSB(hue, sat / n, bri / n);
	}

	// ---- pixel notes ----

	/** Pixel arrows for a key count in the current skin and colours (17 px frames, one column per lane). **/
	public static function pixelArrows(keys:Int):FlxGraphic
	{
		var s = NoteSkins.current();
		var src = s.pixelImage != null ? s.pixelImage : 'weeb/pixelUI/arrows-pixels';
		var space = s.pixelImage != null ? null : 'weeb/pixelUI/arrows-pixels-space';
		return pixelSheet(keys, src, space, 17, 17, 5, 1);
	}

	/** Pixel hold pieces (7 x 6 frames, row 0 hold, row 1 end). **/
	public static function pixelEnds(keys:Int):FlxGraphic
	{
		var s = NoteSkins.current();
		var src = s.pixelEnds != null ? s.pixelEnds : 'weeb/pixelUI/arrowEnds';
		var space = s.pixelEnds != null ? null : 'weeb/pixelUI/arrowEnds-space';
		return pixelSheet(keys, src, space, 7, 6, 2, 0);
	}

	static function pixelSheet(keys:Int, src:String, spaceSrc:String, fw:Int, fh:Int, rows:Int, firstColoredRow:Int):FlxGraphic
	{
		var s = NoteSkins.current();
		var cacheKey = src + "|" + keys + "|" + NoteColors.signature(keys) + "|" + NoteSkins.recolors(s) + "|" + version;
		var g = pixelCache.get(cacheKey);
		if (g != null && g.bitmap != null)
			return g;
		var source:BitmapData = NoteLayout.loadBitmap(src);
		if (source == null)
			source = NoteLayout.loadBitmap('weeb/pixelUI/' + (fw == 17 ? 'arrows-pixels' : 'arrowEnds'));
		var space:BitmapData = spaceSrc == null ? null : NoteLayout.loadBitmap(spaceSrc);
		var defaultArt = src.startsWith('weeb/pixelUI/');
		var out = new BitmapData(fw * keys, fh * rows, true, 0);
		for (lane in 0...keys)
		{
			var d = NoteLayout.dir(keys, lane);
			var useSpace = d == 4 && space != null;
			var from = useSpace ? space : source;
			var col = useSpace ? 0 : (d == 4 ? 2 : d);
			for (r in 0...rows)
				out.copyPixels(from, new Rectangle(col * fw, r * fh, fw, fh), new Point(lane * fw, r * fh));
			var want = shownColor(keys, lane);
			var l = NoteLayout.letter(keys, lane);
			var orig:Null<FlxColor> = if (useSpace) NoteColors.original("E") else if (defaultArt) NoteColors.original("ABCD".charAt(col)) else
				pixelDominant(source, col * fw, fh * firstColoredRow, fw, fh);
			if (want != null && orig != null && want != orig)
				NoteLayout.recolor(out, new Rectangle(lane * fw, firstColoredRow * fh, fw, fh * (rows - firstColoredRow)), orig, want);
		}
		g = FlxGraphic.fromBitmapData(out, false, "notepixel-" + Std.random(1000000));
		g.persist = true;
		g.destroyOnNoUse = false;
		pixelCache.set(cacheKey, g);
		return g;
	}

	/** Main colour of a whole picture (grey if it has none). **/
	public static function dominantOf(b:BitmapData):FlxColor
	{
		if (b == null)
			return 0xFF888888;
		var c = pixelDominant(b, 0, 0, b.width, b.height);
		return c != null ? c : 0xFF888888;
	}

	public static function pixelDominant(b:BitmapData, x:Int, y:Int, w:Int, h:Int):Null<FlxColor>
	{
		var hx = 0.0, hy = 0.0, sat = 0.0, bri = 0.0, n = 0;
		for (yy in y...y + h)
			for (xx in x...x + w)
			{
				var c:FlxColor = b.getPixel32(xx, yy);
				if (c.alpha > 128 && c.saturation > 0.3 && c.brightness > 0.25)
				{
					var a = c.hue * Math.PI / 180;
					hx += Math.cos(a);
					hy += Math.sin(a);
					sat += c.saturation;
					bri += c.brightness;
					n++;
				}
			}
		if (n == 0)
			return null;
		var hue = Math.atan2(hy, hx) * 180 / Math.PI;
		return FlxColor.fromHSB(hue < 0 ? hue + 360 : hue, sat / n, bri / n);
	}

	/** Splash picture for the current skin ("" = the default). **/
	public static function splashSkin():String
	{
		var s = NoteSkins.current();
		var usingSong = NoteSkins.songSkin != null && NoteSkins.songSkin.trim() != "" && !options.Settings.alwaysMySkin;
		if (usingSong && NoteSkins.songSplash != null && NoteSkins.songSplash != "")
			return NoteSkins.songSplash;
		return s.splash != null ? s.splash : "";
	}
}
