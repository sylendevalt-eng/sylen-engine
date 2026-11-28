package;

import triggers.TriggerSystem;
import Section.SwagSection;
import Song.SwagSong;
import WiggleEffect.WiggleEffectType;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxGame;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.addons.display.FlxGridOverlay;
import flixel.addons.effects.FlxTrail;
import flixel.addons.effects.FlxTrailArea;
import flixel.addons.effects.chainable.FlxEffectSprite;
import flixel.addons.effects.chainable.FlxWaveEffect;
import flixel.addons.transition.FlxTransitionableState;
import flixel.graphics.atlas.FlxAtlas;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.ui.FlxBar;
import flixel.util.FlxCollision;
import flixel.util.FlxColor;
import flixel.util.FlxSort;
import flixel.util.FlxStringUtil;
import flixel.util.FlxTimer;
import haxe.Json;
import lime.utils.Assets;
import openfl.display.BlendMode;
import openfl.display.StageQuality;
import openfl.filters.ShaderFilter;

using StringTools;

class PlayState extends MusicBeatState
{
	public static var curStage:String = '';
	/** Pixel-art stage (week 6 style UI, notes and countdown). Set from the stage file. **/
	public static var isPixelStage:Bool = false;

	/** Number of lanes per side in the current song (1-9, normally 4). **/
	public static var keyCount:Int = 4;

	/** Name of the difficulty being played ("Easy", "Normal", "Hard" or a custom one). **/
	public static var difficultyName:String = null;
	/** Every named object of the current stage (for stage behaviours, triggers and groups). **/
	public var stageObjects:Map<String, stages.StageSprite> = new Map();
	public static var SONG:SwagSong;
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	public static var storyPlaylist:Array<String> = [];
	public static var storyDifficulty:Int = 1;

	var halloweenLevel:Bool = false;

	private var vocals:FlxSound;

	private var dad:Character;
	private var gf:Character;
	private var boyfriend:Boyfriend;

	private var notes:FlxTypedGroup<Note>;
	private var unspawnNotes:Array<Note> = [];

	private var strumLine:FlxSprite;
	private var curSection:Int = 0;

	private var camFollow:FlxObject;

	private static var prevCamFollow:FlxObject;

	private var strumLineNotes:FlxTypedGroup<FlxSprite>;
	private var playerStrums:FlxTypedGroup<StrumNote>;
	private var opponentStrums:FlxTypedGroup<StrumNote>;
	/** Pool of note splashes (reused, never more than are visible at once). **/
	var grpNoteSplashes:FlxTypedGroup<NoteSplash>;

	private var camZooming:Bool = false;
	private var curSong:String = "";

	private var gfSpeed:Int = 1;
	private var health:Float = 1;
	private var combo:Int = 0;

	private var healthBarBG:FlxSprite;
	private var healthBar:FlxBar;

	private var generatedMusic:Bool = false;
	private var startingSong:Bool = false;

	// ---- Claude Engine: chart editor playtests, events, note types ----
	/** Set by the character editor before a test song: the character to go back to. **/
	public static var charEditorReturn:String = null;
	var charTest:String = null;

	/** True while playing a test started from the chart editor. **/
	var editorTest:Bool = false;
	var testStart:Float = 0;
	var extraVocals:Array<FlxSound> = [];

	/**
		Every vocal track with who sings it: owner 0 = player, 1 = opponent, -1 = both (one shared Voices file).
		`vocals` is always the first track (or a silent sound when the song has none).
	**/
	var voiceTracks:Array<{snd:FlxSound, owner:Int}> = [];

	/**
		The song clock: chart time = music time + clockOffset.
		clockOffset = the chart's own "offset" (Psych style) minus the player's note offset from Options,
		so a positive note offset makes notes arrive later (for audio that reaches your ears late).
	**/
	var clockOffset:Float = 0;

	/** Where the music starts (ms into the audio file). 0 normally, later for an editor quick test. **/
	var audioStart:Float = 0;

	// ---- HUD: score, misses, accuracy (Psych-style), time bar
	var misses:Int = 0;
	var sicks:Int = 0;
	var goods:Int = 0;
	var bads:Int = 0;
	var shits:Int = 0;
	var notesPlayed:Int = 0;
	var notesHitValue:Float = 0;
	var timeBarBG:FlxSprite;
	var timeBar:FlxBar;
	var timeTxt:FlxText;
	var songPercent:Float = 0;

	// ---- Camera: per-character settings from the chart (see chart.CameraSettings)
	var camSettings:chart.CameraSettings;
	var stageZoom:Float = 1.05;
	/** Where the camera looks for the focused character, before "follows notes" leaning. **/
	var camBase:flixel.math.FlxPoint = new flixel.math.FlxPoint();
	var camBaseSet:Bool = false;
	var camMover:FlxObject;
	var camMoving:Bool = false;
	var camMoveT:Float = 0;
	var camMoveDur:Float = 0;
	var camMoveEase:Float->Float;
	var camMoveFrom:flixel.math.FlxPoint = new flixel.math.FlxPoint();
	var zoomFrom:Float = 1;
	var zoomTo:Float = 1;
	/** A character's custom zoom is in use (the zoom follows it even before the beat zooms start). **/
	var zoomOverride:Bool = false;

	/** F5 hot reload: song time to continue from after reloading (-1 = start normally). **/
	static var hotReloadAt:Float = -1;
	var resuming:Bool = false;

	/** F5: reload the chart, characters, stage and pictures from disk, then carry on from here. **/
	public function hotReload():Void
	{
		if (editorTest || charTest != null || Song.lastName == null)
			return; // editor tests reload from the editor
		var at = Math.max(0, Conductor.songPosition - 1000);
		try
		{
			PlayState.SONG = Song.loadFromJson(Song.lastName, Song.lastFolder);
		}
		catch (e:Dynamic)
		{
			trace('Hot reload: could not read the chart: $e');
			return;
		}
		FlxG.sound.music.stop();
		for (t in voiceTracks)
			t.snd.stop();
		FlxG.bitmap.clearCache();
		hotReloadAt = at;
		FlxG.resetState();
	}

	/** Geometry Dash-style triggers (groups of things changed by chart events). **/
	public var triggers:TriggerSystem = new TriggerSystem();

	/** Test hook (CLAUDE_TRACE_AUDIO=1): prints clock and vocal sync once a second. **/
	static var traceAudio:Bool = #if sys Sys.getEnv("CLAUDE_TRACE_AUDIO") == "1" #else false #end;
	var audioTraceTimer:Float = 0;
	var voiceFixes:Int = 0;
	var lastClockStamp:Float = 0;

	// Music time only moves in steps; these let the clock guess the time between steps.
	var lastMusicRaw:Float = -1;
	var lastMusicStamp:Float = 0;

	/** Music time right now: the last reported time plus the real time since it was reported. **/
	function musicNow():Float
	{
		var music = FlxG.sound.music;
		var raw = music.time;
		var now = haxe.Timer.stamp();
		if (raw != lastMusicRaw)
		{
			lastMusicRaw = raw;
			lastMusicStamp = now;
			return raw;
		}
		return raw + Math.min(100, (now - lastMusicStamp) * 1000);
	}
	var songEvents:Array<chart.ChartData.ChartEvent> = [];
	var camForced:Bool = false;
	var baseScrollSpeed:Float = 1;

	private var iconP1:HealthIcon;
	private var iconP2:HealthIcon;
	private var camHUD:FlxCamera;
	private var camGame:FlxCamera;

	var dialogue:Array<String> = ['blah blah blah', 'coolswag'];

	var halloweenBG:stages.StageSprite;
	var isHalloween:Bool = false;

	var phillyCityLights:FlxTypedGroup<FlxSprite>;
	var phillyTrain:FlxSprite;
	var trainSound:FlxSound;

	var limo:FlxSprite;
	var grpLimoDancers:FlxTypedGroup<stages.StageSprite>;
	var fastCar:FlxSprite;

	var upperBoppers:stages.StageSprite;
	var bottomBoppers:stages.StageSprite;
	var santa:stages.StageSprite;

	var bgGirls:stages.StageSprite;
	var wiggleShit:WiggleEffect = new WiggleEffect();

	var talking:Bool = true;
	var songScore:Int = 0;
	var scoreTxt:FlxText;

	public static var campaignScore:Int = 0;

	var defaultCamZoom:Float = 1.05;

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;

	var inCutscene:Bool = false;

