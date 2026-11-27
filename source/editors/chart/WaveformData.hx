package editors.chart;

import lime.media.AudioBuffer;

/**
	Pre-computed waveform peaks for one audio file.

	The file is decoded once; for every 4 ms "bucket" the lowest and highest
	sample are stored (as -1..1). Drawing then only reads these small arrays,
	which keeps the editor smooth on low-end PCs.
**/
class WaveformData
{
	public static inline var BUCKET_MS:Float = 4;

	public var mins:Array<Float> = [];
	public var maxs:Array<Float> = [];
	public var lengthMs:Float = 0;
	public var ok:Bool = false;

	public function new() {}

	public static function fromFile(path:String):WaveformData
	{
		var w = new WaveformData();
		#if sys
		if (path == null || !sys.FileSystem.exists(path))
			return w;
		var buf:AudioBuffer = null;
		try
		{
			buf = AudioBuffer.fromFile(path);
		}
		catch (e:Dynamic)
		{
			trace('Waveform: could not decode $path: $e');
			return w;
		}
		if (buf == null || buf.data == null || buf.sampleRate <= 0)
			return w;
		var channels = buf.channels > 0 ? buf.channels : 1;
		var rate = buf.sampleRate;
		var bytesPerSample = Std.int(buf.bitsPerSample / 8);
		if (bytesPerSample != 2 && bytesPerSample != 1)
			return w;
		var data = buf.data;
		var frameBytes = bytesPerSample * channels;
		var frames = Std.int(data.length / frameBytes);
		w.lengthMs = frames / rate * 1000;
		var framesPerBucket = Std.int(Math.max(1, rate * BUCKET_MS / 1000));
		var bucketCount = Std.int(Math.ceil(frames / framesPerBucket));
		var pos = 0;
		for (b in 0...bucketCount)
		{
			var lo:Float = 0, hi:Float = 0;
			var end = Std.int(Math.min(frames, (b + 1) * framesPerBucket));
			var f = b * framesPerBucket;
			// Sample every other frame for speed: still accurate enough for drawing.
			while (f < end)
			{
				var off = f * frameBytes;
				var v:Float;
				if (bytesPerSample == 2)
				{
					var lo8:Int = data[off] & 0xFF;
					var hi8:Int = data[off + 1] & 0xFF;
					var s:Int = (hi8 << 8) | lo8;
					if (s > 32767)
						s -= 65536;
					v = s / 32768.0;
				}
				else
					v = ((data[off] & 0xFF) - 128) / 128.0;
				if (v < lo)
					lo = v;
				if (v > hi)
					hi = v;
				f += 2;
			}
			w.mins.push(lo);
			w.maxs.push(hi);
		}
		buf.data = null;
		buf.dispose();
		w.ok = true;
		#end
		return w;
	}

	/** Peak (0..1) between two times in ms. **/
	public inline function peakBetween(fromMs:Float, toMs:Float):Float
	{
		var a = Std.int(fromMs / BUCKET_MS);
		var b = Std.int(toMs / BUCKET_MS);
		if (a < 0)
			a = 0;
		if (b >= mins.length)
			b = mins.length - 1;
		var p:Float = 0;
		var i = a;
		while (i <= b)
		{
			var m = maxs[i] > -mins[i] ? maxs[i] : -mins[i];
			if (m > p)
				p = m;
			i++;
		}
		return p;
	}
}
