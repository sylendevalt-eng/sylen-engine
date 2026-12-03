package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.Point;
import openfl.geom.Rectangle;

/**
	Everything that depends on the number of keys (lanes) in a song: 1 to 9.

	4 keys uses the normal FNF arrows (images/NOTE_assets) exactly like the base game.
	Every other key count uses the Shaggy-style sheet (images/NOTE_assets_extra), which has
	nine colours, A to I, each with "X" (note), "X press", "X confirm", "X hold", "X tail",
	plus the grey arrowLEFT/DOWN/UP/RIGHT/SPACE strums.

	A mod can give a key count its own art by adding images/NOTE_assets_<n>k.png/.xml
	(for example NOTE_assets_6k), using the same animation names as NOTE_assets_extra.
**/
class NoteLayout
{
	public static inline var MIN_KEYS:Int = 1;
	public static inline var MAX_KEYS:Int = 9;

	/** Colour letter of each lane, per key count (same order as Shaggy's mod for 6, 7 and 9). **/
	static var LETTERS:Array<String> = ["", "E", "AD", "AED", "ABCD", "ABECD", "ACDFBI", "ACDEFBI", "ABCDFGHI", "ABCDEFGHI"];

	/** 0 left, 1 down, 2 up, 3 right, 4 space (a diamond) **/
	static var DIR_OF_LETTER:Map<String, Int> = ["A" => 0, "B" => 1, "C" => 2, "D" => 3, "E" => 4, "F" => 0, "G" => 1, "H" => 2, "I" => 3];

