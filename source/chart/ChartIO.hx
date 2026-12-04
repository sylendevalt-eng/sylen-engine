package chart;

import chart.ChartData;
import haxe.Json;

using StringTools;

/**
	Reads and writes chart files.

	Reads:
	 - Psych Engine 1.0 charts (`format: "psych_v1"`, fixed lanes: 0-3 player, 4-7 opponent)
	 - "legacy" charts: original FNF (Week 1-6), Kade Engine and Psych 0.x
	   (lanes relative to `mustHitSection`, `lengthInSteps` or `sectionBeats`,
	   events stored as notes with lane -1, trailing junk after the JSON)
	 - a separate `events.json` (Psych) merged into a chart

	Writes: Psych Engine 1.0 format, so charts made in Claude Engine also play in Psych.
**/
class ChartIO
{
	/** Psych Engine's built-in note types, in the order old charts store them as numbers. **/
	public static var DEFAULT_NOTE_TYPES:Array<String> = ["", "Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];

	/** Problems found while loading (not fatal). Shown by the editor's chart check. **/
	public static var lastWarnings:Array<String> = [];

	/** Remove anything after the last closing brace (some FNF charts have junk there). **/
	public static function cleanJson(raw:String):String
	{
		if (raw == null)
			return null;
		raw = raw.trim();
		// Strip a UTF-8 BOM
		if (raw.length > 0 && raw.charCodeAt(0) == 0xFEFF)
			raw = raw.substr(1);
		var end = raw.lastIndexOf("}");
		if (end >= 0 && end < raw.length - 1)
			raw = raw.substr(0, end + 1);
		return raw;
	}

	/** Parse chart text of any supported format. Throws a readable message if it is not a chart. **/
	public static function parse(raw:String, ?sourcePath:String):Chart
	{
		lastWarnings = [];
		var cleaned = cleanJson(raw);
		if (cleaned == null || cleaned.length == 0)
			throw "The chart file is empty.";
		var root:Dynamic;
		try
		{
			root = Json.parse(cleaned);
		}
		catch (e:Dynamic)
		{
			throw "The chart file is not valid JSON: " + Std.string(e);
		}

		var song:Dynamic = root;
		var wrapped:Dynamic = Reflect.field(root, "song");
		if (wrapped != null && Reflect.isObject(wrapped) && !Std.is(wrapped, String))
			song = wrapped;

		if (Reflect.field(song, "notes") == null)
			throw "This file has no \"notes\" list, so it is not an FNF chart.";

		var fmt:String = Reflect.field(song, "format");
		var chart = new Chart();
		chart.sourcePath = sourcePath;
		var isV1 = fmt != null && fmt.startsWith("psych_v1");
		chart.sourceFormat = isV1 ? "psych_v1" : "legacy";

		readMeta(chart, song);
		// The Claude Engine extra file (<chart>.claude.json) wins over anything in the chart itself.
		var extras = readExtras(sourcePath);
		if (extras != null)
		{
			var k = toFloat(Reflect.field(extras, "keys"));
			if (!Math.isNaN(k))
				chart.meta.keys = Std.int(k);
			chart.meta.camera = CameraSettings.fromJson(Reflect.field(extras, "camera"));
		}
		if (chart.meta.keys < NoteLayout.MIN_KEYS || chart.meta.keys > NoteLayout.MAX_KEYS)
		{
			lastWarnings.push('The chart asks for ${chart.meta.keys} keys; Claude Engine supports 1 to 9. Using ${NoteLayout.clampKeys(chart.meta.keys)}.');
			chart.meta.keys = NoteLayout.clampKeys(chart.meta.keys);
		}
		var K = chart.meta.keys;

		var sections:Array<Dynamic> = Reflect.field(song, "notes");
		var secIndex = 0;
		for (secData in sections)
		{
			var sec = new ChartSection();
			var beats:Null<Float> = Reflect.field(secData, "sectionBeats");
			if (beats == null || Math.isNaN(beats))
			{
				var steps:Null<Float> = Reflect.field(secData, "lengthInSteps");
				beats = (steps != null && !Math.isNaN(steps) && steps > 0) ? steps / 4 : 4;
			}
			if (beats <= 0)
			{
				lastWarnings.push('Section ${secIndex + 1} has a length of $beats beats; using 4.');
				beats = 4;
			}
			sec.beats = beats;
			sec.mustHit = boolField(secData, "mustHitSection", true);
			sec.gfSection = boolField(secData, "gfSection", false);
			sec.altAnim = boolField(secData, "altAnim", false);
			sec.changeBPM = boolField(secData, "changeBPM", false);
			var bpm:Null<Float> = Reflect.field(secData, "bpm");
			sec.bpm = (bpm != null && !Math.isNaN(bpm)) ? bpm : 0;
			if (sec.changeBPM && sec.bpm <= 0)
			{
				lastWarnings.push('Section ${secIndex + 1} changes BPM to ${sec.bpm}; ignoring that change.');
				sec.changeBPM = false;
			}
			chart.sections.push(sec);
			secIndex++;
		}
		chart.rebuildTiming();

		secIndex = 0;
		for (secData in sections)
		{
			var sec = chart.sections[secIndex];
			var list:Array<Dynamic> = Reflect.field(secData, "sectionNotes");
			if (list != null)
			{
				for (n in list)
				{
					if (!Std.is(n, Array))
					{
						lastWarnings.push('Section ${secIndex + 1} contains something that is not a note; skipped.');
						continue;
					}
					var arr:Array<Dynamic> = n;
					var time:Float = toFloat(arr[0]);
					var lane:Float = toFloat(arr[1]);
					if (Math.isNaN(time) || Math.isNaN(lane))
					{
						lastWarnings.push('Section ${secIndex + 1}: a note has an invalid time or lane; skipped.');
						continue;
					}
					if (lane < 0)
					{
						// Old Psych stored events as notes with lane -1: [time, -1, name, v1, v2]
						chart.events.push(new ChartEvent(time, Std.string(arr[2]), strOrEmpty(arr[3]), strOrEmpty(arr[4])));
						continue;
					}
					var laneInt = Std.int(lane);
					var column = laneInt % K;
					var firstHalf = laneInt % (K * 2) < K;
					var isPlayer:Bool;
					if (isV1)
						isPlayer = firstHalf;
					else
						isPlayer = firstHalf ? sec.mustHit : !sec.mustHit;
					if (laneInt > K * 2 - 1)
						lastWarnings.push('Section ${secIndex + 1}: a note uses lane $laneInt (only 0-${K * 2 - 1} exist with $K keys); placed in lane ${laneInt % (K * 2)}.');
					var length:Float = toFloat(arr[2]);
					if (Math.isNaN(length) || length < 0)
						length = 0;
					var type:String = noteTypeOf(arr[3]);
					chart.notes.push(new ChartNote(time, isPlayer ? Chart.PLAYER : Chart.OPPONENT, column, length, type));
				}
			}
			secIndex++;
		}

		var events:Array<Dynamic> = Reflect.field(song, "events");
		if (events != null)
			readEvents(chart, events);

		chart.sortNotes();
		chart.sortEvents();
		return chart;
	}

	/** Psych events: [[time, [[name, v1, v2], ...]], ...] **/
	public static function readEvents(chart:Chart, events:Array<Dynamic>):Void
	{
		for (ev in events)
		{
			if (!Std.is(ev, Array))
				continue;
			var arr:Array<Dynamic> = ev;
			var time = toFloat(arr[0]);
			if (Math.isNaN(time))
				continue;
			if (Std.is(arr[1], Array))
			{
				var subs:Array<Dynamic> = arr[1];
				for (sub in subs)
				{
					if (!Std.is(sub, Array))
						continue;
					var s:Array<Dynamic> = sub;
					chart.events.push(new ChartEvent(time, strOrEmpty(s[0]), strOrEmpty(s[1]), strOrEmpty(s[2])));
				}
			}
			else
			{
				// Very old single-event format: [time, name, v1, v2]
				chart.events.push(new ChartEvent(time, strOrEmpty(arr[1]), strOrEmpty(arr[2]), strOrEmpty(arr[3])));
			}
		}
	}

	/** Merge the events of an `events.json` file into a chart (skips exact duplicates). **/
	public static function mergeEventsFile(chart:Chart, raw:String):Void
	{
		var root:Dynamic = Json.parse(cleanJson(raw));
		var song:Dynamic = root;
		var wrapped:Dynamic = Reflect.field(root, "song");
		if (wrapped != null && Reflect.isObject(wrapped))
			song = wrapped;
		var tmp = new Chart();
		var events:Array<Dynamic> = Reflect.field(song, "events");
		if (events != null)
			readEvents(tmp, events);
		// Legacy events-as-notes inside an events file
		var notes:Array<Dynamic> = Reflect.field(song, "notes");
		if (notes != null)
			for (sec in notes)
			{
				var list:Array<Dynamic> = Reflect.field(sec, "sectionNotes");
				if (list != null)
					for (n in list)
						if (Std.is(n, Array) && toFloat(n[1]) < 0)
							tmp.events.push(new ChartEvent(toFloat(n[0]), strOrEmpty(n[2]), strOrEmpty(n[3]), strOrEmpty(n[4])));
			}
		for (e in tmp.events)
		{
			var dup = false;
			for (o in chart.events)
				if (Math.abs(o.time - e.time) < 0.5 && o.name == e.name && o.value1 == e.value1 && o.value2 == e.value2)
				{
					// Same event in both files: keep one, remember it lives in both.
					o.shared = true;
					dup = true;
					break;
				}
			if (!dup)
			{
				e.shared = true;
				e.local = false;
				chart.events.push(e);
			}
		}
		chart.sortEvents();
	}

	static function readMeta(chart:Chart, song:Dynamic):Void
	{
		var m = chart.meta;
		var known = [
			"song", "notes", "events", "bpm", "needsVoices", "speed", "offset", "player1", "player2", "player3", "gfVersion", "stage", "format",
			"validScore", "sections", "sectionLengths", "keys", "mania"
		];
		m.song = strOr(Reflect.field(song, "song"), "Untitled");
		var bpm = toFloat(Reflect.field(song, "bpm"));
		if (Math.isNaN(bpm) || bpm <= 0)
		{
			lastWarnings.push('The chart has no valid BPM; using 100.');
			bpm = 100;
		}
		m.bpm = bpm;
		var speed = toFloat(Reflect.field(song, "speed"));
		m.speed = (Math.isNaN(speed) || speed <= 0) ? 1 : speed;
		m.needsVoices = boolField(song, "needsVoices", true);
		var offset = toFloat(Reflect.field(song, "offset"));
		m.offset = Math.isNaN(offset) ? 0 : offset;
		m.player1 = strOr(Reflect.field(song, "player1"), "bf");
		m.player2 = strOr(Reflect.field(song, "player2"), "dad");
		var gf:String = Reflect.field(song, "gfVersion");
		if (gf == null)
			gf = Reflect.field(song, "player3");
		m.gfVersion = strOr(gf, "gf");
		m.stage = strOr(Reflect.field(song, "stage"), "");
		var keys = toFloat(Reflect.field(song, "keys"));
		var mania = toFloat(Reflect.field(song, "mania")); // Shaggy mod charts
		if (!Math.isNaN(keys))
			m.keys = Std.int(keys);
		else if (!Math.isNaN(mania))
			m.keys = NoteLayout.keysFromMania(Std.int(mania));
		else
			m.keys = 4;
		for (f in Reflect.fields(song))
			if (known.indexOf(f) < 0)
				m.extraFields.set(f, Reflect.field(song, f));
	}

	/** Serialize a chart to Psych Engine 1.0 JSON text. **/
	public static function toPsychJson(chart:Chart):String
	{
		chart.sortNotes();
		chart.sortEvents();
		chart.rebuildTiming();
		// Make sure every note has a section to live in.
		var lastNoteEnd:Float = 0;
		for (n in chart.notes)
			if (n.time > lastNoteEnd)
				lastNoteEnd = n.time;
		chart.ensureSectionsUntil(lastNoteEnd + 1);

		var secNotes:Array<Array<String>> = [for (s in chart.sections) []];
		for (n in chart.notes)
		{
			var i = chart.sectionAtTime(n.time);
			if (i >= secNotes.length)
				i = secNotes.length - 1;
			var lane = n.column + (n.strum == Chart.PLAYER ? 0 : chart.meta.keys);
			var parts = [num(n.time), Std.string(lane), num(n.length)];
			if (n.type != null && n.type.length > 0)
				parts.push(Json.stringify(n.type));
			secNotes[i].push("[" + parts.join(",") + "]");
		}

		var m = chart.meta;
		var b = new StringBuf();
		b.add("{\n");
		b.add('\t"song": ${Json.stringify(m.song)},\n');
		b.add('\t"bpm": ${num(m.bpm)},\n');
		b.add('\t"speed": ${num(m.speed)},\n');
		b.add('\t"offset": ${num(m.offset)},\n');
		b.add('\t"needsVoices": ${m.needsVoices},\n');
		b.add('\t"player1": ${Json.stringify(m.player1)},\n');
		b.add('\t"player2": ${Json.stringify(m.player2)},\n');
		b.add('\t"gfVersion": ${Json.stringify(m.gfVersion)},\n');
		b.add('\t"stage": ${Json.stringify(m.stage)},\n');
		for (k in m.extraFields.keys())
			b.add('\t${Json.stringify(k)}: ${Json.stringify(m.extraFields.get(k))},\n');
		// Shaggy's mod reads "mania" for 6, 7 and 9 keys. The real key count is in the .claude.json file.
		if (NoteLayout.maniaFromKeys(m.keys) > 0)
			b.add('\t"mania": ${NoteLayout.maniaFromKeys(m.keys)},\n');

		b.add('\t"events": ' + eventsArrayJson(chart.events) + ",\n");

		b.add('\t"notes": [\n');
		for (si in 0...chart.sections.length)
		{
			var s = chart.sections[si];
			b.add("\t\t{\n");
			b.add('\t\t\t"sectionBeats": ${num(s.beats)},\n');
			b.add('\t\t\t"mustHitSection": ${s.mustHit},\n');
			b.add('\t\t\t"gfSection": ${s.gfSection},\n');
			b.add('\t\t\t"altAnim": ${s.altAnim},\n');
			b.add('\t\t\t"changeBPM": ${s.changeBPM},\n');
			b.add('\t\t\t"bpm": ${num(s.changeBPM ? s.bpm : chart.sectionBpm(si))},\n');
			b.add('\t\t\t"sectionNotes": [' + secNotes[si].join(",") + "]\n");
			b.add("\t\t}" + (si < chart.sections.length - 1 ? "," : "") + "\n");
		}
		b.add("\t],\n");
		b.add('\t"format": "psych_v1"\n');
		b.add("}\n");
		return b.toString();
	}

	/** `songs/x/x-hard.json` -> `songs/x/x-hard.claude.json` **/
	public static function extrasPath(chartPath:String):String
	{
		if (chartPath == null)
			return null;
		var base = chartPath.toLowerCase().endsWith(".json") ? chartPath.substr(0, chartPath.length - 5) : chartPath;
		return base + ".claude.json";
	}

	/** What a chart's extra file holds (null when it needs none: 4 keys and default camera). **/
	public static function extrasFor(chart:Chart):Dynamic
	{
		if (chart.meta.keys == 4 && chart.meta.camera.isDefault())
			return null;
		var d:Dynamic = {keys: chart.meta.keys};
		if (!chart.meta.camera.isDefault())
			d.camera = chart.meta.camera.toJson();
		return d;
	}

	/** Claude Engine's extra settings for a chart (key count…), or null if there is no extra file. **/
	public static function readExtras(chartPath:String):Dynamic
	{
		var p = extrasPath(chartPath);
		if (p == null)
			return null;
		var raw:String = null;
		#if sys
		if (sys.FileSystem.exists(p))
			raw = sys.io.File.getContent(p);
		#end
		if (raw == null && lime.utils.Assets.exists(p))
			raw = lime.utils.Assets.getText(p);
		if (raw == null)
			return null;
		try
		{
			return Json.parse(cleanJson(raw));
		}
		catch (e:Dynamic)
		{
			lastWarnings.push('Could not read ${p}: $e');
			return null;
		}
	}

	/**
		Write (or update) the extra file next to a saved chart. Only written when it carries
		something: a 4-key chart with no extra file gets none, so normal charts stay a single file.
	**/
	public static function writeExtras(chartPath:String, chart:Chart):Void
	{
		#if sys
		var p = extrasPath(chartPath);
		var data:Dynamic = {};
		if (sys.FileSystem.exists(p))
		{
			try
			{
				data = Json.parse(cleanJson(sys.io.File.getContent(p)));
			}
			catch (e:Dynamic)
				data = {};
		}
		else if (chart.meta.keys == 4 && chart.meta.camera.isDefault())
			return;
		Reflect.setField(data, "keys", chart.meta.keys);
		if (chart.meta.camera.isDefault())
			Reflect.deleteField(data, "camera");
		else
			Reflect.setField(data, "camera", chart.meta.camera.toJson());
		sys.io.File.saveContent(p, Json.stringify(data, "\t"));
		#end
	}

	/** Events only, as a Psych `events.json`. **/
	public static function eventsToPsychJson(events:Array<ChartEvent>):String
	{
		return '{\n\t"events": ' + eventsArrayJson(events) + ',\n\t"format": "psych_v1"\n}\n';
	}

	/** Events grouped by time, Psych style: [time, [[name, v1, v2], ...]] **/
	static function eventsArrayJson(evs:Array<ChartEvent>):String
	{
		var sorted = evs.copy();
		sorted.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		var groups:Array<String> = [];
		var i = 0;
		while (i < sorted.length)
		{
			var t = sorted[i].time;
			var subs:Array<String> = [];
			while (i < sorted.length && sorted[i].time == t)
			{
				var e = sorted[i];
				subs.push("[" + Json.stringify(e.name) + "," + Json.stringify(e.value1) + "," + Json.stringify(e.value2) + "]");
				i++;
			}
			groups.push("[" + num(t) + ",[" + subs.join(",") + "]]");
		}
		if (groups.length == 0)
			return "[]";
		return "[\n\t\t" + groups.join(",\n\t\t") + "\n\t]";
	}

	/**
		Convert to the original game's in-memory song format so the existing
		PlayState keeps working unchanged. Lanes become section-relative again.
		Note types are kept as a 4th value in each note.
	**/
	public static function toSwagSong(chart:Chart):Song.SwagSong
	{
		chart.sortNotes();
		chart.rebuildTiming();
		var lastNote:Float = 0;
		for (n in chart.notes)
			if (n.endTime() > lastNote)
				lastNote = n.endTime();
		chart.ensureSectionsUntil(lastNote + 1);

		var secs:Array<Section.SwagSection> = [];
		for (si in 0...chart.sections.length)
		{
			var s = chart.sections[si];
			secs.push({
				sectionNotes: [],
				lengthInSteps: Math.round(s.beats * 4),
				sectionBeats: s.beats,
				typeOfSection: 0,
				mustHitSection: s.mustHit,
				gfSection: s.gfSection,
				bpm: chart.sectionBpm(si),
				changeBPM: s.changeBPM,
				altAnim: s.altAnim
			});
		}
		for (n in chart.notes)
		{
			var i = chart.sectionAtTime(n.time);
			if (i >= secs.length)
				i = secs.length - 1;
			var sec = secs[i];
			var isPlayer = n.strum == Chart.PLAYER;
			var lane = n.column + ((isPlayer == sec.mustHitSection) ? 0 : chart.meta.keys);
			sec.sectionNotes.push([n.time, lane, n.length, n.type]);
		}
		return {
			song: chart.meta.song,
			notes: secs,
			bpm: chart.meta.bpm,
			needsVoices: chart.meta.needsVoices,
			speed: chart.meta.speed,
			player1: chart.meta.player1,
			player2: chart.meta.player2,
			gfVersion: chart.meta.gfVersion,
			stage: chart.meta.stage,
			offset: chart.meta.offset,
			keys: chart.meta.keys,
			camera: chart.meta.camera.toJson(),
			// Psych note skin fields (kept in extraFields, written back unchanged when saving)
			arrowSkin: chart.meta.extraFields.exists("arrowSkin") ? Std.string(chart.meta.extraFields.get("arrowSkin")) : null,
			splashSkin: chart.meta.extraFields.exists("splashSkin") ? Std.string(chart.meta.extraFields.get("splashSkin")) : null,
			countdown: chart.meta.extraFields.get("countdown") != false,
			countdownStyle: extraString(chart, "countdownStyle"),
			artist: extraString(chart, "artist"),
			charter: extraString(chart, "charter"),
			validScore: true
		};
	}

	// ---------- helpers ----------

	static function extraString(chart:Chart, key:String):String
		return chart.meta.extraFields.exists(key) && chart.meta.extraFields.get(key) != null ? Std.string(chart.meta.extraFields.get(key)) : null;

	/** Write numbers compactly: 100 not 100.0, at most 3 decimals for ms values. **/
	public static function num(v:Float):String
	{
		if (Math.isNaN(v))
			return "0";
		var r = Math.round(v * 1000) / 1000;
		if (r == Math.ffloor(r) && Math.abs(r) < 1e15)
			return Std.string(Std.int(r));
		return Std.string(r);
	}

	static function noteTypeOf(v:Dynamic):String
	{
		if (v == null)
			return "";
		if (Std.is(v, String))
			return v;
		if (Std.is(v, Bool))
			return v ? "Alt Animation" : ""; // Week 7 / Kade alt-note flag
		var f = toFloat(v);
		if (!Math.isNaN(f))
		{
			var i = Std.int(f);
			if (i >= 0 && i < DEFAULT_NOTE_TYPES.length)
				return DEFAULT_NOTE_TYPES[i];
		}
		return "";
	}

	static function toFloat(v:Dynamic):Float
	{
		if (v == null)
			return Math.NaN;
		if (Std.is(v, Float) || Std.is(v, Int))
			return v;
		if (Std.is(v, String))
			return Std.parseFloat(v);
		if (Std.is(v, Bool))
			return v ? 1 : 0;
		return Math.NaN;
	}

	static function boolField(o:Dynamic, name:String, def:Bool):Bool
	{
		var v:Dynamic = Reflect.field(o, name);
		if (v == null)
			return def;
		if (Std.is(v, Bool))
			return v;
		return toFloat(v) != 0;
	}

	static inline function strOr(v:Dynamic, def:String):String
		return (v == null || Std.string(v).length == 0) ? def : Std.string(v);

	static inline function strOrEmpty(v:Dynamic):String
		return v == null ? "" : Std.string(v);
}
