package;

import lime.utils.Assets;

using StringTools;

class CoolUtil
{
	/**
		Main colour of a picture (used for health bar and Freeplay colours from health icons):
		ignores transparent, very dark, very light and grey pixels, then takes the most
		common remaining colour (grouped into buckets) and averages the pixels in that bucket.
		Only the first `maxWidth` pixels of each row are used (the "normal" face of an icon).
	**/
	public static function dominantColor(bmp:openfl.display.BitmapData, maxWidth:Int = -1, fallback:Int = 0xFFA1A1A1):Int
	{
		if (bmp == null)
			return fallback;
		var w = maxWidth > 0 ? Std.int(Math.min(maxWidth, bmp.width)) : bmp.width;
		var counts:Map<Int, Int> = new Map();
		var sums:Map<Int, Array<Float>> = new Map();
		var best = -1, bestCount = 0;
		var y = 0;
		while (y < bmp.height)
		{
			var x = 0;
			while (x < w)
			{
				var c = bmp.getPixel32(x, y);
				x += 2;
				var a = (c >>> 24) & 0xFF;
				if (a < 200)
					continue;
				var r = (c >> 16) & 0xFF, g = (c >> 8) & 0xFF, b = c & 0xFF;
				var mx = Math.max(r, Math.max(g, b)) / 255, mn = Math.min(r, Math.min(g, b)) / 255;
				var l = (mx + mn) / 2;
				var s = mx == mn ? 0 : (l > 0.5 ? (mx - mn) / (2 - mx - mn) : (mx - mn) / (mx + mn));
				if (l < 0.15 || l > 0.9 || s < 0.25)
					continue;
				var key = (Std.int(r / 24) << 16) | (Std.int(g / 24) << 8) | Std.int(b / 24);
				var n = (counts.exists(key) ? counts.get(key) : 0) + 1;
				counts.set(key, n);
				var sum = sums.get(key);
				if (sum == null)
				{
					sum = [0, 0, 0];
					sums.set(key, sum);
				}
				sum[0] += r;
				sum[1] += g;
				sum[2] += b;
				if (n > bestCount)
				{
					bestCount = n;
					best = key;
				}
			}
			y += 2;
		}
		if (best < 0)
			return fallback;
		var s = sums.get(best);
		return 0xFF000000 | (Math.round(s[0] / bestCount) << 16) | (Math.round(s[1] / bestCount) << 8) | Math.round(s[2] / bestCount);
	}

	public static inline var ENGINE_NAME:String = "Claude Engine";
	public static inline var ENGINE_VERSION:String = "0.1";

	public static function coolTextFile(path:String):Array<String>
	{
		// path can be a key ("data/x.txt") or a full "assets/..." path; mods can replace it
		var raw = Paths.getText(path);
		if (raw == null)
		{
			trace('Missing text file: ' + path);
			return [];
		}
		var daList:Array<String> = raw.trim().split('\n');

		for (i in 0...daList.length)
		{
			daList[i] = daList[i].trim();
		}

		return daList;
	}

	public static function numberArray(max:Int, ?min = 0):Array<Int>
	{
		var dumbArray:Array<Int> = [];
		for (i in min...max)
		{
			dumbArray.push(i);
		}
		return dumbArray;
	}
}
