package editors.chart;

import flixel.FlxG;
import flixel.system.FlxSound;
import openfl.media.Sound;

using StringTools;

/**
	Instrumental + vocals playback for the chart editor.

	Vocals can be one file (`Voices`) or split into player and opponent
	files (`Voices-Player` / `Voices-Opponent`, Psych Engine style).
	Playback speed uses OpenAL's pitch directly, because HaxeFlixel 4's
	`pitch` is not available with this Lime version (same approach Kade
	Engine uses). Speed and pitch change together.
**/
class EditorAudio
{
	public var inst:FlxSound;
	public var vocals:Array<FlxSound> = [];
	/** Which strum line each vocal track belongs to: -1 = both, 0 = player, 1 = opponent. **/
	public var vocalOwners:Array<Int> = [];
	public var vocalPaths:Array<String> = [];
	public var instPath:String;

	public var rate(default, null):Float = 1;

	/**
		The chart's audio offset (Psych style): chart time = audio time + offset.
		Everything here takes and returns chart time; the offset is applied inside.
	**/
	public var offset:Float = 0;

	/** Chart time still to wait before the audio starts (when playing from before the audio's beginning). **/
	var waitMs:Float = 0;
	var waitTime:Float = 0;
	public var playing(default, null):Bool = false;
	public var length(get, never):Float;

	public var instVolume:Float = 1;
	public var vocalVolume:Float = 1;
	public var instMuted:Bool = false;
	public var vocalsMuted:Array<Bool> = [false, false, false];

	public function new() {}

	/** Load sounds from files on disk (or game assets). Missing vocals are allowed. **/
	public function load(instFile:String, vocalFiles:Array<{path:String, owner:Int}>):Void
	{
		destroy();
		instPath = instFile;
		inst = new FlxSound();
		var s = loadSound(instFile);
		if (s != null)
			inst.loadEmbedded(s);
		inst.persist = false;
		FlxG.sound.list.add(inst);
		for (v in vocalFiles)
		{
			var vs = loadSound(v.path);
			if (vs == null)
				continue;
			var snd = new FlxSound().loadEmbedded(vs);
			FlxG.sound.list.add(snd);
			vocals.push(snd);
			vocalOwners.push(v.owner);
			vocalPaths.push(v.path);
		}
		applyVolumes();
	}

	public static function loadSound(path:String):Sound
	{
		if (path == null)
			return null;
		#if sys
		if (sys.FileSystem.exists(path))
		{
			try
			{
				return Sound.fromFile(path);
			}
			catch (e:Dynamic)
			{
				trace('Could not load $path: $e');
				return null;
			}
		}
		#end
		if (openfl.utils.Assets.exists(path))
			return openfl.utils.Assets.getSound(path);
		return null;
	}

	public function hasInst():Bool
		return inst != null && inst.length > 0;

	function get_length():Float
		return hasInst() ? inst.length + offset : 0;

	public var time(get, never):Float;

	function get_time():Float
	{
		if (waitMs > 0)
			return waitTime;
		return inst != null ? inst.time + offset : 0;
	}

	public function play(fromTime:Float):Void
	{
		if (!hasInst())
			return;
		playing = true;
		fromTime -= offset; // chart time -> audio time
		if (fromTime < 0)
		{
			// Before the audio starts: wait, then start at 0
			waitMs = -fromTime;
			waitTime = fromTime + offset;
			inst.pause();
			for (v in vocals)
				v.pause();
			return;
		}
		waitMs = 0;
		inst.play(true, fromTime);
		for (v in vocals)
			if (fromTime < v.length)
				v.play(true, fromTime);
		applyRate();
		applyVolumes();
	}

	public function pause():Void
	{
		playing = false;
		waitMs = 0;
		if (inst != null)
			inst.pause();
		for (v in vocals)
			v.pause();
	}

	public function seek(t:Float):Void
	{
		if (playing)
			play(t);
	}

	/** Keep vocals in line with the instrumental. Call every frame while playing. **/
	public function sync():Void
	{
		if (!playing || inst == null)
			return;
		if (waitMs > 0)
		{
			var step = FlxG.elapsed * 1000 * rate;
			waitMs -= step;
			waitTime += step;
			if (waitMs <= 0)
			{
				waitMs = 0;
				inst.play(true, 0);
				for (v in vocals)
					v.play(true, 0);
				applyRate();
				applyVolumes();
			}
			return;
		}
		if (!inst.playing)
		{
			// Song ended
			playing = false;
			for (v in vocals)
				v.pause();
			return;
		}
		var t = inst.time;
		for (v in vocals)
			if (v.playing && Math.abs(v.time - t) > 40 * rate && t < v.length)
			{
				v.time = t;
				applyRateTo(v, rate);
			}
	}

	public function setRate(r:Float):Void
	{
		if (r < 0.25)
			r = 0.25;
		if (r > 3)
			r = 3;
		rate = Math.round(r * 100) / 100;
		applyRate();
	}

	public function applyRate():Void
	{
		if (inst != null)
			applyRateTo(inst, rate);
		for (v in vocals)
			applyRateTo(v, rate);
	}

	/** Set OpenAL pitch on a playing sound and fix Lime's "song finished" timer to match the new speed. **/
	public static function applyRateTo(snd:FlxSound, r:Float):Void
	{
		#if cpp
		@:privateAccess {
			if (snd == null || snd._channel == null)
				return;
			var src:lime.media.AudioSource = snd._channel.__source;
			if (src == null || src.__backend == null)
				return;
			var be = src.__backend;
			if (be.handle == null)
				return;
			lime.media.openal.AL.sourcef(be.handle, lime.media.openal.AL.PITCH, r);
			if (be.playing && be.timer != null)
			{
				be.timer.stop();
				var remaining = (be.getLength() - be.getCurrentTime()) / r;
				if (remaining < 1)
					remaining = 1;
				be.timer = new haxe.Timer(Std.int(remaining));
				be.timer.run = be.timer_onRun;
			}
		}
		#end
	}

	public function applyVolumes():Void
	{
		if (inst != null)
			inst.volume = instMuted ? 0 : instVolume;
		for (i in 0...vocals.length)
		{
			var o = vocalOwners[i];
			var idx = o < 0 ? 2 : o;
			vocals[i].volume = vocalsMuted[idx] ? 0 : vocalVolume;
		}
	}

	public function hasSplitVocals():Bool
		return vocalOwners.indexOf(0) >= 0 || vocalOwners.indexOf(1) >= 0;

	public function destroy():Void
	{
		playing = false;
		if (inst != null)
		{
			inst.stop();
			FlxG.sound.list.remove(inst);
			inst.destroy();
			inst = null;
		}
		for (v in vocals)
		{
			v.stop();
			FlxG.sound.list.remove(v);
			v.destroy();
		}
		vocals = [];
		vocalOwners = [];
		vocalPaths = [];
	}
}
