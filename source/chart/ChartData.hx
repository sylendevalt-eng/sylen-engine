package chart;

using StringTools;

/**
	SylenEngine's in-memory chart model.

	The editor and the game both work from this model. Unlike the original
	FNF format (notes stored inside 16-step sections, lanes relative to
	whoever owns the section), notes here are one flat list with absolute
	times and absolute sides, which makes moving notes, undo and tempo
	changes simple. Sections only describe timing and camera focus.

	Files are converted to and from this model in `ChartIO`.
**/
class ChartNote
{
	/** Time in milliseconds from the start of the song. **/
	public var time:Float;

	/** Which strum line: 0 = player (BF), 1 = opponent. More may be added later (GF lane, extra players). **/
	public var strum:Int;

	/** Column inside the strum line: 0 = left, 1 = down, 2 = up, 3 = right (4-key). **/
	public var column:Int;

	/** Hold length in milliseconds (0 = tap note). **/
	public var length:Float;

	/** Note type name ("" = normal). Matches Psych Engine names, e.g. "Hurt Note", "Alt Animation". **/
	public var type:String;

	/** Editor only: is this note selected? Never saved. **/
	public var selected:Bool = false;

	public function new(time:Float, strum:Int, column:Int, length:Float = 0, type:String = "")
	{
		this.time = time;
		this.strum = strum;
		this.column = column;
		this.length = length;
		this.type = type == null ? "" : type;
	}

	public function clone():ChartNote
	{
		return new ChartNote(time, strum, column, length, type);
	}

	public function copyFrom(other:ChartNote):Void
	{
		time = other.time;
		strum = other.strum;
		column = other.column;
		length = other.length;
		type = other.type;
	}

	public inline function endTime():Float
		return time + length;
}

class ChartEvent
{
	public var time:Float;
	public var name:String;
	public var value1:String;
	public var value2:String;

	/** Editor only. **/
	public var selected:Bool = false;

	/** Saved in the song's events.json (used by every difficulty). **/
	public var shared:Bool = false;

	/** Saved inside this difficulty's chart file. **/
	public var local:Bool = true;

	public function new(time:Float, name:String, value1:String = "", value2:String = "")
	{
		this.time = time;
		this.name = name == null ? "" : name;
		this.value1 = value1 == null ? "" : value1;
		this.value2 = value2 == null ? "" : value2;
	}

	public function clone():ChartEvent
	{
		var e = new ChartEvent(time, name, value1, value2);
		e.shared = shared;
		e.local = local;
		return e;
	}

	public function copyFrom(other:ChartEvent):Void
	{
		time = other.time;
		name = other.name;
		value1 = other.value1;
		value2 = other.value2;
		shared = other.shared;
		local = other.local;
	}
}

/**
	One section ("measure") of the song. Sections hold the tempo map
	(BPM changes happen at section starts, like in Psych Engine) and the
	camera focus.
**/
class ChartSection
{
	/** Length in beats. Usually 4. May be fractional (Psych allows this). **/
	public var beats:Float;

	/** true = camera on the player (BF) for this section. **/
	public var mustHit:Bool;

	/** true = Girlfriend sings the notes of this section instead of the opponent. **/
	public var gfSection:Bool;

	/** true = opponent uses "-alt" sing animations. **/
	public var altAnim:Bool;

	/** true = the BPM changes to `bpm` at the start of this section. **/
	public var changeBPM:Bool;

	public var bpm:Float;

	/** A name for the section (shown in the chart editor, with a quick-jump list). Not used by the game. **/
	public var name:String = "";

	public function new(beats:Float = 4, mustHit:Bool = true)
	{
		this.beats = beats;
		this.mustHit = mustHit;
		gfSection = false;
		altAnim = false;
		changeBPM = false;
		bpm = 0;
	}

	public function clone():ChartSection
	{
		var s = new ChartSection(beats, mustHit);
		s.gfSection = gfSection;
		s.altAnim = altAnim;
		s.changeBPM = changeBPM;
		s.bpm = bpm;
		s.name = name;
		return s;
	}
}

class ChartMeta
{
	public var song:String = "Untitled";
	public var bpm:Float = 100;
	public var speed:Float = 1;
	public var needsVoices:Bool = true;
	/** Audio offset in ms (Psych "offset"): positive = notes later. **/
	public var offset:Float = 0;
	public var player1:String = "bf";
	public var player2:String = "dad";
	public var gfVersion:String = "gf";
	public var stage:String = "stage";
	/** Keys per strum line (1-9). Stored in the .claude.json extra file. **/
	public var keys:Int = 4;

	/** Camera settings per character (SylenEngine only, stored in the .claude.json extra file). **/
	public var camera:CameraSettings = new CameraSettings();

