package scene;

import Song.SwagSong;
import chart.CameraSettings;
import chart.CameraSettings.CameraSide;
import chart.ChartData.ChartEvent;
import effects.DaveEffects;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.addons.effects.FlxTrail;
import flixel.group.FlxGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import triggers.TriggerSystem;

using StringTools;

/**
	The song's world: stage, characters, camera, triggers and the visual chart events.

	Shared by the real game (PlayState) and the chart editor's live preview, so the preview
	shows exactly what the game does: same stage building, same camera rules, same triggers.
	Gameplay itself (notes, input, HUD, audio, dialogue, the base game's stage gimmicks) stays
	in PlayState.

	Camera focus:
	- Charts with "Character Camera" triggers: each trigger moves the camera to its character
	  with its own settings (time, curve, zoom, offset). Every trigger stands alone.
	- Older charts: the camera follows each section's "Must hit" like the original game.
**/
class SongScene extends FlxTypedGroup<FlxBasic>
{
	public static var CHAR_CAMERA:String = "Character Camera";
	public static var POSITION_SWAP:String = "Position Swap";
	public static var BEAT_ZOOM:String = "Beat Zoom";

	public var song:SwagSong;
	public var cam:FlxCamera;
	public var hudCam:FlxCamera;

	public var curStage:String;
	public var isPixelStage:Bool = false;
	public var gf:Character;
	public var dad:Character;
	public var boyfriend:Boyfriend;
	public var stageObjects:Map<String, stages.StageSprite> = new Map();
	public var bfCamOffset:Array<Float> = [0, 0];
	public var dadCamOffset:Array<Float> = [0, 0];
	public var gfCamOffset:Array<Float> = [0, 0];
	/** Camera zoom when looking at Boyfriend / the opponent / Girlfriend (stage file; default = stage zoom). **/
	public var charZooms:Array<Float> = [1.05, 1.05, 1.05];
	/** Trigger groups of the characters ("gf" / "dad" / "boyfriend"), from the stage file. **/
	public var charGroups:Map<String, Array<String>> = new Map();
	/** Where the camera starts (between the characters, like the original game). **/
	public var startCamPos:FlxPoint;

	// ---- Camera
	public var camFollow:FlxObject;
	public var camMover:FlxObject;
	public var defaultCamZoom:Float = 1.05;
	public var stageZoom:Float = 1.05;
	public var camZooming:Bool = false;
	public var camForced:Bool = false;
	/** -1 none yet, 0 Boyfriend, 1 opponent, 2 Girlfriend **/
	public var camTarget:Int = -1;
	/** Song-wide settings of older charts (SylenEngine 2026-11-28 build). Not used with Character Camera triggers. **/
	public var camSettings:CameraSettings;
	/** The chart has Character Camera triggers: they decide where the camera looks. **/
	public var useCharTriggers:Bool = false;
	/** The settings of the trigger (or song-wide side) the camera is using now. **/
	public var activeCam:CameraSide = new CameraSide();

	// ---- Position Swap (Phase 3.3)
	/** Boyfriend and the opponent are in each other's places. **/
	public var charsSwapped:Bool = false;
	/** The note lanes are on each other's sides. **/
	public var notesSwapped:Bool = false;
	/** The health bar and icons are (heading to) swapped: every Position Swap switches them, sliding over its time. **/
	public var hudSwapped:Bool = false;
	var hudFrom:Float = 0;
	var hudStart:Float = 0;
	var hudDur:Float = 0;
	var hudEase:Float->Float = null;
	/** Lanes can swap (not in middlescroll, where your lanes stay in the middle). **/
	public var allowNoteSwap:Bool = true;

	/** The character the camera is on, and where it was: the camera follows it when it moves. **/
	var focusChar:Character = null;
	var focusCharX:Float = 0;
	var focusCharY:Float = 0;

	var camBase:FlxPoint = new FlxPoint();
	var camBaseSet:Bool = false;
	public var camMoving:Bool = false;
	var camMoveT:Float = 0;
	var camMoveDur:Float = 0;
	var camMoveEase:Float->Float;
	var camMoveFrom:FlxPoint = new FlxPoint();
	var zoomFrom:Float = 1;
	var zoomTo:Float = 1;
	var zoomOverride:Bool = false;
	var zoomTween:FlxTween;

	// ---- Beat zoom ("Beat Zoom" event; defaults = the original game)
	public var bzOn:Bool = true;
	/** The chart makes its own beat bumps (repeating Scale Group on camera / hud). **/
	public var customBumps:Bool = false;
	public var bzGame:Float = 0.015;
	public var bzHud:Float = 0.03;
	public var bzEvery:Int = 4;
	public var bzSpeed:Float = 1;

