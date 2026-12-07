package chart;

import chart.MidiFile;

/** What a MIDI track becomes. **/
enum abstract TrackUse(String) to String from String
{
	/** Notes at the top of the piano roll = opponent, bottom = player, split at `splitPitch`. **/
	var SPLIT = "split";
	var OPPONENT = "opponent";
	var PLAYER = "player";
	/** Copied to both sides. **/
	var BOTH = "both";
	var IGNORE = "ignore";
}

typedef MidiImportSettings =
{
	var keys:Int;
	/** "melody" (higher = further right), "random", "fixed" (C D E F… = left down up right…), "loop" (pitch around the lanes) **/
	var mode:String;
	var avoidJacks:Bool;
	/** "top" (keep the highest), "two" (at most 2 at once), "spread" (all, across lanes) **/
	var chords:String;
	/** Notes shorter than this (beats) are taps. **/
	var minHold:Float;
	/** 0 = off, else 4 / 8 / 12 / 16 / 24 / 32 / 48 / 64 (notes per bar of 4 beats). **/
	var snap:Int;
	/** 0-1: how far notes move onto the grid. **/
	var snapStrength:Float;
	var uses:Array<String>;
	var splitPitch:Int;
	/** Random mode: the same seed gives the same arrows (preview = import). **/
	var seed:Int;
	/** Velocity (how hard a MIDI note is played, 1-127) to note types: loud notes and quiet notes. "" = off. **/
	@:optional var loudType:String;
	@:optional var loudVel:Null<Int>;
	@:optional var quietType:String;
	@:optional var quietVel:Null<Int>;
	/** A melody that comes back (same rhythm and shape, even moved up or down) gets the same arrows again. null = on. **/
	@:optional var repeatPhrases:Null<Bool>;
}

/** A finished note, in MIDI beats. strum: 0 = player, 1 = opponent. **/
typedef ImportedNote =
{
	beat:Float,
	lengthBeats:Float,
	lane:Int,
	strum:Int,
	pitch:Int,
	/** score for thinning (strong beats keep): higher = more important **/
	weight:Float,
	/** note type from the note's velocity ("" = normal) **/
	?type:String
}

