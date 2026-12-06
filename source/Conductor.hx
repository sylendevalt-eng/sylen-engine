package;

import Song.SwagSong;

/**
 * ...
 * @author
 */
typedef BPMChangeEvent =
{
	var stepTime:Float;
	var songTime:Float;
	var bpm:Float;
}

class Conductor
{
	public static var bpm:Float = 100;
	public static var crochet:Float = ((60 / bpm) * 1000); // beats in milliseconds
	public static var stepCrochet:Float = crochet / 4; // steps in milliseconds
	public static var songPosition:Float;
	public static var lastSongPos:Float;
	public static var offset:Float = 0;

	public static var safeFrames:Int = 10;
	public static var safeZoneOffset:Float = (safeFrames / 60) * 1000; // is calculated in create(), is safeFrames in milliseconds

	public static var bpmChangeMap:Array<BPMChangeEvent> = [];

	public function new()
	{
	}

	public static function mapBPMChanges(song:SwagSong)
	{
		bpmChangeMap = [];

		var curBPM:Float = song.bpm;
		var totalSteps:Float = 0;
		var totalPos:Float = 0;
		for (i in 0...song.notes.length)
		{
			if (song.notes[i].changeBPM && song.notes[i].bpm != curBPM)
			{
				curBPM = song.notes[i].bpm;
				var event:BPMChangeEvent = {
					stepTime: totalSteps,
					songTime: totalPos,
					bpm: curBPM
				};
				bpmChangeMap.push(event);
			}

			var deltaSteps:Float = sectionSteps(song.notes[i]);
			totalSteps += deltaSteps;
			totalPos += ((60 / curBPM) * 1000 / 4) * deltaSteps;
		}
	}

	/** Length of a section in steps, using the exact beat count when the chart has one. **/
	public static function sectionSteps(sec:Section.SwagSection):Float
	{
		if (sec.sectionBeats != null && !Math.isNaN(sec.sectionBeats) && sec.sectionBeats > 0)
			return sec.sectionBeats * 4;
		return sec.lengthInSteps;
	}

	/** Index of the section playing at `time` ms (time-based, so sections of any length work). **/
	public static function sectionIndexAt(song:SwagSong, time:Float):Int
	{
		if (song == null || song.notes == null || song.notes.length == 0)
			return 0;
		var curBPM:Float = song.bpm;
		var pos:Float = 0;
		for (i in 0...song.notes.length)
		{
			var sec = song.notes[i];
			if (sec.changeBPM && sec.bpm > 0)
				curBPM = sec.bpm;
			var len = ((60 / curBPM) * 1000 / 4) * sectionSteps(sec);
			if (time < pos + len)
				return i;
			pos += len;
		}
		return song.notes.length; // past the end (callers check for null)
	}

	public static function changeBPM(newBpm:Float)
	{
		// a broken BPM (0, negative, not a number, huge) would stop the song clock
		if (Math.isNaN(newBpm) || newBpm <= 0)
			newBpm = bpm > 0 ? bpm : 100;
		bpm = Math.min(newBpm, chart.ChartData.Chart.MAX_BPM);

		crochet = ((60 / bpm) * 1000);
		stepCrochet = crochet / 4;
	}
}