	override public function create()
	{
		var t = editors.chart.ChartEditorState.test;
		editorTest = t != null;
		charTest = charEditorReturn;
		charEditorReturn = null;
		testStart = editorTest && t.quick ? t.startTime : 0;
		resuming = hotReloadAt >= 0;
		if (resuming)
			testStart = hotReloadAt;
		hotReloadAt = -1;
		DevTools.hits = [];
		songEvents = [];
		if (Song.lastChart != null)
			for (e in Song.lastChart.events)
				songEvents.push(e);
		songEvents.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		baseScrollSpeed = SONG.speed;
		keyCount = NoteLayout.clampKeys(SONG.keys == null ? 4 : SONG.keys);
		if (options.Settings.scrollSpeed > 0)
			SONG.speed = baseScrollSpeed = options.Settings.scrollSpeed;
		Conductor.safeZoneOffset = options.Settings.hitWindow;
		camSettings = chart.CameraSettings.fromJson(SONG.camera);
		// var gameCam:FlxCamera = FlxG.camera;
		camGame = new FlxCamera();
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;

		FlxG.cameras.reset(camGame);
		FlxG.cameras.add(camHUD);

		FlxCamera.defaultCameras = [camGame];

		persistentUpdate = true;
		persistentDraw = true;

		if (SONG == null)
			SONG = Song.loadFromJson('tutorial');

		Conductor.mapBPMChanges(SONG);
		Conductor.changeBPM(SONG.bpm);

		switch (SONG.song.toLowerCase())
		{
			case 'tutorial':
				dialogue = ["Hey you're pretty cute.", 'Use the arrow keys to keep up \nwith me singing.'];
			case 'bopeebo':
				dialogue = [
					'HEY!',
					"You think you can just sing\nwith my daughter like that?",
					"If you want to date her...",
					"You're going to have to go \nthrough ME first!"
				];
			case 'fresh':
				dialogue = ["Not too shabby boy.", ""];
			case 'dadbattle':
				dialogue = [
					"gah you think you're hot stuff?",
					"If you can beat me here...",
					"Only then I will even CONSIDER letting you\ndate my daughter!"
				];
			case 'senpai':
				dialogue = CoolUtil.coolTextFile('data/senpai/senpaiDialogue.txt');
			case 'roses':
				dialogue = CoolUtil.coolTextFile('data/roses/rosesDialogue.txt');
			case 'thorns':
				dialogue = CoolUtil.coolTextFile('data/thorns/thornsDialogue.txt');
		}

		// ---- Stage: stages/<name>.json (Psych Engine format), chosen by the chart or the song ----
		curStage = (SONG.stage != null && SONG.stage != '') ? SONG.stage : stages.StageData.vanillaSongStage(SONG.song);
		var stageFile = stages.StageData.getFile(curStage);
		defaultCamZoom = stageFile.defaultZoom;
		isPixelStage = stageFile.isPixelStage == true;
		halloweenLevel = isHalloween = curStage == 'spooky';
		if (stageFile.camera_boyfriend != null)
			bfCamOffset = stageFile.camera_boyfriend;
		if (stageFile.camera_opponent != null)
			dadCamOffset = stageFile.camera_opponent;

		// Girlfriend: the chart's choice, otherwise the stage's usual one
		var gfVersion:String = SONG.gfVersion;
		if (gfVersion == null || gfVersion == '' || gfVersion == 'gf')
		{
			gfVersion = 'gf';
			switch (curStage)
			{
				case 'limo':
					gfVersion = 'gf-car';
				case 'mall' | 'mallEvil':
					gfVersion = 'gf-christmas';
				case 'school' | 'schoolEvil':
					gfVersion = 'gf-pixel';
			}
		}

		gf = new Character(0, 0, gfVersion);
		startCharacterPos(gf, stageFile.girlfriend[0], stageFile.girlfriend[1]);
		gf.scrollFactor.set(0.95, 0.95);
		if (stageFile.hide_girlfriend == true)
			gf.visible = false;

		dad = new Character(0, 0, SONG.player2);
		startCharacterPos(dad, stageFile.opponent[0], stageFile.opponent[1]);
		if (dad.curCharacter.startsWith('gf'))
		{
			// Girlfriend as the opponent (Tutorial): she takes her own spot
			startCharacterPos(dad, stageFile.girlfriend[0], stageFile.girlfriend[1]);
			gf.visible = false;
		}

		var camPos:FlxPoint = new FlxPoint(gf.getGraphicMidpoint().x + gf.cameraPosition[0], gf.getGraphicMidpoint().y + gf.cameraPosition[1]);
		if (dad.curCharacter.startsWith('gf') && isStoryMode)
		{
			camPos.x += 600;
			tweenCamIn();
		}

		boyfriend = new Boyfriend(0, 0, SONG.player1);
		startCharacterPos(boyfriend, stageFile.boyfriend[0], stageFile.boyfriend[1]);

		// Build the stage in file order; characters go where the file puts their layers
		var placed:Map<String, Bool> = new Map();
		function placeChar(which:String)
		{
			if (placed.exists(which))
				return;
			placed.set(which, true);
			if (curStage == 'schoolEvil' && Lambda.count(placed) == 1)
				add(new FlxTrail(dad, null, 4, 24, 0.3, 0.069)); // Spirit's trail sits behind the characters
			add(which == 'gf' ? gf : (which == 'dad' ? dad : boyfriend));
		}
		stageObjects = stages.StageData.buildObjects(stageFile.objects, function(o) add(o), placeChar);
		for (c in ['gf', 'dad', 'boyfriend'])
			placeChar(c);
		setupStageBehaviour();

		var doof:DialogueBox = new DialogueBox(false, dialogue);
		// doof.x += 70;
		// doof.y = FlxG.height * 0.5;
		doof.scrollFactor.set();
		doof.finishThing = startCountdown;

		Conductor.songPosition = -5000;

		strumLine = new FlxSprite(0, options.Settings.downscroll ? FlxG.height - 150 : 50).makeGraphic(FlxG.width, 10);
		strumLine.scrollFactor.set();

		strumLineNotes = new FlxTypedGroup<FlxSprite>();
		add(strumLineNotes);
		grpNoteSplashes = new FlxTypedGroup<NoteSplash>();
		add(grpNoteSplashes);
		// Preload one splash so the first hit doesn't stutter
		var warm = new NoteSplash();
		warm.kill();
		grpNoteSplashes.add(warm);

		playerStrums = new FlxTypedGroup<StrumNote>();
		opponentStrums = new FlxTypedGroup<StrumNote>();

		// startCountdown();

		generateSong(SONG.song);

		// add(strumLine);

		camFollow = new FlxObject(0, 0, 1, 1);

		camFollow.setPosition(camPos.x, camPos.y);

		if (prevCamFollow != null)
		{
			camFollow = prevCamFollow;
			prevCamFollow = null;
		}

		add(camFollow);

		FlxG.camera.follow(camFollow, LOCKON, 0.04);
		camMover = new FlxObject(0, 0, 1, 1);
		add(camMover);
		// FlxG.camera.setScrollBounds(0, FlxG.width, 0, FlxG.height);
		FlxG.camera.zoom = defaultCamZoom;
		stageZoom = defaultCamZoom;
		FlxG.camera.focusOn(camFollow.getPosition());

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);

		FlxG.fixedTimestep = false;

		healthBarBG = new FlxSprite(0, options.Settings.downscroll ? FlxG.height * 0.11 : FlxG.height * 0.9).loadGraphic(Paths.image('healthBar'));
		healthBarBG.screenCenter(X);
		healthBarBG.scrollFactor.set();
		add(healthBarBG);

		healthBar = new FlxBar(healthBarBG.x + 4, healthBarBG.y + 4, RIGHT_TO_LEFT, Std.int(healthBarBG.width - 8), Std.int(healthBarBG.height - 8), this,
			'health', 0, 2);
		healthBar.scrollFactor.set();
		healthBar.createFilledBar(0xFFFF0000, 0xFF66FF33);
		// healthBar
		add(healthBar);

