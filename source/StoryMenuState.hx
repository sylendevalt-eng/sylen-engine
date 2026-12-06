package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.transition.FlxTransitionableState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;

using StringTools;

/**
	Story mode menu, driven by the week files (weeks/<name>.json, Psych Engine format) of the game and every mod.
	Weeks: title picture (images/storymenu/<file>.png, or the game's own week pictures, or the week name as text),
	the three menu characters (weekCharacters), the story text (storyName), difficulties, background
	(images/menubackgrounds/menu_<weekBackground>.png, or the yellow strip), locking (startUnlocked + weekBefore,
	hiddenUntilUnlocked) and hideStoryMode. Made in the Weeks & Freeplay editor.
**/
class StoryMenuState extends MusicBeatState
{
	/** Kept for old saves; weeks are now unlocked by name (see WeekData.isDone). **/
	public static var weekUnlocked:Array<Bool> = [true, true, true, true, true, true, true];

	var weeks:Array<WeekData> = [];
	var scoreText:FlxText;
	var txtWeekTitle:FlxText;
	var curWeek:Int = 0;
	var curDifficulty:Int = 1;
	var txtTracklist:FlxText;
	var grpWeekText:FlxTypedGroup<MenuItem>;
	var grpLocks:FlxTypedGroup<FlxSprite>;
	var difficultySelectors:FlxGroup;
	var sprDifficulty:FlxSprite;
	var diffText:FlxText;
	var leftArrow:FlxSprite;
	var rightArrow:FlxSprite;
	var bgStrip:FlxSprite;
	var bgPicture:FlxSprite;

	/** One spot per character: the game's outlined character, or a file-based one. **/
	var builtIns:Array<MenuCharacter> = [];
	var customs:Array<FlxSprite> = [null, null, null];
	var charLayer:FlxGroup;

	static var lastDiffName:String = "Normal";

	public static function visibleWeeks():Array<WeekData>
		return [
			for (w in WeekData.load())
				if (Reflect.field(w.data, "hideStoryMode") != true && !(w.locked() && Reflect.field(w.data, "hiddenUntilUnlocked") == true)) w
		];

