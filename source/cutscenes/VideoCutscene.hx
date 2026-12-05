package cutscenes;

import flixel.FlxG;

/**
	Plays a video (videos/<name>.mp4, from mods or the game) over everything, then calls onDone.
	Enter skips it when skippable. Where videos can't play (no video library), onDone runs at once.
**/
class VideoCutscene
{
	public static function path(name:String):String
	{
		for (ext in ["", ".mp4", ".webm", ".mkv"])
		{
			var p = Paths.resolve("videos/" + name + ext);
			if (p != null && (ext != "" || name.indexOf(".") > 0))
				return p;
		}
		return null;
	}

	public static function play(name:String, onDone:Void->Void, skippable:Bool = true):Void
	{
		var p = path(name);
		#if hxCodec
		if (p != null)
		{
			var v = new hxcodec.flixel.FlxVideo();
			var finished = false;
			var check:openfl.events.Event->Void = null;
			function finish()
			{
				if (finished)
					return;
				finished = true;
				FlxG.stage.removeEventListener(openfl.events.Event.ENTER_FRAME, check);
				v.dispose();
				onDone();
			}
			check = function(_)
			{
				if (skippable && (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE || FlxG.keys.justPressed.ESCAPE))
					finish();
			};
			v.onEndReached.add(finish);
			v.onEncounteredError.add(function()
			{
				trace("Video error: " + name);
				finish();
			});
			FlxG.stage.addEventListener(openfl.events.Event.ENTER_FRAME, check);
			if (v.play(p) != 0)
				finish();
			return;
		}
		#end
		trace("Video not played: " + name + (p == null ? " (file not found)" : " (videos not supported in this build)"));
		onDone();
	}
}
