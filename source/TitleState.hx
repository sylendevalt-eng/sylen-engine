package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.addons.display.FlxGridOverlay;
import flixel.addons.transition.FlxTransitionSprite.GraphicTransTileDiamond;
import flixel.addons.transition.FlxTransitionableState;
import flixel.addons.transition.TransitionData;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxGroup;
import flixel.input.gamepad.FlxGamepad;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxSound;
import flixel.system.ui.FlxSoundTray;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import io.newgrounds.NG;
import lime.app.Application;
import openfl.Assets;

using StringTools;

class TitleState extends MusicBeatState
{
	static var initialized:Bool = false;

	/** Play the intro again next time (the Menus editor's "Try it"). **/
	public static function replayIntro():Void
		initialized = false;
	static public var soundExt:String = ".mp3";

	var blackScreen:FlxSprite;
	var credGroup:FlxGroup;
	var credTextShit:Alphabet;
	var textGroup:FlxGroup;
	var ngSpr:FlxSprite;

	var curWacky:Array<String> = [];

	var wackyImage:FlxSprite;

	override public function create():Void
	{
		// Psych-style mods folder (replaces the old, unfinished Polymod example)
		Paths.refreshMods();

		#if (!web)
		TitleState.soundExt = '.ogg';
		#end

		PlayerSettings.init();

		curWacky = FlxG.random.getObject(MenuData.introLines());

		// DEBUG BULLSHIT

		super.create();

		NGio.noLogin(APIStuff.API);

		#if ng
		var ng:NGio = new NGio(APIStuff.API, APIStuff.EncKey);
		trace('NEWGROUNDS LOL');
		#end

		FlxG.save.bind('funkin', 'ninjamuffin99');
		options.Settings.load();
		options.NoteKeybinds.load();
		#if sys
		// Test hook: CLAUDE_SETTINGS="downscroll=true,scrollSpeed=2" overrides settings for this run (not saved)
		var testSettings = Sys.getEnv("CLAUDE_SETTINGS");
		if (testSettings != null && testSettings != "")
			for (pair in testSettings.split(","))
			{
				var kv = pair.split("=");
				if (kv.length == 2)
				{
					var v:Dynamic = kv[1] == "true" ? true : (kv[1] == "false" ? false : Std.parseFloat(kv[1]));
					if (kv[1] != "true" && kv[1] != "false" && Math.isNaN(v))
						v = kv[1]; // text, e.g. noteSkin=circles
					if (kv[0] == "preset")
						notes.NoteArt.NoteColors.applyPreset(kv[1]); // preset=Protanopia (note colours)
					else
						Reflect.setField(options.Settings, kv[0], v);
				}
			}
		#end

		Highscore.load();

		if (FlxG.save.data.weekUnlocked != null)
		{
			// FIX LATER!!!
			// WEEK UNLOCK PROGRESSION!!
			// StoryMenuState.weekUnlocked = FlxG.save.data.weekUnlocked;

			if (StoryMenuState.weekUnlocked.length < 4)
				StoryMenuState.weekUnlocked.insert(0, true);

			// QUICK PATCH OOPS!
			if (!StoryMenuState.weekUnlocked[0])
				StoryMenuState.weekUnlocked[0] = true;
		}

		#if sys
		// Developer shortcut: start the game with CLAUDE_EDITOR=<song> to open the chart editor directly.
		var editStage = Sys.getEnv("CLAUDE_STAGEEDIT");
		if (editStage != null && editStage != "")
		{
			// CLAUDE_STAGEEDIT=<stage> opens the stage editor; CLAUDE_STAGEEDIT=hub opens the editor list
			FlxG.switchState(editStage == "hub" ? new editors.EditorHubState() : new editors.stage.StageEditorState(editStage));
			return;
		}
		var editDlg = Sys.getEnv("CLAUDE_DIALOGUE");
		if (editDlg != null && editDlg != "")
		{
			// CLAUDE_DIALOGUE=<song> (or <song>:end) opens the dialogue editor
			var parts = editDlg.split(":");
			FlxG.switchState(new editors.dialogue.DialogueEditorState(parts[0], parts.length > 1 && parts[1] == "end"));
			return;
		}
		var editChar = Sys.getEnv("CLAUDE_CHAREDITOR");
		if (editChar != null && editChar != "")
		{
			FlxG.switchState(new editors.character.CharacterEditorState(editChar));
			return;
		}
		// CLAUDE_PLAY=<song> or <song>:<chart file> starts a song in normal gameplay (freeplay rules).
		var playSong = Sys.getEnv("CLAUDE_PLAY");
		if (playSong != null && playSong != "")
		{
			// CLAUDE_STORY=1: play it as a one-song story week instead (results + week total)
			var parts = playSong.split(":");
			try
			{
				PlayState.SONG = Song.loadFromJson(parts.length > 1 ? parts[1] : parts[0], parts[0]);
			}
			catch (e:Dynamic)
			{
				// what Freeplay does with a chart it can't read: a message, no song
				trace("TEST: chart could not be loaded: " + e);
				FlxG.switchState(new FreeplayState());
				return;
			}
			PlayState.isStoryMode = Sys.getEnv("CLAUDE_STORY") == "1";
			if (PlayState.isStoryMode)
			{
				PlayState.storyPlaylist = [parts[0]];
				PlayState.campaignScore = 0;
				PlayState.campaignStats = null;
			}
			PlayState.storyDifficulty = 1;
			LoadingState.go();
			return;
		}
		// CLAUDE_NOTES=colors | skin[:name] | import | types[:name] | hud | countdown | icons | songinfo  opens the note colour editor / Note Skin Editor / Note Editor
		var noteHook = Sys.getEnv("CLAUDE_NOTES");
		if (noteHook != null && noteHook != "")
		{
			var parts = noteHook.split(":");
			switch (parts[0])
			{
				case "colors":
					FlxG.switchState(new editors.notes.NoteColorsState("hub"));
				case "import":
					FlxG.switchState(new editors.notes.NoteImportState());
				case "options":
					FlxG.switchState(new options.OptionsState());
				case "countdown":
					FlxG.switchState(new editors.hud.CountdownEditorState());
				case "songinfo":
					FlxG.switchState(new editors.hud.SongInfoEditorState());
				case "hud":
					FlxG.switchState(new editors.hud.HudEditorState(parts.length > 1 ? parts[1] : null));
				case "hub":
					FlxG.switchState(new editors.EditorHubState());
				case "modchart":
					FlxG.switchState(new editors.modchart.ModchartEditorState(parts.length > 1 ? parts[1] : null));
				case "cutscene":
					FlxG.switchState(new editors.cutscene.CutsceneEditorState(parts.length > 1 ? parts[1] : null, parts.length > 2 && parts[2] == "end"));
				case "video":
					cutscenes.VideoCutscene.play(parts[1], function() FlxG.switchState(new MainMenuState()));
				case "menus":
					FlxG.switchState(new editors.menus.MenusEditorState(parts.length > 1 ? Std.parseInt(parts[1]) : 0));
				case "weeks":
					FlxG.switchState(new editors.weeks.WeeksEditorState());
				case "story":
					FlxG.switchState(new StoryMenuState());
				case "freeplay":
					FlxG.switchState(new FreeplayState());
				case "mainmenu":
					FlxG.switchState(new MainMenuState());
				case "credits":
					FlxG.switchState(new CreditsState());
				case "types":
					FlxG.switchState(new editors.notes.NoteTypeEditorState(parts.length > 1 ? parts[1] : null));
				default:
					editors.notes.NoteSkinEditorState.openName = parts.length > 1 ? parts[1] : null;
					FlxG.switchState(new editors.notes.NoteSkinEditorState());
			}
			return;
		}
		var editSong = Sys.getEnv("CLAUDE_EDITOR");
		if (editSong != null && editSong != "")
		{
			FlxG.switchState(editors.chart.ChartEditorState.openSong(editSong));
			return;
		}
		#end
		#if FREEPLAY
		FlxG.switchState(new FreeplayState());
		#elseif CHARTING
		FlxG.switchState(new editors.chart.ChartEditorState());
		#else
		new FlxTimer().start(1, function(tmr:FlxTimer)
		{
			startIntro();
		});
		#end
	}

