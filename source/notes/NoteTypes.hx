package notes;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.util.FlxColor;
import haxe.Json;
import notes.NoteArt.NoteColors;
import notes.NoteArt.NoteSkins;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;

using StringTools;

/**
	Note types (Phase 3.8): what a special note looks like and what it does.

	A note type is one JSON file named after the type, in `custom_notetypes/` (the same folder Psych uses, so a
	Psych chart's "Bullet Note" finds "Bullet Note.json"). Files in a mod folder win over the engine's own
	(assets/custom_notetypes), and a file with a built-in type's name replaces the built-in one.
	The five Psych built-ins (Hurt Note, Alt Animation, Hey!, GF Sing, No Animation) are defined in code.

	Health amounts are in percent of the health bar (the bar holds 100).
**/
typedef NoteTypeLook =
{
	/** "normal", "recolor" (one colour, keeps shading), "tint" (darken by multiplying), "pictures", "label". **/
	var mode:String;
	@:optional var color:String;
	/** Sparrow sheet (images/ key): "note" or "note left/down/up/right/middle", optional "hold"/"end" the same way. **/
	@:optional var image:String;
	/** Picture per note skin: skin name ("default", "circles"...; "*" = every other skin) -> sheet key, or "#RRGGBB" to recolour. **/
	@:optional var skins:Dynamic;
	/** Pixel stages: 17 x 17 frames, one per direction in a row (left, down, up, right) or a single one. **/
	@:optional var pixelImage:String;
	/** Hold colour when the picture has no hold parts (default: color). **/
	@:optional var holdColor:String;
	@:optional var label:String;
	@:optional var labelColor:String;
}

typedef NoteTypeSplash =
{
	/** "normal", "none", "recolor", "hurt", "image". **/
	var mode:String;
	@:optional var color:String;
	@:optional var image:String;
}

typedef NoteTypeEffect =
{
	/** Health change, percent of the bar (+ heals, - hurts). Null = the normal amount. **/
	@:optional var health:Null<Float>;
	/** Extra score (+ or -). **/
	@:optional var score:Null<Int>;
	/** Hit: counts for accuracy, rating and combo. Miss: counts as a miss. **/
	@:optional var counts:Null<Bool>;
	/** Sound (sounds/ key, "" = none, null = the normal one). **/
	@:optional var sound:String;
	@:optional var volume:Null<Float>;
	/** Hit: "normal", "alt", "none", "hey", "custom". Miss: "miss", "none", "custom". **/
	@:optional var anim:String;
	@:optional var animName:String;
	/** "singer", "gf", "both". **/
	@:optional var who:String;
	/** Camera shake strength (0 = none, 0.01 = small, 0.03 = big). **/
	@:optional var shake:Null<Float>;
	/** Screen flash colour ("" = none). **/
	@:optional var flash:String;
	/** A chart event to run. **/
	@:optional var event:String;
	@:optional var value1:String;
	@:optional var value2:String;
	@:optional var gameOver:Null<Bool>;
}

typedef NoteTypeData =
{
	var name:String;
	@:optional var description:String;
	/** "hit" (must hit), "avoid" (must avoid), "optional" (bonus). **/
	@:optional var kind:String;
	@:optional var look:NoteTypeLook;
	@:optional var splash:NoteTypeSplash;
	@:optional var hit:NoteTypeEffect;
	@:optional var miss:NoteTypeEffect;
	/** The opponent hits these (default true); false = they pass the opponent. **/
	@:optional var opponentHits:Null<Bool>;
	/** The note fades out before reaching the arrows (ghost note). **/
	@:optional var fade:Null<Bool>;
	/** Short tag shown on the note in the chart editor. **/
	@:optional var tag:String;
	/** Built in (defined in code, read-only in the editor). **/
	@:optional var builtIn:Null<Bool>;
	/** Where it was loaded from (not saved). **/
	@:optional var file:String;
}

