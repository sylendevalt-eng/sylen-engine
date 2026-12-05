package hud;

import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;

using StringTools;

/**
	A health icon's faces (normal, losing, winning; 150 x 150 each), loaded from and saved to
	images/icons/icon-<name>.png (+ icon-<name>.json {"pixel": true} for sharp pixels).
	Used by the Character Editor's Icon tab.
**/
class IconFaces
{
	public static inline var FACE = 150;

	public var faces:Array<BitmapData> = [null, null, null];
	public var pixel:Bool = false;

	public function new() {}

	public static function iconKey(n:String):String
	{
		if (Paths.exists('images/icons/icon-' + n + '.png'))
			return 'icons/icon-' + n;
		if (Paths.exists('images/icons/' + n + '.png'))
			return 'icons/' + n;
		return null;
	}

	public function load(n:String):Void
	{
		faces = [null, null, null];
		pixel = n.endsWith("-pixel");
		var key = iconKey(n);
		if (key == null)
			return;
		var bmp:BitmapData = null;
		#if sys
		var p = Paths.resolve('images/' + key + '.png');
		if (p != null && sys.FileSystem.exists(p))
			bmp = BitmapData.fromFile(p);
		#end
		if (bmp == null)
			bmp = openfl.Assets.getBitmapData('assets/images/' + key + '.png');
		if (bmp == null)
			return;
		var count = bmp.width >= bmp.height * 3 ? 3 : (bmp.width >= bmp.height * 2 ? 2 : 1);
		var w = Std.int(bmp.width / count);
		for (i in 0...count)
		{
			var f = new BitmapData(w, bmp.height, true, 0);
			f.copyPixels(bmp, new Rectangle(i * w, 0, w, bmp.height), new Point(0, 0));
			faces[i] = fit(f, pixel);
		}
		var raw = Paths.getText('images/' + key + '.json');
		if (raw != null && raw.replace(" ", "").indexOf('"pixel":true') >= 0)
			pixel = true;
	}

	/** A picture fitted into 150 x 150 (centred, keeping its shape). **/
	public static function fit(src:BitmapData, sharp:Bool):BitmapData
	{
		var out = new BitmapData(FACE, FACE, true, 0);
		var k = Math.min(FACE / src.width, FACE / src.height);
		var m = new Matrix();
		m.scale(k, k);
		m.translate((FACE - src.width * k) / 2, (FACE - src.height * k) / 2);
		out.draw(src, m, null, null, null, !sharp);
		return out;
	}

	public function setFace(i:Int, src:BitmapData):Void
		faces[i] = src == null ? null : fit(src, pixel);

	/** The icon sheet: 2 faces (normal, losing) or 3 with a winning face. **/
	public function sheet():BitmapData
	{
		var count = faces[2] != null ? 3 : 2;
		var out = new BitmapData(FACE * count, FACE, true, 0);
		for (i in 0...count)
		{
			var f = faces[i] != null ? faces[i] : faces[0];
			if (f != null)
				out.copyPixels(f, f.rect, new Point(i * FACE, 0));
		}
		return out;
	}

	/** Save as icon-<name>.png in the mod you are working on. Returns the path (null if there is no normal face). **/
	public function save(name:String):String
	{
		if (faces[0] == null)
			return null;
		#if sys
		var dir = Paths.savePath("images/icons/");
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		var p = dir + "icon-" + name + ".png";
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/icons"))
				sys.FileSystem.createDirectory("backups/icons");
			sys.io.File.copy(p, "backups/icons/icon-" + name + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".png");
		}
		var s = sheet();
		sys.io.File.saveBytes(p, s.encode(s.rect, new openfl.display.PNGEncoderOptions()));
		var side = dir + "icon-" + name + ".json";
		if (pixel && !name.endsWith("-pixel"))
			sys.io.File.saveContent(side, '{"pixel": true}\n');
		else if (sys.FileSystem.exists(side))
			sys.io.File.saveContent(side, '{"pixel": false}\n');
		var cached = flixel.FlxG.bitmap.get(Paths.image('icons/icon-' + name));
		if (cached != null)
			flixel.FlxG.bitmap.remove(cached);
		return p;
		#else
		return null;
		#end
	}
}