	var logoBl:FlxSprite;
	var gfDance:FlxSprite;
	var td:MenuData.TitleData;

	/** A title picture: a Sparrow sheet with the given animation prefix, or a plain PNG. **/
	public static function makeTitleSprite(image:String, anim:String, x:Float, y:Float, scale:Float):FlxSprite
	{
		var spr = new FlxSprite(x, y);
		if (Paths.exists('images/' + image + '.xml'))
		{
			spr.frames = Paths.getSparrowAtlas(image);
			spr.animation.addByPrefix('anim', anim == null ? "" : anim, 24, false);
			if (spr.animation.getByName('anim') == null)
				spr.animation.addByPrefix('anim', "", 24, false);
			spr.animation.play('anim');
		}
		else if (Paths.exists('images/' + image + '.png'))
			spr.loadGraphic(Paths.image(image));
		else
			spr.makeGraphic(1, 1, 0);
		spr.antialiasing = true;
		if (scale != 1)
		{
			spr.scale.set(scale, scale);
			spr.updateHitbox();
		}
		return spr;
	}
	var danceLeft:Bool = false;
	var titleText:FlxSprite;

	function startIntro()
	{
		if (!initialized)
		{
			var diamond:FlxGraphic = FlxGraphic.fromClass(GraphicTransTileDiamond);
			diamond.persist = true;
			diamond.destroyOnNoUse = false;

			FlxTransitionableState.defaultTransIn = new TransitionData(FADE, FlxColor.BLACK, 1, new FlxPoint(0, -1), {asset: diamond, width: 32, height: 32},
				new FlxRect(-200, -200, FlxG.width * 1.4, FlxG.height * 1.4));
			FlxTransitionableState.defaultTransOut = new TransitionData(FADE, FlxColor.BLACK, 0.7, new FlxPoint(0, 1),
				{asset: diamond, width: 32, height: 32}, new FlxRect(-200, -200, FlxG.width * 1.4, FlxG.height * 1.4));

			transIn = FlxTransitionableState.defaultTransIn;
			transOut = FlxTransitionableState.defaultTransOut;

			// HAD TO MODIFY SOME BACKEND SHIT
			// IF THIS PR IS HERE IF ITS ACCEPTED UR GOOD TO GO
			// https://github.com/HaxeFlixel/flixel-addons/pull/348

			// var music:FlxSound = new FlxSound();
			// music.loadStream('assets/music/freakyMenu' + TitleState.soundExt);
			// FlxG.sound.list.add(music);
			// music.play();
			FlxG.sound.playMusic(Paths.music(MenuData.title().music), 0);

			FlxG.sound.music.fadeIn(4, 0, 0.7);
		}

		td = MenuData.title();
		Conductor.changeBPM(td.bpm);
		persistentUpdate = true;

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.WHITE);
		bg.color = MenuData.colorOf(td.backgroundColor, 0xFF000000);
		add(bg);
		if (td.background != "" && Paths.exists('images/' + td.background + '.png'))
		{
			var pic = new FlxSprite().loadGraphic(Paths.image(td.background));
			pic.setGraphicSize(FlxG.width, FlxG.height);
			pic.updateHitbox();
			pic.antialiasing = true;
			add(pic);
		}