/**
	The smart MIDI importer's rules (Phase 3.7). Pure logic: the importer screen shows the result and the
	chart editor puts it into the chart.
**/
class MidiImport
{
	public static var NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];

	public static function pitchName(p:Int):String
		return NOTE_NAMES[p % 12] + (Std.int(p / 12) - 1);

	public static function defaults(keys:Int):MidiImportSettings
		return {
			keys: keys,
			mode: "melody",
			avoidJacks: true,
			chords: "top",
			minHold: 0.5,
			snap: 0,
			snapStrength: 1,
			uses: [],
			splitPitch: 60,
			seed: 1,
			loudType: "",
			loudVel: 100,
			quietType: "",
			quietVel: 40,
			repeatPhrases: true
		};

	/** The note type a MIDI note gets from how loud it is ("" = normal). **/
	public static function velocityType(s:MidiImportSettings, velocity:Int):String
	{
		if (s.loudType != null && s.loudType != "" && velocity >= (s.loudVel != null ? s.loudVel : 100))
			return s.loudType;
		if (s.quietType != null && s.quietType != "" && velocity <= (s.quietVel != null ? s.quietVel : 40))
			return s.quietType;
		return "";
	}

	/** Guess what each track is from its name; anything else is split by the top / bottom layout. **/
	public static function guessUses(m:MidiFile):Array<String>
	{
		var out:Array<String> = [];
		for (t in m.tracks)
		{
			var n = t.name.toLowerCase();
			var u:String = SPLIT;
			if (t.notes.length == 0)
				u = IGNORE;
			else if (n.indexOf("both") >= 0 || n.indexOf("duet") >= 0)
				u = BOTH;
			else if (n.indexOf("bf") >= 0 || n.indexOf("boyfriend") >= 0 || n.indexOf("player") >= 0 || n.indexOf("vocals 1") >= 0 || n.indexOf("p1") >= 0)
				u = PLAYER;
			else if (n.indexOf("dad") >= 0 || n.indexOf("opponent") >= 0 || n.indexOf("enemy") >= 0 || n.indexOf("vocals 2") >= 0 || n.indexOf("p2") >= 0
				|| n.indexOf("bambi") >= 0 || n.indexOf("dave") >= 0)
				u = OPPONENT;
			else if (n.indexOf("drum") >= 0 || n.indexOf("kick") >= 0 || n.indexOf("snare") >= 0 || n.indexOf("hat") >= 0 || n.indexOf("bass") >= 0
				|| t.channels.indexOf(9) >= 0)
				u = IGNORE; // drums / bass are rarely what you want to chart
			out.push(u);
		}
		return out;
	}

	/**
		Best split point for the top / bottom layout: the middle of the biggest pitch gap among the split
		tracks' notes (the empty space between the two singers). -1 if there are no notes.
	**/
	public static function guessSplit(m:MidiFile, uses:Array<String>):Int
	{
		var pitches:Array<Int> = [];
		for (i in 0...m.tracks.length)
			if (uses[i] == SPLIT)
				for (n in m.tracks[i].notes)
					if (pitches.indexOf(n.pitch) < 0)
						pitches.push(n.pitch);
		if (pitches.length == 0)
			return -1;
		pitches.sort(function(a, b) return a - b);
		var best = 0, at = pitches[0] + 1;
		for (i in 1...pitches.length)
			if (pitches[i] - pitches[i - 1] > best)
			{
				best = pitches[i] - pitches[i - 1];
				at = pitches[i - 1] + Std.int(Math.ceil(best / 2));
			}
		return best >= 2 ? at : pitches[Std.int(pitches.length / 2)];
	}

	/** Turn the MIDI into chart notes (in MIDI beats). **/
	public static function convert(m:MidiFile, s:MidiImportSettings):Array<ImportedNote>
	{
		// 1. Which notes go to which side
		var sides:Array<Array<MidiNote>> = [[], []]; // 0 player, 1 opponent
		for (i in 0...m.tracks.length)
		{
			var u = i < s.uses.length ? s.uses[i] : SPLIT;
			for (n in m.tracks[i].notes)
				switch (u)
				{
					case SPLIT:
						sides[n.pitch >= s.splitPitch ? 1 : 0].push(n);
					case OPPONENT:
						sides[1].push(n);
					case PLAYER:
						sides[0].push(n);
					case BOTH:
						sides[0].push(n);
						sides[1].push(n);
					default:
				}
		}
		var out:Array<ImportedNote> = [];
		var rng = new flixel.math.FlxRandom(s.seed);
		var repeat = s.repeatPhrases != false && (s.mode == "melody" || s.mode == "random" || s.mode == null || s.mode == "");
		for (strum in 0...2)
		{
			var list = sides[strum];
			list.sort(function(a, b) return a.tick != b.tick ? a.tick - b.tick : b.pitch - a.pitch);
			// 2. Chords: notes starting together (within a 1/64)
			var groups:Array<Array<MidiNote>> = [];
			var tol = m.division / 16;
			for (n in list)
			{
				if (groups.length > 0 && n.tick - groups[groups.length - 1][0].tick <= tol)
					groups[groups.length - 1].push(n);
				else
					groups.push([n]);
			}
			for (g in groups)
				g.sort(function(a, b) return b.pitch - a.pitch); // highest first
			// 3. Phrases: groups of notes between rests (a gap of 3/4 of a beat with nothing sounding, or 2 beats
			//    between two starts); very long runs are cut every 16 notes
			var phrases:Array<Array<Int>> = [];
			var soundingUntil = -1;
			for (gi in 0...groups.length)
			{
				var g = groups[gi];
				var startTick = g[0].tick;
				var cur = phrases.length > 0 ? phrases[phrases.length - 1] : null;
				var newPhrase = cur == null || cur.length >= 16 || startTick - soundingUntil >= m.division * 0.75
					|| startTick - groups[cur[cur.length - 1]][0].tick >= m.division * 2;
				if (newPhrase)
				{
					cur = [];
					phrases.push(cur);
					soundingUntil = -1;
				}
				cur.push(gi);
				for (n in g)
					if (n.endTick > soundingUntil)
						soundingUntil = n.endTick;
			}

			var prevLane = -1, prevPitch = -1, prevBeat = -100.0;
			var lane = Std.int((s.keys - 1) / 2);
			var memory:Map<String, Array<Int>> = new Map();
			for (phrase in phrases)
			{
				var keepCount = s.chords == "top" ? 1 : (s.chords == "two" ? 2 : s.keys);
				var leads = [for (gi in phrase) groups[gi][0]];
				var beat0 = snapBeat(m.beatOf(leads[0].tick), s);
				var minP = 999, maxP = -1;
				for (l in leads)
				{
					if (l.pitch < minP)
						minP = l.pitch;
					if (l.pitch > maxP)
						maxP = l.pitch;
				}
				// the phrase's shape: rhythm (from its first note) + pitch moves (from its first note) + chord sizes
				var key = "";
				if (repeat)
				{
					var parts:Array<String> = [];
					for (i in 0...phrase.length)
					{
						var g = groups[phrase[i]];
						var b = snapBeat(m.beatOf(g[0].tick), s) - beat0;
						parts.push(Math.round(b * 48) + "/" + (g[0].pitch - leads[0].pitch) + "/" + Std.int(Math.min(g.length, keepCount)));
					}
					key = parts.join(",");
				}
				var remembered = repeat ? memory.get(key) : null;
				var lanes:Array<Int> = [];
				for (i in 0...phrase.length)
				{
					var lead = leads[i];
					var beat = snapBeat(m.beatOf(lead.tick), s);
					if (remembered != null)
					{
						lane = remembered[i];
						// only the join with what came before may need a fix
						if (i == 0 && s.avoidJacks && s.keys > 1 && lane == prevLane && beat - prevBeat < 1.001)
							lane = lane + 1 < s.keys ? lane + 1 : lane - 1;
					}
					else
					{
						// 4. The lead note's lane
						switch (s.mode)
						{
							case "random":
								lane = rng.int(0, s.keys - 1);
								if (s.avoidJacks && s.keys > 1)
									while (lane == prevLane)
										lane = rng.int(0, s.keys - 1);
							case "fixed":
								lane = whiteIndex(lead.pitch) % s.keys;
							case "loop":
								lane = lead.pitch % s.keys;
							default: // melody shape
								lane = melodyLane(s.keys, lead.pitch, prevPitch, prevLane, minP, maxP, i == 0);
						}
						// 5. No jacks: the same arrow again soon (within a beat) moves to a neighbour
						if (s.avoidJacks && s.keys > 1 && lane == prevLane && beat - prevBeat < 1.001)
							lane = lane + 1 < s.keys ? lane + 1 : lane - 1;
					}
					lanes.push(lane);
					emitChord(out, groups[phrase[i]], lane, beat, strum, keepCount, m, s);
					prevLane = lane;
					prevPitch = lead.pitch;
					prevBeat = beat;
				}
				if (repeat && remembered == null && phrase.length >= 3)
					memory.set(key, lanes);
			}
		}
		// 5. A hold never runs into the next note of the same lane
		out.sort(function(a, b) return a.beat < b.beat ? -1 : (a.beat > b.beat ? 1 : 0));
		for (i in 0...out.length)
		{
			var n = out[i];
			if (n.lengthBeats <= 0)
				continue;
			for (j in i + 1...out.length)
			{
				var o = out[j];
				if (o.strum == n.strum && o.lane == n.lane)
				{
					if (n.beat + n.lengthBeats > o.beat - 0.125)
						n.lengthBeats = Math.max(0, o.beat - n.beat - 0.25);
					if (n.lengthBeats < s.minHold)
						n.lengthBeats = 0;
					break;
				}
			}
		}
		return out;
	}

	/**
		Melody shape: inside a phrase the notes are spread over the lanes by how high they are (its lowest note on
		the left, its highest on the right), and the arrows always move the way the melody moves (up = right,
		down = left, same note = same arrow). Phrases with only a small range fall back to stepping from the last arrow.
	**/
	static function melodyLane(keys:Int, pitch:Int, prevPitch:Int, prevLane:Int, minP:Int, maxP:Int, phraseStart:Bool):Int
	{
		if (keys <= 1)
			return 0;
		var d = prevPitch < 0 ? 0 : pitch - prevPitch;
		if (maxP - minP >= 3)
		{
			var lane = Math.round((pitch - minP) / (maxP - minP) * (keys - 1));
			if (prevLane >= 0 && !phraseStart)
			{
				if (d > 0 && lane <= prevLane)
					lane = prevLane + 1 < keys ? prevLane + 1 : prevLane;
				else if (d < 0 && lane >= prevLane)
					lane = prevLane - 1 >= 0 ? prevLane - 1 : prevLane;
				else if (d == 0)
					lane = prevLane;
			}
			return lane;
		}
		if (prevPitch < 0 || prevLane < 0)
			return Std.int((keys - 1) / 2);
		var step = d == 0 ? 0 : (Math.abs(d) <= 2 ? 1 : (Math.abs(d) <= 7 ? 2 : 3));
		var lane = prevLane + (d > 0 ? step : -step);
		// bounce back from the edges so it keeps moving the way the melody does
		if (lane >= keys)
			lane = Std.int(Math.max(0, prevLane - 1));
		if (lane < 0)
			lane = Std.int(Math.min(keys - 1, prevLane + 1));
		return lane;
	}

	/** One group of notes starting together: the lead note on `lane`, the rest on the nearest free lanes. **/
	static function emitChord(out:Array<ImportedNote>, g:Array<MidiNote>, lane:Int, beat:Float, strum:Int, keepCount:Int, m:MidiFile,
			s:MidiImportSettings):Void
	{
		var chord = g.slice(0, Std.int(Math.min(keepCount, s.keys)));
		var used:Array<Int> = [];
		for (ci in 0...chord.length)
		{
			var n = chord[ci];
			var l = lane;
			if (ci > 0)
			{
				// other chord notes: the nearest free lanes, lower notes to the left
				l = -1;
				for (dist in 1...s.keys)
				{
					if (lane - dist >= 0 && used.indexOf(lane - dist) < 0)
					{
						l = lane - dist;
						break;
					}
					if (lane + dist < s.keys && used.indexOf(lane + dist) < 0)
					{
						l = lane + dist;
						break;
					}
				}
				if (l < 0)
					continue;
			}
			used.push(l);
			var len = m.beatOf(n.endTick - n.tick);
			out.push({
				beat: beat,
				lengthBeats: len >= s.minHold ? len : 0,
				lane: l,
				strum: strum,
				pitch: n.pitch,
				weight: weightOf(beat),
				type: velocityType(s, n.velocity)
			});
		}
	}

	static function snapBeat(beat:Float, s:MidiImportSettings):Float
	{
		if (s.snap <= 0)
			return beat;
		var grid = 4 / s.snap;
		var target = Math.round(beat / grid) * grid;
		return beat + (target - beat) * s.snapStrength;
	}

	/** White-key number (C D E F G A B = 0-6, next octave 7…); black keys count as the white key below. **/
	static function whiteIndex(p:Int):Int
	{
		var inOct = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6][p % 12];
		return Std.int(p / 12) * 7 + inOct;
	}

	/** How important a note is for easier charts: on the beat > half beat > quarter > the rest. **/
	static function weightOf(beat:Float):Float
	{
		var f = beat - Math.floor(beat);
		var eps = 0.02;
		if (f < eps || f > 1 - eps)
			return (Math.round(beat) % 2 == 0 ? 4 : 3);
		if (Math.abs(f - 0.5) < eps)
			return 2;
		if (Math.abs(f - 0.25) < eps || Math.abs(f - 0.75) < eps)
			return 1;
		return 0;
	}

	/**
		An easier version: keep `keep` (0-1) of each side's notes, never two closer than `minGap` beats; holds shorter
		than `minHold` beats become taps and at most `maxChord` notes are kept at once. Which notes stay: strong
		beats first, then the notes that give the melody its shape (the first note after a rest, its highest and
		lowest points and where it turns round), then held notes.
	**/
	public static function thin(notes:Array<ImportedNote>, keep:Float, minGap:Float, minHold:Float, maxChord:Int = 99):Array<ImportedNote>
	{
		var out:Array<ImportedNote> = [];
		for (strum in 0...2)
		{
			var side = [for (n in notes) if (n.strum == strum) n];
			side.sort(function(a, b) return a.beat < b.beat ? -1 : (a.beat > b.beat ? 1 : b.pitch - a.pitch));
			// how much each note matters (same order as `side`)
			var score:Array<Float> = [for (n in side) n.weight + (n.lengthBeats > 0 ? 0.5 : 0)];
			// the lead (highest) note of each moment, in time order (indexes into `side`)
			var leads:Array<Int> = [];
			for (i in 0...side.length)
				if (leads.length == 0 || Math.abs(side[leads[leads.length - 1]].beat - side[i].beat) > 0.001)
					leads.push(i);
			for (li in 0...leads.length)
			{
				var n = side[leads[li]];
				var prev = li > 0 ? side[leads[li - 1]] : null;
				var next = li + 1 < leads.length ? side[leads[li + 1]] : null;
				if (prev == null || n.beat - (prev.beat + Math.max(prev.lengthBeats, 0.25)) >= 0.75)
					score[leads[li]] += 1.5; // first note after a rest
				if (prev != null && next != null)
				{
					var up = n.pitch - prev.pitch, down = next.pitch - n.pitch;
					if ((up > 0 && down < 0) || (up < 0 && down > 0))
						score[leads[li]] += 1; // the melody turns round here (a peak or a dip)
				}
			}
			var target = Std.int(Math.ceil(side.length * keep));
			var order = [for (i in 0...side.length) i];
			order.sort(function(a, b)
			{
				if (score[a] != score[b])
					return score[a] > score[b] ? -1 : 1;
				// ties: earlier first
				if (side[a].beat != side[b].beat)
					return side[a].beat < side[b].beat ? -1 : 1;
				return side[b].pitch - side[a].pitch;
			});
			var ranked = [for (i in order) side[i]];
			var chosen:Array<ImportedNote> = [];
			for (n in ranked)
			{
				if (chosen.length >= target)
					break;
				var close = false;
				var together = 0;
				for (c in chosen)
				{
					if (c.beat == n.beat)
						together++;
					else if (Math.abs(c.beat - n.beat) < minGap - 0.001)
					{
						close = true;
						break;
					}
				}
				if (!close && together < maxChord)
					chosen.push(n);
			}
			for (n in chosen)
				out.push({
					beat: n.beat,
					lengthBeats: n.lengthBeats >= minHold ? n.lengthBeats : 0,
					lane: n.lane,
					strum: n.strum,
					pitch: n.pitch,
					weight: n.weight,
					type: n.type
				});
		}
		out.sort(function(a, b) return a.beat < b.beat ? -1 : (a.beat > b.beat ? 1 : 0));
		return out;
	}

	/** Problems worth a look: overlapping notes on one arrow, holds over other notes, very fast streams. **/
	public static function problems(notes:Array<ImportedNote>, m:MidiFile):Array<{beat:Float, text:String}>
	{
		var out:Array<{beat:Float, text:String}> = [];
		var last:Map<String, ImportedNote> = new Map();
		for (n in notes)
		{
			var k = n.strum + ":" + n.lane;
			var p = last.get(k);
			if (p != null && n.beat - p.beat < 0.06)
				out.push({beat: n.beat, text: (n.strum == 0 ? "Player" : "Opponent") + ": two notes on the same arrow at once"});
			else if (p != null && p.lengthBeats > 0 && p.beat + p.lengthBeats > n.beat)
				out.push({beat: n.beat, text: (n.strum == 0 ? "Player" : "Opponent") + ": a hold runs into the next note"});
			last.set(k, n);
		}
		// streams: 8+ notes in a row each less than a 1/16 apart (at the MIDI's first tempo)
		for (strum in 0...2)
		{
			var side = [for (n in notes) if (n.strum == strum) n];
			var run = 1;
			for (i in 1...side.length)
			{
				if (side[i].beat - side[i - 1].beat < 0.2499 && side[i].beat != side[i - 1].beat)
					run++;
				else
				{
					if (run >= 8)
						out.push({beat: side[i - run].beat, text: (strum == 0 ? "Player" : "Opponent") + ": very fast stream (" + run + " notes)"});
					run = 1;
				}
			}
		}
		out.sort(function(a, b) return a.beat < b.beat ? -1 : 1);
		return out;
	}
}