	override function create()
	{
		transIn = FlxTransitionableState.defaultTransIn;
		transOut = FlxTransitionableState.defaultTransOut;
		if (FlxG.sound.music == null || !FlxG.sound.music.playing)
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		persistentUpdate = persistentDraw = true;
		weeks = visibleWeeks();

		scoreText = new FlxText(10, 10, 0, "SCORE: 0", 36);
		scoreText.setFormat("VCR OSD Mono", 32);
		txtWeekTitle = new FlxText(FlxG.width * 0.7, 10, 0, "", 32);
		txtWeekTitle.setFormat("VCR OSD Mono", 32, FlxColor.WHITE, RIGHT);
		txtWeekTitle.alpha = 0.7;

		var ui_tex = Paths.getSparrowAtlas('campaign_menu_UI_assets');
		bgStrip = new FlxSprite(0, 56).makeGraphic(FlxG.width, 400, 0xFFF9CF51);
		bgPicture = new FlxSprite(0, 56);
		bgPicture.visible = false;

		grpWeekText = new FlxTypedGroup<MenuItem>();
		add(grpWeekText);
		add(new FlxSprite().makeGraphic(FlxG.width, 56, FlxColor.BLACK));
		grpLocks = new FlxTypedGroup<FlxSprite>();
		add(grpLocks);

		for (i in 0...weeks.length)
		{
			var weekThing = new MenuItem(0, bgStrip.y + bgStrip.height + 10, weeks[i]);
			weekThing.y += ((weekThing.height + 20) * i);
			weekThing.targetY = i;
			grpWeekText.add(weekThing);
			weekThing.screenCenter(X);
			weekThing.antialiasing = true;
			if (weeks[i].locked())
			{
				var lock = new FlxSprite(weekThing.width + 10 + weekThing.x);
				lock.frames = ui_tex;
				lock.animation.addByPrefix('lock', 'lock');
				lock.animation.play('lock');
				lock.ID = i;
				lock.antialiasing = true;
				grpLocks.add(lock);
			}
		}

		// the game's outlined characters, set up like the original menu
		for (slot in 0...3)
		{
			var c = new MenuCharacter((FlxG.width * 0.25) * (1 + slot) - 150, ['dad', 'bf', 'gf'][slot]);
			c.y += 70;
			c.antialiasing = true;
			switch (slot)
			{
				case 0:
					c.setGraphicSize(Std.int(c.width * 0.5));
					c.updateHitbox();
				case 1:
					c.setGraphicSize(Std.int(c.width * 0.9));
					c.updateHitbox();
					c.x -= 80;
				default:
					c.setGraphicSize(Std.int(c.width * 0.5));
					c.updateHitbox();
			}
			builtIns.push(c);
		}

		difficultySelectors = new FlxGroup();
		add(difficultySelectors);
		var firstItem = grpWeekText.members.length > 0 ? grpWeekText.members[0] : null;
		var arrowX = firstItem != null ? firstItem.x + firstItem.width + 10 : FlxG.width * 0.68;
		var arrowY = firstItem != null ? firstItem.y + 10 : 480;
		leftArrow = new FlxSprite(Math.max(arrowX, FlxG.width * 0.62), arrowY);
		leftArrow.frames = ui_tex;
		leftArrow.animation.addByPrefix('idle', "arrow left");
		leftArrow.animation.addByPrefix('press', "arrow push left");
		leftArrow.animation.play('idle');
		difficultySelectors.add(leftArrow);
		sprDifficulty = new FlxSprite(leftArrow.x + 130, leftArrow.y);
		sprDifficulty.frames = ui_tex;
		sprDifficulty.animation.addByPrefix('easy', 'EASY');
		sprDifficulty.animation.addByPrefix('normal', 'NORMAL');
		sprDifficulty.animation.addByPrefix('hard', 'HARD');
		sprDifficulty.animation.play('easy');
		difficultySelectors.add(sprDifficulty);
		diffText = new FlxText(leftArrow.x + 60, leftArrow.y + 10, 200, "", 40);
		diffText.setFormat("assets/fonts/vcr.ttf", 40, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		diffText.borderSize = 3;
		difficultySelectors.add(diffText);
		rightArrow = new FlxSprite(sprDifficulty.x + sprDifficulty.width + 50, leftArrow.y);
		rightArrow.frames = ui_tex;
		rightArrow.animation.addByPrefix('idle', 'arrow right');
		rightArrow.animation.addByPrefix('press', "arrow push right", 24, false);
		rightArrow.animation.play('idle');
		difficultySelectors.add(rightArrow);

		add(bgStrip);
		add(bgPicture);
		charLayer = new FlxGroup();
		add(charLayer);

		txtTracklist = new FlxText(0, bgStrip.x + bgStrip.height + 100, 420, "Tracks", 32);
		txtTracklist.alignment = CENTER;
		txtTracklist.font = "assets/fonts/vcr.ttf";
		txtTracklist.color = 0xFFe55777;
		add(txtTracklist);
		add(scoreText);
		add(txtWeekTitle);

		if (weeks.length == 0)
		{
			txtTracklist.text = "No weeks";
			super.create();
			return;
		}
		var diffs = weeks[0].difficulties();
		curDifficulty = diffs.indexOf(lastDiffName) >= 0 ? diffs.indexOf(lastDiffName) : Std.int(Math.min(1, diffs.length - 1));
		changeWeek(0, false);
		super.create();
	}

	override function update(elapsed:Float)
	{
		lerpScore = Math.floor(FlxMath.lerp(lerpScore, intendedScore, 0.5));
		scoreText.text = "WEEK SCORE:" + lerpScore;
		if (weeks.length > 0)
		{
			var sn:Dynamic = Reflect.field(weeks[curWeek].data, "storyName");
			txtWeekTitle.text = (sn != null ? Std.string(sn) : "").toUpperCase();
			txtWeekTitle.x = FlxG.width - (txtWeekTitle.width + 10);
			difficultySelectors.visible = !weeks[curWeek].locked();
		}
		grpLocks.forEach(function(lock:FlxSprite) lock.y = grpWeekText.members[lock.ID].y);

		if (!movedBack && weeks.length > 0)
		{
			if (!selectedWeek)
			{
				if (controls.UP_P)
					changeWeek(-1);
				if (controls.DOWN_P)
					changeWeek(1);
				rightArrow.animation.play(controls.RIGHT ? 'press' : 'idle');
				leftArrow.animation.play(controls.LEFT ? 'press' : 'idle');
				if (controls.RIGHT_P)
					changeDifficulty(1);
				if (controls.LEFT_P)
					changeDifficulty(-1);
			}
			if (controls.ACCEPT)
				selectWeek();
			else if (FlxG.keys.justPressed.R && !selectedWeek)
			{
				// R: reset this week's score on this difficulty
				var w = weeks[curWeek];
				var diffName = w.difficulties()[curDifficulty];
				var title:Dynamic = w.data.weekName;
				openSubState(new ResetScoreSubState((title != null && title != "" ? Std.string(title) : w.file) + " (" + diffName + ")", function()
				{
					Highscore.resetWeekScoreNamed(w.file, diffName);
					changeDifficulty(0);
				}));
			}
		}
		if (controls.BACK && !movedBack && !selectedWeek)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			movedBack = true;
			FlxG.switchState(new MainMenuState());
		}
		super.update(elapsed);
	}