		logoBl = makeTitleSprite(td.logo, td.logoAnim, td.logoX, td.logoY, td.logoScale);
		if (logoBl.animation.getByName('anim') != null)
		{
			logoBl.animation.rename('anim', 'bump');
			logoBl.animation.play('bump');
		}

		gfDance = null;
		if (td.dancer == "gf")
		{
			gfDance = new FlxSprite(td.dancerX, td.dancerY);
			gfDance.frames = Paths.getSparrowAtlas('gfDanceTitle');
			gfDance.animation.addByIndices('danceLeft', 'gfDance', [30, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], "", 24, false);
			gfDance.animation.addByIndices('danceRight', 'gfDance', [15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29], "", 24, false);
			gfDance.antialiasing = true;
			if (td.dancerScale != 1)
			{
				gfDance.scale.set(td.dancerScale, td.dancerScale);
				gfDance.updateHitbox();
			}
		}
		else if (td.dancer == "own")
			gfDance = makeTitleSprite(td.dancerImage, td.dancerAnim, td.dancerX, td.dancerY, td.dancerScale);
		if (gfDance != null)
			add(gfDance);
		add(logoBl);

		titleText = new FlxSprite(td.enterX, td.enterY);
		if (Paths.exists('images/' + td.enterImage + '.xml'))
		{
			titleText.frames = Paths.getSparrowAtlas(td.enterImage);
			titleText.animation.addByPrefix('idle', "Press Enter to Begin", 24);
			titleText.animation.addByPrefix('press', "ENTER PRESSED", 24);
			if (titleText.animation.getByName('idle') == null)
				titleText.animation.addByPrefix('idle', "", 24);
			titleText.animation.play('idle');
		}
		else
			titleText.loadGraphic(Paths.image(Paths.exists('images/' + td.enterImage + '.png') ? td.enterImage : 'titleEnter'));
		titleText.antialiasing = true;
		titleText.updateHitbox();
		add(titleText);