	/** Unknown top-level fields from the loaded file, written back unchanged so nothing is lost. **/
	public var extraFields:Map<String, Dynamic> = new Map();

	public function new() {}

	public function clone():ChartMeta
	{
		var m = new ChartMeta();
		m.song = song;
		m.bpm = bpm;
		m.speed = speed;
		m.needsVoices = needsVoices;
		m.offset = offset;
		m.player1 = player1;
		m.player2 = player2;
		m.gfVersion = gfVersion;
		m.stage = stage;
		m.keys = keys;
		m.camera = camera.clone();
		for (k in extraFields.keys())
			m.extraFields.set(k, extraFields.get(k));
		return m;
	}
}

class Chart
{
	public var meta:ChartMeta;
	public var notes:Array<ChartNote> = [];
	public var events:Array<ChartEvent> = [];
	public var sections:Array<ChartSection> = [];

	/** Where this chart was loaded from (absolute path), or null. **/
	public var sourcePath:String = null;

	/** The format the file was loaded from ("psych_v1", "legacy", "new"). **/
	public var sourceFormat:String = "new";

	// Timing cache, rebuilt by `rebuildTiming()`.
	var secStartBeat:Array<Float> = [];
	var secStartTime:Array<Float> = [];
	var secBpm:Array<Float> = [];

	public function new()
	{
		meta = new ChartMeta();
	}

	public function clone():Chart
	{
		var c = new Chart();
		c.meta = meta.clone();
		for (n in notes)
			c.notes.push(n.clone());
		for (e in events)
			c.events.push(e.clone());
		for (s in sections)
			c.sections.push(s.clone());
		c.sourcePath = sourcePath;
		c.sourceFormat = sourceFormat;
		c.rebuildTiming();
		return c;
	}

	/** Recompute section start times. Call after changing BPMs or section lengths. **/
	public function rebuildTiming():Void
	{
		secStartBeat = [];
		secStartTime = [];
		secBpm = [];
		var beat:Float = 0;
		var time:Float = 0;
		var bpm:Float = meta.bpm > 0 ? meta.bpm : 100;
		for (s in sections)
		{
			if (s.changeBPM && s.bpm > 0)
				bpm = s.bpm;
			secStartBeat.push(beat);
			secStartTime.push(time);
			secBpm.push(bpm);
			var b = s.beats > 0 ? s.beats : 4;
			beat += b;
			time += b * 60000 / bpm;
		}
	}

	inline function crochetOf(bpm:Float):Float
		return 60000 / bpm;

	public function sectionCount():Int
		return sections.length;

	public function sectionStartTime(i:Int):Float
	{
		if (i < 0)
			return 0;
		if (i < secStartTime.length)
			return secStartTime[i];
		// Past the end: extend with the last BPM and 4-beat sections.
		var n = secStartTime.length;
		if (n == 0)
			return i * 4 * crochetOf(meta.bpm);
		var last = n - 1;
		var endOfLast = secStartTime[last] + (sections[last].beats > 0 ? sections[last].beats : 4) * crochetOf(secBpm[last]);
		return endOfLast + (i - n) * 4 * crochetOf(secBpm[last]);
	}

	public function sectionStartBeat(i:Int):Float
	{
		if (i < 0)
			return 0;
		if (i < secStartBeat.length)
			return secStartBeat[i];
		var n = secStartBeat.length;
		if (n == 0)
			return i * 4;
		var last = n - 1;
		return secStartBeat[last] + sections[last].beats + (i - n) * 4;
	}

	public function sectionBpm(i:Int):Float
	{
		if (secBpm.length == 0)
			return meta.bpm;
		if (i < 0)
			return secBpm[0];
		if (i >= secBpm.length)
			return secBpm[secBpm.length - 1];
		return secBpm[i];
	}

	/** Index of the section that contains `time` (may be >= sections.length past the end). **/
	public function sectionAtTime(time:Float):Int
	{
		var n = secStartTime.length;
		if (n == 0)
			return Std.int(Math.max(0, Math.floor(time / (4 * crochetOf(meta.bpm)))));
		if (time < 0)
			return 0;
		// binary search
		var lo = 0, hi = n - 1;
		while (lo < hi)
		{
			var mid = (lo + hi + 1) >> 1;
			if (secStartTime[mid] <= time)
				lo = mid;
			else
				hi = mid - 1;
		}
		var endOfLo = secStartTime[lo] + sections[lo].beats * crochetOf(secBpm[lo]);
		if (lo == n - 1 && time >= endOfLo)
			return n + Std.int(Math.floor((time - endOfLo) / (4 * crochetOf(secBpm[lo]))));
		return lo;
	}