		// Score | Misses | Accuracy (rating) - FC, centred under the health bar
		scoreTxt = new FlxText(0, healthBarBG.y + 36, FlxG.width, "", 20);
		scoreTxt.setFormat("assets/fonts/vcr.ttf", 20, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		scoreTxt.borderSize = 1.25;
		scoreTxt.scrollFactor.set();
		add(scoreTxt);

		// Time bar with the song name and time left (top, or bottom in downscroll)
		var tbY = options.Settings.downscroll ? FlxG.height - 34 : 14;
		timeBarBG = new FlxSprite(0, tbY).makeGraphic(408, 22, FlxColor.BLACK);
		timeBarBG.screenCenter(X);
		timeBarBG.scrollFactor.set();
		timeBarBG.alpha = 0;
		add(timeBarBG);
		timeBar = new FlxBar(timeBarBG.x + 4, tbY + 4, LEFT_TO_RIGHT, 400, 14, this, 'songPercent', 0, 1);
		timeBar.createFilledBar(0xFF303030, FlxColor.WHITE);
		timeBar.numDivisions = 400;
		timeBar.scrollFactor.set();
		timeBar.alpha = 0;
		add(timeBar);
		timeTxt = new FlxText(0, tbY - 3, FlxG.width, SONG.song, 24);
		timeTxt.setFormat("assets/fonts/vcr.ttf", 24, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		timeTxt.borderSize = 2;
		timeTxt.scrollFactor.set();
		timeTxt.alpha = 0;
		add(timeTxt);

		iconP1 = new HealthIcon(boyfriend.healthIcon, true);
		iconP1.y = healthBar.y - (iconP1.height / 2);
		add(iconP1);

		iconP2 = new HealthIcon(dad.healthIcon, false);
		iconP2.y = healthBar.y - (iconP2.height / 2);
		add(iconP2);

		strumLineNotes.cameras = [camHUD];
		grpNoteSplashes.cameras = [camHUD];
		notes.cameras = [camHUD];
		healthBar.cameras = [camHUD];
		healthBarBG.cameras = [camHUD];
		iconP1.cameras = [camHUD];
		iconP2.cameras = [camHUD];
		scoreTxt.cameras = [camHUD];
		timeBarBG.cameras = [camHUD];
		timeBar.cameras = [camHUD];
		timeTxt.cameras = [camHUD];
		doof.cameras = [camHUD];

		// if (SONG.song == 'South')
		// FlxG.camera.alpha = 0.7;
		// UI_camera.zoom = 1;

		// cameras = [FlxG.cameras.list[1]];
		startingSong = true;

		if (isStoryMode && !resuming)
		{
			switch (curSong.toLowerCase())
			{
				case "winter-horrorland":
					var blackScreen:FlxSprite = new FlxSprite(0, 0).makeGraphic(Std.int(FlxG.width * 2), Std.int(FlxG.height * 2), FlxColor.BLACK);
					add(blackScreen);
					blackScreen.scrollFactor.set();
					camHUD.visible = false;

					new FlxTimer().start(0.1, function(tmr:FlxTimer)
					{
						remove(blackScreen);
						FlxG.sound.play(Paths.sound('Lights_Turn_On'));
						camFollow.y = -2050;
						camFollow.x += 200;
						FlxG.camera.focusOn(camFollow.getPosition());
						FlxG.camera.zoom = 1.5;

						new FlxTimer().start(0.8, function(tmr:FlxTimer)
						{
							camHUD.visible = true;
							remove(blackScreen);
							FlxTween.tween(FlxG.camera, {zoom: defaultCamZoom}, 2.5, {
								ease: FlxEase.quadInOut,
								onComplete: function(twn:FlxTween)
								{
									startCountdown();
								}
							});
						});
					});
				case 'senpai':
					schoolIntro(doof);
				case 'roses':
					FlxG.sound.play(Paths.sound('ANGRY'));
					schoolIntro(doof);
				case 'thorns':
					schoolIntro(doof);
				default:
					startCountdown();
			}
		}
		else
		{
			switch (curSong.toLowerCase())
			{
				default:
					startCountdown();
			}
		}

		if (options.Settings.lowEnd)
			lowEndPass();
		setupTriggers();

		super.create();
	}

	function schoolIntro(?dialogueBox:DialogueBox):Void
	{
		var black:FlxSprite = new FlxSprite(-100, -100).makeGraphic(FlxG.width * 2, FlxG.height * 2, FlxColor.BLACK);
		black.scrollFactor.set();
		add(black);

		var red:FlxSprite = new FlxSprite(-100, -100).makeGraphic(FlxG.width * 2, FlxG.height * 2, 0xFFff1b31);
		red.scrollFactor.set();

		var senpaiEvil:FlxSprite = new FlxSprite();
		senpaiEvil.frames = Paths.getSparrowAtlas('weeb/senpaiCrazy');
		senpaiEvil.animation.addByPrefix('idle', 'Senpai Pre Explosion', 24, false);
		senpaiEvil.setGraphicSize(Std.int(senpaiEvil.width * 6));
		senpaiEvil.scrollFactor.set();
		senpaiEvil.updateHitbox();
		senpaiEvil.screenCenter();

		if (SONG.song.toLowerCase() == 'roses' || SONG.song.toLowerCase() == 'thorns')
		{
			remove(black);

			if (SONG.song.toLowerCase() == 'thorns')
			{
				add(red);
			}
		}

		new FlxTimer().start(0.3, function(tmr:FlxTimer)
		{
			black.alpha -= 0.15;

			if (black.alpha > 0)
			{
				tmr.reset(0.3);
			}
			else
			{
				if (dialogueBox != null)
				{
					inCutscene = true;

					if (SONG.song.toLowerCase() == 'thorns')
					{
						add(senpaiEvil);
						senpaiEvil.alpha = 0;
						new FlxTimer().start(0.3, function(swagTimer:FlxTimer)
						{
							senpaiEvil.alpha += 0.15;
							if (senpaiEvil.alpha < 1)
							{
								swagTimer.reset();
							}
							else
							{
								senpaiEvil.animation.play('idle');
								FlxG.sound.play(Paths.sound('Senpai_Dies'), 1, false, null, true, function()
								{
									remove(senpaiEvil);
									remove(red);
									FlxG.camera.fade(FlxColor.WHITE, 0.01, true, function()
									{
										add(dialogueBox);
									}, true);
								});
								new FlxTimer().start(3.2, function(deadTime:FlxTimer)
								{
									FlxG.camera.fade(FlxColor.WHITE, 1.6, false);
								});
							}
						});
					}
					else
					{
						add(dialogueBox);
					}
				}
				else
					startCountdown();

				remove(black);
			}
		});
	}

	var startTimer:FlxTimer;
	var perfectMode:Bool = false;

	function startCountdown():Void
	{
		inCutscene = false;

		generateStaticArrows(0);
		generateStaticArrows(1);
		for (spr in playerStrums.members)
		{
			triggers.addSprite("playerStrums", spr);
			triggers.addSprite("strums", spr);
		}
		for (spr in opponentStrums.members)
		{
			triggers.addSprite("opponentStrums", spr);
			triggers.addSprite("strums", spr);
		}

		talking = false;
		startedCountdown = true;
		clockOffset = (SONG.offset == null || Math.isNaN(SONG.offset) ? 0 : SONG.offset) - options.Settings.noteOffset;
		audioStart = testStart > 0 ? Math.max(0, testStart - clockOffset) : 0;
		Conductor.songPosition = Math.min(testStart, audioStart + clockOffset);
		Conductor.songPosition -= Conductor.crochet * 5;

		var swagCounter:Int = 0;

		startTimer = new FlxTimer().start(Conductor.crochet / 1000, function(tmr:FlxTimer)
		{
			dad.dance();
			gf.dance();
			boyfriend.playAnim('idle');

			var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
			introAssets.set('default', ['ready.png', "set.png", "go.png"]);
			introAssets.set('school', [
				'weeb/pixelUI/ready-pixel.png',
				'weeb/pixelUI/set-pixel.png',
				'weeb/pixelUI/date-pixel.png'
			]);
			introAssets.set('schoolEvil', [
				'weeb/pixelUI/ready-pixel.png',
				'weeb/pixelUI/set-pixel.png',
				'weeb/pixelUI/date-pixel.png'
			]);

			var introAlts:Array<String> = introAssets.get('default');
			var altSuffix:String = "";

			if (isPixelStage)
			{
				introAlts = introAssets.get('school');
				altSuffix = '-pixel';
			}

			switch (swagCounter)

			{
				case 0:
					FlxG.sound.play(Paths.sound('intro3' + altSuffix), 0.6);
				case 1:
					var ready:FlxSprite = new FlxSprite().loadGraphic(Paths.image('' + introAlts[0]));
					ready.scrollFactor.set();
					ready.updateHitbox();

					if (isPixelStage)
						ready.setGraphicSize(Std.int(ready.width * daPixelZoom));

					ready.screenCenter();
					add(ready);
					FlxTween.tween(ready, {y: ready.y += 100, alpha: 0}, Conductor.crochet / 1000, {
						ease: FlxEase.cubeInOut,
						onComplete: function(twn:FlxTween)
						{
							ready.destroy();
						}
					});
					FlxG.sound.play(Paths.sound('intro2' + altSuffix), 0.6);
				case 2:
					var set:FlxSprite = new FlxSprite().loadGraphic(Paths.image('' + introAlts[1]));
					set.scrollFactor.set();

					if (isPixelStage)
						set.setGraphicSize(Std.int(set.width * daPixelZoom));

					set.screenCenter();
					add(set);
					FlxTween.tween(set, {y: set.y += 100, alpha: 0}, Conductor.crochet / 1000, {
						ease: FlxEase.cubeInOut,
						onComplete: function(twn:FlxTween)
						{
							set.destroy();
						}
					});
					FlxG.sound.play(Paths.sound('intro1' + altSuffix), 0.6);
				case 3:
					var go:FlxSprite = new FlxSprite().loadGraphic(Paths.image('' + introAlts[2]));
					go.scrollFactor.set();

					if (isPixelStage)
						go.setGraphicSize(Std.int(go.width * daPixelZoom));

					go.updateHitbox();

					go.screenCenter();
					add(go);
					FlxTween.tween(go, {y: go.y += 100, alpha: 0}, Conductor.crochet / 1000, {
						ease: FlxEase.cubeInOut,
						onComplete: function(twn:FlxTween)
						{
							go.destroy();
						}
					});
					FlxG.sound.play(Paths.sound('introGo' + altSuffix), 0.6);
				case 4:
			}

			swagCounter += 1;
			// generateSong('fresh');
		}, 5);
	}

	var previousFrameTime:Int = 0;
	var lastReportedPlayheadPosition:Int = 0;
	var songTime:Float = 0;

	function startSong():Void
	{
		startingSong = false;

		previousFrameTime = FlxG.game.ticks;
		lastReportedPlayheadPosition = 0;

		if (!paused)
		{
			if (editorTest)
				FlxG.sound.playMusic(editors.chart.EditorAudio.loadSound(editors.chart.ChartEditorState.test.instPath), 1, false);
			else
				FlxG.sound.playMusic(Paths.inst(SONG.song), 1, false);
		}
		FlxG.sound.music.onComplete = endSong;
		for (o in [timeBarBG, timeBar, timeTxt])
			FlxTween.tween(o, {alpha: 1}, 0.5, {ease: FlxEase.circOut});
		if (audioStart > 0)
			FlxG.sound.music.time = audioStart;
		Conductor.songPosition = FlxG.sound.music.time + clockOffset;
		for (t in voiceTracks)
		{
			if (audioStart > 0)
				t.snd.time = audioStart;
			t.snd.play();
		}
	}

	var debugNum:Int = 0;

	private function generateSong(dataPath:String):Void
	{
		// FlxG.log.add(ChartParser.parse());

		var songData = SONG;
		Conductor.changeBPM(songData.bpm);

		curSong = songData.song;

		if (editorTest)
		{
			var tv = editors.chart.ChartEditorState.test.vocals;
			if (SONG.needsVoices)
				for (v in tv)
				{
					var snd = editors.chart.EditorAudio.loadSound(v.path);
					if (snd != null)
						voiceTracks.push({snd: new FlxSound().loadEmbedded(snd), owner: v.owner});
				}
		}
		else
		{
			// Single Voices file, or separate player / opponent tracks
			if (SONG.needsVoices)
				for (v in Paths.vocalFiles(curSong))
					voiceTracks.push({snd: new FlxSound().loadEmbedded(Paths.audioFile(v.path)), owner: v.owner});
		}
		for (t in voiceTracks)
			FlxG.sound.list.add(t.snd);
		if (voiceTracks.length > 0)
		{
			vocals = voiceTracks[0].snd;
			for (i in 1...voiceTracks.length)
				extraVocals.push(voiceTracks[i].snd);
		}
		else
		{
			vocals = new FlxSound(); // silent placeholder so pause/stop code keeps working
			FlxG.sound.list.add(vocals);
		}

		notes = new FlxTypedGroup<Note>();
		add(notes);

		var noteData:Array<SwagSection>;

		// NEW SHIT
		noteData = songData.notes;

		var playerCounter:Int = 0;

		var daBeats:Int = 0; // Not exactly representative of 'daBeats' lol, just how much it has looped
		for (section in noteData)
		{
			var coolSection:Int = Std.int(section.lengthInSteps / 4);

			for (songNotes in section.sectionNotes)
			{
				var daStrumTime:Float = songNotes[0];
				var daNoteData:Int = Std.int(songNotes[1] % keyCount);
				if (daStrumTime < testStart - 1)
					continue;
				var daType:String = songNotes.length > 3 && songNotes[3] != null ? Std.string(songNotes[3]) : "";

				var gottaHitNote:Bool = section.mustHitSection;

				if (songNotes[1] >= keyCount)
				{
					gottaHitNote = !section.mustHitSection;
				}

				var oldNote:Note;
				if (unspawnNotes.length > 0)
					oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];
				else
					oldNote = null;

				var swagNote:Note = new Note(daStrumTime, daNoteData, oldNote);
				swagNote.sustainLength = songNotes[2];
				swagNote.noteType = daType;
				if (daType == "Hurt Note")
					swagNote.color = 0xFF5A1A22;
				swagNote.scrollFactor.set(0, 0);

				var susLength:Float = swagNote.sustainLength;

				susLength = susLength / Conductor.stepCrochet;
				unspawnNotes.push(swagNote);

				for (susNote in 0...Math.floor(susLength))
				{
					oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];

					var sustainNote:Note = new Note(daStrumTime + (Conductor.stepCrochet * susNote) + Conductor.stepCrochet, daNoteData, oldNote, true);
					sustainNote.scrollFactor.set();
					sustainNote.noteType = daType;
					if (daType == "Hurt Note")
						sustainNote.color = 0xFF5A1A22;
					unspawnNotes.push(sustainNote);

					sustainNote.mustPress = gottaHitNote;
				}

				swagNote.mustPress = gottaHitNote;
			}
			daBeats += 1;
		}

		// trace(unspawnNotes.length);
		// playerCounter += 1;

		unspawnNotes.sort(sortByShit);

