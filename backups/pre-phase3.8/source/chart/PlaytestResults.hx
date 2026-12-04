package chart;

/**
	Timing of every note hit during editor playtests, used by the chart
	editor's timing heatmap. Offsets are in ms: positive = hit early,
	negative = hit late (same sign as the original game's `noteDiff`).
**/
class PlaytestResults
{
	/** key -> list of offsets. A miss is stored as NaN. **/
	public static var hits:Map<String, Array<Float>> = new Map();

	public static var runs:Int = 0;

	public static inline function key(time:Float, strum:Int, column:Int):String
		return Std.int(Math.round(time)) + ":" + strum + ":" + column;

	public static function record(time:Float, strum:Int, column:Int, offset:Float):Void
	{
		var k = key(time, strum, column);
		if (!hits.exists(k))
			hits.set(k, []);
		var l = hits.get(k);
		l.push(offset);
		if (l.length > 8)
			l.shift();
	}

	public static function clear():Void
	{
		hits = new Map();
		runs = 0;
	}

	/** Average offset of the recorded hits (ignoring misses), and how many were misses. **/
	public static function summary(time:Float, strum:Int, column:Int):{avg:Float, hits:Int, misses:Int}
	{
		var l = hits.get(key(time, strum, column));
		if (l == null)
			return null;
		var sum = 0.0, n = 0, m = 0;
		for (v in l)
			if (Math.isNaN(v))
				m++;
			else
			{
				sum += v;
				n++;
			}
		return {avg: n > 0 ? sum / n : 0, hits: n, misses: m};
	}

	public static function isEmpty():Bool
	{
		for (k in hits.keys())
			return false;
		return true;
	}
}