class NoteTypes
{
	public static var BUILT_IN:Array<String> = ["Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];

	/** Normal note amounts (percent of the bar). **/
	public static inline var HIT_HEALTH:Float = 1.15;
	public static inline var HOLD_HEALTH:Float = 0.2;
	public static inline var MISS_HEALTH:Float = -2.375;

	static var cache:Map<String, NoteTypeData> = new Map();
	/** The Note Type Editor's unsaved settings while testing in a song (used for that name). **/
	public static var testType:NoteTypeData = null;
	static var missing:Map<String, Bool> = new Map();

	public static function builtIn(name:String):NoteTypeData
	{
		return switch (name)
		{
			case "Alt Animation":
				{name: name, builtIn: true, kind: "hit", description: "The singer uses the '-alt' version of the sing animation.", hit: {anim: "alt"}, tag: "ALT"};
			case "Hey!":
				{name: name, builtIn: true, kind: "hit", description: "The singer plays the 'hey' animation when this note is hit.", hit: {anim: "hey"}, tag: "HEY"};
			case "Hurt Note":
				{
					name: name, builtIn: true, kind: "avoid", description: "Don't press it: hitting it hurts. Missing it is safe.",
					look: {mode: "tint", color: "#5A1A22"}, splash: {mode: "hurt"},
					hit: {health: -15, counts: false, anim: "miss", sound: "missnote1", volume: 0.2},
					miss: {health: 0, counts: false}, opponentHits: false, tag: "HURT"
				};
			case "GF Sing":
				{name: name, builtIn: true, kind: "hit", description: "Girlfriend sings this note instead.", hit: {who: "gf"}, tag: "GF"};
			case "No Animation":
				{name: name, builtIn: true, kind: "hit", description: "Counts as a normal note, but nobody animates.", hit: {anim: "none"}, tag: "NO ANIM"};
			default: null;
		};
	}

	/** A note type by name, or null for "" and unknown names. **/
	public static function get(name:String):NoteTypeData
	{
		if (name == null || name == "")
			return null;
		if (testType != null && testType.name == name)
			return testType;
		if (cache.exists(name))
			return cache.get(name);
		var t:NoteTypeData = null;
		if (name.startsWith("Sing: "))
		{
			// made for an extra character (Add Character): only that character sings these notes
			t = {
				name: name,
				description: "Sung by " + name.substr(6) + " (an extra character) instead of the side's main character.",
				hit: {who: name.substr(6)},
				builtIn: true,
				tag: name.substr(6).length > 6 ? name.substr(6, 6) : name.substr(6)
			};
			cache.set(name, t);
			return t;
		}
		var key = 'custom_notetypes/' + name + '.json';
		var raw = Paths.getText(key);
		if (raw != null)
		{
			try
			{
				t = Json.parse(chart.ChartIO.cleanJson(raw));
				t.name = name;
				t.builtIn = false;
				t.file = Paths.resolve(key);
			}
			catch (e:Dynamic)
			{
				trace('note type $name: bad file ($e)');
				t = null;
			}
		}
		if (t == null)
			t = builtIn(name);
		cache.set(name, t);
		return t;
	}

	public static function exists(name:String):Bool
		return name == "" || get(name) != null;

	/** Forget loaded types (after editing or switching mods). **/
	public static function clearCache():Void
	{
		cache = new Map();
		missing = new Map();
		artCache = new Map();
		pixelCache = new Map();
	}

	/** Every type: built-ins, then custom ones from mods and the engine folder. **/
	public static function list():Array<String>
	{
		var out = BUILT_IN.copy();
		for (f in editors.AssetPicker.AssetLists.files("custom_notetypes", ".json"))
			if (out.indexOf(f.name) < 0)
				out.push(f.name);
		return out;
	}

	/** Custom type files only (with where they come from). **/
	public static function customFiles():Array<{name:String, from:String}>
		return [for (f in editors.AssetPicker.AssetLists.files("custom_notetypes", ".json")) {name: f.name, from: f.from}];

	public static function kindOf(t:NoteTypeData):String
		return t == null || t.kind == null ? "hit" : t.kind;

	public static function opponentHits(t:NoteTypeData):Bool
		return t == null || t.opponentHits != false;

	public static function colorOf(s:String, ?fallback:FlxColor = 0xFFFFFFFF):FlxColor
	{
		if (s == null || s.trim() == "")
			return fallback;
		var c = FlxColor.fromString(s.trim().startsWith("#") || s.trim().startsWith("0x") ? s.trim() : "#" + s.trim());
		return c != null ? c : fallback;
	}

	/** Colour shown for a type in the chart editor (its look colour, or a fixed one per name). **/
	public static function chartColor(t:NoteTypeData):Null<FlxColor>
	{
		if (t == null)
			return null;
		if (t.look != null && t.look.color != null && t.look.color != "")
			return colorOf(t.look.color);
		return null;
	}

	public static function tagOf(name:String):String
	{
		var t = get(name);
		if (t != null && t.tag != null && t.tag != "")
			return t.tag;
		return name.length > 6 ? name.substr(0, 6) : name;
	}

	/** Note this missing type once (for the compatibility report / warnings). **/
	public static function reportMissing(name:String):Void
		if (name != null && name != "" && get(name) == null)
			missing.set(name, true);

	public static function missingTypes():Array<String>
		return [for (k in missing.keys()) k];

	/** Save a custom type to a file path (fields of the editor; "file"/"builtIn" left out). **/
	public static function save(t:NoteTypeData, path:String):Void
	{
		#if sys
		var copy:Dynamic = Json.parse(Json.stringify(t));
		Reflect.deleteField(copy, "file");
		Reflect.deleteField(copy, "builtIn");
		Reflect.deleteField(copy, "name");
		var dir = haxe.io.Path.directory(path);
		if (dir != "" && !sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(path, Json.stringify(copy, null, "\t"));
		#end
		cache.remove(t.name);
		artCache = new Map();
		pixelCache = new Map();
	}

	// ------------------------------------------------------------------ pictures

	static var artCache:Map<String, FlxAtlasFrames> = new Map();
	static var pixelCache:Map<String, FlxGraphic> = new Map();
	static var DIR_NAMES = ["left", "down", "up", "right", "middle"];

	/** What a type's notes are drawn with on the current skin: "normal", "tint", "recolor", "pictures" or "label". **/
	public static function lookOn(t:NoteTypeData, pixel:Bool):{mode:String, color:Null<FlxColor>, image:String}
	{
		if (t == null || t.look == null || t.look.mode == null || t.look.mode == "normal")
			return {mode: "normal", color: null, image: null};
		var l = t.look;
		var col:Null<FlxColor> = l.color != null && l.color != "" ? colorOf(l.color) : null;
		switch (l.mode)
		{
			case "tint":
				return {mode: col != null ? "tint" : "normal", color: col, image: null};
			case "recolor":
				return {mode: col != null ? "recolor" : "normal", color: col, image: null};
			case "label":
				return {mode: pixel ? "normal" : "label", color: col, image: null};
			case "pictures":
				if (pixel)
				{
					if (l.pixelImage != null && l.pixelImage != "" && Paths.exists('images/' + l.pixelImage + '.png'))
						return {mode: "pictures", color: col, image: l.pixelImage};
					return {mode: col != null ? "recolor" : "normal", color: col, image: null};
				}
				// Per skin: its own entry, then "*" (every other skin), then the main picture
				var skin = NoteSkins.current();
				var img:String = l.skins != null ? Reflect.field(l.skins, NoteSkins.isDefault(skin) ? "default" : skin.name) : null;
				if (img == null && l.skins != null)
					img = Reflect.field(l.skins, "*");
				if (img == null)
					img = l.image;
				if (img != null && img.startsWith("#"))
					return {mode: "recolor", color: colorOf(img), image: null};
				if (img != null && img != "" && NoteLayout.sheetFrames(img) != null)
					return {mode: "pictures", color: col, image: img};
				return {mode: col != null ? "recolor" : "normal", color: col, image: null};
			default:
				return {mode: "normal", color: null, image: null};
		}
	}

	/** Frames for a type's notes (names "L<lane> note/hold/end"), or null when the normal art is used. **/
	public static function frames(t:NoteTypeData, keys:Int):FlxAtlasFrames
	{
		var look = lookOn(t, false);
		if (look.mode == "normal" || look.mode == "tint")
			return null;
		var s = NoteSkins.current();
		var key = t.name + "|" + s.name + "|" + keys + "|" + NoteColors.signature(keys) + "|" + NoteSkins.recolors(s) + "|" + NoteArt.version + "|"
			+ look.mode + "|" + look.image + "|" + look.color + "|" + (t.look.label) + "|" + t.look.holdColor;
		var c = artCache.get(key);
		if (c != null && c.parent != null && c.parent.bitmap != null)
			return c;
		c = build(t, keys, look);
		artCache.set(key, c);
		return c;
	}

	static function firstFrame(f:FlxAtlasFrames, prefix:String):FlxFrame
	{
		var best:FlxFrame = null;
		for (fr in f.frames)
			if (fr.name != null && fr.name.startsWith(prefix) && (best == null || fr.name < best.name))
				best = fr;
		return best;
	}

	/** One frame of a picture sheet: "<part> <dir>" first, then "<part>". **/
	static function pictureFrame(f:FlxAtlasFrames, part:String, dir:Int):FlxFrame
	{
		var fr = firstFrame(f, part + " " + DIR_NAMES[dir]);
		if (fr == null && dir == 4)
			fr = firstFrame(f, part + " up");
		if (fr == null)
			fr = firstFrame(f, part);
		return fr;
	}

	static function build(t:NoteTypeData, keys:Int, look:{mode:String, color:Null<FlxColor>, image:String}):FlxAtlasFrames
	{
		var base = NoteArt.frames(keys);
		var pics = look.mode == "pictures" ? NoteLayout.sheetFrames(look.image) : null;
		var holdCol:Null<FlxColor> = t.look.holdColor != null && t.look.holdColor != "" ? colorOf(t.look.holdColor) : look.color;
		// What goes in: for each lane and part, a source frame, its bitmap, and the colour change / label
		var jobs:Array<{lane:Int, part:String, fr:FlxFrame, bmp:BitmapData, to:Null<FlxColor>, fit:Bool, label:Bool}> = [];
		for (l in 0...keys)
		{
			var d = NoteLayout.dir(keys, l);
			for (p in ["note", "hold", "end"])
			{
				var bf = firstFrame(base, 'L$l $p');
				if (bf == null)
					continue;
				var pf = pics != null ? pictureFrame(pics, p, d) : null;
				if (pf != null)
					jobs.push({lane: l, part: p, fr: pf, bmp: pics.parent.bitmap, to: null, fit: p == "note", label: false});
				else
				{
					var to:Null<FlxColor> = look.mode == "label" ? null : (p == "note" ? look.color : holdCol);
					jobs.push({lane: l, part: p, fr: bf, bmp: base.parent.bitmap, to: to, fit: false, label: look.mode == "label" && p == "note"});
				}
			}
		}
		// Pack
		var W = 2048, x = 0, y = 0, rowH = 0;
		var spots:Array<Rectangle> = [];
		var sizes:Array<{w:Int, h:Int, srcW:Float, srcH:Float}> = [];
		for (j in jobs)
		{
			var bf = firstFrame(base, 'L${j.lane} note');
			var w = Math.ceil(j.fr.frame.width), h = Math.ceil(j.fr.frame.height);
			var srcW = j.fr.sourceSize.x, srcH = j.fr.sourceSize.y;
			if (j.fit && bf != null)
			{
				// Pictures are sized so their width matches the skin's note
				var k = bf.sourceSize.x / j.fr.sourceSize.x;
				w = Math.ceil(j.fr.frame.width * k);
				h = Math.ceil(j.fr.frame.height * k);
				srcW = j.fr.sourceSize.x * k;
				srcH = j.fr.sourceSize.y * k;
			}
			if (x + w + 2 > W)
			{
				x = 0;
				y += rowH;
				rowH = 0;
			}
			spots.push(new Rectangle(x + 1, y + 1, w, h));
			sizes.push({w: w, h: h, srcW: srcW, srcH: srcH});
			x += w + 2;
			rowH = Std.int(Math.max(rowH, h + 2));
		}
		var bmp = new BitmapData(W, Std.int(Math.max(4, y + rowH + 2)), true, 0);
		for (n in 0...jobs.length)
		{
			var j = jobs[n], r = spots[n], fr = j.fr.frame;
			if (j.fit)
			{
				var piece = new BitmapData(Math.ceil(fr.width), Math.ceil(fr.height), true, 0);
				piece.copyPixels(j.bmp, new Rectangle(fr.x, fr.y, fr.width, fr.height), new Point(0, 0));
				var m = new Matrix();
				m.scale(r.width / fr.width, r.height / fr.height);
				m.translate(r.x, r.y);
				bmp.draw(piece, m, null, null, null, true);
				piece.dispose();
			}
			else
				bmp.copyPixels(j.bmp, new Rectangle(fr.x, fr.y, r.width, r.height), new Point(r.x, r.y));
			if (j.to != null)
			{
				var from = NoteArt.pixelDominant(bmp, Std.int(r.x), Std.int(r.y), Std.int(r.width), Std.int(r.height));
				if (from != null && from != j.to)
					NoteLayout.recolor(bmp, r, from, j.to);
			}
			if (j.label)
				drawLabel(bmp, r, t.look.label, colorOf(t.look.labelColor, 0xFFFFFFFF));
		}
		var g = FlxGraphic.fromBitmapData(bmp, false, "notetype-" + Std.random(1000000));
		g.persist = true;
		g.destroyOnNoUse = false;
		var out = new FlxAtlasFrames(g);
		for (n in 0...jobs.length)
		{
			var j = jobs[n], r = spots[n], sz = sizes[n];
			var off = j.fr.offset;
			var k = j.fit ? sz.w / j.fr.frame.width : 1.0;
			var srcSize = FlxPoint.get(sz.srcW, sz.srcH);
			var offset = FlxPoint.get(off.x * k, off.y * k);
			if (j.fit)
			{
				// Same box as the skin's note, the picture centred in it
				var bf = firstFrame(base, 'L${j.lane} note');
				if (bf != null)
				{
					offset.x += (bf.sourceSize.x - sz.srcW) / 2;
					offset.y += (bf.sourceSize.y - sz.srcH) / 2;
					srcSize.set(bf.sourceSize.x, bf.sourceSize.y);
				}
			}
			out.addAtlasFrame(FlxRect.get(r.x, r.y, r.width, r.height), srcSize, offset, 'L${j.lane} ${j.part}0000', j.fr.angle, j.fr.flipX, j.fr.flipY);
		}
		return out;
	}

	static function drawLabel(bmp:BitmapData, r:Rectangle, text:String, col:FlxColor):Void
	{
		if (text == null || text == "")
			return;
		var tf = new openfl.text.TextField();
		var fmt = new openfl.text.TextFormat(openfl.Assets.getFont("assets/fonts/vcr.ttf").fontName, Std.int(Math.max(12, r.height * 0.3)), col, true);
		fmt.align = openfl.text.TextFormatAlign.CENTER;
		tf.defaultTextFormat = fmt;
		tf.embedFonts = true;
		tf.width = r.width;
		tf.height = r.height;
		tf.text = text;
		tf.filters = [new openfl.filters.GlowFilter(0x000000, 1, 4, 4, 8)];
		var m = new Matrix();
		m.translate(r.x, r.y + (r.height - tf.textHeight) / 2 - 2);
		bmp.draw(tf, m, null, null, r, true);
	}

	/** Give a sprite (already set up with NoteLayout.addNoteAnims) a type's look: frames and tint. **/
	public static function dress(spr:flixel.FlxSprite, t:NoteTypeData, keys:Int, lane:Int):Void
	{
		var f = frames(t, keys);
		if (f != null)
		{
			spr.frames = f;
			spr.animation.addByPrefix('scroll', 'L$lane note');
			spr.animation.addByPrefix('hold', 'L$lane hold');
			spr.animation.addByPrefix('holdend', 'L$lane end');
		}
		var look = lookOn(t, false);
		spr.color = look.mode == "tint" && look.color != null ? look.color : 0xFFFFFFFF;
	}

	// ---- pixel stages ----

	/** Pixel notes of a type: same layout as NoteArt.pixelArrows (row 1 = notes), or null for the normal ones. **/
	public static function pixelArrows(t:NoteTypeData, keys:Int):FlxGraphic
	{
		var look = lookOn(t, true);
		if (look.mode == "normal" || look.mode == "tint")
			return null;
		var key = "a|" + t.name + "|" + NoteSkins.current().name + "|" + keys + "|" + NoteColors.signature(keys) + "|" + NoteArt.version + "|" + look.mode
			+ "|" + look.image + "|" + look.color;
		var g = pixelCache.get(key);
		if (g != null && g.bitmap != null)
			return g;
		var src = NoteArt.pixelArrows(keys).bitmap;
		var out = src.clone();
		var pic = look.mode == "pictures" ? NoteLayout.loadBitmap(look.image) : null;
		for (l in 0...keys)
		{
			var r = new Rectangle(l * 17, 17, 17, 17);
			if (pic != null)
			{
				var d = NoteLayout.dir(keys, l);
				var col = pic.width >= 17 * 4 ? (d == 4 ? 2 : d) : 0;
				out.fillRect(r, 0);
				out.copyPixels(pic, new Rectangle(col * 17, 0, 17, 17), new Point(r.x, r.y));
			}
			else if (look.color != null)
			{
				var from = NoteArt.pixelDominant(out, Std.int(r.x), Std.int(r.y), 17, 17);
				if (from != null)
					NoteLayout.recolor(out, r, from, look.color);
			}
		}
		g = FlxGraphic.fromBitmapData(out, false, "notetypepx-" + Std.random(1000000));
		g.persist = true;
		g.destroyOnNoUse = false;
		pixelCache.set(key, g);
		return g;
	}

	/** Pixel holds of a type (recoloured), or null for the normal ones. **/
	public static function pixelEnds(t:NoteTypeData, keys:Int):FlxGraphic
	{
		var look = lookOn(t, true);
		var holdCol:Null<FlxColor> = t == null || t.look == null ? null : (t.look.holdColor != null
			&& t.look.holdColor != "" ? colorOf(t.look.holdColor) : look.color);
		if (look.mode == "normal" || look.mode == "tint" || holdCol == null)
			return null;
		var key = "e|" + t.name + "|" + NoteSkins.current().name + "|" + keys + "|" + NoteColors.signature(keys) + "|" + NoteArt.version + "|" + holdCol;
		var g = pixelCache.get(key);
		if (g != null && g.bitmap != null)
			return g;
		var out = NoteArt.pixelEnds(keys).bitmap.clone();
		for (l in 0...keys)
		{
			var r = new Rectangle(l * 7, 0, 7, 12);
			var from = NoteArt.pixelDominant(out, Std.int(r.x), 0, 7, 12);
			if (from != null)
				NoteLayout.recolor(out, r, from, holdCol);
		}
		g = FlxGraphic.fromBitmapData(out, false, "notetypepxe-" + Std.random(1000000));
		g.persist = true;
		g.destroyOnNoUse = false;
		pixelCache.set(key, g);
		return g;
	}
}
