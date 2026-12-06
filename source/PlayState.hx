package;

import notes.NoteArt;
import notes.NoteTypes;
import notes.NoteTypes.NoteTypeData;
import notes.NoteTypes.NoteTypeEffect;
import scene.SongScene;
import dialogue.DialogueData.DialogueFile;
import dialogue.DialoguePlayer;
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
	public var stageObjects(get, never):Map<String, stages.StageSprite>;

	inline function get_stageObjects()
		return scene.stageObjects;
	public static var SONG:SwagSong;
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	/** The week file being played in story mode. **/
	public static var storyWeekFile:String = "";
	public static var storyPlaylist:Array<String> = [];
	public static var storyDifficulty:Int = 1;

	var halloweenLevel:Bool = false;

	private var vocals:FlxSound;

	/** Stage, characters, camera, triggers and visual events (shared with the editor preview). **/
	public var scene:SongScene;

	var dad(get, never):Character;
	var gf(get, never):Character;
	var boyfriend(get, never):Boyfriend;

	inline function get_dad()
		return scene.dad;

	inline function get_gf()
		return scene.gf;

	inline function get_boyfriend()
		return scene.boyfriend;

	private var notes:FlxTypedGroup<Note>;
	private var unspawnNotes:Array<Note> = [];

	private var strumLine:FlxSprite;
	private var curSection:Int = 0;

	var camFollow(get, never):FlxObject;

	inline function get_camFollow()
		return scene.camFollow;

	private static var prevCamFollow:FlxObject;

	private var strumLineNotes:FlxTypedGroup<FlxSprite>;
	private var playerStrums:FlxTypedGroup<StrumNote>;
	private var opponentStrums:FlxTypedGroup<StrumNote>;
	/** Pool of note splashes (reused, never more than are visible at once). **/
	var grpNoteSplashes:FlxTypedGroup<NoteSplash>;

	var camZooming(get, set):Bool;

	inline function get_camZooming()
		return scene.camZooming;

	inline function set_camZooming(v:Bool)
		return scene.camZooming = v;
	private var curSong:String = "";

	var gfSpeed(get, set):Int;

	inline function get_gfSpeed()
		return scene.gfSpeed;

	inline function set_gfSpeed(v:Int)
		return scene.gfSpeed = v;
	private var health:Float = 1;
	private var combo:Int = 0;

	private var healthBarBG:FlxSprite;
	private var healthBar:FlxBar;

	private var generatedMusic:Bool = false;
	private var startingSong:Bool = false;

	// ---- SylenEngine: chart editor playtests, events, note types ----
	/** Set by the character editor before a test song: the character to go back to. **/
	public static var charEditorReturn:String = null;
	var charTest:String = null;

	/** Set by the stage editor before "Test this Stage": go back to the stage editor afterwards. **/
	public static var stageEditorReturn:Bool = false;
	/** Test from the Note Type Editor (works like a stage test, then goes back to that editor). **/
	public static var noteTypeEditorReturn:Bool = false;
	var typeTest:Bool = false;
	/** Test from the HUD Layout Editor, with its (unsaved) layout. **/
	public static var hudEditorReturn:Bool = false;
	public static var hudTestLayout:hud.HudLayout.HudLayoutData = null;
	var hudTest:Bool = false;
	/** Position Swap: the health bar drawn by hand while it is (being) swapped: the opponent's colour, Boyfriend's colour on top. **/
	var swapBarBack:FlxSprite;
	var swapBarFill:FlxSprite;
	var iconP1Flip:Bool = false;
	var iconP2Flip:Bool = false;
	var stageTest:Bool = false;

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
	var maxCombo:Int = 0;
	/** Every judged note for the results screen: [song time, offset ms (+ = early, NaN = miss), rating 0-3]. **/
	var hitLog:Array<Array<Float>> = [];
	var judgeTxt:FlxText;
	/** The HUD layout this song uses (Phase 3.9). **/
	public var hudLayout:hud.HudLayout.HudLayoutData;
	var iconBop:hud.IconBop = new hud.IconBop();
	var modeTxt:FlxText;

	// ---- Pause menu options (Phase 3.5): stay on until turned off, through restarts and the next songs
	public static var practiceMode:Bool = false;
	public static var botplayOn:Bool = false;
	// Used at any point in this song: the score is shown but not saved
	var usedPractice:Bool = false;
	var usedBotplay:Bool = false;
	var usedJump:Bool = false;
	/** Score and stats carried over a pause-menu jump (the song restarts at the new time). **/
	static var jumpCarry:Dynamic = null;

	/** Week totals for the results screen after the last song of a week. **/
	public static var campaignStats:Dynamic = null;
	var timeBarBG:FlxSprite;
	var timeBar:FlxBar;
	var timeTxt:FlxText;
	var songPercent:Float = 0;

	// The camera, triggers and characters live in `scene` (scene.SongScene).
	var camMoving(get, never):Bool;

	inline function get_camMoving()
		return scene.camMoving;

	var camTarget(get, never):Int;

	inline function get_camTarget()
		return scene.camTarget;

	public var triggers(get, never):TriggerSystem;

	inline function get_triggers()
		return scene.triggers;

	/** F5 hot reload: song time to continue from after reloading (-1 = start normally). **/
	public static var hotReloadAt:Float = -1;
	var resuming:Bool = false;

	/** F5: reload the chart, characters, stage and pictures from disk, then carry on from here. **/
	public function hotReload():Void
	{
		if (editorTest || charTest != null || stageTest || Song.lastName == null)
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


	/** Test hook (CLAUDE_TRACE_AUDIO=1): prints clock and vocal sync once a second. **/
	/** Test hook (CLAUDE_TRACE_CAM=1): prints the game camera 20 times a second. **/
	static var traceCam:Bool = #if sys Sys.getEnv("CLAUDE_TRACE_CAM") == "1" #else false #end;
	var camTraceTimer:Float = 0;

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
	var camForced(get, set):Bool;

	inline function get_camForced()
		return scene.camForced;

	inline function set_camForced(v:Bool)
		return scene.camForced = v;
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

	var defaultCamZoom(get, set):Float;

	inline function get_defaultCamZoom()
		return scene.defaultCamZoom;

	inline function set_defaultCamZoom(v:Float)
		return scene.defaultCamZoom = v;

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;

	var inCutscene:Bool = false;

	override public function create()
	{
		var t = editors.chart.ChartEditorState.test;
		editorTest = t != null;
		charTest = charEditorReturn;
		charEditorReturn = null;
		stageTest = stageEditorReturn || noteTypeEditorReturn || hudEditorReturn;
		typeTest = noteTypeEditorReturn;
		hudTest = hudEditorReturn;
		stageEditorReturn = false;
		noteTypeEditorReturn = false;
		hudEditorReturn = false;
		testStart = editorTest && t.quick ? t.startTime : 0;
		resuming = hotReloadAt >= 0;
		if (resuming)
			testStart = hotReloadAt;
		hotReloadAt = -1;
		modTest = modchartTest;
		modchartTest = null;
		if (jumpCarry != null)
		{
			// Jumped from the pause menu: keep the score and stats so far
			var c = jumpCarry;
			jumpCarry = null;
			songScore = c.score;
			misses = c.misses;
			sicks = c.sicks;
			goods = c.goods;
			bads = c.bads;
			shits = c.shits;
			notesPlayed = c.notesPlayed;
			notesHitValue = c.notesHitValue;
			maxCombo = c.maxCombo;
			hitLog = c.hitLog;
			usedPractice = c.usedPractice;
			usedBotplay = c.usedBotplay;
			if (c.typeStats != null)
				typeStats = c.typeStats;
			usedJump = true;
		}
		DevTools.hits = [];
		songEvents = [];
		if (Song.lastChart != null)
			for (e in Song.lastChart.events)
				songEvents.push(e);
		songEvents.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		baseScrollSpeed = SONG.speed;
		keyCount = NoteLayout.clampKeys(SONG.keys == null ? 4 : SONG.keys);
		oppKeys = plrKeys = keyCount;
		laneStride = SONG.stride != null && SONG.stride > keyCount ? NoteLayout.clampKeys(SONG.stride) : keyCount;
		keyChanges = [];
		if (Song.lastChart != null)
			for (e in Song.lastChart.events)
				if (e.name == chart.ChartData.Chart.KEY_CHANGE)
					keyChanges.push({time: e.time, counts: chart.ChartData.Chart.keyChange(e)});
		keyChanges.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		if (options.Settings.scrollSpeed > 0)
			SONG.speed = baseScrollSpeed = options.Settings.scrollSpeed;
		else if (options.Settings.scrollMult != 1)
			SONG.speed = baseScrollSpeed = SONG.speed * options.Settings.scrollMult;
		// Gameplay changers: song speed (everything in the song runs at that speed)
		rate = Math.max(0.5, Math.min(2, options.Settings.playbackRate));
		FlxG.timeScale = rate;
		Conductor.safeZoneOffset = options.Settings.hitWindow;
		// var gameCam:FlxCamera = FlxG.camera;
		camGame = new FlxCamera();
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;

		FlxG.cameras.reset(camGame);
		// between the stage and the HUD (cinematic bars, flashes in front of the characters)
		camMid = new FlxCamera();
		camMid.bgColor.alpha = 0;
		FlxG.cameras.add(camMid, false);
		FlxG.cameras.add(camHUD);
		// above everything (flashes in front of everything, subtitles)
		camTop = new FlxCamera();
		camTop.bgColor.alpha = 0;
		FlxG.cameras.add(camTop, false);

		FlxCamera.defaultCameras = [camGame];

		persistentUpdate = true;
		persistentDraw = true;

		if (SONG == null)
			SONG = Song.loadFromJson('tutorial');
		// The song's own note skin (Psych arrowSkin / splashSkin), unless you always use yours
		NoteSkins.songSkin = SONG.arrowSkin;
		NoteSkins.songSplash = SONG.splashSkin;

		Conductor.mapBPMChanges(SONG);
		Conductor.changeBPM(SONG.bpm);
		var cw = chart.ChartIO.lastWarnings;
		if (cw != null && cw.length > 0)
			ModNotices.problem(SONG.song + " chart: " + cw[0] + (cw.length > 1 ? " (and " + (cw.length - 1) + " more; F6 lists them)" : ""));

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

		// ---- Stage, characters, camera and triggers: the shared scene (also used by the editor preview) ----
		scene = new SongScene(SONG, camGame, camHUD, Song.lastChart != null ? Song.lastChart.events : [], isStoryMode);
		scene.cameraOnNote = options.Settings.cameraOnNote;
		scene.allowNoteSwap = !options.Settings.middlescroll; // in middlescroll your lanes stay in the middle
		scene.zoomsAllowed = options.Settings.zoomsOn();
		scene.flashingLights = options.Settings.flashingLights;
		scene.onFocus = onCameraFocus;
		scene.extras.setCameras(camMid, camTop);
		scene.extras.onBars = barsChanged;
		scene.extras.onExtrasChanged = extrasChanged;
		add(scene);
		// Pre-song lane, top row: events "at load" (before cutscenes, dialogue and the countdown)
		var loadCut = -Conductor.crochet * 5 - 0.5;
		while (songEvents.length > 0 && songEvents[0].time < loadCut)
		{
			var e = songEvents.shift();
			try
			{
				if (SongScene.handles(e.name))
					scene.runEvent(e.name, e.value1, e.value2, Conductor.songPosition);
				else
					runEvent(e.name, e.value1, e.value2);
			}
			catch (err:Dynamic)
				trace('Event "${e.name}" failed: $err');
		}
		curStage = scene.curStage;
		isPixelStage = scene.isPixelStage;
		halloweenLevel = isHalloween = curStage == 'spooky';
		if (dad.curCharacter.startsWith('gf') && isStoryMode)
			tweenCamIn();
		setupStageBehaviour();

		// Dialogue before the song: always in story mode, in Freeplay when the option is on.
		// Week 6's original .txt dialogue keeps the original box; everything else uses the new player.
		var introBox:flixel.group.FlxSpriteGroup = null;
		if (dialogueAllowed() && !resuming)
		{
			var dlg = DialogueFile.forSong(songFolder(), false);
			if (dlg != null)
			{
				if (dlg.fromTxt && isWeek6Song())
				{
					var doof:DialogueBox = new DialogueBox(false, this.dialogue);
					doof.finishThing = startCountdown;
					introBox = doof;
				}
				else
				{
					var p = new DialoguePlayer(dlg);
					p.finishThing = startCountdown;
					introBox = p;
				}
				introBox.scrollFactor.set();
			}
		}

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

		// Story mode carries the camera position over from the previous song
		var carried = prevCamFollow;
		prevCamFollow = null;
		scene.startCamera(carried);

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);

		FlxG.fixedTimestep = false;

		// HUD layout (Phase 3.9): your own, or the mod's / song's
		hudLayout = hud.HudLayout.forSong(Song.lastFolder != null ? Song.lastFolder : SONG.song);
		if (hudTest && hudTestLayout != null)
			hudLayout = hudTestLayout;
		var hpP = hud.HudLayout.piece(hudLayout, "healthBar");
		var barKey = hudLayout.healthBarImage != null && hudLayout.healthBarImage != "" ? hudLayout.healthBarImage : 'healthBar';
		if (barKey != 'healthBar' && !Paths.exists('images/' + barKey + '.png'))
		{
			hud.HudLayout.warnings.push("Health bar picture \"" + barKey + "\" not found: the normal one is used");
			barKey = 'healthBar';
		}
		healthBarBG = new FlxSprite(0, options.Settings.downscroll ? FlxG.height * 0.11 : FlxG.height * 0.9).loadGraphic(Paths.image(barKey));
		var barLen = hud.HudLayout.num(hpP.scale, 1), barThick = hud.HudLayout.num(hpP.thick, 1);
		if (barLen != 1 || barThick != 1)
		{
			healthBarBG.setGraphicSize(Std.int(healthBarBG.width * barLen), Std.int(healthBarBG.height * barThick));
			healthBarBG.updateHitbox();
		}
		healthBarBG.screenCenter(X);
		healthBarBG.x += hud.HudLayout.num(hpP.x, 0);
		healthBarBG.y += hud.HudLayout.dy(hpP);
		healthBarBG.scrollFactor.set();
		add(healthBarBG);

		var inset = Math.max(2, Math.round(4 * barThick));
		healthBar = new FlxBar(healthBarBG.x + inset, healthBarBG.y + inset, RIGHT_TO_LEFT, Std.int(healthBarBG.width - inset * 2),
			Std.int(Math.max(2, healthBarBG.height - inset * 2)), this, 'health', 0, 2);
		healthBar.scrollFactor.set();
		if (options.Settings.modernHealthBar)
			healthBar.createFilledBar(dad.healthColor, boyfriend.healthColor); // each side in its character's colour (Psych style)
		else
			healthBar.createFilledBar(0xFFFF0000, 0xFF66FF33); // the original game's red and green
		// healthBar
		add(healthBar);
		// Stand-in for the bar while a Position Swap has it on the other side (or sliding over)
		swapBarBack = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		swapBarFill = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		swapBarBack.color = options.Settings.modernHealthBar ? dad.healthColor : 0xFFFF0000;
		swapBarFill.color = options.Settings.modernHealthBar ? boyfriend.healthColor : 0xFF66FF33;
		for (b in [swapBarBack, swapBarFill])
		{
			b.origin.set(0, 0);
			b.scrollFactor.set();
			b.visible = false;
			b.cameras = [camHUD];
			add(b);
		}

		// Score | Misses | Accuracy (rating) - FC, centred under the health bar
		scoreTxt = new FlxText(0, (options.Settings.downscroll ? FlxG.height * 0.11 : FlxG.height * 0.9) + 36, FlxG.width, "", 20);
		scoreTxt.setFormat("assets/fonts/vcr.ttf", 20, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		scoreTxt.borderSize = 1.25;
		scoreTxt.scrollFactor.set();
		add(scoreTxt);

		judgeTxt = new FlxText(16, 0, 240, "", 20);
		judgeTxt.setFormat("assets/fonts/vcr.ttf", 20, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
		judgeTxt.borderSize = 1.25;
		judgeTxt.scrollFactor.set();
		judgeTxt.visible = options.Settings.judgementCounter;
		add(judgeTxt);

		modeTxt = new FlxText(0, (options.Settings.downscroll ? FlxG.height * 0.11 : FlxG.height * 0.9) - 52, FlxG.width, "", 22);
		modeTxt.setFormat("assets/fonts/vcr.ttf", 22, 0xFFFFE070, CENTER, OUTLINE, FlxColor.BLACK);
		modeTxt.borderSize = 1.5;
		modeTxt.scrollFactor.set();
		add(modeTxt);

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
		iconP1Flip = iconP1.flipX;
		iconP2Flip = iconP2.flipX;
		applyHudLayout();

		strumLineNotes.cameras = [camHUD];
		grpNoteSplashes.cameras = [camHUD];
		notes.cameras = [camHUD];
		healthBar.cameras = [camHUD];
		healthBarBG.cameras = [camHUD];
		iconP1.cameras = [camHUD];
		iconP2.cameras = [camHUD];
		scoreTxt.cameras = [camHUD];
		judgeTxt.cameras = [camHUD];
		modeTxt.cameras = [camHUD];
		timeBarBG.cameras = [camHUD];
		timeBar.cameras = [camHUD];
		timeTxt.cameras = [camHUD];
		if (introBox != null)
			introBox.cameras = [camHUD];

		// if (SONG.song == 'South')
		// FlxG.camera.alpha = 0.7;
		// UI_camera.zoom = 1;

		// cameras = [FlxG.cameras.list[1]];
		startingSong = true;

		// A cutscene made with the Cutscene editor plays first (same rules as dialogue)
		var cut = (dialogueAllowed() && !resuming) ? cutscenes.CutsceneData.forSong(songFolder(), false) : null;
		if (cutsceneTest != null)
		{
			// Cutscene editor's "Test in game": play it, then go back to the editor
			var t = cutsceneTest;
			cutsceneTest = null;
			cutsceneTestBack = t;
			playCutscene(t.file, function() editors.cutscene.CutsceneEditorState.backFromTest(t));
		}
		else if (cut != null)
			playCutscene(cut, function() startOpening(introBox));
		else
			startOpening(introBox);

		if (options.Settings.lowEnd)
			lowEndPass();
		super.create();
	}


	/** The opening before the countdown: the base game's week openings, dialogue, or straight to the countdown. **/
	function startOpening(introBox:flixel.group.FlxSpriteGroup):Void
	{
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
					schoolIntro(introBox);
				case 'roses':
					FlxG.sound.play(Paths.sound('ANGRY'));
					schoolIntro(introBox);
				case 'thorns':
					schoolIntro(introBox);
				default:
					introDialogue(introBox);
			}
		}
		else if (introBox != null)
		{
			// Freeplay with "Dialogue in Freeplay" on: same openings as story mode
			switch (curSong.toLowerCase())
			{
				case 'senpai' | 'thorns':
					schoolIntro(introBox);
				case 'roses':
					FlxG.sound.play(Paths.sound('ANGRY'));
					schoolIntro(introBox);
				default:
					introDialogue(introBox);
			}
		}
		else
			startCountdown();
	}

	/** Set by the Cutscene editor's "Test in game". **/
	public static var cutsceneTest:Dynamic = null;
	var cutsceneTestBack:Dynamic = null;

	var camCutscene:FlxCamera;
	var cutscenePlaying:Bool = false;

	/** Play a cutscene on the stage, then carry on. **/
	function playCutscene(file:cutscenes.CutsceneData.CutsceneFile, then:Void->Void):Void
	{
		if (camCutscene == null)
		{
			camCutscene = new FlxCamera();
			camCutscene.bgColor.alpha = 0;
			FlxG.cameras.add(camCutscene, false);
		}
		inCutscene = true;
		cutscenePlaying = true;
		var p = new cutscenes.CutscenePlayer(file, scene, camCutscene, songFolder(), false, camHUD);
		p.onDone = function()
		{
			cutscenePlaying = false;
			remove(p, true);
			then();
		};
		add(p);
		p.begin();
	}

	// ---- Modcharts (data/<song>/modchart.json, made with the Modchart editor) ----
	public var modchartFile:modchart.Modchart.ModchartFile = null;
	/** Set by the Modchart editor's "Test in game": {file, song, beat, botplay}. **/
	public static var modchartTest:Dynamic = null;
	var modTest:Dynamic = null;
	var modBeat:Float = 0;
	var noteMod:modchart.Modchart.ModState = new modchart.Modchart.ModState();

	function loadModchart():Void
	{
		modchartFile = null;
		if (options.Settings.modcharts || modTest != null)
			modchartFile = modTest != null ? modTest.file : modchart.Modchart.forSong(songFolder());
	}

	/** Every frame: how each arrow is moved, turned, sized and faded. **/
	function applyModchart():Void
	{
		if (modchartFile == null)
			return;
		modBeat = modchart.Modchart.beatAt(Conductor.songPosition);
		var spacing = NoteLayout.spacing(keyCount);
		var gap = NoteLayout.strumX(keyCount, 0, 1) - NoteLayout.strumX(keyCount, 0, 0);
		for (side in 0...2)
		{
			var group = side == 0 ? opponentStrums : playerStrums;
			for (i in 0...group.members.length)
			{
				var st:StrumNote = cast group.members[i];
				if (st == null)
					continue;
				if (st.mod == null)
					st.mod = new modchart.Modchart.ModState();
				modchart.Modchart.strum(modchartFile, modBeat, side, i, keyCount, spacing, gap, options.Settings.downscroll, options.Settings.lowEnd,
					st.mod);
			}
		}
	}

	function modNote(n:Note, strum:FlxSprite, dist:Float):Void
	{
		if (n.mod == null)
			n.mod = new modchart.Modchart.ModState();
		var side = n.mustPress ? 1 : 0;
		modchart.Modchart.note(modchartFile, modBeat, side, n.noteData, -dist, options.Settings.lowEnd, noteMod);
		var sm:modchart.Modchart.ModState = strum != null ? (cast strum : StrumNote).mod : null;
		var m = n.mod;
		m.copyFrom(noteMod);
		if (sm != null)
		{
			m.x += sm.x;
			m.y += sm.y;
			m.scale *= sm.scale;
			m.alpha *= sm.alpha;
			if (!n.isSustainNote)
				m.angle += sm.angle;
		}
	}

	// ---- Newer triggers handled by the game itself ----
	var camMid:FlxCamera;
	var camTop:FlxCamera;

	// Health Drain
	var drainOn:Bool = false;
	var drainNote:Float = 0;
	var drainSec:Float = 0;
	var drainKill:Bool = false;

	/** Take `percent` of the full health bar (never the last bit unless the trigger allows it). **/
	function drain(percent:Float):Void
	{
		if (percent <= 0)
			return;
		var floor = drainKill ? -1.0 : 0.02;
		if (health > floor)
			health = Math.max(floor, health - percent / 100 * 2);
	}

	// Window shake / title
	var winShake:Float = 0;
	var winShakeEnd:Float = 0;
	var winShakeDur:Float = 0;
	var winBase:Array<Int> = null;
	static var winTitle:String = null;

	function windowEvent(v1:String, v2:String):Void
	{
		#if desktop
		var w = lime.app.Application.current.window;
		if (w == null)
			return;
		var p = TriggerSystem.params(v2);
		var a = v1 == null ? "" : v1.trim().toLowerCase();
		if (winTitle == null)
			winTitle = w.title;
		switch (a)
		{
			case "title":
				w.title = p.exists("text") ? p.get("text").replace("_", " ") : (v2 != null ? v2 : winTitle);
			case "reset":
				w.title = winTitle;
			default:
				if (FlxG.fullscreen || options.Settings.lowEnd)
					return;
				winShake = p.exists("amount") ? Std.parseFloat(p.get("amount")) : 10;
				winShakeDur = (p.exists("time") ? Std.parseFloat(p.get("time")) : 0.5) * 1000;
				winShakeEnd = Conductor.songPosition + winShakeDur;
				if (winBase == null)
					winBase = [w.x, w.y];
		}
		#end
	}

	override function destroy()
	{
		FlxG.timeScale = 1;
		#if desktop
		var w = lime.app.Application.current.window;
		if (w != null)
		{
			if (winBase != null)
			{
				w.x = winBase[0];
				w.y = winBase[1];
				winBase = null;
			}
			if (winTitle != null)
				w.title = winTitle;
		}
		#end
		super.destroy();
	}

	function updateWindow():Void
	{
		#if desktop
		if (winBase == null)
			return;
		var w = lime.app.Application.current.window;
		var left = winShakeEnd - Conductor.songPosition;
		if (left <= 0 || FlxG.fullscreen)
		{
			w.x = winBase[0];
			w.y = winBase[1];
			winBase = null;
			return;
		}
		var k = winShake * Math.min(1, left / Math.max(1, winShakeDur));
		w.x = winBase[0] + Std.int((Math.random() * 2 - 1) * k);
		w.y = winBase[1] + Std.int((Math.random() * 2 - 1) * k);
		#end
	}

	// Cinematic bars: the arrows slide in with them, the HUD can hide
	var barShift:Float = 0;

	function barsChanged(h:Float):Void
	{
		var want = scene.extras.barArrows ? h : 0;
		var d = want - barShift;
		if (d != 0)
		{
			var dir = options.Settings.downscroll ? -1 : 1;
			strumLine.y += d * dir;
			for (st in strumLineNotes.members)
				if (st != null)
					st.y += d * dir;
			barShift = want;
		}
		var hide = scene.extras.barHideHud && h > 1;
		for (o in [healthBarBG, healthBar, iconP1, iconP2, scoreTxt, judgeTxt, timeBarBG, timeBar, timeTxt])
			if (o != null)
				o.alpha = hide ? Math.max(0, 1 - h / 40) : 1;
		for (i in extraIcons)
			i.alpha = hide ? 0 : 1;
	}

	// Extra characters' icons, side by side next to the main ones
	var extraIcons:Array<HealthIcon> = [];
	var extraIconSide:Array<Int> = [];
	var moreLeft:FlxText;
	var moreRight:FlxText;

	function extrasChanged():Void
	{
		for (i in extraIcons)
		{
			remove(i, true);
			i.destroy();
		}
		extraIcons = [];
		extraIconSide = [];
		for (e in scene.extras.extras)
		{
			if (e.side == 2)
				continue;
			var ic = new HealthIcon(e.ch.healthIcon, e.side == 1);
			ic.cameras = [camHUD];
			add(ic);
			extraIcons.push(ic);
			extraIconSide.push(e.side);
		}
		if (moreLeft == null)
		{
			moreLeft = new FlxText(0, 0, 0, "", 20);
			moreRight = new FlxText(0, 0, 0, "", 20);
			for (t in [moreLeft, moreRight])
			{
				t.setFormat("assets/fonts/vcr.ttf", 20, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
				t.cameras = [camHUD];
				add(t);
			}
		}
	}

	function placeExtraIcons():Void
	{
		if (extraIcons.length == 0 && moreLeft == null)
			return;
		var counts = [0, 0];
		for (s in extraIconSide)
			counts[s]++;
		var shown = [0, 0];
		for (i in 0...extraIcons.length)
		{
			var side = extraIconSide[i];
			var ic = extraIcons[i];
			var n = counts[side];
			var k = Math.max(0.4, 0.75 - 0.04 * n);
			ic.scale.set(k, k);
			ic.updateHitbox();
			ic.setMood(side == 1 ? healthBar.percent / 50 : 2 - healthBar.percent / 50);
			if (shown[side] >= 8)
			{
				ic.visible = false;
				continue;
			}
			ic.visible = true;
			var step = 150 * k * 0.6; // they overlap a little
			var main = side == 1 ? iconP1 : iconP2;
			var j = shown[side] + 1;
			ic.x = side == 1 ? main.x + main.width * 0.6 + (j - 1) * step : main.x - j * step;
			ic.y = main.y + (main.height - ic.height) / 2;
			shown[side]++;
		}
		for (side in 0...2)
		{
			var t = side == 1 ? moreRight : moreLeft;
			if (t == null)
				continue;
			var extra = counts[side] - shown[side];
			t.visible = extra > 0;
			t.text = "+" + extra;
			var main = side == 1 ? iconP1 : iconP2;
			t.y = main.y + main.height - 24;
			t.x = side == 1 ? main.x + main.width * 0.6 + 8 * 150 * 0.4 * 0.6 + 50 : main.x - 8 * 150 * 0.4 * 0.6 - 60;
		}
	}

	// ---- Change Key Amount ----
	var oppKeys:Int = 4;
	var plrKeys:Int = 4;
	/** Lanes per side the chart numbers its notes with. **/
	var laneStride:Int = 4;
	var keyChanges:Array<{time:Float, counts:Array<Int>}> = [];
	var keyHints:Array<FlxText> = [];

	/** Lanes a side has at a song time. side: 0 opponent, 1 player. **/
	function keysAt(time:Float, side:Int):Int
	{
		var k = NoteLayout.clampKeys(SONG.keys == null ? 4 : SONG.keys);
		for (c in keyChanges)
			if (c.time <= time + 0.5 && c.counts[side] > 0)
				k = c.counts[side];
		return k;
	}

	/** The arrows change: the old ones fade out while the new ones slide in. **/
	function changeKeys(v1:String, v2:String, instant:Bool):Void
	{
		var counts = chart.ChartData.Chart.keyChange(new chart.ChartData.ChartEvent(0, "", v1, v2));
		var p = TriggerSystem.params(v2);
		var secs = p.exists("time") ? Std.parseFloat(p.get("time")) : 0.4;
		if (Math.isNaN(secs) || instant)
			secs = instant ? 0 : 0.4;
		for (side in 0...2)
		{
			var k = counts[side];
			if (k <= 0 || k == (side == 1 ? plrKeys : oppKeys))
				continue;
			var group = side == 1 ? playerStrums : opponentStrums;
			for (old in group.members.copy())
			{
				if (old == null)
					continue;
				group.remove(old, true);
				triggers.removeSprite(old);
				var o = old;
				if (secs <= 0)
				{
					strumLineNotes.remove(o, true);
					o.destroy();
				}
				else
					FlxTween.tween(o, {alpha: 0, y: o.y + (options.Settings.downscroll ? 30 : -30)}, secs, {
						ease: FlxEase.quadIn,
						onComplete: function(_)
						{
							strumLineNotes.remove(o, true);
							o.destroy();
						}
					});
			}
			if (side == 1)
				plrKeys = keyCount = k;
			else
				oppKeys = k;
			for (i in 0...k)
			{
				var st = new StrumNote(strumXFor(k, i, side), strumLine.y, i, k, NoteSkins.usePixel());
				st.cameras = [camHUD];
				if (options.Settings.middlescroll && side == 0)
					st.visible = false;
				if (secs > 0)
				{
					var y = st.y;
					st.y += options.Settings.downscroll ? -30 : 30;
					st.alpha = 0;
					FlxTween.tween(st, {alpha: 1, y: y}, secs, {ease: FlxEase.quadOut, startDelay: secs * 0.5});
				}
				group.add(st);
				strumLineNotes.add(st);
				triggers.addSprite(side == 1 ? "playerStrums" : "opponentStrums", st);
				triggers.addSprite("strums", st);
				triggers.addSprite((side == 1 ? "boyfriend arrow " : "opponent arrow ") + (i + 1), st);
				if (side == 1)
					triggers.addSprite("player arrow " + (i + 1), st);
			}
			if (side == 1)
				showKeyHints(k);
		}
	}

	/** Under your arrows: which keys play them now (Options can turn this off). **/
	function showKeyHints(k:Int):Void
	{
		for (t in keyHints)
		{
			remove(t, true);
			t.destroy();
		}
		keyHints = [];
		if (!options.Settings.keyHints || botplayOn)
			return;
		for (i in 0...playerStrums.members.length)
		{
			var st = playerStrums.members[i];
			var name = options.NoteKeybinds.prettyKey(options.NoteKeybinds.get(k, i, 0));
			var t = new FlxText(0, 0, 80, name, 20);
			t.setFormat("assets/fonts/vcr.ttf", 20, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
			t.cameras = [camHUD];
			t.x = strumXFor(k, i, 1) + NoteLayout.spacing(k) / 2 - 40;
			t.y = options.Settings.downscroll ? strumLine.y - 34 : strumLine.y + NoteLayout.spacing(k) + 6;
			add(t);
			keyHints.push(t);
			FlxTween.tween(t, {alpha: 0}, 0.6, {startDelay: 2.2});
		}
	}

	/** Song dialogue plays in story mode, and in Freeplay when the option is on (never in editor tests). **/
	function dialogueAllowed():Bool
		return (isStoryMode || options.Settings.freeplayDialogue) && !editorTest && charTest == null && !stageTest;

	/** The folder the chart came from (data/<folder>/): where its dialogue files are. **/
	static function songFolder():String
		return Song.lastFolder != null && Song.lastFolder != "" ? Song.lastFolder : SONG.song;

	inline function isWeek6Song():Bool
		return ['senpai', 'roses', 'thorns'].indexOf(SONG.song.toLowerCase()) >= 0;

	/** Show dialogue before the countdown (no dialogue = straight to the countdown). **/
	function introDialogue(box:flixel.group.FlxSpriteGroup):Void
	{
		if (box == null)
		{
			startCountdown();
			return;
		}
		inCutscene = true;
		add(box);
	}

	var endDialogueDone:Bool = false;
	var endCutsceneDone:Bool = false;
	var endDialogueShowing:Bool = false;

	function schoolIntro(?dialogueBox:flixel.group.FlxSpriteGroup):Void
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

		// starting mid-song: the key amount at that point
		oppKeys = keysAt(testStart, 0);
		plrKeys = keyCount = keysAt(testStart, 1);
		generateStaticArrows(0);
		generateStaticArrows(1);
		loadModchart();
		for (i in 0...playerStrums.members.length)
		{
			var spr = playerStrums.members[i];
			triggers.addSprite("playerStrums", spr);
			triggers.addSprite("strums", spr);
			triggers.addSprite("boyfriend arrow " + (i + 1), spr);
			triggers.addSprite("player arrow " + (i + 1), spr);
		}
		for (i in 0...opponentStrums.members.length)
		{
			var spr = opponentStrums.members[i];
			triggers.addSprite("opponentStrums", spr);
			triggers.addSprite("strums", spr);
			triggers.addSprite("opponent arrow " + (i + 1), spr);
		}

		talking = false;
		startedCountdown = true;
		clockOffset = (SONG.offset == null || Math.isNaN(SONG.offset) ? 0 : SONG.offset) - options.Settings.noteOffset;
		audioStart = testStart > 0 ? Math.max(0, testStart - clockOffset) : 0;
		Conductor.songPosition = Math.min(testStart, audioStart + clockOffset);
		Conductor.songPosition -= Conductor.crochet * 5;

		// Countdown at the start (chart "countdown": false = none, just a short silent wait)
		var withCountdown = Reflect.field(SONG, "countdown") != false;
		if (!withCountdown)
			Conductor.songPosition += Conductor.crochet * 3; // 2 beats of quiet instead of 5

		var swagCounter:Int = 0;

		startTimer = new FlxTimer().start(Conductor.crochet / 1000, function(tmr:FlxTimer)
		{
			dad.dance();
			gf.dance();
			boyfriend.playAnim('idle');
			if (withCountdown)
				countdownStep(swagCounter, true);
			swagCounter += 1;
		}, withCountdown ? 5 : 2);
	}

	/**
		One step of the 3-2-1-Go countdown (0 = "3", 1 = Ready, 2 = Set, 3 = Go), with the stage's pictures
		(pixel ones on pixel stages). Used at the start and by the Countdown event.
	**/
	function countdownStep(step:Int, sound:Bool):Void
	{
		if (traceCam)
			Sys.println('[countdown] step=$step t=' + Std.int(Conductor.songPosition));
		if (countdownStyle == null)
			countdownStyle = hud.Countdowns.forSong(Reflect.field(SONG, "countdownStyle"), isPixelStage, hudWarn);
		hud.Countdowns.playStep(countdownStyle, step, Conductor.crochet, sound, function(spr) add(spr), [camHUD], hudWarn);
	}

	/** The song credit card (Options -> HUD -> Song credit card). Not in editor tests or after a jump. **/
	function showSongCard():Void
	{
		if (!options.Settings.songCard || editorTest || audioStart > 0 || usedJump)
			return;
		var folder = Song.lastFolder != null ? Song.lastFolder : SONG.song;
		var info = hud.SongCard.info(folder, SONG.artist, SONG.charter);
		var style = hud.SongCard.style(info.cardStyle);
		if (style == null)
		{
			if (info.cardStyle != null && info.cardStyle != "")
				hudWarn('Card style "${info.cardStyle}" not found: the normal one is used');
			style = hud.SongCard.builtIn("Slide in");
		}
		var card = new hud.SongCard(SONG.song, info, style, options.Settings.lowEnd);
		card.cameras = [camHUD];
		add(card);
	}

	var countdownStyle:hud.Countdowns.CountdownStyle = null;
	var warned:Map<String, Bool> = new Map();
	var warnY:Float = 60;

	/** A small warning on screen (a missing picture, a broken file...), once each. **/
	public function hudWarn(msg:String):Void
	{
		if (warned.exists(msg))
			return;
		warned.set(msg, true);
		trace("warning: " + msg);
		var t = new FlxText(10, warnY, FlxG.width - 20, "! " + msg, 14);
		t.setFormat("assets/fonts/vcr.ttf", 14, 0xFFFFD060, LEFT, OUTLINE, FlxColor.BLACK);
		t.scrollFactor.set();
		t.cameras = [camHUD];
		add(t);
		warnY += 18;
		FlxTween.tween(t, {alpha: 0}, 1, {startDelay: 5, onComplete: function(_) t.destroy()});
	}

	/** Countdown event: plays the countdown from now, one step per beat, over the song (which keeps going). **/
	function playCountdown(sound:Bool):Void
	{
		var step = 0;
		countdownStep(step++, sound);
		new FlxTimer().start(Conductor.crochet / 1000, function(t:FlxTimer) countdownStep(step++, sound), 3);
	}

	var previousFrameTime:Int = 0;
	var lastReportedPlayheadPosition:Int = 0;
	var songTime:Float = 0;

	function startSong():Void
	{
		startingSong = false;

		previousFrameTime = FlxG.game.ticks;
		lastReportedPlayheadPosition = 0;

		// Always load the song's music, even if the game got paused at this exact moment (it is then paused
		// right away); otherwise the previous screen's music could be left behind.
		if (editorTest)
			FlxG.sound.playMusic(editors.chart.EditorAudio.loadSound(editors.chart.ChartEditorState.test.instPath), 1, false);
		else
			FlxG.sound.playMusic(Paths.inst(SONG.song), 1, false);
		FlxG.sound.music.onComplete = endSong;
		showSongCard();
		var timeP = hud.HudLayout.piece(hudLayout, "time");
		if (hud.HudLayout.shown(timeP) && hudLayout.timeMode != "hidden")
			for (o in [timeBarBG, timeBar, timeTxt])
				FlxTween.tween(o, {alpha: hud.HudLayout.num(timeP.alpha, 1)}, 0.5, {ease: FlxEase.circOut});
		if (audioStart > 0)
			FlxG.sound.music.time = audioStart;
		Conductor.songPosition = FlxG.sound.music.time + clockOffset;
		for (t in voiceTracks)
		{
			if (t.snd == null)
				continue;
			if (audioStart > 0)
				t.snd.time = audioStart;
			t.snd.play();
		}
		applyRate();
		if (paused)
		{
			FlxG.sound.music.pause();
			for (t in voiceTracks)
				if (t.snd != null)
					t.snd.pause();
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
				var daNoteData:Int = Std.int(songNotes[1] % laneStride);
				if (daStrumTime < testStart - 1)
					continue;
				var daType:String = songNotes.length > 3 && songNotes[3] != null ? Std.string(songNotes[3]) : "";

				var gottaHitNote:Bool = section.mustHitSection;

				if (songNotes[1] >= laneStride)
				{
					gottaHitNote = !section.mustHitSection;
				}
				// lanes the note's side has at that moment (Change Key Amount)
				var noteKeys = keysAt(daStrumTime, gottaHitNote ? 1 : 0);
				if (daNoteData >= noteKeys)
					daNoteData = noteKeys - 1;

				var oldNote:Note;
				if (unspawnNotes.length > 0)
					oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];
				else
					oldNote = null;

				var swagNote:Note = new Note(daStrumTime, daNoteData, oldNote, false, noteKeys, daType);
				swagNote.sustainLength = songNotes[2];
				if (swagNote.typeData != null)
					typesInSong.set(daType, true);
				swagNote.scrollFactor.set(0, 0);

				var susLength:Float = swagNote.sustainLength;

				susLength = susLength / Conductor.stepCrochet;
				unspawnNotes.push(swagNote);

				for (susNote in 0...Math.floor(susLength))
				{
					oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];

					var sustainNote:Note = new Note(daStrumTime + (Conductor.stepCrochet * susNote) + Conductor.stepCrochet, daNoteData, oldNote, true, noteKeys,
						daType);
					sustainNote.scrollFactor.set();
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

	/** Where a side's arrow goes with k lanes (middlescroll: your arrows in the middle). **/
	function strumXFor(k:Int, i:Int, player:Int):Float
	{
		var sx = NoteLayout.strumX(k, i, player);
		if (options.Settings.middlescroll)
		{
			var first = NoteLayout.strumX(k, 0, 0), last = NoteLayout.strumX(k, k - 1, 0) + NoteLayout.spacing(k);
			sx = NoteLayout.strumX(k, i, 0) + (FlxG.width / 2 - (first + last) / 2);
		}
		return sx;
	}

	private function generateStaticArrows(player:Int):Void
	{
		var keyCount = player == 1 ? plrKeys : oppKeys;
		for (i in 0...keyCount)
		{
			var sx = strumXFor(keyCount, i, player);
			var babyArrow = new StrumNote(sx, strumLine.y, i, keyCount, NoteSkins.usePixel());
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

	/** The camera switched character: the original game's Tutorial zooms and Mom's vocals. **/
	function onCameraFocus(opponent:Bool):Void
	{
		if (opponent)
		{
			if (dad.curCharacter == 'mom')
				setVoice(false, true);
			if (SONG.song.toLowerCase() == 'tutorial')
				tweenCamIn();
		}
		else if (SONG.song.toLowerCase() == 'tutorial')
			FlxTween.tween(FlxG.camera, {zoom: 1}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut});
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
				if (rate != 1)
					AudioRate.apply(t.snd, rate);
			}
			else if (!music.playing && t.snd.playing)
				t.snd.pause();
			else if (music.playing && Math.abs(t.snd.time - mt) > (rate == 1 ? 15 : 30))
			{
				t.snd.time = mt;
				if (rate != 1)
					AudioRate.apply(t.snd, rate);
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
		applyRate();
	}

	/** Song speed changer: the music and voices play at that speed. **/
	var rate:Float = 1;

	function applyRate():Void
	{
		if (rate == 1)
			return;
		AudioRate.apply(FlxG.sound.music, rate);
		for (t in voiceTracks)
			if (t.snd != null)
				AudioRate.apply(t.snd, rate);
	}

	/** Health up (gain changer) or down (loss changer). **/
	inline function addHealth(v:Float):Void
		health += v > 0 ? v * options.Settings.healthGain : v * options.Settings.healthLoss;

	/** Instakill changer: a miss ends the song (not in practice mode). **/
	function instakillCheck():Void
	{
		if (options.Settings.instakill && !practiceMode && !botplayOn)
			health = -1;
	}

	private var paused:Bool = false;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;

	/** Which character the camera is on: 0 = Boyfriend, 1 = opponent, -1 = not set yet. **/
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

	/**
		Position Swap: slide the health bar to the other side. amount 0 = normal, 1 = swapped: Boyfriend's part
		of the bar and the icons glide across (mirrored around the bar's middle), the icons turn halfway.
	**/
	function updateSwappedHealthBar():Void
	{
		var a = scene.hudAmount(Conductor.songPosition);
		var swapping = a > 0.0001;
		healthBar.visible = !swapping;
		swapBarBack.visible = swapBarFill.visible = swapping;
		iconP1.flipX = iconP1Flip != (a >= 0.5);
		iconP2.flipX = iconP2Flip != (a >= 0.5);
		if (!swapping)
			return;
		var w = healthBar.width, h = healthBar.height;
		var bfW = w * healthBar.percent / 100;
		swapBarBack.setPosition(healthBar.x, healthBar.y);
		swapBarBack.scale.set(w, h);
		// Boyfriend's colour: on the right normally, on the left when swapped
		swapBarFill.setPosition(healthBar.x + (w - bfW) * (1 - a), healthBar.y);
		swapBarFill.scale.set(Math.max(0.001, bfW), h);
		swapBarFill.visible = bfW > 0.5;
		var mid2 = healthBar.x * 2 + w;
		iconP1.x += (mid2 - iconP1.x * 2 - iconP1.width) * a;
		iconP2.x += (mid2 - iconP2.x * 2 - iconP2.width) * a;
	}

	/** Pause menu "Jump to time": the song starts again at that time with everything in place; the score so far is kept but won't be saved. **/
	public function jumpTo(ms:Float):Void
	{
		jumpCarry = {
			score: songScore, misses: misses, sicks: sicks, goods: goods, bads: bads, shits: shits,
			notesPlayed: notesPlayed, notesHitValue: notesHitValue, maxCombo: maxCombo, hitLog: hitLog,
			usedPractice: usedPractice || practiceMode, usedBotplay: usedBotplay || botplayOn, typeStats: typeStats
		};
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		for (t in voiceTracks)
			t.snd.stop();
		hotReloadAt = Math.max(0, ms);
		FlxG.resetState();
	}

	/** Song length in ms (for the jump slider). **/
	public function songLength():Float
		return FlxG.sound.music != null ? FlxG.sound.music.length : 0;

	public inline function songTimeNow():Float
		return Conductor.songPosition;

	function backToStageEditor():Void
	{
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if (vocals != null)
			vocals.stop();
		for (ex in extraVocals)
			ex.stop();
		if (hudTest)
		{
			hudTestLayout = null;
			FlxG.switchState(new editors.hud.HudEditorState());
			return;
		}
		if (typeTest)
		{
			NoteTypes.testType = null;
			NoteTypes.clearCache();
			FlxG.switchState(new editors.notes.NoteTypeEditorState());
			return;
		}
		stages.StageData.testOverride = null;
		FlxG.switchState(new editors.stage.StageEditorState());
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

	/** Run chart events (Psych 1.0 names) whose time has come. Events SylenEngine doesn't know are skipped. **/
	function processEvents():Void
	{
		while (songEvents.length > 0 && songEvents[0].time <= Conductor.songPosition)
		{
			var e = songEvents.shift();
			if (e.time < testStart - 1)
			{
				// Starting mid-song (editor test, hot reload): lasting effects still set the scene
				if (SongScene.handles(e.name))
					scene.runEvent(e.name, e.value1, e.value2, e.time, true);
				else if (e.name == "Health Drain" || e.name == "Window")
					runEvent(e.name, e.value1, e.value2);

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

	function runEvent(name:String, v1:String, v2:String):Void
	{
		if (SongScene.handles(name))
		{
			scene.runEvent(name, v1, v2, Conductor.songPosition);
			return;
		}
		var f1 = Std.parseFloat(v1), f2 = Std.parseFloat(v2);
		switch (name)
		{
			case "Change Scroll Speed":
				var mult = Math.isNaN(f1) || f1 <= 0 ? 1 : Math.min(f1, 20);
				var target = baseScrollSpeed * mult;
				if (Math.isNaN(f2) || f2 <= 0)
					SONG.speed = target;
				else
					FlxTween.num(SONG.speed, target, f2, {ease: FlxEase.linear}, function(v) SONG.speed = v);
			case "Countdown":
				// v2 "nosound" = pictures only
				playCountdown(v2 == null || v2.indexOf("nosound") < 0);
			case "Change Key Amount":
				changeKeys(v1, v2, false);
			case "Health Drain":
				var p = TriggerSystem.params(v2);
				var a = v1 == null ? "" : v1.trim().toLowerCase();
				drainOn = !(a == "off" || a == "0" || a == "false");
				drainNote = p.exists("note") ? Std.parseFloat(p.get("note")) : 1;
				drainSec = p.exists("second") ? Std.parseFloat(p.get("second")) : 0;
				drainKill = p.exists("kill");
				if (Math.isNaN(drainNote))
					drainNote = 1;
				if (Math.isNaN(drainSec))
					drainSec = 0;
			case "Window":
				windowEvent(v1, v2);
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
		scene.triggers.update(Conductor.songPosition);
		syncVoices();

		if (scoreTxt.visible)
			scoreTxt.text = hudText();
		if (practiceMode)
			usedPractice = true;
		if (botplayOn)
			usedBotplay = true;
		modeTxt.text = (botplayOn ? "BOTPLAY" : "") + (botplayOn && practiceMode ? "  ·  " : "") + (practiceMode ? "PRACTICE MODE" : "");
		if (judgeTxt.visible)
		{
			judgeTxt.text = "Sick: " + sicks + "\nGood: " + goods + "\nBad: " + bads + "\nShit: " + shits + "\nMisses: " + misses;
			judgeTxt.y = (FlxG.height - judgeTxt.height) / 2 + hud.HudLayout.dy(hud.HudLayout.piece(hudLayout, "judge"));
		}
		if (FlxG.sound.music != null && !startingSong && FlxG.sound.music.length > 0)
		{
			var len = FlxG.sound.music.length;
			var pos = Math.max(0, Conductor.songPosition - clockOffset);
			songPercent = Math.min(1, pos / len);
			timeTxt.text = hud.HudLayout.timeText(hudLayout, SONG.song, pos, len);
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
		if (modTest != null && FlxG.keys.justPressed.ESCAPE)
		{
			FlxG.sound.music.stop();
			for (t in voiceTracks)
				t.snd.stop();
			editors.modchart.ModchartEditorState.backFromTest(modTest);
			return;
		}
		if (cutsceneTestBack != null && FlxG.keys.justPressed.ESCAPE)
		{
			editors.cutscene.CutsceneEditorState.backFromTest(cutsceneTestBack);
			return;
		}
		if (stageTest && (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.SEVEN))
		{
			backToStageEditor();
			return;
		}

		if (FlxG.keys.justPressed.ENTER && startedCountdown && canPause)
		{
			persistentUpdate = false;
			persistentDraw = true;
			paused = true;

			openSubState(new PauseSubState(this));
		}

		if (FlxG.keys.justPressed.SEVEN)
		{
			returnToEditor();
		}

		// FlxG.watch.addQuick('VOL', vocals.amplitudeLeft);
		// FlxG.watch.addQuick('VOLRight', vocals.amplitudeRight);

		iconBop.update(elapsed);
		iconBop.apply(iconP1);
		iconBop.apply(iconP2);

		var iconOffset:Int = 26;

		if (options.Settings.stationaryIcons)
		{
			// Fixed at the ends of the bar, where the original puts them at full health either way.
			// Placed by their centre, so the beat bounce grows them in place instead of shifting them.
			// The icons' pictures are narrower than their 150 px frames: pull them 20 px in so they touch the bar
			var rest = 150, snug = 20;
			iconP2.x = healthBar.x - (rest - iconOffset) + rest / 2 + snug - iconP2.width / 2;
			iconP1.x = healthBar.x + healthBar.width - iconOffset + rest / 2 - snug - iconP1.width / 2;
		}
		else
		{
			// Legacy: the icons slide with the health
			iconP1.x = healthBar.x + (healthBar.width * (FlxMath.remapToRange(healthBar.percent, 0, 100, 100, 0) * 0.01) - iconOffset);
			iconP2.x = healthBar.x + (healthBar.width * (FlxMath.remapToRange(healthBar.percent, 0, 100, 100, 0) * 0.01)) - (iconP2.width - iconOffset);
		}

		updateSwappedHealthBar();
		placeExtraIcons();
		updateWindow();
		if (drainOn && drainSec > 0 && startedCountdown && !inCutscene && !paused)
			drain(drainSec * elapsed);

		if (health > 2)
			health = 2;

		// faces: losing below 20%, winning (3-face icons) above 80%
		iconP1.setMood(healthBar.percent / 50);
		iconP2.setMood(2 - healthBar.percent / 50);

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
			Conductor.songPosition += realMs * rate;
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
		if (traceCam && !startingSong)
		{
			camTraceTimer += elapsed;
			if (camTraceTimer >= 0.05)
			{
				camTraceTimer = 0;
				Sys.println('[cam] t=' + Math.round(Conductor.songPosition) + ' target=' + scene.camTarget + ' zoom=' + Math.round(camGame.zoom * 1000) / 1000
					+ ' follow=' + Math.round(scene.camFollow.x) + ',' + Math.round(scene.camFollow.y) + ' center=' + Math.round(camGame.scroll.x + camGame.width / 2)
					+ ',' + Math.round(camGame.scroll.y + camGame.height / 2));
				Sys.println('[hud] t=' + Math.round(Conductor.songPosition) + ' health=' + Math.round(health * 1000) / 1000 + ' bar=' + Math.round(healthBar.percent)
					+ ' p1x=' + Math.round(iconP1.x + iconP1.width / 2) + ' p2x=' + Math.round(iconP2.x + iconP2.width / 2) + ' p1frame=' + iconP1.animation.curAnim.curFrame);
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

		scene.songTime = Conductor.songPosition;
		if (!inCutscene)
			scene.updateCamera(elapsed);
		// Older charts: the section's Must hit picks the camera's character (charts with
		// Character Camera triggers move it with their triggers instead)
		if (generatedMusic && PlayState.SONG.notes[curSectionIndex()] != null)
			scene.sectionFocus(PlayState.SONG.notes[curSectionIndex()].mustHitSection);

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

		if ((editorTest || charTest != null || stageTest || practiceMode) && health <= 0)
			health = 0.001; // playtests and Practice Mode never end in a game over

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
			applyModchart();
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
				if (modchartFile != null)
					modNote(daNote, laneStrum, dist);
				if (daNote.fades)
				{
					// Ghost notes: fully seen far away, gone a little before the arrows
					var ahead = (daNote.strumTime - Conductor.songPosition) / 1000;
					daNote.alpha = Math.max(0, Math.min(1, (ahead - 0.25) / 0.35)) * (daNote.isSustainNote ? 0.6 : 1);
				}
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

					var sec = SONG.notes[curSectionIndex()];
					var hitFx:NoteTypeEffect = daNote.typeData != null ? daNote.typeData.hit : null;
					var singer:Character = dad;
					if (sec != null && sec.gfSection)
						singer = gf;
					singNote(daNote, singer, hitFx, altAnim);
					if (drainOn && !daNote.isSustainNote)
						drain(drainNote);

					// The opponent's arrow lights up like the player's does (no splash). Purely visual.
					var glow = opponentStrums.members[daNote.noteData];
					if (glow != null)
					{
						glow.playAnim('confirm', true);
						glow.resetTimer = 0.15 + (daNote.isSustainNote ? 0.15 : 0);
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
						var kind = NoteTypes.kindOf(daNote.typeData);
						if ((daNote.tooLate || !daNote.wasGoodHit) && daNote.mustPress && kind == "hit")
						{
							var missFx:NoteTypeEffect = daNote.typeData != null ? daNote.typeData.miss : null;
							var counts = missFx == null || missFx.counts != false;
							addHealth(missFx != null && missFx.health != null ? missFx.health / 50 / (daNote.isSustainNote ? 4 : 1) : -0.0475);
							if (counts && !daNote.isSustainNote)
								instakillCheck();
							if (!daNote.isSustainNote)
							{
								if (counts)
								{
									misses++;
									notesPlayed++;
									combo = 0;
									hitLog.push([daNote.strumTime, Math.NaN, -1]);
								}
								countType(daNote, false);
								if (missFx != null)
									typeEffects(daNote, missFx, false);
							}
							setVoice(true, false); // only the player's vocals go quiet
							if (editorTest && !daNote.isSustainNote)
								chart.PlaytestResults.record(daNote.strumTime, 0, daNote.noteData, Math.NaN);
						}
						else if (!daNote.wasGoodHit && daNote.mustPress && !daNote.isSustainNote)
							countType(daNote, false);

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
			if (botPlay || botplayOn)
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
		if (modTest != null)
		{
			editors.modchart.ModchartEditorState.backFromTest(modTest);
			return;
		}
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
		if (stageTest)
		{
			backToStageEditor();
			return;
		}
		if (endDialogueShowing)
			return;
		canPause = false;
		FlxG.sound.music.volume = 0;
		for (t in voiceTracks)
			t.snd.volume = 0;
		// Dialogue after the song (dialogueEnd.json): same rules as the one before it
		if (!endDialogueDone && dialogueAllowed())
		{
			var dlg = DialogueFile.forSong(songFolder(), true);
			if (dlg != null)
			{
				endDialogueShowing = true;
				inCutscene = true;
				camZooming = false; // no beat zoom on the HUD while the dialogue shows
				for (t in voiceTracks)
					t.snd.pause();
				var p = new DialoguePlayer(dlg);
				p.cameras = [camHUD];
				p.finishThing = function()
				{
					endDialogueShowing = false;
					endDialogueDone = true;
					endSong();
				};
				add(p);
				return;
			}
		}
		endDialogueDone = true;
		// Cutscene after the song (cutsceneEnd.json): after the end dialogue, same rules
		if (!endCutsceneDone && dialogueAllowed())
		{
			endCutsceneDone = true;
			var cut = cutscenes.CutsceneData.forSong(songFolder(), true);
			if (cut != null)
			{
				for (t in voiceTracks)
					t.snd.pause();
				camZooming = false;
				playCutscene(cut, endSong);
				return;
			}
		}
		if (cutscenePlaying)
			return;
		if (resultsShown)
			return;
		resultsShown = true;
		var data = resultsData();
		if (isStoryMode)
		{
			// Week totals so far (shown on the last song's results)
			if (campaignStats == null)
				campaignStats = {score: 0, misses: 0, sicks: 0, goods: 0, bads: 0, shits: 0, notesPlayed: 0, notesHitValue: 0.0, songs: 0, unsaved: false};
			var w:Dynamic = campaignStats;
			w.score += songScore;
			w.misses += misses;
			w.sicks += sicks;
			w.goods += goods;
			w.bads += bads;
			w.shits += shits;
			w.notesPlayed += notesPlayed;
			w.notesHitValue += notesHitValue;
			w.songs += 1;
			if (data.unsaved.length > 0)
				w.unsaved = true;
			if (storyPlaylist.length <= 1)
				data.week = w;
		}
		persistentUpdate = false;
		persistentDraw = true;
		paused = true;
		openSubState(new ResultsSubState(data, finishSong, function():Void
		{
			// Play again: same song, same settings (a week keeps its totals without this attempt)
			if (isStoryMode && campaignStats != null)
			{
				var w:Dynamic = campaignStats;
				w.score -= songScore;
				w.misses -= misses;
				w.sicks -= sicks;
				w.goods -= goods;
				w.bads -= bads;
				w.shits -= shits;
				w.notesPlayed -= notesPlayed;
				w.notesHitValue -= notesHitValue;
				w.songs -= 1;
			}
			FlxG.resetState();
		}));
	}

	var resultsShown:Bool = false;

	/** Why this song's score is not saved (empty = it is saved). **/
	function unsavedReasons():Array<String>
	{
		var r:Array<String> = [];
		if (usedPractice)
			r.push("Practice Mode");
		if (usedBotplay || botPlay)
			r.push("Botplay");
		if (usedJump)
			r.push("jumped to a time");
		return r;
	}

	function resultsData():Dynamic
	{
		var pct = notesPlayed == 0 ? 0.0 : notesHitValue / notesPlayed;
		return {
			song: SONG.song,
			difficulty: difficultyName != null ? difficultyName : ["Easy", "Normal", "Hard"][Std.int(Math.max(0, Math.min(2, storyDifficulty)))],
			score: songScore,
			accuracy: pct,
			misses: misses,
			sicks: sicks,
			goods: goods,
			bads: bads,
			shits: shits,
			maxCombo: maxCombo,
			notesPlayed: notesPlayed,
			hits: hitLog,
			length: FlxG.sound.music != null ? FlxG.sound.music.length : 0,
			safeZone: Conductor.safeZoneOffset,
			unsaved: unsavedReasons(),
			changers: options.Settings.changersText(),
			story: isStoryMode,
			week: null,
			types: [
				for (k in typesInSong.keys())
					{
						name: k,
						kind: NoteTypes.kindOf(NoteTypes.get(k)),
						hit: typeStats.exists(k) ? typeStats.get(k)[0] : 0,
						missed: typeStats.exists(k) ? typeStats.get(k)[1] : 0
					}
			]
		};
	}

	/** After the results screen: save the score (unless not allowed) and go on (next song / menu). **/
	function finishSong():Void
	{
		var saveOk = unsavedReasons().length == 0;
		if (SONG.validScore && saveOk)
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

				if (SONG.validScore && (campaignStats == null || campaignStats.unsaved != true))
				{
					NGio.unlockMedal(60961);
					Highscore.saveWeekScoreNamed(storyWeekFile, campaignScore, difficultyName != null ? difficultyName : "Normal");
					// beating a week unlocks the weeks that need it (weekBefore)
					WeekData.markDone(storyWeekFile);
				}
				campaignStats = null;
			}
			else
			{
				var nextDiff = difficultyName != null ? difficultyName : ["Easy", "Normal", "Hard"][Std.int(Math.max(0, Math.min(2, storyDifficulty)))];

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

				PlayState.SONG = Song.loadFromJson(WeekData.chartName(PlayState.storyPlaylist[0], nextDiff), Paths.formatSong(PlayState.storyPlaylist[0]));
				FlxG.sound.music.stop();

				LoadingState.go();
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
	function typeSplashAt(lane:Int, t:NoteTypeData):Void
	{
		if (!options.Settings.splashesOn())
			return;
		switch (t.splash.mode)
		{
			case "none":
			case "hurt":
				spawnSplash(playerStrums, lane, true);
			case "recolor":
				spawnSplash(playerStrums, lane, false, null, NoteTypes.colorOf(t.splash.color));
			case "image":
				spawnSplash(playerStrums, lane, false, t.splash.image);
			default:
				spawnSplash(playerStrums, lane, false, boyfriend.noteSplash);
		}
	}

	function spawnSplash(strums:FlxTypedGroup<StrumNote>, lane:Int, hurt:Bool, ?skin:String, ?color:Null<FlxColor>):Void
	{
		var strum = strums.members[lane];
		if (strum == null || options.Settings.lowEnd)
			return;
		var splash = grpNoteSplashes.recycle(NoteSplash);
		var k = strum.keys;
		splash.setup(strum, NoteLayout.splashColor(k, lane), hurt, skin, NoteLayout.scale(k) / 0.7, color != null ? color : NoteArt.shownColor(k, lane));
		grpNoteSplashes.add(splash);
	}

	private function popUpScore(strumtime:Float, ?lane:Int = -1, ?noteType:NoteTypeData):Void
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
		hitLog.push([strumtime, strumtime - Conductor.songPosition, ["sick", "good", "bad", "shit"].indexOf(daRating)]);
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

		if (noteType != null && noteType.splash != null && noteType.splash.mode != null && noteType.splash.mode != "normal")
		{
			if (daRating == 'sick' && lane >= 0)
				typeSplashAt(lane, noteType);
		}
		else if (daRating == 'sick' && lane >= 0 && options.Settings.splashesOn() && boyfriend.noteSplash != "none")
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
		var ratingP = hud.HudLayout.piece(hudLayout, "rating");
		var comboP = hud.HudLayout.piece(hudLayout, "combo");
		rating.screenCenter();
		rating.x = coolText.x - 40 + hud.HudLayout.num(ratingP.x, 0);
		rating.y -= 60 - hud.HudLayout.dy(ratingP);
		rating.visible = hud.HudLayout.shown(ratingP);
		rating.alpha = hud.HudLayout.num(ratingP.alpha, 1);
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
			rating.setGraphicSize(Std.int(rating.width * 0.7 * hud.HudLayout.num(ratingP.scale, 1)));
			rating.antialiasing = true;
			comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.7));
			comboSpr.antialiasing = true;
		}
		else
		{
			rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.7 * hud.HudLayout.num(ratingP.scale, 1)));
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
			var cs = hud.HudLayout.num(comboP.scale, 1);
			numScore.x = coolText.x + (43 * daLoop * cs) - 90 + hud.HudLayout.num(comboP.x, 0);
			numScore.y += 80 + hud.HudLayout.dy(comboP);
			numScore.alpha = hud.HudLayout.num(comboP.alpha, 1);

			if (!isPixelStage)
			{
				numScore.antialiasing = true;
				numScore.setGraphicSize(Std.int(numScore.width * 0.5 * cs));
			}
			else
			{
				numScore.setGraphicSize(Std.int(numScore.width * daPixelZoom * cs));
			}
			numScore.updateHitbox();

			numScore.acceleration.y = FlxG.random.int(200, 300);
			numScore.velocity.y -= FlxG.random.int(140, 160);
			numScore.velocity.x = FlxG.random.float(-5, 5);

			if ((combo >= 10 || combo == 0) && hud.HudLayout.shown(comboP))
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
			if (daNote.mustPress && !daNote.wasGoodHit && daNote.strumTime <= Conductor.songPosition
				&& NoteTypes.kindOf(daNote.typeData) != "avoid")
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
	/** Place and style the HUD pieces from the layout (positions are offsets from the normal places). **/
	function applyHudLayout():Void
	{
		var L = hud.HudLayout;
		var hp = L.piece(hudLayout, "healthBar");
		for (o in [healthBarBG, healthBar, iconP1, iconP2])
		{
			o.visible = L.shown(hp);
			o.alpha = L.num(hp.alpha, 1);
		}
		function styleText(t:FlxText, name:String, baseSize:Int):Void
		{
			var p = L.piece(hudLayout, name);
			t.x += L.num(p.x, 0);
			t.y += L.dy(p);
			t.size = Std.int(Math.max(6, baseSize * L.num(p.scale, 1)));
			if (p.color != null && p.color != "")
				t.color = NoteTypes.colorOf(p.color, t.color);
			t.alpha = L.num(p.alpha, 1);
			t.visible = t.visible && L.shown(p);
		}
		styleText(scoreTxt, "score", 20);
		styleText(judgeTxt, "judge", 20);
		styleText(modeTxt, "mode", 22);
		// time bar: the bar, its back and the text move together; size = bar length and text size
		var tp = L.piece(hudLayout, "time");
		var ts = L.num(tp.scale, 1);
		if (ts != 1)
		{
			timeBarBG.setGraphicSize(Std.int(408 * ts), 22);
			timeBarBG.updateHitbox();
			timeBarBG.screenCenter(X);
			timeBar.setGraphicSize(Std.int(400 * ts), 14);
			timeBar.updateHitbox();
			timeBar.x = timeBarBG.x + 4 * ts;
			timeTxt.size = Std.int(Math.max(6, 24 * ts));
		}
		for (o in [timeBarBG, timeBar])
		{
			o.x += L.num(tp.x, 0);
			o.y += L.dy(tp);
		}
		timeTxt.x += L.num(tp.x, 0);
		timeTxt.y += L.dy(tp);
		if (tp.color != null && tp.color != "")
			timeTxt.color = NoteTypes.colorOf(tp.color, timeTxt.color);
		var timeOn = L.shown(tp) && hudLayout.timeMode != "hidden";
		for (o in [timeBarBG, timeBar, timeTxt])
			o.visible = timeOn;
		for (w in L.warnings)
			hudWarn(w);
	}

	function hudText():String
	{
		if (notesPlayed == 0)
			return hud.HudLayout.scoreLine(hudLayout, songScore, misses, "?", "", "");
		var pct = notesHitValue / notesPlayed;
		var shown = Math.floor(pct * 10000) / 100;
		var name = if (pct >= 1) "Perfect!!" else if (pct < 0.2) "You Suck!" else if (pct < 0.4) "Shit" else if (pct < 0.5) "Bad" else if (pct < 0.6)
			"Bruh" else if (pct < 0.69) "Meh" else if (pct < 0.7) "Nice" else if (pct < 0.8) "Good" else if (pct < 0.9) "Great" else "Sick!";
		var fc = if (misses == 0) (bads > 0 || shits > 0 ? "FC" : (goods > 0 ? "GFC" : "SFC")) else if (misses < 10) "SDCB" else "Clear";
		return hud.HudLayout.scoreLine(hudLayout, songScore, misses, shown + "%", name, fc);
	}

	function noteMiss(direction:Int = 1):Void
	{
		if (!boyfriend.stunned)
		{
			addHealth(-0.04);
			instakillCheck();
			misses++;
			notesPlayed++;
			hitLog.push([Conductor.songPosition, Math.NaN, -1]);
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
		if (note.wasGoodHit)
			return;
		var t = note.typeData;
		var fx:NoteTypeEffect = t != null ? t.hit : null;
		var counts = fx == null || fx.counts != false;
		note.wasGoodHit = true;
		if (editorTest && !note.isSustainNote)
			chart.PlaytestResults.record(note.strumTime, 0, note.noteData, counts ? note.strumTime - Conductor.songPosition : Math.NaN);
		if (!note.isSustainNote)
		{
			if (counts)
			{
				DevTools.hits.push(Conductor.songPosition - note.strumTime);
				popUpScore(note.strumTime, note.noteData, t);
				combo += 1;
				if (combo > maxCombo)
					maxCombo = combo;
			}
			else
			{
				if (NoteTypes.kindOf(t) == "avoid")
					combo = 0;
				typeSplash(note, t);
			}
			countType(note, true);
		}

		if (fx != null && fx.health != null)
			addHealth(fx.health / 50 / (note.isSustainNote ? 4 : 1));
		else if (!note.isSustainNote)
			addHealth(0.023);
		else
			addHealth(0.004);
		if (fx != null && fx.score != null && !note.isSustainNote)
			songScore += fx.score;

		var who:Character = boyfriend;
		singNote(note, who, fx, "");
		boyfriend.holdTimer = 0;
		if (fx != null && !note.isSustainNote)
			typeEffects(note, fx, true);

		var hitStrum = playerStrums.members[note.noteData];
		if (hitStrum != null && NoteTypes.kindOf(t) != "avoid")
			hitStrum.playAnim('confirm', true);

		setVoice(true, NoteTypes.kindOf(t) != "avoid");

		if (!note.isSustainNote)
		{
			note.kill();
			notes.remove(note, true);
			note.destroy();
		}
	}

	/** Note types that appear in this song (for the results screen). **/
	var typesInSong:Map<String, Bool> = new Map();
	/** Per type: [hit, missed]. **/
	public var typeStats:Map<String, Array<Int>> = new Map();

	function countType(note:Note, hit:Bool):Void
	{
		if (note.typeData == null || note.isSustainNote || !note.mustPress)
			return;
		var st = typeStats.get(note.noteType);
		if (st == null)
			typeStats.set(note.noteType, st = [0, 0]);
		st[hit ? 0 : 1]++;
	}

	/** Play the animation a note asks for (hit effect "anim" / "who"), or the normal sing pose. **/
	function singNote(note:Note, singer:Character, fx:NoteTypeEffect, altAnim:String):Void
	{
		var anim = fx != null && fx.anim != null ? fx.anim : "normal";
		var targets:Array<Character> = [singer];
		if (fx != null && fx.who == "gf")
			targets = [gf];
		else if (fx != null && fx.who == "both")
			targets = [singer, gf];
		else if (fx != null && fx.who != null && fx.who != "")
		{
			// a note marked for an extra character (Add Character): only that one sings it
			var ex = scene.extras.character(fx.who);
			if (ex != null)
				targets = [ex];
		}
		if (fx == null || fx.who == null || fx.who == "")
		{
			// extra characters that sing along with their side
			var side = singer == boyfriend ? 1 : (singer == gf ? 2 : 0);
			for (e in scene.extras.extras)
				if (e.side == side && e.sing == "along")
					targets.push(e.ch);
		}
		for (c in targets)
		{
			if (c == null)
				continue;
			var sing = NoteLayout.singAnim(note.keys, note.noteData);
			switch (anim)
			{
				case "none":
				case "hey":
					c.playAnim(c == gf ? 'cheer' : 'hey', true);
				case "miss":
					if (c.animation.getByName(sing + 'miss') != null)
						c.playAnim(sing + 'miss', true);
				case "custom":
					if (fx.animName != null && c.animation.getByName(fx.animName) != null)
						c.playAnim(fx.animName, true);
				default:
					var suffix = anim == "alt" ? "-alt" : altAnim;
					if (suffix != "" && c.animation.getByName(sing + suffix) != null)
						sing += suffix;
					c.playAnim(sing, true);
			}
			c.holdTimer = 0;
		}
	}

	/** Sound, shake, flash, event and game over of a note type's hit or miss. **/
	function typeEffects(note:Note, fx:NoteTypeEffect, hit:Bool):Void
	{
		if (fx.sound != null && fx.sound != "" && Paths.exists('sounds/' + fx.sound + '.ogg'))
			FlxG.sound.play(Paths.sound(fx.sound), fx.volume != null ? fx.volume : 1);
		if (!hit && fx.anim != null)
			singNote(note, boyfriend, fx, "");
		if (fx.shake != null && fx.shake > 0 && !options.Settings.lowEnd)
		{
			camGame.shake(fx.shake, 0.25);
			camHUD.shake(fx.shake * 0.5, 0.25);
		}
		if (fx.flash != null && fx.flash != "")
			camHUD.flash(NoteTypes.colorOf(fx.flash), 0.35, null, true);
		if (fx.event != null && fx.event != "")
			runEvent(fx.event, fx.value1 != null ? fx.value1 : "", fx.value2 != null ? fx.value2 : "");
		if (fx.gameOver == true)
			health = -1;
	}

	/** Splash for a note type whose hit doesn't show a rating. **/
	function typeSplash(note:Note, t:NoteTypeData):Void
	{
		if (t == null || t.splash == null || t.splash.mode == null || t.splash.mode == "normal")
		{
			if (options.Settings.splashesOn() && boyfriend.noteSplash != "none")
				spawnSplash(playerStrums, note.noteData, false, boyfriend.noteSplash);
		}
		else
			typeSplashAt(note.noteData, t);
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


		}
		// FlxG.log.add('change bpm' + SONG.notes[curSectionIndex()].changeBPM);
		wiggleShit.update(Conductor.crochet);

		// HARDCODING FOR MILF ZOOMS!
		if (curSong.toLowerCase() == 'milf' && curBeat >= 168 && curBeat < 200 && camZooming && options.Settings.zoomsOn() && FlxG.camera.zoom < 1.35)
		{
			FlxG.camera.zoom += 0.015;
			camHUD.zoom += 0.03;
		}

		scene.beatZoom(curBeat);

		iconBop.beat(curBeat);
		iconBop.apply(iconP1);
		iconBop.apply(iconP2);

		// Characters' beat (Dad doesn't interrupt his own notes)
		var sec = SONG.notes[curSectionIndex()];
		scene.beatDance(curBeat, sec != null && sec.mustHitSection);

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
