package;

import Section.SwagSection;
import chart.ChartData;
import chart.ChartIO;
import lime.utils.Assets;

using StringTools;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;
	var player1:String;
	var player2:String;
	var validScore:Bool;
	@:optional var gfVersion:String;
	@:optional var stage:String;
	@:optional var offset:Float;
	/** Lanes per side (1-9). Missing = 4. **/
	@:optional var keys:Int;
	/** Lanes per side the notes are numbered with (more than keys when a Change Key Amount event adds lanes). **/
	@:optional var stride:Int;
	/** SylenEngine camera settings (see chart.CameraSettings), as JSON. **/
	@:optional var camera:Dynamic;
	/** Psych: the song's note skin (an image name, e.g. "NOTE_assets_circle"). **/
	@:optional var arrowSkin:String;
	/** Psych: the song's splash picture. **/
	@:optional var splashSkin:String;
	/** SylenEngine: false = no 3-2-1-Go at the start (a short silent wait instead). **/
	@:optional var countdown:Bool;
	/** SylenEngine: countdown style name (empty = automatic). **/
	@:optional var countdownStyle:String;
	/** SylenEngine: the song starts covered in this colour (Screen Flash layer 1, until its next flash). **/
	@:optional var startCover:String;
	/** Artist / charter when the chart file has them (V-Slice style); the song credit card's own file wins. **/
	@:optional var artist:String;
	@:optional var charter:String;
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var speed:Float = 1;

	public var player1:String = 'bf';
	public var player2:String = 'dad';

	/**
		The chart most recently loaded through `loadFromJson`, in SylenEngine's
		own model (absolute lanes, note types, events). The game still plays from
		the returned SwagSong; this is kept for newer systems (editor, events).
	**/
	public static var lastChart:Chart;

	/** Chart file name and folder of the last loadFromJson (for hot reload). **/
	public static var lastName:String;
	public static var lastFolder:String;

	public function new(song, notes, bpm)
	{
		this.song = song;
		this.notes = notes;
		this.bpm = bpm;
	}

	/** Path of a song's chart inside the game folder, e.g. assets/data/bopeebo/bopeebo-hard.json **/
	public static function chartPath(jsonInput:String, folder:String):String
		return Paths.pathOf('data/' + Paths.formatSong(folder) + '/' + jsonInput.toLowerCase() + '.json');

	public static function loadFromJson(jsonInput:String, ?folder:String):SwagSong
	{
		if (folder == null)
			folder = jsonInput;
		var path = chartPath(jsonInput, folder);
		var raw = readText(path);
		if (raw == null)
			throw 'Chart not found: $path';
		lastName = jsonInput;
		lastFolder = folder;
		var chart = ChartIO.parse(raw, path);
		// Psych-style events.json shared by all difficulties
		var eventsRaw = Paths.getText('data/' + Paths.formatSong(folder) + '/events.json');
		if (eventsRaw != null)
		{
			try
			{
				ChartIO.mergeEventsFile(chart, eventsRaw);
			}
			catch (e:Dynamic)
			{
				ModNotices.problem('data/' + Paths.formatSong(folder) + '/events.json has a mistake (' + ModNotices.why(e) + '): its events are skipped');
			}
		}
		lastChart = chart;
		return ChartIO.toSwagSong(chart);
	}

	/** Kept for compatibility with older code: parse chart text into a SwagSong. **/
	public static function parseJSONshit(rawJson:String):SwagSong
	{
		var chart = ChartIO.parse(rawJson);
		lastChart = chart;
		return ChartIO.toSwagSong(chart);
	}

	/**
		Read a text file. On desktop the file on disk wins, so charts saved by the
		editor (or edited by hand) are picked up without rebuilding the game.
	**/
	public static function readText(path:String):String
	{
		#if sys
		if (sys.FileSystem.exists(path))
			return sys.io.File.getContent(path);
		#end
		if (Assets.exists(path))
			return Assets.getText(path);
		return null;
	}
}
