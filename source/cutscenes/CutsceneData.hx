package cutscenes;

import haxe.Json;

using StringTools;

/**
	One thing that happens in a cutscene, at `time` seconds from its start.
	type: anim, move, camera, sound, music, stopmusic, show, hide, picture, dialogue, fade, flash, waitenter, video, end
**/
typedef CutStep =
{
	var time:Float;
	var type:String;
	/** bf / dad / gf, a stage object's name, or a picture's id. **/
	@:optional var target:String;
	@:optional var anim:String;
	@:optional var x:Float;
	@:optional var y:Float;
	/** move: x/y are added to where it is (true) or are its new place (false). **/
	@:optional var relative:Bool;
	@:optional var zoom:Float;
	@:optional var duration:Float;
	@:optional var ease:String;
	/** sound / music / picture / dialogue / video file name. **/
	@:optional var file:String;
	@:optional var volume:Float;
	@:optional var loop:Bool;
	@:optional var color:String;
	@:optional var alpha:Float;
	@:optional var scale:Float;
	/** picture: in front of the characters (true) or behind them. **/
	@:optional var front:Bool;
}

typedef CutsceneFile =
{
	var steps:Array<CutStep>;
	/** Enter skips it. **/
	@:optional var skippable:Bool;
	/** Hide the arrows, health bar and score while it plays. **/
	@:optional var hideHud:Bool;
}

class CutsceneData
{
	public static var TYPES = [
		"anim", "move", "camera", "sound", "music", "stopmusic", "show", "hide", "picture", "dialogue", "fade", "flash", "waitenter", "video", "end"
	];

	public static var NAMES:Map<String, String> = [
		"anim" => "Animation", "move" => "Move", "camera" => "Camera", "sound" => "Sound", "music" => "Music", "stopmusic" => "Stop music",
		"show" => "Show", "hide" => "Hide", "picture" => "Add picture", "dialogue" => "Dialogue", "fade" => "Fade screen", "flash" => "Flash",
		"waitenter" => "Wait for Enter", "video" => "Video", "end" => "End"
	];

	public static var EASES = ["linear", "quadOut", "quadIn", "quadInOut", "cubeOut", "cubeInOut", "sineInOut", "backOut", "elasticOut", "bounceOut"];

	public static inline function fileName(end:Bool):String
		return end ? "cutsceneEnd.json" : "cutscene.json";

	public static function key(song:String, end:Bool):String
		return "data/" + Paths.formatSong(song) + "/" + fileName(end);

	public static function forSong(song:String, end:Bool):CutsceneFile
	{
		var raw = Paths.getText(key(song, end));
		if (raw == null || raw.trim() == "")
			return null;
		try
		{
			var f = parse(raw);
			return f.steps.length > 0 ? f : null;
		}
		catch (e:Dynamic)
		{
			ModNotices.problem(key(song, end) + " has a mistake (" + ModNotices.why(e) + "): the cutscene is skipped");
			return null;
		}
	}

	public static function parse(raw:String):CutsceneFile
	{
		var d:Dynamic = Json.parse(raw);
		var f:CutsceneFile = {steps: [], skippable: d.skippable != false, hideHud: d.hideHud != false};
		var list:Array<Dynamic> = d.steps;
		if (list != null)
			for (s in list)
				if (s != null && s.type != null && TYPES.indexOf(s.type) >= 0)
				{
					if (s.time == null || Math.isNaN(s.time))
						s.time = 0;
					f.steps.push(s);
				}
		sort(f);
		return f;
	}

	public static function sort(f:CutsceneFile):Void
	{
		// stable sort by time (steps at the same time keep their order)
		var indexed = [for (i in 0...f.steps.length) {i: i, s: f.steps[i]}];
		indexed.sort(function(a, b) return a.s.time < b.s.time ? -1 : (a.s.time > b.s.time ? 1 : a.i - b.i));
		f.steps = [for (x in indexed) x.s];
	}

	public static function toText(f:CutsceneFile):String
		return Json.stringify({skippable: f.skippable != false, hideHud: f.hideHud != false, steps: f.steps}, null, "\t");

	/** When the last step finishes (seconds). **/
	public static function length(f:CutsceneFile):Float
	{
		var t = 0.0;
		for (s in f.steps)
		{
			var d = s.duration != null && s.duration > 0 ? s.duration : 0;
			if (s.type == "end")
				return s.time;
			t = Math.max(t, s.time + d);
		}
		return t;
	}

	public static function easeFn(name:String):Float->Float
	{
		var f:Dynamic = name == null || name == "" ? null : Reflect.field(flixel.tweens.FlxEase, name);
		return f != null ? f : flixel.tweens.FlxEase.linear;
	}
}
