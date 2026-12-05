package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;

using StringTools;

/**
	Pause menu (Phase 3.5): Resume, Restart Song, Change Difficulty (restarts on the new one),
	Jump to Time (slider: Left / Right = 1 s, Shift = 10 s, Enter jumps), Practice Mode and Botplay
	toggles, Exit to menu. Practice Mode, Botplay and jumping keep the score on screen but it isn't saved.
**/
class PauseSubState extends MusicBeatSubstate
{
	var grpMenuShit:FlxTypedGroup<Alphabet>;

	var menuItems:Array<String> = [];
	var curSelected:Int = 0;
	/** "main", "difficulty" or "jump" **/
	var mode:String = "main";
	var diffs:Array<String> = [];

	var pauseMusic:FlxSound;
	var game:PlayState;
	var infoTxt:FlxText;

	// Jump to time
	var jumpParts:Array<flixel.FlxObject> = [];
	var jumpFill:FlxSprite;
	var jumpTxt:FlxText;
	var jumpMs:Float = 0;

	public function new(game:PlayState)
	{
		super();
		this.game = game;

		pauseMusic = new FlxSound().loadEmbedded(Paths.music('breakfast'), true, true);
		pauseMusic.volume = 0;
		pauseMusic.play(false, FlxG.random.int(0, Std.int(pauseMusic.length / 2)));
		FlxG.sound.list.add(pauseMusic);

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.6;
		bg.scrollFactor.set();
		add(bg);

		grpMenuShit = new FlxTypedGroup<Alphabet>();
		add(grpMenuShit);

		infoTxt = new FlxText(20, 15, FlxG.width - 40, "", 28);
		infoTxt.setFormat("assets/fonts/vcr.ttf", 28, FlxColor.WHITE, RIGHT, OUTLINE, FlxColor.BLACK);
		infoTxt.scrollFactor.set();
		add(infoTxt);

		var jumpBox = new FlxSprite(FlxG.width / 2 - 330, FlxG.height / 2 - 90).makeGraphic(660, 180, 0xDD000000);
		var jumpBar = new FlxSprite(FlxG.width / 2 - 290, FlxG.height / 2 + 10).makeGraphic(580, 18, 0xFF555555);
		jumpFill = new FlxSprite(jumpBar.x, jumpBar.y).makeGraphic(1, 18, 0xFF31A2FD);
		jumpFill.origin.set(0, 0);
		jumpTxt = new FlxText(jumpBox.x, jumpBox.y + 18, 660, "", 32);
		jumpTxt.setFormat("assets/fonts/vcr.ttf", 32, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		var hint = new FlxText(jumpBox.x, jumpBar.y + 34, 660, "Left / Right: 1 second   Shift: 10 seconds\nEnter: jump   Esc: back", 18);
		hint.setFormat("assets/fonts/vcr.ttf", 18, 0xFFBBBBBB, CENTER);
		for (o in [jumpBox, jumpBar, jumpFill])
			add(o);
		add(jumpTxt);
		add(hint);
		jumpParts = [jumpBox, jumpBar, jumpFill, jumpTxt, hint];

		showMain();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
	}

	function setItems(items:Array<String>, select:Int = 0):Void
	{
		menuItems = items;
		for (a in grpMenuShit.members)
			if (a != null)
				a.destroy();
		grpMenuShit.clear();
		for (i in 0...menuItems.length)
		{
			var t:Alphabet = new Alphabet(0, (70 * i) + 30, menuItems[i], true, false);
			t.isMenuItem = true;
			t.targetY = i;
			grpMenuShit.add(t);
		}
		curSelected = select;
		changeSelection();
	}

	function showMain(select:Int = 0):Void
	{
		mode = "main";
		showJump(false);
		setItems([
			'Resume',
			'Restart Song',
			'Change Difficulty',
			'Jump to Time',
			'Gameplay Changers',
			'Practice Mode ' + (PlayState.practiceMode ? 'ON' : 'OFF'),
			'Botplay ' + (PlayState.botplayOn ? 'ON' : 'OFF'),
			'Exit to menu'
		], select);
		refreshInfo();
	}

	function refreshInfo():Void
	{
		var lines = [PlayState.SONG.song, PlayState.difficultyName != null ? PlayState.difficultyName.toUpperCase() : ""];
		if (PlayState.practiceMode || PlayState.botplayOn)
			lines.push("Score won't be saved");
		var ch = options.Settings.changersText();
		if (ch != "")
			lines.push("Changers: " + ch);
		infoTxt.text = lines.join("\n");
	}

	/** Difficulties of this song (from its week; Easy / Normal / Hard if it isn't in one). **/
	function songDiffs():Array<String>
	{
		var folder = Song.lastFolder != null ? Song.lastFolder : Paths.formatSong(PlayState.SONG.song);
		for (w in WeekData.load())
			for (s in w.songs())
				if (Paths.formatSong(s.name) == Paths.formatSong(folder))
					return s.difficulties;
		return ["Easy", "Normal", "Hard"];
	}

	function showDifficulties():Void
	{
		mode = "difficulty";
		diffs = songDiffs();
		var cur = PlayState.difficultyName == null ? -1 : [for (d in diffs) d.toLowerCase()].indexOf(PlayState.difficultyName.toLowerCase());
		setItems(diffs.concat(['Back']), cur < 0 ? 0 : cur);
	}

	function showJump(on:Bool):Void
	{
		for (o in jumpParts)
			o.visible = on;
		grpMenuShit.visible = !on;
		if (on)
		{
			mode = "jump";
			jumpMs = Math.max(0, game.songTimeNow());
			updateJump();
		}
	}

	static function clock(ms:Float):String
	{
		var secs = Std.int(Math.max(0, ms) / 1000);
		var s = Std.string(secs % 60);
		return Std.int(secs / 60) + ":" + (s.length < 2 ? "0" + s : s);
	}

	function updateJump():Void
	{
		var len = game.songLength();
		if (len > 0)
			jumpMs = Math.min(jumpMs, len - 1000);
		jumpMs = Math.max(0, jumpMs);
		jumpTxt.text = "Jump to " + clock(jumpMs) + " / " + clock(len);
		jumpFill.scale.set(Math.max(1, len > 0 ? 580 * jumpMs / len : 0), 1);
	}

	override function update(elapsed:Float)
	{
		if (pauseMusic.volume < 0.5)
			pauseMusic.volume += 0.01 * elapsed;

		super.update(elapsed);

		if (mode == "jump")
		{
			var step = FlxG.keys.pressed.SHIFT ? 10000 : 1000;
			if (controls.LEFT_P)
			{
				jumpMs -= step;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				updateJump();
			}
			if (controls.RIGHT_P)
			{
				jumpMs += step;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				updateJump();
			}
			if (controls.ACCEPT)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				game.jumpTo(jumpMs);
			}
			else if (controls.BACK)
				showMain(3);
			return;
		}

		if (controls.UP_P)
			changeSelection(-1);
		if (controls.DOWN_P)
			changeSelection(1);
		if (controls.BACK && mode == "difficulty")
		{
			showMain(2);
			return;
		}

		if (controls.ACCEPT)
		{
			var daSelected:String = menuItems[curSelected];
			if (mode == "difficulty")
			{
				if (daSelected == 'Back')
					showMain(2);
				else
					pickDifficulty(curSelected);
				return;
			}
			if (daSelected.startsWith('Practice Mode'))
			{
				PlayState.practiceMode = !PlayState.practiceMode;
				showMain(curSelected);
				return;
			}
			if (daSelected.startsWith('Botplay'))
			{
				PlayState.botplayOn = !PlayState.botplayOn;
				showMain(curSelected);
				return;
			}
			switch (daSelected)
			{
				case "Resume":
					close();
				case "Restart Song":
					FlxG.resetState();
				case "Change Difficulty":
					showDifficulties();
				case "Jump to Time":
					showJump(true);
				case "Gameplay Changers":
					// a change restarts the song (speed, health and scroll are set when it starts)
					openSubState(new GameplayChangersSubState(function(changed)
					{
						if (changed)
							FlxG.resetState();
						else
							showMain(curSelected);
					}));
				case "Exit to menu":
					PlayState.campaignStats = null;
					FlxG.switchState(new MainMenuState());
			}
		}
	}