	var movedBack:Bool = false;
	var selectedWeek:Bool = false;
	var stopspamming:Bool = false;

	function selectWeek()
	{
		var w = weeks[curWeek];
		if (w.locked())
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return;
		}
		var songs = [for (s in w.songs()) s.name];
		if (songs.length == 0)
			return;
		var diffName = w.difficulties()[curDifficulty];
		try
		{
			PlayState.SONG = Song.loadFromJson(WeekData.chartName(songs[0], diffName), Paths.formatSong(songs[0]));
		}
		catch (e:Dynamic)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			var msg = Std.string(e);
			txtTracklist.text = (msg.startsWith("Chart not found") ? "NO " : "BROKEN ") + diffName.toUpperCase() + " CHART\nFOR " + songs[0].toUpperCase();
			if (!msg.startsWith("Chart not found"))
				ModNotices.problem("The " + diffName + " chart of " + songs[0] + " can't be read: " + msg);
			return;
		}
		if (!stopspamming)
		{
			FlxG.sound.play(Paths.sound('confirmMenu'));
			grpWeekText.members[curWeek].week.animation.resume();
			if (customs[1] != null)
				customs[1].animation.play('confirm');
			else
				builtIns[1].animation.play('bfConfirm');
			stopspamming = true;
		}
		PlayState.storyPlaylist = songs;
		PlayState.isStoryMode = true;
		selectedWeek = true;
		PlayState.storyDifficulty = curDifficulty;
		PlayState.difficultyName = diffName;
		PlayState.storyWeekFile = w.file;
		PlayState.storyWeek = curWeek;
		PlayState.campaignScore = 0;
		PlayState.campaignStats = null;
		lastDiffName = diffName;
		new FlxTimer().start(1, function(tmr:FlxTimer)
		{
			if (FlxG.sound.music != null)
				FlxG.sound.music.stop();
			LoadingState.go();
		});
	}

	function changeDifficulty(change:Int = 0):Void
	{
		var diffs = weeks[curWeek].difficulties();
		curDifficulty = (curDifficulty + change + diffs.length) % diffs.length;
		var name = diffs[curDifficulty];
		lastDiffName = name;
		var low = name.toLowerCase();
		sprDifficulty.offset.x = 0;
		sprDifficulty.visible = false;
		diffText.visible = false;
		var pic = 'menudifficulties/' + Paths.formatSong(name);
		if (Paths.exists('images/' + pic + '.png'))
		{
			sprDifficulty.loadGraphic(Paths.image(pic));
			sprDifficulty.visible = true;
		}
		else if (low == "easy" || low == "normal" || low == "hard")
		{
			sprDifficulty.frames = Paths.getSparrowAtlas('campaign_menu_UI_assets');
			sprDifficulty.animation.addByPrefix('easy', 'EASY');
			sprDifficulty.animation.addByPrefix('normal', 'NORMAL');
			sprDifficulty.animation.addByPrefix('hard', 'HARD');
			sprDifficulty.animation.play(low);
			sprDifficulty.offset.x = low == "normal" ? 70 : 20;
			sprDifficulty.visible = true;
		}
		else
		{
			diffText.text = name.toUpperCase();
			diffText.visible = true;
		}
		sprDifficulty.alpha = 0;
		sprDifficulty.y = leftArrow.y - 15;
		FlxTween.tween(sprDifficulty, {y: leftArrow.y + 15, alpha: 1}, 0.07);
		intendedScore = Highscore.getWeekScoreNamed(weeks[curWeek].file, name);
	}

	var lerpScore:Int = 0;
	var intendedScore:Int = 0;

	function changeWeek(change:Int = 0, sound:Bool = true):Void
	{
		curWeek = (curWeek + change + weeks.length) % weeks.length;
		var n = 0;
		for (item in grpWeekText.members)
		{
			item.targetY = n - curWeek;
			item.alpha = item.targetY == 0 && !weeks[curWeek].locked() ? 1 : 0.6;
			n++;
		}
		if (sound)
			FlxG.sound.play(Paths.sound('scrollMenu'));
		var diffs = weeks[curWeek].difficulties();
		var keep = diffs.indexOf(lastDiffName);
		curDifficulty = keep >= 0 ? keep : Std.int(Math.min(curDifficulty, diffs.length - 1));
		changeDifficulty(0);
		updateText();
	}

	function updateText()
	{
		var w = weeks[curWeek];
		var chars:Array<String> = Reflect.field(w.data, "weekCharacters");
		if (chars == null)
			chars = ["dad", "bf", "gf"];
		var bgName:String = Reflect.field(w.data, "weekBackground");
		var bgKey = bgName != null && bgName != "" ? 'menubackgrounds/menu_' + bgName : null;
		if (bgKey != null && Paths.exists('images/' + bgKey + '.png'))
		{
			bgPicture.loadGraphic(Paths.image(bgKey));
			bgPicture.setGraphicSize(FlxG.width, 400);
			bgPicture.updateHitbox();
			bgPicture.visible = true;
		}
		else
			bgPicture.visible = false;
		showCharacters(chars);
		txtTracklist.text = "Tracks\n";
		for (s in w.songs())
			txtTracklist.text += "\n" + s.name;
		txtTracklist.text = txtTracklist.text.toUpperCase();
		txtTracklist.x = FlxG.width * 0.15 - txtTracklist.width / 2;
	}

	/** Show the week's three characters (the game's outlined ones, or file-based ones). **/
	function showCharacters(chars:Array<String>):Void
	{
		charLayer.clear();
		for (slot in 0...3)
		{
			var name = slot < chars.length ? chars[slot] : "";
			if (customs[slot] != null)
			{
				customs[slot].destroy();
				customs[slot] = null;
			}
			if (name == null || name == "")
				continue;
			var file = MenuCharacters.load(name);
			if (file != null)
			{
				var spr = MenuCharacters.make(file);
				if (spr != null)
				{
					var pos = file.position != null && file.position.length >= 2 ? file.position : [0.0, 0.0];
					spr.x = (FlxG.width * 0.25) * (1 + slot) - 150 + pos[0];
					spr.y = 70 + pos[1];
					customs[slot] = spr;
					charLayer.add(spr);
					continue;
				}
			}
			if (MenuCharacters.BUILT_IN.indexOf(name) < 0)
				continue;
			var c = builtIns[slot];
			c.animation.play(name);
			if (slot == 0)
			{
				// the original menu's places for the opponent spot
				switch (name)
				{
					case 'parents-christmas':
						c.offset.set(200, 200);
						c.setGraphicSize(Std.int(c.width * 0.99));
					case 'senpai':
						c.offset.set(130, 0);
						c.setGraphicSize(Std.int(c.width * 1.4));
					case 'mom':
						c.offset.set(100, 200);
						c.setGraphicSize(Std.int(c.width * 1));
					case 'dad':
						c.offset.set(120, 200);
						c.setGraphicSize(Std.int(c.width * 1));
					default:
						c.offset.set(100, 100);
						c.setGraphicSize(Std.int(c.width * 1));
				}
				c.flipX = name == 'pico';
			}
			charLayer.add(c);
		}
	}
}