	public var triggers:TriggerSystem = new TriggerSystem();
	/** Dave & Bambi background effects (stage file + Stage Effect triggers). **/
	public var effects:DaveEffects;
	public var gfSpeed:Int = 1;
	/** Song time (ms) for triggers; set by the owner every frame. **/
	public var songTime:Float = 0;

	/** Called when the camera switches character (PlayState: Tutorial zooms, Mom's vocals). **/
	public var onFocus:Bool->Void;

	/**
		The chart editor's preview draws the game camera small: every zoom the scene uses is
		multiplied by this on the real camera (1 in the game).
	**/
	public var viewScale:Float = 1;

	/** The newer triggers (flash, bars, float, subtitles, extra characters, the "camera" group). **/
	public var extras:SceneExtras;

	var camZoom(get, set):Float;
	var zoomBase:Float = 1;
	var zoomApplied:Float = -1;
	var zoomMulApplied:Float = 1;

	/** The camera's zoom without the "camera" group's size change (someone else changing cam.zoom is taken in). **/
	function get_camZoom():Float
	{
		if (cam.zoom != zoomApplied)
			zoomBase = cam.zoom / (viewScale * zoomMulApplied);
		return zoomBase;
	}

	function set_camZoom(v:Float):Float
	{
		zoomBase = v;
		applyZoom();
		return v;
	}

	function applyZoom():Void
	{
		zoomMulApplied = extras != null ? extras.zoomMul() : 1;
		cam.zoom = zoomApplied = zoomBase * viewScale * zoomMulApplied;
	}

	/** Lean toward the note being sung (Options). The preview passes its own value. **/
	public var cameraOnNote:Bool = true;
	public var zoomsAllowed:Bool = true;
	public var flashingLights:Bool = true;

	/**
		Build the stage and characters for a song. `events` = the chart's events (to know if it
		uses Character Camera triggers). `inStory` keeps the original Tutorial camera opening.
	**/
	public function new(song:SwagSong, cam:FlxCamera, ?hudCam:FlxCamera, ?events:Array<ChartEvent>, inStory:Bool = false)
	{
		super();
		this.song = song;
		this.cam = cam;
		this.hudCam = hudCam;
		camSettings = CameraSettings.fromJson(song.camera);
		if (events != null)
			for (e in events)
			{
				if (e.name == CHAR_CAMERA)
					useCharTriggers = true;
				// Beat bumps made with repeating Scale Group triggers replace the built-in ones
				if (e.name == "Scale Group" && e.value2 != null && e.value2.indexOf("every") >= 0)
				{
					var who = e.value1 == null ? "" : e.value1.toLowerCase();
					if (who.indexOf("camera") >= 0 || who.indexOf("hud") >= 0)
						customBumps = true;
				}
			}
		if (customBumps)
			bzOn = false;

		// ---- Stage: stages/<name>.json (Psych Engine format), chosen by the chart or the song ----
		curStage = (song.stage != null && song.stage != '') ? song.stage : stages.StageData.vanillaSongStage(song.song);
		var stageFile = stages.StageData.getFile(curStage);
		defaultCamZoom = stageZoom = stageFile.defaultZoom;
		isPixelStage = stageFile.isPixelStage == true;
		stageSpots = stageFile.extra_spots;
		if (stageFile.camera_boyfriend != null)
			bfCamOffset = stageFile.camera_boyfriend;
		if (stageFile.camera_opponent != null)
			dadCamOffset = stageFile.camera_opponent;
		if (stageFile.camera_girlfriend != null)
			gfCamOffset = stageFile.camera_girlfriend;
		charZooms = [for (t in 0...3) stages.StageData.charZoom(stageFile, t)];

		// Girlfriend: the chart's choice, otherwise the stage's usual one
		var gfVersion:String = song.gfVersion;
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

		dad = new Character(0, 0, song.player2);
		startCharacterPos(dad, stageFile.opponent[0], stageFile.opponent[1]);
		if (dad.curCharacter.startsWith('gf'))
		{
			// Girlfriend as the opponent (Tutorial): she takes her own spot
			startCharacterPos(dad, stageFile.girlfriend[0], stageFile.girlfriend[1]);
			gf.visible = false;
		}

		startCamPos = cameraPoint(2, gf, gfCamOffset);
		if (dad.curCharacter.startsWith('gf') && inStory)
			startCamPos.x += 600;

		boyfriend = new Boyfriend(0, 0, song.player1);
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
		effects = new DaveEffects(options.Settings.lowEnd);
		var charFx:Map<String, Dynamic> = new Map();
		stageObjects = stages.StageData.buildObjects(stageFile.objects, function(o) add(o), placeChar, charGroups, function(spr, name, data)
		{
			if (spr != null)
				effects.setFromData(spr, data);
			else
				charFx.set(name, data);
		});
		for (slot in charFx.keys())
			effects.setFromData(slot == "gf" ? gf : (slot == "dad" ? dad : boyfriend), charFx.get(slot));
		for (c in ['gf', 'dad', 'boyfriend'])
			placeChar(c);

		camFollow = new FlxObject(0, 0, 1, 1);
		camFollow.setPosition(startCamPos.x, startCamPos.y);
		add(camFollow);
		camMover = new FlxObject(0, 0, 1, 1);
		add(camMover);
		extras = new SceneExtras(this);
		var cover:Dynamic = Reflect.field(song, "startCover");
		if (cover != null)
			extras.startCover(Std.string(cover));
	}