	/** Load the chosen difficulty's chart and start the song again on it. **/
	function pickDifficulty(i:Int):Void
	{
		var diff = diffs[i];
		var folder = Song.lastFolder != null ? Song.lastFolder : Paths.formatSong(PlayState.SONG.song);
		var song:Song.SwagSong;
		try
		{
			song = Song.loadFromJson(WeekData.chartName(folder, diff), folder);
		}
		catch (e:Dynamic)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			infoTxt.text = "No " + diff + " chart for this song";
			return;
		}
		PlayState.SONG = song;
		PlayState.difficultyName = diff;
		var std = ["easy", "normal", "hard"].indexOf(diff.toLowerCase());
		PlayState.storyDifficulty = std >= 0 ? std : i;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		FlxG.resetState();
	}

	override function destroy()
	{
		pauseMusic.destroy();
		super.destroy();
	}

	function changeSelection(change:Int = 0):Void
	{
		curSelected += change;
		if (change != 0)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		if (curSelected < 0)
			curSelected = menuItems.length - 1;
		if (curSelected >= menuItems.length)
			curSelected = 0;

		var bullShit:Int = 0;
		for (item in grpMenuShit.members)
		{
			item.targetY = bullShit - curSelected;
			bullShit++;
			item.alpha = item.targetY == 0 ? 1 : 0.6;
		}
	}
}