		generatedMusic = true;
	}

	function sortByShit(Obj1:Note, Obj2:Note):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.strumTime, Obj2.strumTime);
	}

	private function generateStaticArrows(player:Int):Void
	{
		for (i in 0...keyCount)
		{
			var sx = NoteLayout.strumX(keyCount, i, player);
			if (options.Settings.middlescroll)
			{
				// Your arrows in the middle; the opponent's are hidden
				var first = NoteLayout.strumX(keyCount, 0, 0), last = NoteLayout.strumX(keyCount, keyCount - 1, 0) + NoteLayout.spacing(keyCount);
				sx = NoteLayout.strumX(keyCount, i, 0) + (FlxG.width / 2 - (first + last) / 2);
			}
			var babyArrow = new StrumNote(sx, strumLine.y, i, keyCount, isPixelStage);
			if (options.Settings.middlescroll && player == 0)
				babyArrow.visible = false;

			if (!isStoryMode)
			{
				babyArrow.y -= 10;
				babyArrow.alpha = 0;
				FlxTween.tween(babyArrow, {y: babyArrow.y + 10, alpha: 1}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i * 4 / Math.max(4, keyCount))});
			}

			if (player == 1)
				playerStrums.add(babyArrow);
			else
				opponentStrums.add(babyArrow);

			strumLineNotes.add(babyArrow);
		}
	}

	function tweenCamIn():Void
	{
		FlxTween.tween(FlxG.camera, {zoom: 1.3}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut});
	}

	override function openSubState(SubState:FlxSubState)
	{
		if (paused)
		{
			if (FlxG.sound.music != null)
			{
				FlxG.sound.music.pause();
				for (t in voiceTracks)
					t.snd.pause();
			}

			if (!startTimer.finished)
				startTimer.active = false;
		}

		super.openSubState(SubState);
	}

	override function closeSubState()
	{
		if (paused)
		{
			if (FlxG.sound.music != null && !startingSong)
			{
				resyncVocals();
			}

			if (!startTimer.finished)
				startTimer.active = true;
			paused = false;
		}

		super.closeSubState();
	}

	/**
		Turn a side's vocals on or off. With separate tracks only that side changes;
		with one shared Voices file it behaves like the original game (the shared track).
	**/
	function setVoice(player:Bool, on:Bool):Void
	{
		var split = false;
		for (t in voiceTracks)
			if (t.owner == 0 || t.owner == 1)
				split = true;
		var want = player ? 0 : 1;
		for (t in voiceTracks)
			if (t.owner == want || (!split && t.owner == -1))
				t.snd.volume = on ? 1 : 0;
	}

	/** Keep every vocal track on the music's time (all tracks follow the one song clock). **/
	function syncVoices():Void
	{
		var music = FlxG.sound.music;
		if (music == null || startingSong || paused)
			return;
		var mt = music.time;
		for (t in voiceTracks)
		{
			if (mt >= t.snd.length)
				continue;
			if (music.playing && !t.snd.playing)
			{
				t.snd.time = mt;
				t.snd.play();
			}
			else if (!music.playing && t.snd.playing)
				t.snd.pause();
			else if (music.playing && Math.abs(t.snd.time - mt) > 15)
			{
				t.snd.time = mt;
				voiceFixes++;
			}
		}
	}

	function resyncVocals():Void
	{
		lastClockStamp = 0;
		if (FlxG.sound.music == null)
			return;
		FlxG.sound.music.play();
		Conductor.songPosition = FlxG.sound.music.time + clockOffset;
		for (t in voiceTracks)
		{
			t.snd.pause();
			if (FlxG.sound.music.time < t.snd.length)
			{
				t.snd.time = FlxG.sound.music.time;
				t.snd.play();
			}
		}
	}

	private var paused:Bool = false;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;

	/** Which character the camera is on: 0 = Boyfriend, 1 = opponent, -1 = not set yet. **/
	var camTarget:Int = -1;
	/** Extra camera offset when looking at Boyfriend on this stage. **/
	var bfCamOffset:Array<Float> = [0, 0];
	/** Extra camera offset when looking at the opponent on this stage. **/
	var dadCamOffset:Array<Float> = [0, 0];

	/** Put a character at a slot position plus the character's own offset. **/
	function startCharacterPos(char:Character, x:Float, y:Float):Void
	{
		char.x = x + char.positionArray[0];
		char.y = y + char.positionArray[1];
	}

	/** Point the camera at the opponent (true) or Boyfriend (false), like Psych Engine. **/
	function moveCamera(opponent:Bool):Void
	{
		if (opponent)
		{
			camFollow.setPosition(dad.getMidpoint().x + 150, dad.getMidpoint().y - 100);
			camFollow.x += dad.cameraPosition[0] + dadCamOffset[0];
			camFollow.y += dad.cameraPosition[1] + dadCamOffset[1];
		}
		else
		{
			camFollow.setPosition(boyfriend.getMidpoint().x - 100, boyfriend.getMidpoint().y - 100);
			camFollow.x -= boyfriend.cameraPosition[0] - bfCamOffset[0];
			camFollow.y += boyfriend.cameraPosition[1] + bfCamOffset[1];
		}
		applyCameraSettings(opponent);
	}

	/**
		Use the focused character's camera settings from the chart. Every switch reads that
		character's own settings, so one character's settings never carry over to the other;
		anything left at "default" behaves exactly like the original game.
	**/
	function applyCameraSettings(opponent:Bool):Void
	{
		if (camSettings == null)
			return;
		var cs = opponent ? camSettings.dad : camSettings.bf;
		camFollow.x += cs.x;
		camFollow.y += cs.y;
		camBase.set(camFollow.x, camFollow.y);
		camBaseSet = true;

		// Zoom: the character's own zoom, or the stage's
		var wantZoom = cs.zoom >= 0 ? cs.zoom : stageZoom;
		zoomOverride = cs.zoom >= 0 || defaultCamZoom != stageZoom;
		defaultCamZoom = wantZoom;

		if (!cs.customMove())
		{
			// Original behaviour: the camera glides after camFollow on its own
			if (camMoving)
				stopCameraMove();
			return;
		}
		var dur = cs.moveTime();
		if (dur <= 0)
		{
			stopCameraMove();
			FlxG.camera.focusOn(camFollow.getPosition());
			FlxG.camera.zoom = wantZoom;
			return;
		}
		// Custom move: drive the camera along the chosen curve for `dur` seconds
		camMoveFrom.set(FlxG.camera.scroll.x + FlxG.camera.width / 2, FlxG.camera.scroll.y + FlxG.camera.height / 2);
		camMover.setPosition(camMoveFrom.x, camMoveFrom.y);
		camMoveT = 0;
		camMoveDur = dur;
		camMoveEase = chart.CameraSettings.CameraSide.easeFn(cs.ease);
		zoomFrom = FlxG.camera.zoom;
		zoomTo = wantZoom;
		camMoving = true;
		FlxG.camera.follow(camMover, LOCKON, 1);
	}

	/** Low-end mode: no smoothing (antialiasing) on anything in the song, and stage animations stopped. **/
	function lowEndPass():Void
	{
		function walk(g:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic>)
		{
			for (m in g.members)
			{
				if (m == null)
					continue;
				if (Std.is(m, FlxSprite))
					cast(m, FlxSprite).antialiasing = false;
				if (Std.is(m, stages.StageSprite))
					cast(m, FlxSprite).animation.pause();
				if (Std.is(m, flixel.group.FlxGroup.FlxTypedGroup))
				{
					var sub:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic> = cast m;
					walk(sub);
				}
				else if (Std.is(m, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
				{
					var sg:flixel.group.FlxSpriteGroup = cast m;
					for (sm in sg.members)
						if (sm != null)
							sm.antialiasing = false;
				}
			}
		}
		walk(cast this);
	}

	/** Built-in trigger groups and the stage's own groups. **/
	function setupTriggers():Void
	{
		triggers.addSprite("bf", boyfriend);
		triggers.addSprite("boyfriend", boyfriend);
		triggers.addSprite("dad", dad);
		triggers.addSprite("opponent", dad);
		triggers.addSprite("gf", gf);
		triggers.addSprite("girlfriend", gf);
		triggers.addCamera("hud", camHUD);
		for (name in stageObjects.keys())
		{
			var o = stageObjects.get(name);
			triggers.addSprite("stage", o);
			if (!name.startsWith("_object"))
				triggers.addSprite(name, o);
			for (g in o.groups)
				triggers.addSprite(g, o);
		}
		triggers.onCamera = cameraTrigger;
	}

	/**
		"Camera Trigger" event. Actions (Value 1): zoom, move, shake, flash, reset.
		Value 2: zoom=1.2 / x=100 y=200 / shake=0.02 / color=FFFFFF, plus time= and ease=.
	**/
	function cameraTrigger(action:String, p:Map<String, String>, secs:Float, ease:Float->Float):Void
	{
		inline function n(k:String, d:Float):Float
		{
			var f = p.exists(k) ? Std.parseFloat(p.get(k)) : Math.NaN;
			return Math.isNaN(f) ? d : f;
		}
		switch (action)
		{
			case "zoom":
				var z = n("zoom", defaultCamZoom);
				defaultCamZoom = z;
				zoomOverride = true;
				if (secs <= 0)
					FlxG.camera.zoom = z;
				else
					FlxTween.num(FlxG.camera.zoom, z, secs, {ease: ease}, function(v) FlxG.camera.zoom = v);
			case "move":
				camForced = true;
				camFollow.setPosition(n("x", camFollow.x), n("y", camFollow.y));
				if (secs <= 0)
				{
					stopCameraMove();
					FlxG.camera.focusOn(camFollow.getPosition());
				}
				else
				{
					camMoveFrom.set(FlxG.camera.scroll.x + FlxG.camera.width / 2, FlxG.camera.scroll.y + FlxG.camera.height / 2);
					camMover.setPosition(camMoveFrom.x, camMoveFrom.y);
					camMoveT = 0;
					camMoveDur = secs;
					camMoveEase = ease;
					zoomFrom = zoomTo = FlxG.camera.zoom;
					camMoving = true;
					FlxG.camera.follow(camMover, LOCKON, 1);
				}
			case "shake":
				FlxG.camera.shake(n("shake", 0.02), secs > 0 ? secs : 0.3);
			case "flash":
				if (options.Settings.flashingLights)
					FlxG.camera.flash(FlxColor.fromString("#" + (p.exists("color") ? p.get("color") : "FFFFFF")), secs > 0 ? secs : 0.5);
			case "reset":
				camForced = false;
				zoomOverride = false;
				defaultCamZoom = stageZoom;
				if (camTarget >= 0)
					moveCamera(camTarget == 1);
		}
	}

	function stopCameraMove():Void
	{
		camMoving = false;
		FlxG.camera.follow(camFollow, LOCKON, 0.04);
	}

	/** Runs every frame: custom camera moves, "camera follows notes" leaning, custom zoom. **/
	function updateCamera(elapsed:Float):Void
	{
		// Lean toward the note the focused character is singing
		if (camBaseSet && !camForced && !inCutscene)
		{
			var lx = 0.0, ly = 0.0;
			if (options.Settings.cameraOnNote && camTarget >= 0)
			{
				var ch:Character = camTarget == 0 ? boyfriend : dad;
				if (ch.animation.curAnim != null)
				{
					var n = ch.animation.curAnim.name;
					if (n.startsWith('sing') && !n.endsWith('miss'))
					{
						var amt = 25;
						if (n.startsWith('singLEFT'))
							lx = -amt;
						else if (n.startsWith('singRIGHT'))
							lx = amt;
						else if (n.startsWith('singUP'))
							ly = -amt;
						else if (n.startsWith('singDOWN'))
							ly = amt;
					}
				}
			}
			camFollow.setPosition(camBase.x + lx, camBase.y + ly);
		}

		if (camMoving)
		{
			camMoveT += elapsed;
			var p = Math.min(1, camMoveT / camMoveDur);
			var e = camMoveEase(p);
			camMover.setPosition(camMoveFrom.x + (camFollow.x - camMoveFrom.x) * e, camMoveFrom.y + (camFollow.y - camMoveFrom.y) * e);
			FlxG.camera.zoom = zoomFrom + (zoomTo - zoomFrom) * e;
			if (p >= 1)
				stopCameraMove();
		}
		else if (zoomOverride && !camZooming)
			FlxG.camera.zoom = FlxMath.lerp(defaultCamZoom, FlxG.camera.zoom, Math.pow(0.95, elapsed * 60));
	}

	/** Hook up the animated parts of the base-game stages. Any part a stage file doesn't have is just skipped. **/
	function setupStageBehaviour():Void
	{
		inline function obj(n:String)
			return stageObjects.get(n);
		halloweenBG = obj('halloweenBG');
		isHalloween = isHalloween && halloweenBG != null;

		phillyCityLights = new FlxTypedGroup<FlxSprite>();
		for (i in 0...5)
			if (obj('win' + i) != null)
				phillyCityLights.add(obj('win' + i));
		phillyTrain = obj('train');
		if (phillyTrain != null)
		{
			trainSound = new FlxSound().loadEmbedded(Paths.sound('train_passes'));
			FlxG.sound.list.add(trainSound);
		}

		grpLimoDancers = new FlxTypedGroup<stages.StageSprite>();
		for (i in 0...5)
			if (obj('dancer' + i) != null)
				grpLimoDancers.add(obj('dancer' + i));
		limo = obj('limo');
		fastCar = obj('fastCar');
		if (fastCar != null)
			resetFastCar();

		upperBoppers = obj('upperBoppers');
		bottomBoppers = obj('bottomBoppers');
		santa = obj('santa');

		bgGirls = obj('bgGirls');
		if (bgGirls != null && SONG.song.toLowerCase() == 'roses')
		{
			bgGirls.danceSuffix = '-scared';
			bgGirls.dance();
		}

	}

	function backToCharacterEditor():Void
	{
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if (vocals != null)
			vocals.stop();
		for (ex in extraVocals)
			ex.stop();
		FlxG.switchState(new editors.character.CharacterEditorState(charTest));
	}

	function returnToEditor():Void
	{
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if (vocals != null)
			vocals.stop();
		for (ex in extraVocals)
			ex.stop();
		var diffs = ["easy", "normal", "hard"];
		if (editorTest && editors.chart.ChartEditorState.session != null)
		{
			editors.chart.ChartEditorState.test = null;
			FlxG.switchState(new editors.chart.ChartEditorState());
		}
		else
			FlxG.switchState(editors.chart.ChartEditorState.openSong(SONG.song, diffs[storyDifficulty], Math.max(0, Conductor.songPosition)));
	}

	/** Run chart events (Psych 1.0 names) whose time has come. Events Claude Engine doesn't know are skipped. **/
	function processEvents():Void
	{
		while (songEvents.length > 0 && songEvents[0].time <= Conductor.songPosition)
		{
			var e = songEvents.shift();
			if (e.time < testStart - 1)
			{
				// Starting mid-song (editor test): triggers and camera settings still set the scene
				if (TriggerSystem.isTrigger(e.name) && e.name != "Pulse Group")
					triggers.run(e.name, e.value1, e.value2, e.time, true);
				else if (e.name == "Camera Settings")
					camSettings.side(e.value1).applyText(e.value2);
				continue;
			}
			try
			{
				runEvent(e.name, e.value1, e.value2);
			}
			catch (err:Dynamic)
			{
				trace('Event "${e.name}" failed: $err');
			}
		}
	}

	function eventTarget(v:String, ?fallback:Character):Character
	{
		switch (v.trim().toLowerCase())
		{
			case "bf" | "boyfriend" | "0":
				return boyfriend;
			case "gf" | "girlfriend" | "2":
				return gf;
			case "dad" | "opponent" | "1":
				return dad;
		}
		return fallback != null ? fallback : dad;
	}

	function runEvent(name:String, v1:String, v2:String):Void
	{
		var f1 = Std.parseFloat(v1), f2 = Std.parseFloat(v2);
		switch (name)
		{
			case "Hey!":
				var who = v1.trim().toLowerCase();
				if (who != "gf" && who != "girlfriend" && who != "1")
					boyfriend.playAnim('hey', true);
				if (who != "bf" && who != "boyfriend" && who != "0")
					gf.playAnim('cheer', true);
			case "Set GF Speed":
				var sp = Std.parseInt(v1);
				gfSpeed = (sp == null || sp < 1) ? 1 : sp;
			case "Add Camera Zoom":
				if (FlxG.camera.zoom < 1.35 && options.Settings.zoomsOn())
				{
					FlxG.camera.zoom += Math.isNaN(f1) ? 0.015 : f1;
					camHUD.zoom += Math.isNaN(f2) ? 0.03 : f2;
				}
			case "Play Animation":
				var ch = eventTarget(v2, dad);
				if (ch.animation.getByName(v1) != null)
					ch.playAnim(v1, true);
			case "Move Group" | "Rotate Group" | "Scale Group" | "Fade Group" | "Colour Group" | "Show/Hide Group" | "Pulse Group" | "Follow Group" |
				"Camera Trigger":
				triggers.run(name, v1, v2, Conductor.songPosition, false);
			case "Camera Settings":
				// Change one character's camera settings from here on (v1 = BF or Dad, v2 = settings)
				var cs = camSettings.side(v1);
				cs.applyText(v2);
				var isBf = cs == camSettings.bf;
				if (camTarget == (isBf ? 0 : 1))
					moveCamera(!isBf);
			case "Camera Follow Pos":
				if (Math.isNaN(f1) && Math.isNaN(f2))
					camForced = false;
				else
				{
					camForced = true;
					if (camMoving)
						stopCameraMove();
					camFollow.setPosition(Math.isNaN(f1) ? 0 : f1, Math.isNaN(f2) ? 0 : f2);
				}
			case "Screen Shake":
				for (pair in [{v: v1, cam: FlxG.camera}, {v: v2, cam: camHUD}])
				{
					var parts = pair.v.split(",");
					var dur = Std.parseFloat(parts[0]);
					var amt = parts.length > 1 ? Std.parseFloat(parts[1]) : Math.NaN;
					if (!Math.isNaN(dur) && !Math.isNaN(amt) && dur > 0 && amt != 0)
						pair.cam.shake(amt, dur);
				}
			case "Change Scroll Speed":
				var mult = Math.isNaN(f1) ? 1 : f1;
				var target = baseScrollSpeed * mult;
				if (Math.isNaN(f2) || f2 <= 0)
					SONG.speed = target;
				else
					FlxTween.num(SONG.speed, target, f2, {ease: FlxEase.linear}, function(v) SONG.speed = v);
			case "Play Sound":
				if (Paths.exists('sounds/' + v1.trim() + Paths.SOUND_EXT))
					FlxG.sound.play(Paths.sound(v1.trim()), Math.isNaN(f2) ? 1 : f2);
			default:
				// Unknown here; kept in the chart for Psych Engine.
		}
	}

	/** Section playing right now. Time-based, so charts with sections of any length work. **/
	function curSectionIndex():Int
		return Conductor.sectionIndexAt(SONG, Conductor.songPosition);

	override public function update(elapsed:Float)
	{
		#if !debug
		perfectMode = false;
		#end

		if (FlxG.keys.justPressed.NINE)
		{
			if (iconP1.char == 'bf-old')
				iconP1.changeIcon(boyfriend.healthIcon);
			else
				iconP1.changeIcon('bf-old');
		}

		if (phillyTrain != null && trainMoving)
		{
			trainFrameTiming += elapsed;
			if (trainFrameTiming >= 1 / 24)
			{
				updateTrainPos();
				trainFrameTiming = 0;
			}
		}

		super.update(elapsed);

		processEvents();
		triggers.update(Conductor.songPosition);
		syncVoices();

		scoreTxt.text = hudText();
		if (FlxG.sound.music != null && !startingSong && FlxG.sound.music.length > 0)
		{
			var len = FlxG.sound.music.length;
			var pos = Math.max(0, Conductor.songPosition - clockOffset);
			songPercent = Math.min(1, pos / len);
			var left = Math.max(0, Math.floor((len - pos) / 1000));
			timeTxt.text = SONG.song + " (" + Std.int(left / 60) + ":" + StringTools.lpad(Std.string(Std.int(left % 60)), "0", 2) + ")";
		}

		if (editorTest && FlxG.keys.justPressed.ESCAPE)
		{
			returnToEditor();
			return;
		}
		if (charTest != null && FlxG.keys.justPressed.ESCAPE)
		{
			backToCharacterEditor();
			return;
		}

		if (FlxG.keys.justPressed.ENTER && startedCountdown && canPause)
		{
			persistentUpdate = false;
			persistentDraw = true;
			paused = true;

			openSubState(new PauseSubState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));
		}

		if (FlxG.keys.justPressed.SEVEN)
		{
			returnToEditor();
		}

		// FlxG.watch.addQuick('VOL', vocals.amplitudeLeft);
		// FlxG.watch.addQuick('VOLRight', vocals.amplitudeRight);

		iconP1.setGraphicSize(Std.int(FlxMath.lerp(150, iconP1.width, 0.50)));
		iconP2.setGraphicSize(Std.int(FlxMath.lerp(150, iconP2.width, 0.50)));

		iconP1.updateHitbox();
		iconP2.updateHitbox();

		var iconOffset:Int = 26;

		iconP1.x = healthBar.x + (healthBar.width * (FlxMath.remapToRange(healthBar.percent, 0, 100, 100, 0) * 0.01) - iconOffset);
		iconP2.x = healthBar.x + (healthBar.width * (FlxMath.remapToRange(healthBar.percent, 0, 100, 100, 0) * 0.01)) - (iconP2.width - iconOffset);

		if (health > 2)
			health = 2;

		if (healthBar.percent < 20)
			iconP1.animation.curAnim.curFrame = 1;
		else
			iconP1.animation.curAnim.curFrame = 0;

		if (healthBar.percent > 80)
			iconP2.animation.curAnim.curFrame = 1;
		else
			iconP2.animation.curAnim.curFrame = 0;

		/* if (FlxG.keys.justPressed.NINE)
			FlxG.switchState(new Charting()); */

		#if debug
		if (FlxG.keys.justPressed.EIGHT)
			FlxG.switchState(new AnimationDebug(SONG.player2));
		#end

		if (startingSong)
		{
			if (startedCountdown)
			{
				Conductor.songPosition += FlxG.elapsed * 1000;
				if (Conductor.songPosition >= audioStart + clockOffset)
					startSong();
			}
		}
		else
		{
			// One clock for the whole song: runs on frame time (smooth), and is pulled back to
			// the music whenever they drift, so notes, events and audio can't come apart.
			// (Real time, not FlxG.elapsed: Flixel reports a fixed 1/60 s even when frames take longer.)
			var nowStamp = haxe.Timer.stamp();
			var realMs = lastClockStamp > 0 ? Math.min(100, (nowStamp - lastClockStamp) * 1000) : FlxG.elapsed * 1000;
			lastClockStamp = nowStamp;
			Conductor.songPosition += realMs;
			if (FlxG.sound.music != null && FlxG.sound.music.playing && !paused)
			{
				var target = musicNow() + clockOffset;
				var drift = target - Conductor.songPosition;
				if (Math.abs(drift) > 40)
					Conductor.songPosition = target;
				else
					Conductor.songPosition += drift * 0.2;
			}
		#if sys
		if (traceAudio && FlxG.sound.music != null && !startingSong)
		{
			audioTraceTimer += elapsed;
			if (audioTraceTimer >= 1)
			{
				audioTraceTimer = 0;
				var mt = FlxG.sound.music.time;
				var parts = ['clock=' + Math.round(Conductor.songPosition), 'music=' + Math.round(mt), 'offset=' + clockOffset,
					'clockDrift=' + Math.round(Conductor.songPosition - (musicNow() + clockOffset)), 'voiceFixes=' + voiceFixes];
				for (t in voiceTracks)
					parts.push('voice' + t.owner + ':vol=' + t.snd.volume + ',drift=' + Math.round(t.snd.time - mt));
				Sys.println('[audio] ' + parts.join(' '));
			}
		}
		#end


			if (!paused)
			{
				songTime += FlxG.game.ticks - previousFrameTime;
				previousFrameTime = FlxG.game.ticks;

				// Interpolation type beat
				if (Conductor.lastSongPos != Conductor.songPosition)
				{
					songTime = (songTime + Conductor.songPosition) / 2;
					Conductor.lastSongPos = Conductor.songPosition;
					// Conductor.songPosition += FlxG.elapsed * 1000;
					// trace('MISSED FRAME');
				}
			}

			// Conductor.lastSongPos = FlxG.sound.music.time;
		}

		updateCamera(elapsed);
		if (generatedMusic && !camForced && PlayState.SONG.notes[curSectionIndex()] != null)
		{
			if (curBeat % 4 == 0)
			{
				// trace(PlayState.SONG.notes[curSectionIndex()].mustHitSection);
			}

			var mustHit = PlayState.SONG.notes[curSectionIndex()].mustHitSection;
			if (camTarget != (mustHit ? 0 : 1))
			{
				camTarget = mustHit ? 0 : 1;
				moveCamera(!mustHit);
				if (!mustHit)
				{
					if (dad.curCharacter == 'mom')
						setVoice(false, true);
					if (SONG.song.toLowerCase() == 'tutorial')
						tweenCamIn();
				}
				else if (SONG.song.toLowerCase() == 'tutorial')
					FlxTween.tween(FlxG.camera, {zoom: 1}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut});
			}
		}

		if (camZooming && !camMoving)
		{
			FlxG.camera.zoom = FlxMath.lerp(defaultCamZoom, FlxG.camera.zoom, 0.95);
			camHUD.zoom = FlxMath.lerp(1, camHUD.zoom, 0.95);
		}

		FlxG.watch.addQuick("beatShit", curBeat);
		FlxG.watch.addQuick("stepShit", curStep);

		if (curSong == 'Fresh')
		{
			switch (curBeat)
			{
				case 16:
					camZooming = true;
					gfSpeed = 2;
				case 48:
					gfSpeed = 1;
				case 80:
					gfSpeed = 2;
				case 112:
					gfSpeed = 1;
				case 163:
					// FlxG.sound.music.stop();
					// FlxG.switchState(new TitleState());
			}
		}

		if (curSong == 'Bopeebo')
		{
			switch (curBeat)
			{
				case 128, 129, 130:
					setVoice(true, false);
					setVoice(false, false);
					// FlxG.sound.music.stop();
					// FlxG.switchState(new PlayState());
			}
		}
		// better streaming of shit

		// RESET = Quick Game Over Screen
		if (controls.RESET)
		{
			health = 0;
			trace("RESET = True");
		}

		// CHEAT = brandon's a pussy
		if (controls.CHEAT)
		{
			health += 1;
			trace("User is cheating!");
		}

		if ((editorTest || charTest != null) && health <= 0)
			health = 0.001; // playtests never end in a game over

		if (health <= 0)
		{
			boyfriend.stunned = true;

			persistentUpdate = false;
			persistentDraw = false;
			paused = true;

			for (t in voiceTracks)
				t.snd.stop();
			FlxG.sound.music.stop();

			// 1 / 1000 chance for Gitaroo Man easter egg
			if (FlxG.random.bool(0.1))
			{
				// gitaroo man easter egg
				FlxG.switchState(new GitarooPause());
			}
			else
				openSubState(new GameOverSubstate(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));

			// FlxG.switchState(new GameOverState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));
		}

		if (unspawnNotes[0] != null)
		{
			if (unspawnNotes[0].strumTime - Conductor.songPosition < 1500)
			{
				var dunceNote:Note = unspawnNotes[0];
				notes.add(dunceNote);

				var index:Int = unspawnNotes.indexOf(dunceNote);
				unspawnNotes.splice(index, 1);
			}
		}

		if (generatedMusic)
		{
			notes.forEachAlive(function(daNote:Note)
			{
				var down = options.Settings.downscroll;
				if (down ? daNote.y < -daNote.height : daNote.y > FlxG.height)
				{
					daNote.active = false;
					daNote.visible = false;
				}
				else
				{
					daNote.visible = !(options.Settings.middlescroll && !daNote.mustPress);
					daNote.active = true;
				}

				var dist = (Conductor.songPosition - daNote.strumTime) * (0.45 * FlxMath.roundDecimal(SONG.speed, 2));
				var laneStrum = (daNote.mustPress ? playerStrums : opponentStrums).members[daNote.noteData];
				if (laneStrum != null)
					daNote.x = laneStrum.x + daNote.offsetX;
				var halfLane = NoteLayout.spacing(keyCount) / 2;
				if (!down)
					daNote.y = strumLine.y - dist;
				else if (!daNote.isSustainNote)
					daNote.y = strumLine.y + dist;
				else
				{
					// Downscroll holds: the upscroll picture mirrored around the arrow's middle
					daNote.flipY = true;
					var headH = laneStrum != null ? laneStrum.height : Note.swagWidth;
					daNote.y = strumLine.y + headH + dist - daNote.height;
				}

				// i am so fucking sorry for this if condition
				var holdCanClip = daNote.isSustainNote
					&& (!daNote.mustPress || (daNote.wasGoodHit || (daNote.prevNote.wasGoodHit && !daNote.canBeHit)));
				if (holdCanClip && !down && daNote.y + daNote.offset.y <= strumLine.y + halfLane)
				{
					var swagRect = new FlxRect(0, strumLine.y + halfLane - daNote.y, daNote.width * 2, daNote.height * 2);
					swagRect.y /= daNote.scale.y;
					swagRect.height -= swagRect.y;

					daNote.clipRect = swagRect;
				}
				else if (holdCanClip && down && daNote.y + daNote.height >= strumLine.y + halfLane)
				{
					// Cut off the part of the hold that has passed the arrow (picture is flipped)
					var center = strumLine.y + halfLane;
					var swagRect = new FlxRect(0, 0, daNote.frameWidth, daNote.frameHeight);
					swagRect.height = Math.max(0, (center - daNote.y) / daNote.scale.y);
					swagRect.y = daNote.frameHeight - swagRect.height;
					daNote.clipRect = swagRect;
				}

				if (!daNote.mustPress && daNote.wasGoodHit)
				{
					if (SONG.song != 'Tutorial')
						camZooming = true;

					var altAnim:String = "";

					if (SONG.notes[curSectionIndex()] != null)
					{
						if (SONG.notes[curSectionIndex()].altAnim)
							altAnim = '-alt';
					}

					if (daNote.noteType == "Alt Animation")
						altAnim = '-alt';
					var singer:Character = dad;
					var sec = SONG.notes[curSectionIndex()];
					if (daNote.noteType == "GF Sing" || (sec != null && sec.gfSection))
						singer = gf;
					if (daNote.noteType == "Hurt Note")
					{
						// The opponent never hits hurt notes.
					}
					else if (daNote.noteType == "Hey!")
						singer.playAnim(singer == gf ? 'cheer' : 'hey', true);
					else if (daNote.noteType != "No Animation")
					{
						var anim = NoteLayout.singAnim(keyCount, daNote.noteData);
						if (singer.animation.getByName(anim + altAnim) != null)
							anim += altAnim;
						singer.playAnim(anim, true);
					}

					singer.holdTimer = 0;

					// The opponent's arrow lights up like the player's does (no splash). Purely visual.
					if (daNote.noteType != "Hurt Note")
					{
						var glow = opponentStrums.members[daNote.noteData];
						if (glow != null)
						{
							glow.playAnim('confirm', true);
							glow.resetTimer = 0.15 + (daNote.isSustainNote ? 0.15 : 0);
						}
					}

					if (SONG.needsVoices)
						setVoice(false, true);

					daNote.kill();
					notes.remove(daNote, true);
					daNote.destroy();
				}

				// WIP interpolation shit? Need to fix the pause issue
				// daNote.y = (strumLine.y - (songTime - daNote.strumTime) * (0.45 * PlayState.SONG.speed));

				if (down ? daNote.y > FlxG.height : daNote.y < -daNote.height)
				{
					if (daNote.isSustainNote && daNote.wasGoodHit)
					{
						daNote.kill();
						notes.remove(daNote, true);
						daNote.destroy();
					}
					else
					{
						if ((daNote.tooLate || !daNote.wasGoodHit) && daNote.noteType != "Hurt Note")
						{
							health -= 0.0475;
							if (daNote.mustPress && !daNote.isSustainNote)
							{
								misses++;
								notesPlayed++;
								combo = 0;
							}
							setVoice(true, false); // only the player's vocals go quiet
							if (editorTest && daNote.mustPress && !daNote.isSustainNote)
								chart.PlaytestResults.record(daNote.strumTime, 0, daNote.noteData, Math.NaN);
						}

						daNote.active = false;
						daNote.visible = false;

						daNote.kill();
						notes.remove(daNote, true);
						daNote.destroy();
					}
				}
			});
		}

		if (!inCutscene)
		{
			if (botPlay)
				botHits();
			else
				keyShit();
		}

		#if debug
		if (FlxG.keys.justPressed.ONE)
			endSong();
		#end
	}

	function endSong():Void
	{
		if (editorTest)
		{
			returnToEditor();
			return;
		}
		if (charTest != null)
		{
			backToCharacterEditor();
			return;
		}
		canPause = false;
		FlxG.sound.music.volume = 0;
		for (t in voiceTracks)
			t.snd.volume = 0;
		if (SONG.validScore)
		{
			#if !switch
			Highscore.saveScore(SONG.song, songScore, storyDifficulty);
			#end
		}

		if (isStoryMode)
		{
			campaignScore += songScore;

			storyPlaylist.remove(storyPlaylist[0]);

			if (storyPlaylist.length <= 0)
			{
				FlxG.sound.playMusic(Paths.music('freakyMenu'));

				transIn = FlxTransitionableState.defaultTransIn;
				transOut = FlxTransitionableState.defaultTransOut;

				FlxG.switchState(new StoryMenuState());

				// if ()
				StoryMenuState.weekUnlocked[Std.int(Math.min(storyWeek + 1, StoryMenuState.weekUnlocked.length - 1))] = true;

				if (SONG.validScore)
				{
					NGio.unlockMedal(60961);
					Highscore.saveWeekScore(storyWeek, campaignScore, storyDifficulty);
				}

				FlxG.save.data.weekUnlocked = StoryMenuState.weekUnlocked;
				FlxG.save.flush();
			}
			else
			{
				var difficulty:String = "";

				if (storyDifficulty == 0)
					difficulty = '-easy';

				if (storyDifficulty == 2)
					difficulty = '-hard';

				trace('LOADING NEXT SONG');
				trace(PlayState.storyPlaylist[0].toLowerCase() + difficulty);

				if (SONG.song.toLowerCase() == 'eggnog')
				{
					var blackShit:FlxSprite = new FlxSprite(-FlxG.width * FlxG.camera.zoom,
						-FlxG.height * FlxG.camera.zoom).makeGraphic(FlxG.width * 3, FlxG.height * 3, FlxColor.BLACK);
					blackShit.scrollFactor.set();
					add(blackShit);
					camHUD.visible = false;

					FlxG.sound.play(Paths.sound('Lights_Shut_off'));
				}

				FlxTransitionableState.skipNextTransIn = true;
				FlxTransitionableState.skipNextTransOut = true;
				prevCamFollow = camFollow;

				PlayState.SONG = Song.loadFromJson(PlayState.storyPlaylist[0].toLowerCase() + difficulty, PlayState.storyPlaylist[0]);
				FlxG.sound.music.stop();

				FlxG.switchState(new PlayState());
			}
		}
		else
		{
			trace('WENT BACK TO FREEPLAY??');
			FlxG.switchState(new FreeplayState());
		}
	}

	var endingSong:Bool = false;

	/** Show a note splash over a strum arrow. Purely visual. **/
	function spawnSplash(strums:FlxTypedGroup<StrumNote>, lane:Int, hurt:Bool, ?skin:String):Void
	{
		var strum = strums.members[lane];
		if (strum == null || options.Settings.lowEnd)
			return;
		var splash = grpNoteSplashes.recycle(NoteSplash);
		splash.setup(strum, NoteLayout.splashColor(keyCount, lane), hurt, skin, NoteLayout.scale(keyCount) / 0.7, NoteLayout.extraLetter(keyCount, lane));
		grpNoteSplashes.add(splash);
	}

	private function popUpScore(strumtime:Float, ?lane:Int = -1):Void
	{
		var noteDiff:Float = Math.abs(strumtime - Conductor.songPosition);
		// boyfriend.playAnim('hey');
		setVoice(true, true);

		var placement:String = Std.string(combo);

		var coolText:FlxText = new FlxText(0, 0, 0, placement, 32);
		coolText.screenCenter();
		coolText.x = FlxG.width * 0.55;
		//

		var rating:FlxSprite = new FlxSprite();
		var score:Int = 350;

		var daRating:String = "sick";

		if (noteDiff > Conductor.safeZoneOffset * 0.9)
		{
			daRating = 'shit';
			score = 50;
		}
		else if (noteDiff > Conductor.safeZoneOffset * 0.75)
		{
			daRating = 'bad';
			score = 100;
		}
		else if (noteDiff > Conductor.safeZoneOffset * 0.2)
		{
			daRating = 'good';
			score = 200;
		}

		songScore += score;
		switch (daRating)
		{
			case 'sick':
				sicks++;
				notesHitValue += 1;
			case 'good':
				goods++;
				notesHitValue += 0.67;
			case 'bad':
				bads++;
				notesHitValue += 0.34;
			default:
				shits++;
		}
		notesPlayed++;

		if (daRating == 'sick' && lane >= 0 && options.Settings.splashesOn() && boyfriend.noteSplash != "none")
			spawnSplash(playerStrums, lane, false, boyfriend.noteSplash);

		/* if (combo > 60)
				daRating = 'sick';
			else if (combo > 12)
				daRating = 'good'
			else if (combo > 4)
				daRating = 'bad';
		 */

		var pixelShitPart1:String = "";
		var pixelShitPart2:String = '';

		if (isPixelStage)
		{
			pixelShitPart1 = 'weeb/pixelUI/';
			pixelShitPart2 = '-pixel';
		}

		rating.loadGraphic(Paths.image('' + pixelShitPart1 + daRating + pixelShitPart2));
		rating.screenCenter();
		rating.x = coolText.x - 40;
		rating.y -= 60;
		rating.acceleration.y = 550;
		rating.velocity.y -= FlxG.random.int(140, 175);
		rating.velocity.x -= FlxG.random.int(0, 10);

		var comboSpr:FlxSprite = new FlxSprite().loadGraphic(Paths.image('' + pixelShitPart1 + 'combo' + pixelShitPart2));
		comboSpr.screenCenter();
		comboSpr.x = coolText.x;
		comboSpr.acceleration.y = 600;
		comboSpr.velocity.y -= 150;

		comboSpr.velocity.x += FlxG.random.int(1, 10);
		add(rating);

		if (!isPixelStage)
		{
			rating.setGraphicSize(Std.int(rating.width * 0.7));
			rating.antialiasing = true;
			comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.7));
			comboSpr.antialiasing = true;
		}
		else
		{
			rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.7));
			comboSpr.setGraphicSize(Std.int(comboSpr.width * daPixelZoom * 0.7));
		}

		comboSpr.updateHitbox();
		rating.updateHitbox();

		var seperatedScore:Array<Int> = [];

		seperatedScore.push(Math.floor(combo / 100));
		seperatedScore.push(Math.floor((combo - (seperatedScore[0] * 100)) / 10));
		seperatedScore.push(combo % 10);

		var daLoop:Int = 0;
		for (i in seperatedScore)
		{
			var numScore:FlxSprite = new FlxSprite().loadGraphic(Paths.image('' + pixelShitPart1 + 'num' + Std.int(i) + pixelShitPart2));
			numScore.screenCenter();
			numScore.x = coolText.x + (43 * daLoop) - 90;
			numScore.y += 80;

			if (!isPixelStage)
			{
				numScore.antialiasing = true;
				numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			}
			else
			{
				numScore.setGraphicSize(Std.int(numScore.width * daPixelZoom));
			}
			numScore.updateHitbox();

			numScore.acceleration.y = FlxG.random.int(200, 300);
			numScore.velocity.y -= FlxG.random.int(140, 160);
			numScore.velocity.x = FlxG.random.float(-5, 5);

			if (combo >= 10 || combo == 0)
				add(numScore);

			FlxTween.tween(numScore, {alpha: 0}, 0.2, {
				onComplete: function(tween:FlxTween)
				{
					numScore.destroy();
				},
				startDelay: Conductor.crochet * 0.002
			});

			daLoop++;
		}
		/* 
			trace(combo);
			trace(seperatedScore);
		 */

		coolText.text = Std.string(seperatedScore);
		// add(coolText);

		FlxTween.tween(rating, {alpha: 0}, 0.2, {
			startDelay: Conductor.crochet * 0.001
		});

		FlxTween.tween(comboSpr, {alpha: 0}, 0.2, {
			onComplete: function(tween:FlxTween)
			{
				coolText.destroy();
				comboSpr.destroy();

				rating.destroy();
			},
			startDelay: Conductor.crochet * 0.001
		});

		curSection += 1;
	}

	/** Test helper (CLAUDE_BOTPLAY=1): hits every player note exactly on time. **/
	static var botPlay:Bool = #if sys Sys.getEnv("CLAUDE_BOTPLAY") == "1" #else false #end;

	function botHits():Void
	{
		notes.forEachAlive(function(daNote:Note)
		{
			if (daNote.mustPress && !daNote.wasGoodHit && daNote.strumTime <= Conductor.songPosition && daNote.noteType != "Hurt Note")
			{
				var lane = daNote.noteData;
				goodNoteHit(daNote);
				boyfriend.holdTimer = 0;
				var st = playerStrums.members[lane];
				if (st != null)
					st.resetTimer = 0.15;
			}
		});
		if (boyfriend.holdTimer > Conductor.stepCrochet * 4 * 0.001 && boyfriend.animation.curAnim.name.startsWith('sing'))
			boyfriend.playAnim('idle');
	}

	private function keyShit():Void
	{
		var k = keyCount;
		var holdArray:Array<Bool> = [for (i in 0...k) options.NoteKeybinds.pressed(k, i)];
		var pressArray:Array<Bool> = [for (i in 0...k) options.NoteKeybinds.justPressed(k, i)];
		var releaseArray:Array<Bool> = [for (i in 0...k) options.NoteKeybinds.justReleased(k, i)];
		var anyPress = pressArray.indexOf(true) >= 0;
		var anyHold = holdArray.indexOf(true) >= 0;

		// Tapping: each pressed lane hits its earliest hittable note.
		// A press with nothing to hit in that lane is a miss (no ghost tapping, like the base game).
		if (anyPress && !boyfriend.stunned && generatedMusic)
		{
			boyfriend.holdTimer = 0;

			var firstInLane:Array<Note> = [for (i in 0...k) null];
			var holdInLane:Array<Bool> = [for (i in 0...k) false];
			notes.forEachAlive(function(daNote:Note)
			{
				if (daNote.canBeHit && daNote.mustPress && daNote.isSustainNote)
					holdInLane[daNote.noteData] = true;
				if (daNote.canBeHit && daNote.mustPress && !daNote.tooLate && !daNote.wasGoodHit && !daNote.isSustainNote)
				{
					var cur = firstInLane[daNote.noteData];
					if (cur == null || daNote.strumTime < cur.strumTime)
						firstInLane[daNote.noteData] = daNote;
				}
			});

			for (lane in 0...k)
			{
				if (!pressArray[lane])
					continue;
				var daNote = firstInLane[lane];
				if (daNote != null)
					goodNoteHit(daNote);
				else if (!holdInLane[lane] && !options.Settings.ghostTapping) // pressing again during a hold is not a miss
					noteMiss(lane);
			}
		}

		// Holding: sustain pieces are hit while their lane's key is down.
		if (anyHold && !boyfriend.stunned && generatedMusic)
		{
			notes.forEachAlive(function(daNote:Note)
			{
				if (daNote.canBeHit && daNote.mustPress && daNote.isSustainNote && holdArray[daNote.noteData])
					goodNoteHit(daNote);
			});
		}

		if (boyfriend.holdTimer > Conductor.stepCrochet * 4 * 0.001 && !anyHold)
		{
			if (boyfriend.animation.curAnim.name.startsWith('sing') && !boyfriend.animation.curAnim.name.endsWith('miss'))
			{
				boyfriend.playAnim('idle');
			}
		}

		playerStrums.forEach(function(spr:StrumNote)
		{
			if (pressArray[spr.lane] && spr.current() != 'confirm')
				spr.playAnim('pressed');
			if (releaseArray[spr.lane])
				spr.playAnim('static');
		});
	}

	/** "Score: 1234 | Misses: 2 | Accuracy: 95.12% (Great) - GFC" **/
	function hudText():String
	{
		var t = "Score: " + songScore + " | Misses: " + misses + " | Accuracy: ";
		if (notesPlayed == 0)
			return t + "?";
		var pct = notesHitValue / notesPlayed;
		var shown = Math.floor(pct * 10000) / 100;
		var name = if (pct >= 1) "Perfect!!" else if (pct < 0.2) "You Suck!" else if (pct < 0.4) "Shit" else if (pct < 0.5) "Bad" else if (pct < 0.6)
			"Bruh" else if (pct < 0.69) "Meh" else if (pct < 0.7) "Nice" else if (pct < 0.8) "Good" else if (pct < 0.9) "Great" else "Sick!";
		var fc = if (misses == 0) (bads > 0 || shits > 0 ? "FC" : (goods > 0 ? "GFC" : "SFC")) else if (misses < 10) "SDCB" else "Clear";
		return t + shown + "% (" + name + ") - " + fc;
	}

	function noteMiss(direction:Int = 1):Void
	{
		if (!boyfriend.stunned)
		{
			health -= 0.04;
			misses++;
			notesPlayed++;
			if (combo > 5)
			{
				gf.playAnim('sad');
			}
			combo = 0;

			songScore -= 10;

			FlxG.sound.play(Paths.sound('missnote' + FlxG.random.int(1, 3)), FlxG.random.float(0.1, 0.2));
			// FlxG.sound.play('assets/sounds/missnote1' + TitleState.soundExt, 1, false);
			// FlxG.log.add('played imss note');

			boyfriend.stunned = true;

			// get stunned for 5 seconds
			new FlxTimer().start(5 / 60, function(tmr:FlxTimer)
			{
				boyfriend.stunned = false;
			});

			boyfriend.playAnim(NoteLayout.singAnim(keyCount, direction) + 'miss', true);
		}
	}

	function badNoteCheck()
	{
		for (lane in 0...keyCount)
			if (options.NoteKeybinds.justPressed(keyCount, lane))
				noteMiss(lane);
	}

	function noteCheck(keyP:Bool, note:Note):Void
	{
		if (keyP)
			goodNoteHit(note);
		else
		{
			badNoteCheck();
		}
	}

	function goodNoteHit(note:Note):Void
	{
		if (!note.wasGoodHit && note.noteType == "Hurt Note")
		{
			// Hurt notes damage you when hit
			note.wasGoodHit = true;
			health -= 0.3;
			combo = 0;
			FlxG.sound.play(Paths.sound('missnote' + FlxG.random.int(1, 3)), FlxG.random.float(0.1, 0.2));
			if (!note.isSustainNote && options.Settings.splashesOn())
				spawnSplash(playerStrums, note.noteData, true);
			boyfriend.playAnim(NoteLayout.singAnim(keyCount, note.noteData) + 'miss', true);
			if (editorTest && !note.isSustainNote)
				chart.PlaytestResults.record(note.strumTime, 0, note.noteData, Math.NaN);
			note.kill();
			notes.remove(note, true);
			note.destroy();
			return;
		}
		if (!note.wasGoodHit)
		{
			if (editorTest && !note.isSustainNote)
				chart.PlaytestResults.record(note.strumTime, 0, note.noteData, note.strumTime - Conductor.songPosition);
			if (!note.isSustainNote)
				DevTools.hits.push(Conductor.songPosition - note.strumTime);
			if (!note.isSustainNote)
			{
				popUpScore(note.strumTime, note.noteData);
				combo += 1;
			}

			if (note.noteData >= 0)
				health += 0.023;
			else
				health += 0.004;

			if (note.noteType == "Hey!")
				boyfriend.playAnim('hey', true);
			else if (note.noteType == "GF Sing")
				gf.playAnim(NoteLayout.singAnim(keyCount, note.noteData), true);
			else if (note.noteType != "No Animation")
				boyfriend.playAnim(NoteLayout.singAnim(keyCount, note.noteData), true);

			var hitStrum = playerStrums.members[note.noteData];
			if (hitStrum != null)
				hitStrum.playAnim('confirm', true);

			note.wasGoodHit = true;
			setVoice(true, true);

			if (!note.isSustainNote)
			{
				note.kill();
				notes.remove(note, true);
				note.destroy();
			}
		}
	}

	var fastCarCanDrive:Bool = true;

	function resetFastCar():Void
	{
		fastCar.x = -12600;
		fastCar.y = FlxG.random.int(140, 250);
		fastCar.velocity.x = 0;
		fastCarCanDrive = true;
	}

	function fastCarDrive()
	{
		FlxG.sound.play(Paths.sound('carPass' + FlxG.random.int(0, 1)), 0.7);

		fastCar.velocity.x = (FlxG.random.int(170, 220) / FlxG.elapsed) * 3;
		fastCarCanDrive = false;
		new FlxTimer().start(2, function(tmr:FlxTimer)
		{
			resetFastCar();
		});
	}

	var trainMoving:Bool = false;
	var trainFrameTiming:Float = 0;

	var trainCars:Int = 8;
	var trainFinishing:Bool = false;
	var trainCooldown:Int = 0;

	function trainStart():Void
	{
		trainMoving = true;
		if (!trainSound.playing)
			trainSound.play(true);
	}

	var startedMoving:Bool = false;

	function updateTrainPos():Void
	{
		if (trainSound.time >= 4700)
		{
			startedMoving = true;
			gf.playAnim('hairBlow');
		}

		if (startedMoving)
		{
			phillyTrain.x -= 400;

			if (phillyTrain.x < -2000 && !trainFinishing)
			{
				phillyTrain.x = -1150;
				trainCars -= 1;

				if (trainCars <= 0)
					trainFinishing = true;
			}

			if (phillyTrain.x < -4000 && trainFinishing)
				trainReset();
		}
	}

	function trainReset():Void
	{
		gf.playAnim('hairFall');
		phillyTrain.x = FlxG.width + 200;
		trainMoving = false;
		// trainSound.stop();
		// trainSound.time = 0;
		trainCars = 8;
		trainFinishing = false;
		startedMoving = false;
	}

	function lightningStrikeShit():Void
	{
		FlxG.sound.play(Paths.sound('thunder_' + FlxG.random.int(1, 2)));
		if (options.Settings.flashingLights && !options.Settings.lowEnd)
			halloweenBG.playAnim('lightning', true);

		lightningStrikeBeat = curBeat;
		lightningOffset = FlxG.random.int(8, 24);

		boyfriend.playAnim('scared', true);
		gf.playAnim('scared', true);
	}

	override function stepHit()
	{
		super.stepHit();
		if (SONG.needsVoices && !startingSong && FlxG.sound.music != null)
		{
			syncVoices();
		}

		if (dad.curCharacter == 'spooky' && curStep % 4 == 2)
		{
			// dad.dance();
		}
	}

	var lightningStrikeBeat:Int = 0;
	var lightningOffset:Int = 8;

	override function beatHit()
	{
		super.beatHit();

		if (generatedMusic)
		{
			notes.sort(FlxSort.byY, FlxSort.DESCENDING);
		}

		if (SONG.notes[curSectionIndex()] != null)
		{
			if (SONG.notes[curSectionIndex()].changeBPM)
			{
				Conductor.changeBPM(SONG.notes[curSectionIndex()].bpm);
				FlxG.log.add('CHANGED BPM!');
			}
			// else
			// Conductor.changeBPM(SONG.bpm);

			// Dad doesnt interupt his own notes
			if (SONG.notes[curSectionIndex()].mustHitSection)
				dad.dance();
		}
		// FlxG.log.add('change bpm' + SONG.notes[curSectionIndex()].changeBPM);
		wiggleShit.update(Conductor.crochet);

		// HARDCODING FOR MILF ZOOMS!
		if (curSong.toLowerCase() == 'milf' && curBeat >= 168 && curBeat < 200 && camZooming && options.Settings.zoomsOn() && FlxG.camera.zoom < 1.35)
		{
			FlxG.camera.zoom += 0.015;
			camHUD.zoom += 0.03;
		}

		if (camZooming && options.Settings.zoomsOn() && !camMoving && FlxG.camera.zoom < 1.35 && curBeat % 4 == 0)
		{
			FlxG.camera.zoom += 0.015;
			camHUD.zoom += 0.03;
		}

		iconP1.setGraphicSize(Std.int(iconP1.width + 30));
		iconP2.setGraphicSize(Std.int(iconP2.width + 30));

		iconP1.updateHitbox();
		iconP2.updateHitbox();

		if (curBeat % gfSpeed == 0)
		{
			gf.dance();
		}

		if (!boyfriend.animation.curAnim.name.startsWith("sing"))
		{
			boyfriend.playAnim('idle');
		}

		if (curBeat % 8 == 7 && curSong == 'Bopeebo')
		{
			boyfriend.playAnim('hey', true);

			if (SONG.song == 'Tutorial' && dad.curCharacter == 'gf')
			{
				dad.playAnim('cheer', true);
			}
		}

		// Base-game stage animations, driven by the stage's named objects
		if (bgGirls != null)
			bgGirls.dance();
		for (b in [upperBoppers, bottomBoppers])
			if (b != null)
				b.playAnim('bop', true);
		if (santa != null)
			santa.playAnim('idle', true);
		grpLimoDancers.forEach(function(dancer) dancer.dance());
		if (fastCar != null && FlxG.random.bool(10) && fastCarCanDrive)
			fastCarDrive();
		if (phillyTrain != null && !trainMoving)
			trainCooldown += 1;
		if (phillyCityLights.length > 0 && curBeat % 4 == 0)
		{
			phillyCityLights.forEach(function(light:FlxSprite) light.visible = false);
			curLight = FlxG.random.int(0, phillyCityLights.length - 1);
			phillyCityLights.members[curLight].visible = true;
		}
		if (phillyTrain != null && curBeat % 8 == 4 && FlxG.random.bool(30) && !trainMoving && trainCooldown > 8)
		{
			trainCooldown = FlxG.random.int(-4, 0);
			trainStart();
		}

		if (isHalloween && FlxG.random.bool(10) && curBeat > lightningStrikeBeat + lightningOffset)
		{
			lightningStrikeShit();
		}
	}

	var curLight:Int = 0;
}
