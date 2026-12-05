package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import options.Settings;

/**
	Gameplay changers (Freeplay: Ctrl; pause menu): scroll speed (chart's x N or a fixed speed), song speed,
	health gain / loss, instakill on miss, practice mode, botplay. Up / down picks, left / right changes
	(Shift: bigger steps), Enter switches on / off, R puts the picked one back to normal, Esc closes.
	Botplay and practice mode don't save scores; the other changers do (the results screen lists them).
**/
class GameplayChangersSubState extends MusicBeatSubstate
{
	var rows:Array<{name:String, show:Void->String, change:Int->Void, reset:Void->Void, tip:String}>;
	var texts:Array<FlxText> = [];
	var tipText:FlxText;
	var cur:Int = 0;
	var onDone:Bool->Void;
	var before:String;

	/** onDone(changed) runs when it closes. **/
	public function new(?onDone:Bool->Void)
	{
		super();
		this.onDone = onDone;
		before = state();
		var bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.75;
		bg.scrollFactor.set();
		add(bg);
		var title = new FlxText(0, 40, FlxG.width, "GAMEPLAY CHANGERS", 40);
		title.setFormat("assets/fonts/vcr.ttf", 40, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		add(title);

		inline function x1(v:Float):String
			return (Math.round(v * 100) / 100) + "x";
		rows = [
			{
				name: "Scroll type",
				show: function() return Settings.scrollSpeed > 0 ? "Fixed speed" : "Chart's speed times N",
				change: function(d) Settings.scrollSpeed = Settings.scrollSpeed > 0 ? 0 : 2.5,
				reset: function() Settings.scrollSpeed = 0,
				tip: "Multiply each chart's own note speed, or use one fixed speed for every song."
			},
			{
				name: "Scroll speed",
				show: function() return Settings.scrollSpeed > 0 ? "" + Settings.scrollSpeed : x1(Settings.scrollMult),
				change: function(d)
				{
					var step = FlxG.keys.pressed.SHIFT ? 0.5 : 0.1;
					if (Settings.scrollSpeed > 0)
						Settings.scrollSpeed = Math.round(Math.max(0.5, Math.min(6, Settings.scrollSpeed + d * step)) * 100) / 100;
					else
						Settings.scrollMult = Math.round(Math.max(0.5, Math.min(3, Settings.scrollMult + d * step)) * 100) / 100;
				},
				reset: function()
				{
					if (Settings.scrollSpeed > 0)
						Settings.scrollSpeed = 2.5;
					else
						Settings.scrollMult = 1;
				},
				tip: "How fast the notes scroll."
			},
			{
				name: "Song speed",
				show: function() return x1(Settings.playbackRate),
				change: function(d) Settings.playbackRate = Math.round(Math.max(0.5, Math.min(2, Settings.playbackRate + d * (FlxG.keys.pressed.SHIFT ? 0.25 : 0.05)))
					* 100) / 100,
				reset: function() Settings.playbackRate = 1,
				tip: "The whole song plays faster or slower (the music's pitch changes too). 0.5x to 2x."
			},
			{
				name: "Health gain",
				show: function() return x1(Settings.healthGain),
				change: function(d) Settings.healthGain = Math.round(Math.max(0, Math.min(5, Settings.healthGain + d * (FlxG.keys.pressed.SHIFT ? 0.5 : 0.1))) * 100) / 100,
				reset: function() Settings.healthGain = 1,
				tip: "How much health hitting notes gives."
			},
			{
				name: "Health loss",
				show: function() return x1(Settings.healthLoss),
				change: function(d) Settings.healthLoss = Math.round(Math.max(0.5, Math.min(5, Settings.healthLoss + d * (FlxG.keys.pressed.SHIFT ? 0.5 : 0.1))) * 100) / 100,
				reset: function() Settings.healthLoss = 1,
				tip: "How much health misses take."
			},
			{
				name: "Instakill on miss",
				show: function() return Settings.instakill ? "ON" : "OFF",
				change: function(d) Settings.instakill = !Settings.instakill,
				reset: function() Settings.instakill = false,
				tip: "One miss and it's game over."
			},
			{
				name: "Practice mode",
				show: function() return PlayState.practiceMode ? "ON" : "OFF",
				change: function(d) PlayState.practiceMode = !PlayState.practiceMode,
				reset: function() PlayState.practiceMode = false,
				tip: "You can't die. The score isn't saved."
			},
			{
				name: "Botplay",
				show: function() return PlayState.botplayOn ? "ON" : "OFF",
				change: function(d) PlayState.botplayOn = !PlayState.botplayOn,
				reset: function() PlayState.botplayOn = false,
				tip: "The game plays for you. The score isn't saved."
			}
		];
		for (i in 0...rows.length)
		{
			var t = new FlxText(0, 140 + i * 56, FlxG.width, "", 32);
			t.setFormat("assets/fonts/vcr.ttf", 32, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
			add(t);
			texts.push(t);
		}
		tipText = new FlxText(80, FlxG.height - 110, FlxG.width - 160, "", 20);
		tipText.setFormat("assets/fonts/vcr.ttf", 20, 0xFFDDDDDD, CENTER, OUTLINE, FlxColor.BLACK);
		add(tipText);
		var help = new FlxText(0, FlxG.height - 50, FlxG.width, "Left / Right: change (Shift: bigger steps)   ·   R: normal   ·   Esc: done", 18);
		help.setFormat("assets/fonts/vcr.ttf", 18, 0xFFAAAAAA, CENTER);
		add(help);
		for (o in members)
			if (Std.isOfType(o, FlxSprite))
				(cast o : FlxSprite).scrollFactor.set();
		refresh();
	}

	static function state():String
		return Settings.changersText() + "|" + PlayState.practiceMode + "|" + PlayState.botplayOn;

	function refresh():Void
	{
		for (i in 0...rows.length)
		{
			var v = rows[i].show();
			texts[i].text = (i == cur ? "> " : "") + rows[i].name + ":  " + (i == cur ? "< " + v + " >" : v);
			texts[i].alpha = i == cur ? 1 : 0.6;
		}
		tipText.text = rows[cur].tip;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (controls.UP_P || controls.DOWN_P)
		{
			cur = (cur + (controls.UP_P ? -1 : 1) + rows.length) % rows.length;
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			refresh();
		}
		if (controls.LEFT_P || controls.RIGHT_P || controls.ACCEPT)
		{
			rows[cur].change(controls.LEFT_P ? -1 : 1);
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			refresh();
		}
		if (FlxG.keys.justPressed.R)
		{
			rows[cur].reset();
			refresh();
		}
		if (controls.BACK)
		{
			Settings.flush();
			FlxG.sound.play(Paths.sound('cancelMenu'));
			var changed = state() != before;
			close();
			if (onDone != null)
				onDone(changed);
		}
	}
}