	/** Point the camera at its start position and start following. **/
	public function startCamera(?follow:FlxObject):Void
	{
		if (follow != null)
			camFollow = follow;
		cam.follow(camFollow, LOCKON, 0.04);
		camZoom = defaultCamZoom;
		cam.focusOn(camFollow.getPosition());
		setupTriggers();
	}

	function startCharacterPos(char:Character, x:Float, y:Float):Void
	{
		char.setPosition(x + char.positionArray[0], y + char.positionArray[1]);
	}

	// =====================================================================
	// Camera
	// =====================================================================

	/** Older charts: the section's Must hit picks who the camera looks at. **/
	public function sectionFocus(mustHit:Bool):Void
	{
		if (useCharTriggers || camForced)
			return;
		var want = mustHit ? 0 : 1;
		if (camTarget != want)
			focus(!mustHit, camSettings != null ? (mustHit ? camSettings.bf : camSettings.dad) : null, false);
	}

	/**
		Move the camera to a character. `cs` = the settings to use (a Character Camera trigger's own,
		or null for the original behaviour). `instant` = jump there (preview scrubbing, mid-song starts).
	**/
	public inline function focus(opponent:Bool, ?cs:CameraSide, instant:Bool = false):Void
		focusOn(opponent ? 1 : 0, cs, instant);

	/** Move the camera to 0 Boyfriend, 1 the opponent or 2 Girlfriend (see focus). **/
	public function focusOn(target:Int, ?cs:CameraSide, instant:Bool = false):Void
	{
		camTarget = target;
		activeCam = cs != null ? cs : new CameraSide();
		var ch:Character = target == 0 ? boyfriend : (target == 1 ? dad : gf);
		focusChar = ch;
		focusCharX = ch.x;
		focusCharY = ch.y;
		var p = cameraPoint(target, ch, target == 0 ? bfCamOffset : (target == 1 ? dadCamOffset : gfCamOffset));
		camFollow.setPosition(p.x, p.y);
		p.put();
		applyCamera(activeCam, instant);
		if (onFocus != null && !instant && target < 2)
			onFocus(target == 1);
	}

	/**
		Where the camera looks for a character (before a trigger's own offset): the original game's
		spots plus the stage's camera offsets. Shared with the stage editor's camera markers.
		target: 0 Boyfriend, 1 opponent, 2 Girlfriend.
	**/
	public static function cameraPoint(target:Int, ch:Character, off:Array<Float>):FlxPoint
	{
		var ox = off != null && off.length > 0 ? off[0] : 0.0, oy = off != null && off.length > 1 ? off[1] : 0.0;
		switch (target)
		{
			case 0:
				var m = ch.getMidpoint();
				var p = FlxPoint.get(m.x - 100 - ch.cameraPosition[0] + ox, m.y - 100 + ch.cameraPosition[1] + oy);
				m.put();
				return p;
			case 1:
				var m = ch.getMidpoint();
				var p = FlxPoint.get(m.x + 150 + ch.cameraPosition[0] + ox, m.y - 100 + ch.cameraPosition[1] + oy);
				m.put();
				return p;
			default:
				var m = ch.getGraphicMidpoint();
				var p = FlxPoint.get(m.x + ch.cameraPosition[0] + ox, m.y + ch.cameraPosition[1] + oy);
				m.put();
				return p;
		}
	}

	// ---- Cutscenes take the camera over (cutscenes.CutscenePlayer) ----
	public var cutsceneCam(default, null):Bool = false;

	/** Look at (x, y) at this zoom right now (a cutscene drives these every frame while it moves the camera). **/
	public function cutsceneLook(x:Float, y:Float, zoom:Float):Void
	{
		if (!cutsceneCam)
		{
			cutsceneCam = true;
			camMoving = false;
			camForced = true;
			cam.follow(camMover, LOCKON, 1);
		}
		camMover.setPosition(x, y);
		cam.focusOn(camMover.getPosition());
		camZoom = zoom;
	}

