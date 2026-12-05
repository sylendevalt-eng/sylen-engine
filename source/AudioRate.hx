package;

import flixel.system.FlxSound;

/**
	Song speed (Gameplay changers → Playback rate) for the native builds. The engine's audio library is older than
	Psych Engine's and can't change a sound's speed itself, so this sets OpenAL's pitch on the sound directly and
	re-times the library's "sound finished" timer (it would otherwise fire at the normal-speed moment).
	Call apply() after a sound starts playing and after every jump in its time.
**/
class AudioRate
{
	public static function apply(snd:FlxSound, rate:Float):Void
	{
		#if (cpp && !html5)
		if (snd == null)
			return;
		try
		{
			@:privateAccess
			{
				var ch = snd._channel;
				if (ch == null || ch.__source == null)
					return;
				var be:Dynamic = ch.__source.__backend;
				if (be == null || be.handle == null)
					return;
				lime.media.openal.AL.sourcef(be.handle, lime.media.openal.AL.PITCH, rate);
				// the "finished" timer: what is left, at this speed
				if (be.playing == true)
				{
					var t:haxe.Timer = be.timer;
					if (t != null)
						t.stop();
					var left:Float = (be.getLength() - be.getCurrentTime()) / rate;
					if (left > 0)
					{
						var nt = new haxe.Timer(Std.int(Math.max(1, left)));
						nt.run = be.timer_onRun;
						be.timer = nt;
					}
				}
			}
		}
		catch (e:Dynamic)
			trace("Playback rate: could not change the speed (" + e + ")");
		#end
	}
}