	public static var DIR_NAMES:Array<String> = ["left", "down", "up", "right", "space"];
	public static var SING_ANIMS:Array<String> = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];
	static var STATIC_ARROWS:Array<String> = ["arrowLEFT", "arrowDOWN", "arrowUP", "arrowRIGHT", "arrowSPACE"];
	static var BASE_COLORS:Array<String> = ["purple", "blue", "green", "red"];

	/** Shaggy charts store the key count as "mania": 0 = 4 keys, 1 = 6, 2 = 7, 3 = 9. **/
	public static function keysFromMania(mania:Int):Int
		return switch (mania)
		{
			case 1: 6;
			case 2: 7;
			case 3: 9;
			default: 4;
		};

	public static function maniaFromKeys(keys:Int):Int
		return switch (keys)
		{
			case 6: 1;
			case 7: 2;
			case 9: 3;
			default: 0;
		};

	public static inline function clampKeys(k:Int):Int
		return k < MIN_KEYS ? MIN_KEYS : (k > MAX_KEYS ? MAX_KEYS : k);

	public static function letter(keys:Int, lane:Int):String
	{
		var s = LETTERS[clampKeys(keys)];
		return s.charAt(lane % s.length);
	}

	/** Arrow direction of a lane: 0 left, 1 down, 2 up, 3 right, 4 space. **/
	public static function dir(keys:Int, lane:Int):Int
		return keys == 4 ? lane % 4 : DIR_OF_LETTER.get(letter(keys, lane));

	/** Which of the four sing animations a lane uses (space lanes sing UP, like Shaggy's mod). **/
	public static function singDir(keys:Int, lane:Int):Int
	{
		var d = dir(keys, lane);
		return d == 4 ? 2 : d;
	}

	public static inline function singAnim(keys:Int, lane:Int):String
		return SING_ANIMS[singDir(keys, lane)];

	/** Splash colour (0 purple, 1 blue, 2 green, 3 red) that best matches a lane. **/
	public static function splashColor(keys:Int, lane:Int):Int
		return singDir(keys, lane);

	/** Lane on the other side of the arrows (left <-> right), for the editor's Mirror. **/
	public static inline function mirrorLane(keys:Int, lane:Int):Int
		return keys - 1 - lane;

	/** Readable lane name, e.g. "Left", "Space", "Left 2". **/
	public static function laneName(keys:Int, lane:Int):String
	{
		var d = dir(keys, lane);
		var base = ["Left", "Down", "Up", "Right", "Middle"][d];
		var count = 0, nth = 0;
		for (i in 0...keys)
			if (dir(keys, i) == d)
			{
				count++;
				if (i <= lane)
					nth = count;
			}
		return count > 1 ? base + " " + nth : base;
	}

	// ---------------------------------------------------------------- layout

	/** Horizontal distance between lanes in game (112 for 4 keys, smaller for more keys). **/
	public static function spacing(keys:Int):Float
		return keys <= 4 ? 160 * 0.7 : Math.min(160 * 0.7, 600 / keys);

	/** Sprite scale of notes and strums (0.7 for 4 keys). **/
	public static function scale(keys:Int):Float
		return 0.7 * spacing(keys) / (160 * 0.7);

	/**
		X of a lane's strum. player 0 = left half (opponent), 1 = right half (player).
		4 keys gives exactly the base game positions.
	**/
	public static function strumX(keys:Int, lane:Int, player:Int):Float
	{
		var sp = spacing(keys);
		var half = FlxG.width / 2;
		var left:Float;
		if (keys == 4)
			left = 50;
		else if (keys < 4)
			left = 50 + (4 - keys) * sp / 2; // centred where the 4 arrows would be
		else
			left = (half - keys * sp) / 2; // centred in its half of the screen
		return left + sp * lane + half * player;
	}

	// ---------------------------------------------------------------- art

	public static inline function usesBaseArt(keys:Int):Bool
		return keys == 4;

	/** Image used for a key count (NOTE_assets for 4 keys). **/
	public static function sheetFor(keys:Int):String
	{
		if (keys == 4)
			return 'NOTE_assets';
		if (Paths.exists('images/NOTE_assets_${keys}k.png'))
			return 'NOTE_assets_${keys}k';
		return 'NOTE_assets_extra';
	}

	static var frameCache:Map<String, FlxAtlasFrames> = new Map();

	public static function frames(keys:Int):FlxAtlasFrames
	{
		var sheet = sheetFor(keys);
		var f = frameCache.get(sheet);
		if (f == null || f.parent == null || f.parent.bitmap == null)
		{
			f = Paths.getSparrowAtlas(sheet);
			if (f != null)
			{
				f.parent.persist = true;
				f.parent.destroyOnNoUse = false;
			}
			frameCache.set(sheet, f);
		}
		return f;
	}

	/** Add "static", "pressed" and "confirm" to a strum sprite for a lane. **/
	public static function addStrumAnims(spr:FlxSprite, keys:Int, lane:Int):Void
	{
		spr.frames = frames(keys);
		if (usesBaseArt(keys))
		{
			var d = DIR_NAMES[lane % 4];
			spr.animation.addByPrefix('static', STATIC_ARROWS[lane % 4]);
			spr.animation.addByPrefix('pressed', d + ' press', 24, false);
			spr.animation.addByPrefix('confirm', d + ' confirm', 24, false);
		}
		else
		{
			var l = letter(keys, lane);
			spr.animation.addByPrefix('static', STATIC_ARROWS[dir(keys, lane)]);
			spr.animation.addByPrefix('pressed', l + ' press', 24, false);
			spr.animation.addByPrefix('confirm', l + ' confirm', 24, false);
		}
	}

	/** Add "scroll", "hold" and "holdend" to a note sprite for a lane. **/
	public static function addNoteAnims(spr:FlxSprite, keys:Int, lane:Int):Void
	{
		spr.frames = frames(keys);
		if (usesBaseArt(keys))
		{
			var c = BASE_COLORS[lane % 4];
			spr.animation.addByPrefix('scroll', c + '0');
			spr.animation.addByPrefix('hold', c + ' hold piece');
			// The base sheet misspells the purple tail as "pruple".
			spr.animation.addByPrefix('holdend', c == 'purple' ? 'pruple end hold' : c + ' hold end');
		}
		else
		{
			var l = letter(keys, lane);
			spr.animation.addByPrefix('scroll', l + '0');
			spr.animation.addByPrefix('hold', l + ' hold');
			spr.animation.addByPrefix('holdend', l + ' tail');
		}
	}

	/** Colour letter of a lane, but only when it differs from the base four (E-I), else null. **/
	public static function extraLetter(keys:Int, lane:Int):String
	{
		if (keys == 4)
			return null;
		var l = letter(keys, lane);
		return l > "D" ? l : null;
	}

	static var splashCache:Map<String, FlxAtlasFrames> = new Map();

	/**
		Note splashes recoloured for colour E-I (grey for the diamond, yellow, violet…).
		Made from the splash of the same direction; the splash's own anim names stay the same.
	**/
	public static function recoloredSplash(sheet:String, letter:String, baseIndex:Int):FlxAtlasFrames
	{
		var key = sheet + "#" + letter;
		var f = splashCache.get(key);
		if (f != null && f.parent != null && f.parent.bitmap != null)
			return f;
		var src = loadBitmap(sheet);
		var xmlPath = Paths.resolve('images/' + sheet + '.xml');
		if (src == null || xmlPath == null)
			return null;
		var bmp = src.clone();
		recolor(bmp, bmp.rect, LETTER_COLORS.get(["A", "B", "C", "D"][baseIndex]), LETTER_COLORS.get(letter));
		var g = FlxGraphic.fromBitmapData(bmp, false, key);
		g.persist = true;
		g.destroyOnNoUse = false;
		f = FlxAtlasFrames.fromSparrow(g, Paths.getText('images/' + sheet + '.xml'));
		splashCache.set(key, f);
		return f;
	}

	// ---------------------------------------------------------------- pixel stages

	/** Colours of the nine lanes (A-I), same as the Shaggy sheet. **/
	public static var LETTER_COLORS:Map<String, FlxColor> = [
		"A" => 0xFFC24B99, "B" => 0xFF00FFFF, "C" => 0xFF12FA05, "D" => 0xFFF9393F, "E" => 0xFFEEEEEE,
		"F" => 0xFFFFFF00, "G" => 0xFF8B4AFF, "H" => 0xFFC00000, "I" => 0xFF0033FF
	];

	static var pixelCache:Map<String, FlxGraphic> = new Map();

	/**
		Pixel-stage arrows for any key count, built from weeb/pixelUI/arrows-pixels (17x17 frames,
		rows: static, note, pressed, confirm 1, confirm 2). Column = lane, so frame = row * keys + lane.
		Lanes E-I are recoloured copies of the arrow with the same direction.
		Middle (diamond) lanes use weeb/pixelUI/arrows-pixels-space.png (one 17 px column, same 5 rows)
		if it exists, otherwise the Up arrow.
	**/
	public static function pixelArrows(keys:Int):FlxGraphic
		return pixelSheet(keys, 'weeb/pixelUI/arrows-pixels', 'weeb/pixelUI/arrows-pixels-space', 17, 17, 5, 1);

	/** Pixel hold pieces (7x6 frames, row 0 hold, row 1 tail). Diamond lanes: arrowEnds-space.png. **/
	public static function pixelEnds(keys:Int):FlxGraphic
		return pixelSheet(keys, 'weeb/pixelUI/arrowEnds', 'weeb/pixelUI/arrowEnds-space', 7, 6, 2, 0);

	static function pixelSheet(keys:Int, src:String, spaceSrc:String, fw:Int, fh:Int, rows:Int, firstColoredRow:Int):FlxGraphic
	{
		var cacheKey = src + "-" + keys;
		var g = pixelCache.get(cacheKey);
		if (g != null && g.bitmap != null)
			return g;
		var source:BitmapData = loadBitmap(src);
		var space:BitmapData = loadBitmap(spaceSrc);
		var out = new BitmapData(fw * keys, fh * rows, true, 0);
		for (lane in 0...keys)
		{
			var d = dir(keys, lane);
			var useSpace = d == 4 && space != null;
			var from = useSpace ? space : source;
			var col = useSpace ? 0 : (d == 4 ? 2 : d);
			for (r in 0...rows)
				out.copyPixels(from, new Rectangle(col * fw, r * fh, fw, fh), new Point(lane * fw, r * fh));
			// A-D already have the right colours; E-I (and a stand-in diamond) get recoloured.
			var l = letter(keys, lane);
			if (!useSpace && l > "D")
				recolor(out, new Rectangle(lane * fw, firstColoredRow * fh, fw, fh * (rows - firstColoredRow)), LETTER_COLORS.get(["A", "B", "C", "D"][col]),
					LETTER_COLORS.get(l));
		}
		g = FlxGraphic.fromBitmapData(out, false, cacheKey);
		g.persist = true;
		g.destroyOnNoUse = false;
		pixelCache.set(cacheKey, g);
		return g;
	}

	public static function loadBitmap(key:String):BitmapData
	{
		var path = Paths.resolve('images/' + key + '.png');
		if (path == null)
			return null;
		#if sys
		if (sys.FileSystem.exists(path))
			return BitmapData.fromFile(path);
		#end
		return openfl.Assets.exists(path) ? openfl.Assets.getBitmapData(path) : null;
	}

	/**
		Move the colours of an area from one note colour to another, keeping light and shade:
		hue becomes the target's, saturation and brightness scale by target / source.
		Grey and black pixels (outlines, shines) stay as they are.
	**/
	public static function recolor(bmp:BitmapData, area:Rectangle, from:FlxColor, to:FlxColor):Void
	{
		var satScale = from.saturation > 0 ? to.saturation / from.saturation : 1;
		var briScale = from.brightness > 0 ? to.brightness / from.brightness : 1;
		for (y in Std.int(area.y)...Std.int(area.y + area.height))
			for (x in Std.int(area.x)...Std.int(area.x + area.width))
			{
				var c:FlxColor = bmp.getPixel32(x, y);
				if (c.alpha == 0 || c.saturation < 0.18)
					continue;
				var n = FlxColor.fromHSB(to.hue, Math.min(1, c.saturation * satScale), Math.min(1, c.brightness * briScale), c.alphaFloat);
				bmp.setPixel32(x, y, n);
			}
	}
}
