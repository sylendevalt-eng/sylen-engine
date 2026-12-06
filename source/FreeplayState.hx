package;

import WeekData.WeekSong;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.util.FlxColor;

using StringTools;

/**
	Freeplay, in the 2021 look: the song list in big letters with health icons, on a
	background that takes each song's colour. Songs come from the week files
	(`weeks/*.json`) of the game and of every mod, so a mod's songs show up without code.
	The box at the top right shows the best score, the difficulty, the key count and the mod.
**/
class FreeplayState extends MusicBeatState
{
	var songs:Array<WeekSong> = [];

	var curSelected:Int = 0;
	var curDifficulty:Int = 1;

	var bg:FlxSprite;
	var targetColor:FlxColor = 0xFF9271FD;

	var scoreText:FlxText;
	var diffText:FlxText;
	var infoText:FlxText;
	var scoreBG:FlxSprite;
	var lerpScore:Int = 0;
	var intendedScore:Int = 0;

	var grpSongs:FlxTypedGroup<Alphabet>;
	var icons:Array<HealthIcon> = [];

	/** Remembered between visits, like Psych. **/
	static var lastSelected:Int = 0;
	static var lastDifficulty:String = "Normal";

	override function create()
	{
		Paths.refreshMods();
		for (w in WeekData.load())
			if (!w.hiddenInFreeplay())
				for (s in w.songs())
					songs.push(s);

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = true;
		add(bg);

		grpSongs = new FlxTypedGroup<Alphabet>();
		add(grpSongs);

		for (i in 0...songs.length)
		{
			var songText:Alphabet = new Alphabet(0, (70 * i) + 30, songs[i].name, true, false);
			songText.isMenuItem = true;
			songText.targetY = i;
			grpSongs.add(songText);

			var icon = new HealthIcon(songs[i].icon);
			icon.scrollFactor.set();
			icons.push(icon);
			add(icon);
		}

		scoreBG = new FlxSprite(FlxG.width * 0.7 - 6, 0).makeGraphic(Std.int(FlxG.width * 0.3 + 6), 118, 0xFF000000);
		scoreBG.alpha = 0.6;
		add(scoreBG);

		scoreText = new FlxText(FlxG.width * 0.7, 5, FlxG.width * 0.3 - 10, "", 32);
		scoreText.setFormat("assets/fonts/vcr.ttf", 32, FlxColor.WHITE, RIGHT);
		add(scoreText);
		diffText = new FlxText(FlxG.width * 0.7, 41, FlxG.width * 0.3 - 10, "", 24);
		diffText.setFormat("assets/fonts/vcr.ttf", 24, FlxColor.WHITE, CENTER);
		add(diffText);
		infoText = new FlxText(FlxG.width * 0.7, 70, FlxG.width * 0.3 - 10, "", 16);
		infoText.setFormat("assets/fonts/vcr.ttf", 16, 0xFFCCCCCC, CENTER);
		add(infoText);
		var keysBar = new FlxSprite(0, FlxG.height - 26).makeGraphic(FlxG.width, 26, 0x99000000);
		add(keysBar);
		var keysText = new FlxText(0, FlxG.height - 22, FlxG.width, "CTRL: gameplay changers   ·   R: reset score", 16);
		keysText.setFormat("assets/fonts/vcr.ttf", 16, 0xFFDDDDDD, CENTER);
		add(keysText);

		if (songs.length == 0)
		{
			var t = new FlxText(0, FlxG.height / 2 - 20, FlxG.width, "No songs found.\nAdd week files to weeks/ (or mods/weeks/).", 24);
			t.setFormat("assets/fonts/vcr.ttf", 24, FlxColor.WHITE, CENTER);
			add(t);
		}
		else
		{
			curSelected = Std.int(Math.min(lastSelected, songs.length - 1));
			var diffs = songs[curSelected].difficulties;
			curDifficulty = diffs.indexOf(lastDifficulty) >= 0 ? diffs.indexOf(lastDifficulty) : Std.int(Math.min(1, diffs.length - 1));
			bg.color = targetColor = songs[curSelected].color;
			changeSelection();
		}

		super.create();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * FlxG.elapsed;

		lerpScore = Math.floor(FlxMath.lerp(lerpScore, intendedScore, 0.4));
		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		scoreText.text = "PERSONAL BEST:" + lerpScore;

		// Background fades to the selected song's colour
		bg.color = FlxColor.interpolate(bg.color, targetColor, Math.min(1, elapsed * 4));

		// Icons sit to the right of their song names
		for (i in 0...icons.length)
		{
			var t = grpSongs.members[i];
			icons[i].setPosition(t.x + t.width + 10, t.y - 30);
			icons[i].alpha = t.alpha;
		}

		if (controls.BACK)
		{
			FlxG.switchState(new MainMenuState());
			return;
		}
		if (songs.length == 0)
			return;

		if (controls.UP_P)
			changeSelection(-1);
		if (controls.DOWN_P)
			changeSelection(1);
		if (controls.LEFT_P)
			changeDiff(-1);
		if (controls.RIGHT_P)
			changeDiff(1);

		// Ctrl: gameplay changers
		if (FlxG.keys.justPressed.CONTROL)
		{
			persistentUpdate = false;
			openSubState(new GameplayChangersSubState());
			return;
		}

		// R: reset this song's score on this difficulty
		if (FlxG.keys.justPressed.R)
		{
			var s = songs[curSelected];
			persistentUpdate = false;
			openSubState(new ResetScoreSubState(s.name + " (" + s.difficulties[curDifficulty] + ")", function()
			{
				Highscore.resetScore(s.name, curDifficulty);
				changeSelection(0);
			}));
			return;
		}

		if (controls.ACCEPT)
		{
			var s = songs[curSelected];
			var diffName = s.difficulties[curDifficulty];
			var chartName = WeekData.chartName(s.name, diffName);
			try
			{
				PlayState.SONG = Song.loadFromJson(chartName, Paths.formatSong(s.name));
			}
			catch (e:Dynamic)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				var msg = Std.string(e);
				if (msg.startsWith("Chart not found"))
					infoText.text = "No " + diffName + " chart for this song";
				else
				{
					infoText.text = "This chart has a mistake and can't be played";
					ModNotices.problem("The " + diffName + " chart of " + s.name + " can't be read: " + msg);
				}
				return;
			}
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;
			PlayState.difficultyName = diffName;
			if (FlxG.sound.music != null)
				FlxG.sound.music.stop();
			LoadingState.go();
		}
	}

	function changeDiff(change:Int = 0)
	{
		var diffs = songs[curSelected].difficulties;
		curDifficulty = (curDifficulty + change + diffs.length) % diffs.length;
		if (change != 0)
			lastDifficulty = diffs[curDifficulty];
		intendedScore = Highscore.getScore(songs[curSelected].name, curDifficulty);
		diffText.text = (diffs.length > 1 ? "< " : "") + diffs[curDifficulty].toUpperCase() + (diffs.length > 1 ? " >" : "");
		refreshInfo();
	}

	/** Key count of the chart (from its .claude.json, or Shaggy's "mania") and the mod it comes from. **/
	function refreshInfo():Void
	{
		var s = songs[curSelected];
		var lines:Array<String> = [];
		var keys = 4;
		var path = Song.chartPath(WeekData.chartName(s.name, s.difficulties[curDifficulty]), Paths.formatSong(s.name));
		var ex = chart.ChartIO.readExtras(path);
		if (ex != null && Reflect.field(ex, "keys") != null)
			keys = Std.int(Reflect.field(ex, "keys"));
		else
		{
			var raw = Song.readText(path);
			if (raw != null)
			{
				var r = ~/"mania"\s*:\s*([0-9])/;
				if (r.match(raw))
					keys = NoteLayout.keysFromMania(Std.parseInt(r.matched(1)));
			}
		}
		lines.push(keys + (keys == 1 ? " KEY" : " KEYS"));
		if (s.mod != "")
			lines.push(s.mod == "mods" ? "MOD" : "MOD: " + s.mod.toUpperCase());
		var info = hud.SongCard.info(s.name);
		infoText.text = (info.artist != null && info.artist != "" ? "BY " + info.artist.toUpperCase() + "\n" : "") + lines.join("   ");
	}

	function changeSelection(change:Int = 0)
	{
		if (change != 0)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curSelected = (curSelected + change + songs.length) % songs.length;
		lastSelected = curSelected;
		targetColor = songs[curSelected].color;

		// Keep the same difficulty name when the next song has it
		var diffs = songs[curSelected].difficulties;
		var keep = diffs.indexOf(lastDifficulty);
		curDifficulty = keep >= 0 ? keep : Std.int(Math.min(curDifficulty, diffs.length - 1));
		changeDiff();

		FlxG.sound.playMusic(Paths.inst(songs[curSelected].name), 0);

		var bullShit:Int = 0;
		for (item in grpSongs.members)
		{
			item.targetY = bullShit - curSelected;
			bullShit++;
			item.alpha = item.targetY == 0 ? 1 : 0.6;
		}
	}
}
