package chart;

import haxe.io.Bytes;

/** One note in a MIDI track. Times are in ticks. **/
typedef MidiNote =
{
	tick:Int,
	endTick:Int,
	pitch:Int,
	velocity:Int,
	channel:Int
}

typedef MidiTrack =
{
	name:String,
	notes:Array<MidiNote>,
	channels:Array<Int>
}

/**
	Reads Standard MIDI Files (format 0 and 1, the kind FL Studio exports): tracks, their names and notes,
	tempo changes and time signatures. Things a chart can't use (pitch bends, controllers, lyrics…) are counted
	and listed in `warnings`, never a reason to fail.
**/
class MidiFile
{
	/** Ticks per quarter note (one beat). **/
	public var division:Int = 96;
	public var format:Int = 1;
	public var tracks:Array<MidiTrack> = [];
	/** Tempo changes: tick, microseconds per beat (sorted). **/
	public var tempos:Array<{tick:Int, us:Int}> = [];
	/** Time signatures: tick, beats per bar, beat note (4 = quarter). **/
	public var signatures:Array<{tick:Int, num:Int, den:Int}> = [];
	public var warnings:Array<String> = [];

	var pos:Int = 0;
	var b:Bytes;

	public function new() {}

	public static function fromFile(path:String):MidiFile
	{
		#if sys
		return parse(sys.io.File.getBytes(path));
		#else
		throw "Reading files is not supported here";
		#end
	}

	public static function parse(bytes:Bytes):MidiFile
	{
		var m = new MidiFile();
		m.b = bytes;
		m.read();
		m.b = null;
		return m;
	}

	inline function u8():Int
		return b.get(pos++);

	function u16():Int
		return (u8() << 8) | u8();

	function u32():Int
		return (u8() << 24) | (u8() << 16) | (u8() << 8) | u8();

	function varLen():Int
	{
		var v = 0;
		for (i in 0...4)
		{
			var c = u8();
			v = (v << 7) | (c & 0x7F);
			if (c & 0x80 == 0)
				break;
		}
		return v;
	}

	function str(n:Int):String
	{
		var s = b.getString(pos, n);
		pos += n;
		return s;
	}

	function read():Void
	{
		if (b.length < 14 || b.getString(0, 4) != "MThd")
			throw "This is not a MIDI file (.mid)";
		pos = 4;
		var hlen = u32();
		format = u16();
		var ntrk = u16();
		var div = u16();
		pos = 8 + hlen;
		if (div & 0x8000 != 0)
		{
			warnings.push("The MIDI uses SMPTE timing; it is read as 96 ticks per beat at 120 BPM.");
			division = 96;
		}
		else
			division = div > 0 ? div : 96;
		if (format == 2)
			warnings.push("MIDI format 2 (separate patterns) is read as one song.");
		var counts:Map<String, Int> = new Map();
		for (t in 0...ntrk)
		{
			if (pos + 8 > b.length)
				break;
			var id = str(4);
			var len = u32();
			var end = pos + len;
			if (id != "MTrk")
			{
				pos = end;
				continue;
			}
			var track:MidiTrack = {name: "", notes: [], channels: []};
			var open:Map<Int, Array<MidiNote>> = new Map(); // channel*128+pitch -> notes waiting for their end
			var tick = 0, status = 0;
			while (pos < end && pos < b.length)
			{
				tick += varLen();
				var c = b.get(pos);
				if (c & 0x80 != 0)
				{
					status = c;
					pos++;
				}
				else if (status == 0)
				{
					pos++;
					continue;
				}
				var type = status & 0xF0, ch = status & 0x0F;
				if (status == 0xFF)
				{
					var meta = u8();
					var mlen = varLen();
					var start = pos;
					switch (meta)
					{
						case 0x03:
							track.name = str(mlen);
						case 0x51:
							if (mlen >= 3)
								tempos.push({tick: tick, us: (u8() << 16) | (u8() << 8) | u8()});
						case 0x58:
							if (mlen >= 2)
							{
								var num = u8(), den = 1 << u8();
								signatures.push({tick: tick, num: num, den: den});
							}
						case 0x2F:
						default:
					}
					pos = start + mlen;
					status = 0; // meta events cancel running status
					continue;
				}
				if (status == 0xF0 || status == 0xF7)
				{
					var slen = varLen();
					pos += slen;
					status = 0;
					continue;
				}
				switch (type)
				{
					case 0x80 | 0x90:
						var pitch = u8(), vel = u8();
						var key = ch * 128 + pitch;
						if (type == 0x90 && vel > 0)
						{
							var n:MidiNote = {tick: tick, endTick: -1, pitch: pitch, velocity: vel, channel: ch};
							track.notes.push(n);
							if (!open.exists(key))
								open.set(key, []);
							open.get(key).push(n);
							if (track.channels.indexOf(ch) < 0)
								track.channels.push(ch);
						}
						else
						{
							var l = open.get(key);
							if (l != null && l.length > 0)
								l.shift().endTick = tick;
						}
					case 0xA0:
						pos += 2;
						count(counts, "key pressure");
					case 0xB0:
						pos += 2;
						count(counts, "controllers (volume, pan, sustain…)");
					case 0xC0:
						pos += 1;
					case 0xD0:
						pos += 1;
						count(counts, "channel pressure");
					case 0xE0:
						pos += 2;
						count(counts, "pitch bends");
					default:
						pos++;
				}
			}
			// Notes never ended: give them a sixteenth
			for (n in track.notes)
				if (n.endTick < 0)
					n.endTick = n.tick + Std.int(division / 4);
			track.notes.sort(function(a, b) return a.tick != b.tick ? a.tick - b.tick : b.pitch - a.pitch);
			tracks.push(track);
			pos = end;
		}
		tempos.sort(function(a, b) return a.tick - b.tick);
		if (tempos.length == 0 || tempos[0].tick > 0)
			tempos.unshift({tick: 0, us: 500000});
		signatures.sort(function(a, b) return a.tick - b.tick);
		for (k in counts.keys())
			warnings.push("Ignored " + counts.get(k) + " " + k + " (charts only use notes).");
		for (i in 0...tracks.length)
			if (tracks[i].name == "")
				tracks[i].name = "Track " + (i + 1);
	}

	static function count(m:Map<String, Int>, k:String):Void
		m.set(k, (m.exists(k) ? m.get(k) : 0) + 1);

	/** Beats (quarter notes) from the start for a tick. **/
	public inline function beatOf(tick:Float):Float
		return tick / division;

	/** Milliseconds from the start for a tick, following the tempo changes. **/
	public function msOf(tick:Float):Float
	{
		var ms = 0.0;
		var last = 0, us = tempos[0].us;
		for (t in tempos)
		{
			if (t.tick >= tick)
				break;
			ms += (t.tick - last) / division * us / 1000;
			last = t.tick;
			us = t.us;
		}
		return ms + (tick - last) / division * us / 1000;
	}

	public inline function bpmAt(i:Int):Float
		return 60000000 / tempos[i].us;

	/** Ticks of the last note end. **/
	public function lengthTicks():Int
	{
		var m = 0;
		for (t in tracks)
			for (n in t.notes)
				if (n.endTick > m)
					m = n.endTick;
		return m;
	}
}