		var logo:FlxSprite = new FlxSprite().loadGraphic(Paths.image('logo'));
		logo.screenCenter();
		logo.antialiasing = true;
		// add(logo);

		// FlxTween.tween(logoBl, {y: logoBl.y + 50}, 0.6, {ease: FlxEase.quadInOut, type: PINGPONG});
		// FlxTween.tween(logo, {y: logoBl.y + 50}, 0.6, {ease: FlxEase.quadInOut, type: PINGPONG, startDelay: 0.1});

		credGroup = new FlxGroup();
		add(credGroup);
		textGroup = new FlxGroup();

		blackScreen = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		credGroup.add(blackScreen);

		credTextShit = new Alphabet(0, 0, "ninjamuffin99\nPhantomArcade\nkawaisprite\nevilsk8er", true);
		credTextShit.screenCenter();

		// credTextShit.alignment = CENTER;

		credTextShit.visible = false;

		ngSpr = new FlxSprite(0, FlxG.height * 0.52).loadGraphic(Paths.image(Paths.exists('images/' + td.introPicture + '.png') ? td.introPicture : 'newgrounds_logo'));
		add(ngSpr);
		ngSpr.visible = false;
		ngSpr.setGraphicSize(Std.int(ngSpr.width * 0.8));
		ngSpr.updateHitbox();
		ngSpr.screenCenter(X);
		ngSpr.antialiasing = true;

		FlxTween.tween(credTextShit, {y: credTextShit.y + 20}, 2.9, {ease: FlxEase.quadInOut, type: PINGPONG});

		FlxG.mouse.visible = false;

		if (initialized)
			skipIntro();
		else
			initialized = true;