	public function sectionAtBeat(beat:Float):Int
	{
		var n = secStartBeat.length;
		if (n == 0)
			return Std.int(Math.max(0, Math.floor(beat / 4)));
		if (beat < 0)
			return 0;
		var lo = 0, hi = n - 1;
		while (lo < hi)
		{
			var mid = (lo + hi + 1) >> 1;
			if (secStartBeat[mid] <= beat)
				lo = mid;
			else
				hi = mid - 1;
		}
		var endOfLo = secStartBeat[lo] + sections[lo].beats;
		if (lo == n - 1 && beat >= endOfLo)
			return n + Std.int(Math.floor((beat - endOfLo) / 4));
		return lo;
	}

	public function timeToBeat(time:Float):Float
	{
		var i = sectionAtTime(time);
		var bpm = sectionBpm(i);
		return sectionStartBeat(i) + (time - sectionStartTime(i)) / crochetOf(bpm);
	}

	public function beatToTime(beat:Float):Float
	{
		var i = sectionAtBeat(beat);
		var bpm = sectionBpm(i);
		return sectionStartTime(i) + (beat - sectionStartBeat(i)) * crochetOf(bpm);
	}

	// ---- Change Key Amount events ----

	public static inline var KEY_CHANGE:String = "Change Key Amount";

	/** What a Change Key Amount event sets: [opponent, player] (-1 = that side doesn't change). **/
	public static function keyChange(e:ChartEvent):Array<Int>
	{
		var both = Std.parseInt(e.value1 == null ? "" : e.value1.trim());
		var out = [both != null ? both : -1, both != null ? both : -1];
		var p = triggers.TriggerSystem.params(e.value2);
		if (p.exists("opponent"))
		{
			var v = Std.parseInt(p.get("opponent"));
			if (v != null)
				out[0] = v;
		}
		if (p.exists("player"))
		{
			var v = Std.parseInt(p.get("player"));
			if (v != null)
				out[1] = v;
		}
		for (i in 0...2)
			if (out[i] < 1)
				out[i] = -1; // 0 or less keys: not a real change, ignored
			else
				out[i] = NoteLayout.clampKeys(out[i]);
		return out;
	}

	/** Lanes a side has at a time (the starting count, changed by Change Key Amount events). strum: PLAYER / OPPONENT. **/
	public function keysAt(time:Float, strum:Int):Int
	{
		var k = meta.keys;
		var side = strum == PLAYER ? 1 : 0;
		for (e in events)
			if (e.name == KEY_CHANGE && e.time <= time + 0.5)
			{
				var c = keyChange(e)[side];
				if (c > 0)
					k = c;
			}
		return k;
	}

	/** The most lanes any side ever has: notes are saved with this many lanes per side. **/
	public function strideKeys():Int
	{
		var k = meta.keys;
		for (e in events)
			if (e.name == KEY_CHANGE)
				for (c in keyChange(e))
					if (c > k)
						k = c;
		return k;
	}

	public function bpmAtTime(time:Float):Float
		return sectionBpm(sectionAtTime(time));

	/** Total length covered by the sections, in ms. **/
	public function sectionsEndTime():Float
		return sectionStartTime(sections.length);

	/** Make sure sections cover at least `timeMs` (adds 4-beat sections). **/
	public function ensureSectionsUntil(timeMs:Float):Void
	{
		if (secStartTime.length != sections.length)
			rebuildTiming();
		// a broken chart (a note hours away) must not make millions of sections
		if (Math.isNaN(timeMs) || timeMs > MAX_TIME)
			timeMs = MAX_TIME;
		var end = sectionsEndTime();
		if (end >= timeMs)
			return;
		var bpm = secBpm.length > 0 ? secBpm[secBpm.length - 1] : (meta.bpm > 0 ? meta.bpm : 100);
		var need = Std.int(Math.min(Math.ceil((timeMs - end) / (4 * crochetOf(bpm))), 50000));
		var mustHit = sections.length > 0 ? sections[sections.length - 1].mustHit : true;
		for (i in 0...need)
			sections.push(new ChartSection(4, mustHit));
		rebuildTiming();
	}

	public function sortNotes():Void
	{
		notes.sort(function(a, b)
		{
			if (a.time != b.time)
				return a.time < b.time ? -1 : 1;
			if (a.strum != b.strum)
				return a.strum - b.strum;
			return a.column - b.column;
		});
	}

	public function sortEvents():Void
	{
		events.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
	}

	/** Strum line that a section "belongs" to for camera purposes. **/
	/** Limits that keep a broken chart from freezing the game. **/
	public static inline var MAX_BPM:Float = 10000;
	public static inline var MAX_TIME:Float = 3 * 3600 * 1000;
	public static inline var MAX_HOLD:Float = 5 * 60 * 1000;

	public static inline var PLAYER:Int = 0;

	public static inline var OPPONENT:Int = 1;
}
