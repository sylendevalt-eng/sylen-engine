package editors.chart;

import chart.ChartData;
import editors.chart.ChartHistory;

enum CheckLevel
{
	ERROR;
	WARNING;
	INFO;
}

typedef CheckIssue =
{
	var level:CheckLevel;
	var message:String;
	/** Where to jump to (ms), or -1. **/
	var time:Float;
	/** Notes involved (selected when you jump there). **/
	var notes:Array<ChartNote>;
	/** Optional one-click fix. **/
	@:optional var fixLabel:String;
	@:optional var fix:ChartEdit->Void;
}

/**
	"Chart check": finds common charting mistakes before players do.
	Runs on demand (F9) and before saving.
**/
class ChartChecker
{
	public static inline var STACK_MS:Float = 2;
	public static inline var FAST_JACK_MS:Float = 45;

	public static function run(chart:Chart, audioLengthMs:Float):Array<CheckIssue>
	{
		var out:Array<CheckIssue> = [];
		chart.sortNotes();

		if (chart.meta.bpm <= 0)
			out.push({level: ERROR, message: "The song's BPM is 0 or less.", time: -1, notes: []});

		if (chart.notes.length == 0)
			out.push({level: INFO, message: "The chart has no notes yet.", time: -1, notes: []});

		// Note types with no file (they play as normal notes)
		var unknown:Map<String, Array<ChartNote>> = new Map();
		for (n in chart.notes)
			if (n.type != "" && !notes.NoteTypes.NoteTypes.exists(n.type))
			{
				if (!unknown.exists(n.type))
					unknown.set(n.type, []);
				unknown.get(n.type).push(n);
			}
		for (k in unknown.keys())
		{
			var list = unknown.get(k);
			out.push({
				level: WARNING,
				message: 'Note type "$k" (${list.length} notes) has no file in custom_notetypes/: these notes play as normal notes.',
				time: list[0].time,
				notes: list
			});
		}

		// Group notes by lane, already sorted by time
		var lanes:Map<Int, Array<ChartNote>> = new Map();
		for (n in chart.notes)
		{
			var key = n.strum * 100 + n.column;
			if (!lanes.exists(key))
				lanes.set(key, []);
			lanes.get(key).push(n);

			if (n.time < 0)
				out.push({level: ERROR, message: 'A note is placed before the song starts (${fmt(n.time)}).', time: 0, notes: [n]});
			else if (audioLengthMs > 0 && n.time > audioLengthMs)
				out.push({
					level: WARNING,
					message: 'A note at ${fmt(n.time)} is after the end of the song (${fmt(audioLengthMs)}); players can never hit it.',
					time: n.time,
					notes: [n],
					fixLabel: "Delete it",
					fix: function(e) e.removeNote(n)
				});
		}

		for (key in lanes.keys())
		{
			var list = lanes.get(key);
			for (i in 1...list.length)
			{
				var a = list[i - 1], b = list[i];
				var gap = b.time - a.time;
				if (gap < STACK_MS)
				{
					out.push({
						level: WARNING,
						message: 'Two notes are stacked on the same lane at ${fmt(b.time)} ${sideName(b)}. Players only see one.',
						time: b.time,
						notes: [a, b],
						fixLabel: "Delete the duplicate",
						fix: function(e) e.removeNote(b)
					});
					continue;
				}
				if (a.length > 0 && a.time + a.length > b.time + 1)
				{
					var newLen = Math.max(0, b.time - a.time - 40);
					out.push({
						level: WARNING,
						message: 'A hold at ${fmt(a.time)} ${sideName(a)} goes past the next note on the same lane.',
						time: a.time,
						notes: [a, b],
						fixLabel: "Shorten the hold",
						fix: function(e)
						{
							e.modifyNote(a);
							a.length = newLen;
						}
					});
				}
				else if (gap < FAST_JACK_MS && a.length == 0)
					out.push({
						level: INFO,
						message: 'Very fast repeat (${Math.round(gap)} ms apart) at ${fmt(b.time)} ${sideName(b)}. Is this on purpose?',
						time: b.time,
						notes: [a, b]
					});
			}
		}

		// Camera pointing at a side with no notes while the other side sings
		for (i in 0...chart.sections.length)
		{
			var start = chart.sectionStartTime(i);
			var end = chart.sectionStartTime(i + 1);
			var p = 0, o = 0;
			for (n in chart.notes)
			{
				if (n.time >= end)
					break;
				if (n.time >= start)
				{
					if (n.strum == Chart.PLAYER)
						p++;
					else
						o++;
				}
			}
			var s = chart.sections[i];
			if (s.mustHit && p == 0 && o > 0)
				out.push({level: INFO, message: 'Section ${i + 1}: the camera follows the player, but only the opponent sings.', time: start, notes: []});
			else if (!s.mustHit && o == 0 && p > 0)
				out.push({level: INFO, message: 'Section ${i + 1}: the camera follows the opponent, but only the player sings.', time: start, notes: []});
		}

		var unknownTypes:Map<String, Bool> = new Map();
		for (n in chart.notes)
			if (n.type != "" && ChartDefs.NOTE_TYPES.indexOf(n.type) < 0)
				unknownTypes.set(n.type, true);
		for (t in unknownTypes.keys())
			out.push({level: INFO, message: 'Note type "$t" is custom. It is kept in the chart, but plays as a normal note in Claude Engine.', time: -1, notes: []});

		var unknownEvents:Map<String, Bool> = new Map();
		for (e in chart.events)
			if (ChartDefs.SUPPORTED_IN_GAME.indexOf(e.name) < 0)
				unknownEvents.set(e.name, true);
		for (n in unknownEvents.keys())
			out.push({
				level: INFO,
				message: 'Event "$n" is saved with the chart, but Claude Engine\'s gameplay does not act on it yet.',
				time: -1,
				notes: []
			});

		out.sort(function(a, b)
		{
			var la = levelRank(a.level), lb = levelRank(b.level);
			if (la != lb)
				return la - lb;
			return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0);
		});
		return out;
	}

	static function levelRank(l:CheckLevel):Int
		return switch (l)
		{
			case ERROR: 0;
			case WARNING: 1;
			case INFO: 2;
		};

	static function sideName(n:ChartNote):String
	{
		var dir = ["left", "down", "up", "right"][n.column % 4];
		return '(${n.strum == Chart.PLAYER ? "player" : "opponent"} $dir)';
	}

	public static function fmt(ms:Float):String
	{
		if (ms < 0)
			ms = 0;
		var totalSec = ms / 1000;
		var m = Std.int(totalSec / 60);
		var s = totalSec - m * 60;
		var ss = Std.string(Math.floor(s * 1000) / 1000);
		var whole = Std.int(s);
		var pad = whole < 10 ? "0" : "";
		return '$m:$pad${ss}';
	}
}