		// credGroup.add(credTextShit);
	}

	function getIntroTextShit():Array<Array<String>>
	{
		var fullText:String = Paths.getText('data/introText.txt');

		var firstArray:Array<String> = fullText.split('\n');
		var swagGoodArray:Array<Array<String>> = [];

		for (i in firstArray)
		{
			swagGoodArray.push(i.split('--'));
		}

		return swagGoodArray;
	}

	var transitioning:Bool = false;

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null)
			Conductor.songPosition = FlxG.sound.music.time;
		// FlxG.watch.addQuick('amp', FlxG.sound.music.amplitude);

		if (FlxG.keys.justPressed.F)
		{
			FlxG.fullscreen = !FlxG.fullscreen;
		}

		var pressedEnter:Bool = FlxG.keys.justPressed.ENTER;

		var gamepad:FlxGamepad = FlxG.gamepads.lastActive;

		if (gamepad != null)
		{
			if (gamepad.justPressed.START)
				pressedEnter = true;

			#if switch
			if (gamepad.justPressed.B)
				pressedEnter = true;
			#end
		}

		if (pressedEnter && !transitioning && skippedIntro)
		{
			#if !switch
			NGio.unlockMedal(60960);

			// If it's Friday according to da clock
			if (Date.now().getDay() == 5)
				NGio.unlockMedal(61034);
			#end

			if (titleText.animation.getByName('press') != null)
				titleText.animation.play('press');

			FlxG.camera.flash(FlxColor.WHITE, 1);
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.7);

			transitioning = true;
			// FlxG.sound.music.stop();

			new FlxTimer().start(2, function(tmr:FlxTimer)
			{
				// Check if version is outdated

				var version:String = "v" + Application.current.meta.get('version');

				if (NGio.GAME_VER_NUMS != "" && version.trim() != NGio.GAME_VER_NUMS && !OutdatedSubState.leftState)
				{
					trace('OLD VERSION!');
					FlxG.switchState(new OutdatedSubState());
				}
				else
				{
					FlxG.switchState(new MainMenuState());
				}
			});
			// FlxG.sound.play('assets/music/titleShoot' + TitleState.soundExt, 0.7);
		}

		if (pressedEnter && !skippedIntro)
		{
			skipIntro();
		}

		super.update(elapsed);
	}

	function createCoolText(textArray:Array<String>)
	{
		for (i in 0...textArray.length)
		{
			var money:Alphabet = new Alphabet(0, 0, textArray[i], true, false);
			money.screenCenter(X);
			money.y += (i * 60) + 200;
			credGroup.add(money);
			textGroup.add(money);
		}
	}

	function addMoreText(text:String)
	{
		var coolText:Alphabet = new Alphabet(0, 0, text, true, false);
		coolText.screenCenter(X);
		coolText.y += (textGroup.length * 60) + 200;
		credGroup.add(coolText);
		textGroup.add(coolText);
	}

	function deleteCoolText()
	{
		while (textGroup.members.length > 0)
		{
			credGroup.remove(textGroup.members[0], true);
			textGroup.remove(textGroup.members[0], true);
		}
	}

	override function beatHit()
	{
		super.beatHit();

		// The music can reach a beat before the title's pictures exist (slow first load): nothing to animate yet
		if (logoBl == null || td == null)
			return;

		if (logoBl.animation.getByName('bump') != null)
			logoBl.animation.play('bump', true);
		else if (td.logoBump)
		{
			logoBl.scale.set(td.logoScale * 1.06, td.logoScale * 1.06);
			FlxTween.tween(logoBl.scale, {x: td.logoScale, y: td.logoScale}, Conductor.crochet / 1000 * 0.8, {ease: FlxEase.quadOut});
		}
		danceLeft = !danceLeft;

		if (gfDance != null)
		{
			if (gfDance.animation.getByName('danceLeft') != null)
				gfDance.animation.play(danceLeft ? 'danceRight' : 'danceLeft');
			else if (gfDance.animation.getByName('anim') != null)
				gfDance.animation.play('anim', true);
		}

		if (skippedIntro)
			return;
		for (step in td.intro)
			if (step.beat == curBeat)
				runIntroStep(step);
	}

	function runIntroStep(step:MenuData.IntroStep):Void
	{
		var t = step.text == null ? "" : step.text;
		t = t.replace("{random1}", curWacky[0]).replace("{random2}", curWacky.length > 1 ? curWacky[1] : "");
		switch (step.action)
		{
			case "show":
				deleteCoolText();
				createCoolText(t.split("\n"));
			case "add":
				for (l in t.split("\n"))
					addMoreText(l);
			case "clear":
				deleteCoolText();
			case "picture":
				ngSpr.visible = true;
			case "hidepicture":
				ngSpr.visible = false;
			case "end":
				skipIntro();
		}
	}

	var skippedIntro:Bool = false;

	function skipIntro():Void
	{
		if (!skippedIntro)
		{
			remove(ngSpr);

			FlxG.camera.flash(FlxColor.WHITE, 4);
			remove(credGroup);
			skippedIntro = true;
		}
	}
}
