package;

import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.math.FlxPoint;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;

class GameOverSubstate extends MusicBeatSubstate
{
	var bf:Boyfriend;
	var camFollow:FlxObject;

	var stageSuffix:String = "";

	var style:MenuData.GameOverStyle;

	public function new(x:Float, y:Float)
	{
		var song = PlayState.SONG;
		style = MenuData.pickStyle(song != null ? song.song : "", song != null ? song.player1 : "bf", PlayState.isPixelStage, song);
		var daBf:String = style.character;

		super();

		Conductor.songPosition = 0;

		bf = new Boyfriend(x, y, daBf);
		add(bf);

		camFollow = new FlxObject(bf.getGraphicMidpoint().x, bf.getGraphicMidpoint().y, 1, 1);
		add(camFollow);

		if (style.deathSound != "")
			FlxG.sound.play(Paths.sound(style.deathSound));
		Conductor.changeBPM(style.bpm);

		FlxG.camera.scroll.set();
		FlxG.camera.target = null;
		if (style.zoom != null && style.zoom > 0)
			flixel.tweens.FlxTween.tween(FlxG.camera, {zoom: style.zoom}, 1.2, {ease: flixel.tweens.FlxEase.quadOut});

		bf.playAnim('firstDeath');
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (controls.ACCEPT)
		{
			endBullshit();
		}

		if (controls.BACK)
		{
			FlxG.sound.music.stop();

			if (PlayState.isStoryMode)
				FlxG.switchState(new StoryMenuState());
			else
				FlxG.switchState(new FreeplayState());
		}

		if (bf.animation.curAnim != null && bf.animation.curAnim.name == 'firstDeath' && bf.animation.curAnim.curFrame == 12)
		{
			FlxG.camera.follow(camFollow, LOCKON, 0.01);
		}

		if (bf.animation.curAnim != null && bf.animation.curAnim.name == 'firstDeath' && bf.animation.curAnim.finished)
		{
			if (style.loopMusic != "")
				FlxG.sound.playMusic(Paths.music(style.loopMusic));
		}

		if (FlxG.sound.music != null && FlxG.sound.music.playing)
		{
			Conductor.songPosition = FlxG.sound.music.time;
		}
	}

	override function beatHit()
	{
		super.beatHit();

		FlxG.log.add('beat');
	}

	var isEnding:Bool = false;

	function endBullshit():Void
	{
		if (!isEnding)
		{
			isEnding = true;
			bf.playAnim('deathConfirm', true);
			if (FlxG.sound.music != null)
				FlxG.sound.music.stop();
			if (style.retrySound != "")
				FlxG.sound.play(Paths.music(style.retrySound));
			new FlxTimer().start(0.7, function(tmr:FlxTimer)
			{
				FlxG.camera.fade(FlxColor.BLACK, 2, false, function()
				{
					FlxG.switchState(new PlayState());
				});
			});
		}
	}
}