	/** Where the camera looks now, and its zoom (game units). **/
	public function cameraNow():Array<Float>
		return [cam.scroll.x + cam.width / 2, cam.scroll.y + cam.height / 2, camZoom];

	/** Give the camera back to the song after a cutscene. **/
	public function endCutsceneCamera(instant:Bool = false):Void
	{
		if (!cutsceneCam)
			return;
		cutsceneCam = false;
		camForced = false;
		defaultCamZoom = stageZoom;
		cam.follow(camFollow, LOCKON, 0.04);
		if (camTarget >= 0)
			focusOn(camTarget, activeCam, instant);
	}

	/** A character, a stage object, or null. **/
	public function findTarget(name:String):flixel.FlxSprite
	{
		if (name == null)
			return null;
		switch (name.trim().toLowerCase())
		{
			case "bf" | "boyfriend" | "player":
				return boyfriend;
			case "gf" | "girlfriend":
				return gf;
			case "dad" | "opponent":
				return dad;
		}
		return stageObjects.get(name.trim());
	}

	/** Re-aim at the current character with its current settings (after a character moves, etc.). **/
	public inline function refocus():Void
		if (camTarget >= 0)
			focusOn(camTarget, activeCam, false);

	function applyCamera(cs:CameraSide, instant:Bool):Void
	{
		camFollow.x += cs.x;
		camFollow.y += cs.y;
		camBase.set(camFollow.x, camFollow.y);
		camBaseSet = true;

		// A trigger's own zoom, otherwise the stage's zoom for this character (= the stage zoom unless set)
		var wantZoom = cs.zoom >= 0 ? cs.zoom : (camTarget >= 0 && camTarget < 3 ? charZooms[camTarget] : stageZoom);
		zoomOverride = wantZoom != stageZoom || defaultCamZoom != stageZoom;
		defaultCamZoom = wantZoom;

		if (instant)
		{
			stopCameraMove();
			cam.focusOn(camFollow.getPosition());
			camZoom = wantZoom;
			return;
		}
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
			cam.focusOn(camFollow.getPosition());
			camZoom = wantZoom;
			return;
		}
		startMove(dur, CameraSide.easeFn(cs.ease), wantZoom);
	}

	function startMove(secs:Float, ease:Float->Float, toZoom:Float):Void
	{
		camMoveFrom.set(cam.scroll.x + cam.width / 2, cam.scroll.y + cam.height / 2);
		camMover.setPosition(camMoveFrom.x, camMoveFrom.y);
		camMoveT = 0;
		camMoveDur = secs;
		camMoveEase = ease;
		zoomFrom = camZoom;
		zoomTo = toZoom;
		camMoving = true;
		cam.follow(camMover, LOCKON, 1);
	}

	public function stopCameraMove():Void
	{
		camMoving = false;
		cam.follow(camFollow, LOCKON, 0.04);
	}

	/** Every frame: custom moves, leaning toward notes, zoom easing back after beat zooms. **/
	public function updateCamera(elapsed:Float):Void
	{
		updateCameraInner(elapsed);
		if (extras != null)
		{
			camZoom; // take in outside changes
			applyZoom();
			extras.applyCamera();
		}
	}

	function updateCameraInner(elapsed:Float):Void
	{
		if (cutsceneCam)
			return;
		// A character the camera is on moved (Position Swap, Move Group…): the camera spot moves with it
		if (focusChar != null)
		{
			var dx = focusChar.x - focusCharX, dy = focusChar.y - focusCharY;
			focusCharX = focusChar.x;
			focusCharY = focusChar.y;
			if (camBaseSet && (dx != 0 || dy != 0))
				camBase.add(dx, dy);
		}
		if (camBaseSet && !camForced)
		{
			var lx = 0.0, ly = 0.0;
			if (cameraOnNote && camTarget >= 0)
			{
				var ch:Character = camTarget == 0 ? boyfriend : (camTarget == 1 ? dad : gf);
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
			camZoom = zoomFrom + (zoomTo - zoomFrom) * e;
			if (p >= 1)
				stopCameraMove();
		}
		else if (camZooming)
		{
			// After a beat zoom, ease back (speed from the Beat Zoom event; 1 = original)
			var k = Math.pow(0.95, bzSpeed * elapsed * 60);
			camZoom = FlxMath.lerp(defaultCamZoom, camZoom, k);
			if (hudCam != null)
				hudCam.zoom = FlxMath.lerp(1, hudCam.zoom, k);
		}
		else if (zoomOverride)
			camZoom = FlxMath.lerp(defaultCamZoom, camZoom, Math.pow(0.95, elapsed * 60));
	}

	/** Beat zoom bump (the original every-4-beats zoom, changeable with Beat Zoom events). **/
	public function beatZoom(beat:Int):Void
	{
		if (!bzOn || !camZooming || !zoomsAllowed || camMoving || camZoom >= 1.35)
			return;
		if (bzEvery < 1 || beat % bzEvery != 0)
			return;
		camZoom += bzGame;
		if (hudCam != null)
			hudCam.zoom += bzHud;
	}

	/** Characters' beat: GF bops, the opponent dances in the player's sections, BF idles. **/
	public function beatDance(beat:Int, sectionMustHit:Bool):Void
	{
		if (sectionMustHit)
			dad.dance();
		if (beat % gfSpeed == 0)
			gf.dance();
		if (boyfriend.animation.curAnim != null && !boyfriend.animation.curAnim.name.startsWith("sing"))
			boyfriend.playAnim('idle');
		extras.danceExtras(beat);
	}

	// =====================================================================
	// Triggers and visual events
	// =====================================================================

	function setupTriggers():Void
	{
		triggers.addSprite("bf", boyfriend);
		triggers.addSprite("boyfriend", boyfriend);
		triggers.addSprite("dad", dad);
		triggers.addSprite("opponent", dad);
		triggers.addSprite("gf", gf);
		triggers.addSprite("girlfriend", gf);
		if (hudCam != null)
			triggers.addCamera("hud", hudCam);
		for (name in stageObjects.keys())
		{
			var o = stageObjects.get(name);
			triggers.addSprite("stage", o);
			if (!name.startsWith("_object"))
				triggers.addSprite(name, o);
			for (g in o.groups)
				triggers.addSprite(g, o);
		}
		for (slot in charGroups.keys())
			for (g in charGroups.get(slot))
				triggers.addSprite(g, slot == "gf" ? gf : (slot == "dad" ? dad : boyfriend));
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
				if (zoomTween != null)
					zoomTween.cancel();
				if (secs <= 0)
					camZoom = z;
				else
					zoomTween = FlxTween.num(camZoom, z, secs, {ease: ease}, function(v) camZoom = v);
			case "move":
				camForced = true;
				camFollow.setPosition(n("x", camFollow.x), n("y", camFollow.y));
				if (secs <= 0)
				{
					stopCameraMove();
					cam.focusOn(camFollow.getPosition());
				}
				else
					startMove(secs, ease, camZoom);
			case "shake":
				cam.shake(n("shake", 0.02), secs > 0 ? secs : 0.3);
			case "flash":
				if (flashingLights)
					cam.flash(FlxColor.fromString("#" + (p.exists("color") ? p.get("color") : "FFFFFF")), secs > 0 ? secs : 0.5);
			case "reset":
				camForced = false;
				zoomOverride = false;
				defaultCamZoom = stageZoom;
				refocus();
		}
	}

	public function eventTarget(v:String, ?fallback:Character):Character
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

	/** Is this one of the scene's events (the rest are gameplay or Psych-only events)? **/
	public static function handles(name:String):Bool
		return TriggerSystem.isTrigger(name) || [
			"Hey!", "Set GF Speed", "Add Camera Zoom", "Play Animation", "Camera Follow Pos", "Screen Shake", "Camera Settings", CHAR_CAMERA, BEAT_ZOOM,
			POSITION_SWAP, "Stage Effect", "Screen Flash", "Cinematic Bars", "Character Float", "Subtitles", "Add Character", "Remove Character", "Shader"
		].indexOf(name) >= 0;

	/**
		Run a visual event. `instant` = we are catching up to a point in the song (mid-song start,
		preview scrubbing): lasting changes are applied at once, one-off effects are skipped.
	**/
	public function runEvent(name:String, v1:String, v2:String, time:Float, instant:Bool = false):Void
	{
		var f1 = Std.parseFloat(v1), f2 = Std.parseFloat(v2);
		switch (name)
		{
			case "Hey!":
				if (instant)
					return;
				var who = v1.trim().toLowerCase();
				if (who != "gf" && who != "girlfriend" && who != "1")
					boyfriend.playAnim('hey', true);
				if (who != "bf" && who != "boyfriend" && who != "0")
					gf.playAnim('cheer', true);
			case "Set GF Speed":
				var sp = Std.parseInt(v1);
				gfSpeed = (sp == null || sp < 1) ? 1 : sp;
			case "Add Camera Zoom":
				if (instant)
					return;
				if (camZoom < 1.35 && zoomsAllowed)
				{
					camZoom += Math.isNaN(f1) ? 0.015 : f1;
					if (hudCam != null)
						hudCam.zoom += Math.isNaN(f2) ? 0.03 : f2;
				}
			case "Play Animation":
				if (instant)
					return;
				// v1: animation (", seconds" = go back to idle after that), v2: one or more characters
				var parts = (v1 == null ? "" : v1).split(",");
				var anim = parts[0].trim();
				var secs = parts.length > 1 ? Std.parseFloat(parts[1]) : Math.NaN;
				var who = v2 == null || v2.trim() == "" ? ["dad"] : v2.split(",");
				for (w in who)
				{
					var ch = extras.character(w);
					if (ch == null)
						ch = eventTarget(w, dad);
					if (ch.animation.getByName(anim) == null)
						continue;
					ch.playAnim(anim, true);
					if (!Math.isNaN(secs) && secs > 0)
					{
						var c = ch;
						triggers.at(time + secs * 1000, time, function()
						{
							if (c.animation.curAnim != null && c.animation.curAnim.name == anim)
								c.dance();
						});
					}
				}
			case "Camera Settings":
				// Older SylenEngine charts (song-wide camera settings, changed from here on)
				var cs = camSettings.side(v1);
				cs.applyText(v2);
				var isBf = cs == camSettings.bf;
				if (!useCharTriggers && camTarget == (isBf ? 0 : 1))
					focus(!isBf, cs, instant);
			case "Character Camera":
				// One trigger: look at this character (or a spot) with this trigger's own settings
				var cs = new CameraSide();
				cs.applyText(v2);
				camForced = false;
				var w = v1 == null ? "" : v1.trim().toLowerCase();
				if (w == "point" || w == "spot")
					focusPoint(cs, instant);
				else
				{
					var extra = extras.character(v1);
					if (extra != null && extra != boyfriend && extra != dad && extra != gf)
						focusExtra(extra, cs, instant);
					else
						focusOn(isGf(v1) ? 2 : (isBf(v1) ? 0 : 1), cs, instant);
				}
			case "Screen Flash":
				if (!flashingLights && !instant)
				{
					var p = TriggerSystem.params(v2);
					// flashing lights off: much gentler
					if (p.exists("alpha"))
						p.set("alpha", "" + Math.min(0.25, Std.parseFloat(p.get("alpha"))));
					else
						p.set("alpha", "0.25");
					extras.flash(v1, p, time);
				}
				else
					extras.flash(v1, TriggerSystem.params(v2), time);
			case "Cinematic Bars":
				extras.bars(v1, TriggerSystem.params(v2), time, instant);
			case "Character Float":
				extras.float(v1, TriggerSystem.params(v2), time);
			case "Subtitles":
				extras.subtitle(v1, TriggerSystem.params(v2), time);
			case "Add Character":
				extras.addCharacter(v1, TriggerSystem.params(v2), stageSpots);
			case "Remove Character":
				extras.removeCharacter(v1);
			case "Shader":
				extras.shader(v1, TriggerSystem.params(v2), time);
			case "Beat Zoom":
				applyBeatZoom(v1, v2);
			case "Position Swap":
				positionSwap(v1, v2, time, instant);
			case "Stage Effect":
				var p = TriggerSystem.params(v2);
				var who = v1 == null || v1.trim() == "" ? "stage" : v1;
				effects.trigger([for (t in triggers.resolve(who)) if (t.spr != null) t.spr], p, time, TriggerSystem.easeOf(p));
			case "Camera Follow Pos":
				if (Math.isNaN(f1) && Math.isNaN(f2))
					camForced = false;
				else
				{
					camForced = true;
					if (camMoving)
						stopCameraMove();
					camFollow.setPosition(Math.isNaN(f1) ? 0 : f1, Math.isNaN(f2) ? 0 : f2);
					if (instant)
						cam.focusOn(camFollow.getPosition());
				}
			case "Screen Shake":
				if (instant)
					return;
				for (pair in [{v: v1, c: cam}, {v: v2, c: hudCam}])
				{
					if (pair.c == null)
						continue;
					var parts = pair.v.split(",");
					var dur = Std.parseFloat(parts[0]);
					var amt = parts.length > 1 ? Std.parseFloat(parts[1]) : Math.NaN;
					if (!Math.isNaN(dur) && !Math.isNaN(amt) && dur > 0 && amt != 0)
						pair.c.shake(amt, dur);
				}
			default:
				if (TriggerSystem.isTrigger(name))
				{
					if (instant && name == "Pulse Group")
						return;
					triggers.run(name, v1, v2, time, instant);
				}
		}
	}

	/**
		"Position Swap" event. Value 1: what swaps: both (blank), characters, or notes.
		Value 2: time=1 ease=smooth (how long it takes), noturn (characters keep facing the same way),
		to=swap / to=back (go to that state; default = swap, or swap back if already swapped).
		Swapping is done by moving each side to where the other one is right now, so a second swap brings
		everything back, and it adds up with Move Group triggers.
	**/
	public function positionSwap(v1:String, v2:String, time:Float, instant:Bool):Void
	{
		var what = v1 == null ? "" : v1.trim().toLowerCase();
		var doChars = what != "notes" && what != "lanes";
		var doNotes = what != "characters" && what != "chars";
		var p = TriggerSystem.params(v2);
		var to = p.exists("to") ? p.get("to").trim().toLowerCase() : "";
		var secs = p.exists("time") ? Std.parseFloat(p.get("time")) : 1.0;
		if (Math.isNaN(secs) || secs < 0)
			secs = 1;
		var dur = instant ? 0 : secs * 1000;
		var ease = TriggerSystem.easeOf(p);
		var mid = time + dur / 2;
		var now = instant ? Math.POSITIVE_INFINITY : time;
		function wanted(cur:Bool):Bool
			return to == "swap" ? true : (to == "back" ? false : !cur);
		var changed = false;

		if (doChars)
		{
			var want = wanted(charsSwapped);
			if (want != charsSwapped)
			{
				charsSwapped = want;
				changed = true;
				// Side to side by their middles; up and down by where each one stands (their feet line)
				var bm = boyfriend.getMidpoint(), dm = dad.getMidpoint();
				var dx = dm.x - bm.x;
				var dy = (dad.y - dad.positionArray[1]) - (boyfriend.y - boyfriend.positionArray[1]);
				bm.put();
				dm.put();
				triggers.moveBy(triggers.targetOf(boyfriend), dx, dy, time, dur, ease);
				triggers.moveBy(triggers.targetOf(dad), -dx, -dy, time, dur, ease);
				var face = want && !p.exists("noturn");
				var b = boyfriend, d = dad;
				triggers.at(mid, now, function()
				{
					b.setTurned(face);
					d.setTurned(face);
				});
			}
		}
		if (doNotes && allowNoteSwap)
		{
			var want = wanted(notesSwapped);
			if (want != notesSwapped)
			{
				notesSwapped = want;
				changed = true;
				var pl = triggers.resolve("playerStrums"), op = triggers.resolve("opponentStrums");
				for (i in 0...Std.int(Math.min(pl.length, op.length)))
				{
					var dx = op[i].get("x") - pl[i].get("x");
					triggers.moveBy(pl[i], dx, 0, time, dur, ease);
					triggers.moveBy(op[i], -dx, 0, time, dur, ease);
				}
			}
		}
		// The health bar switches sides on every swap, sliding with it
		if (changed)
		{
			hudFrom = hudAmount(time);
			hudSwapped = !hudSwapped;
			hudStart = time;
			hudDur = dur;
			hudEase = ease;
		}
	}

	/** How far the health bar is swapped at a song time: 0 = normal, 1 = swapped (eased in between). **/
	public function hudAmount(now:Float):Float
	{
		var to = hudSwapped ? 1.0 : 0.0;
		if (hudDur <= 0 || now >= hudStart + hudDur)
			return to;
		if (now <= hudStart)
			return hudFrom;
		var e = hudEase((now - hudStart) / hudDur);
		return hudFrom + (to - hudFrom) * e;
	}

	public static function isBf(who:String):Bool
	{
		var w = who == null ? "" : who.trim().toLowerCase();
		return w == "bf" || w == "boyfriend" || w == "player" || w == "0";
	}

	public static function isGf(who:String):Bool
	{
		var w = who == null ? "" : who.trim().toLowerCase();
		return w == "gf" || w == "girlfriend" || w == "2";
	}

	/**
		"Beat Zoom" event. Value 1: on / off. Value 2 (all optional): game=0.015 hud=0.03 every=4 speed=1
		- game / hud: how far each camera zooms in (0 = that camera doesn't zoom)
		- every: every how many beats; speed: how fast it eases back (1 = original, 2 = twice as fast)
		"default" (in either value) = back to the original game's beat zoom.
	**/
	public function applyBeatZoom(v1:String, v2:String):Void
	{
		var a = v1 == null ? "" : v1.trim().toLowerCase();
		var p = TriggerSystem.params(v2);
		if (a == "default" || p.exists("default"))
		{
			// The original game's bumping (starts with the opponent's first note), then any changes given
			bzOn = true;
			bzGame = 0.015;
			bzHud = 0.03;
			bzEvery = 4;
			bzSpeed = 1;
		}
		else if (a == "off" || a == "false" || a == "0")
			bzOn = false;
		else if (a == "on" || a == "true" || a == "1" || a == "")
		{
			bzOn = true;
			camZooming = true;
		}
		inline function n(k:String, d:Float):Float
		{
			var f = p.exists(k) ? Std.parseFloat(p.get(k)) : Math.NaN;
			return Math.isNaN(f) ? d : f;
		}
		bzGame = n("game", bzGame);
		bzHud = n("hud", bzHud);
		bzEvery = Std.int(Math.max(1, n("every", bzEvery)));
		bzSpeed = Math.max(0.05, n("speed", bzSpeed));
	}

	/**
		Jump to a point of the song (preview scrubbing): put everything back as it was at the start,
		then apply every lasting event before `time` instantly, and aim the camera with no transition.
	**/
	public function seek(time:Float, events:Array<ChartEvent>, sectionMustHitAt:Float->Bool):Void
	{
		triggers.resetAll();
		effects.resetAll(true);
		extras.reset();
		var cover:Dynamic = Reflect.field(song, "startCover");
		if (cover != null)
			extras.startCover(Std.string(cover));
		charsSwapped = notesSwapped = hudSwapped = false;
		hudFrom = 0;
		hudDur = 0;
		boyfriend.setTurned(false);
		dad.setTurned(false);
		camForced = false;
		zoomOverride = false;
		defaultCamZoom = stageZoom;
		camTarget = -1;
		camSettings = CameraSettings.fromJson(song.camera);
		bzOn = !customBumps;
		bzGame = 0.015;
		bzHud = 0.03;
		bzEvery = 4;
		bzSpeed = 1;
		gfSpeed = 1;
		if (zoomTween != null)
			zoomTween.cancel();
		stopCameraMove();
		var sorted = events.copy();
		sorted.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		for (e in sorted)
		{
			if (e.time > time)
				continue;
			// Moved groups are where they were at this event's time (the camera aims at characters as they were then)
			triggers.update(e.time);
			if (e.name == "Camera Trigger")
			{
				// zoom / move / reset land at their end state; a shake or flash is over by now
				var a = e.value1 == null ? "" : e.value1.trim().toLowerCase();
				if (a != "shake" && a != "flash")
					triggers.run(e.name, e.value1, e.value2, e.time, true);
			}
			else if (TriggerSystem.isTrigger(e.name))
				triggers.run(e.name, e.value1, e.value2, e.time, false); // triggers.update() puts it where it should be by now
			else if (handles(e.name))
				runEvent(e.name, e.value1, e.value2, e.time, true);
		}
		// Put moved groups (characters too) where they are by now, THEN aim the camera at them
		triggers.update(time);
		if (!camForced)
		{
			if (!useCharTriggers)
			{
				var mh = sectionMustHitAt(time);
				focus(!mh, camSettings != null ? (mh ? camSettings.bf : camSettings.dad) : null, true);
			}
			else if (camTarget < 0)
				focus(false, null, true);
			else
			{
				// The trigger already set where to look (moved along with its character since); just be there
				if (focusChar != null && camBaseSet)
				{
					camBase.add(focusChar.x - focusCharX, focusChar.y - focusCharY);
					focusCharX = focusChar.x;
					focusCharY = focusChar.y;
					camFollow.setPosition(camBase.x, camBase.y);
				}
				stopCameraMove();
				cam.focusOn(camFollow.getPosition());
			}
		}
		camZoom = defaultCamZoom;
		effects.update(0, time);
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		effects.update(elapsed, songTime);
		extras.update(songTime, elapsed);
	}

	override function destroy():Void
	{
		if (extras != null)
			extras.dispose();
		super.destroy();
	}

	/** Stage file "extra_spots": {"name": [x, y]} — where Add Character can put people. **/
	public var stageSpots:Dynamic = null;

	/** Look at a fixed spot (Character Camera "point": x / y are the spot). **/
	function focusPoint(cs:CameraSide, instant:Bool):Void
	{
		camTarget = -1;
		focusChar = null;
		activeCam = cs;
		camFollow.setPosition(0, 0);
		applyCamera(cs, instant);
	}

	/** Look at an extra character (Add Character). **/
	function focusExtra(ch:Character, cs:CameraSide, instant:Bool):Void
	{
		camTarget = -1;
		activeCam = cs;
		focusChar = ch;
		focusCharX = ch.x;
		focusCharY = ch.y;
		var m = ch.getGraphicMidpoint();
		camFollow.setPosition(m.x + ch.cameraPosition[0], m.y + ch.cameraPosition[1]);
		m.put();
		applyCamera(cs, instant);
	}
}
