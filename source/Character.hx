package;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import haxe.Json;

using StringTools;

typedef CharacterAnim =
{
	var anim:String;
	var name:String;
	@:optional var fps:Int;
	@:optional var loop:Bool;
	@:optional var indices:Array<Int>;
	@:optional var offsets:Array<Float>;
}

/** Character file format (same fields as Psych Engine's characters/*.json). **/
typedef CharacterFile =
{
	var animations:Array<CharacterAnim>;
	var image:String;
	@:optional var scale:Float;
	@:optional var sing_duration:Float;
	@:optional var healthicon:String;
	@:optional var position:Array<Float>;
	@:optional var camera_position:Array<Float>;
	@:optional var flip_x:Bool;
	@:optional var no_antialiasing:Bool;
	@:optional var healthbar_colors:Array<Int>;
	/** SylenEngine: note splash for this character ("" = default, "none" = no splashes). **/
	@:optional var note_splash:String;
	/** SylenEngine: this file is a costume of another character (editor grouping only). **/
	@:optional var costume_of:String;
}

/**
	A character loaded from characters/<name>.json (mods first, then the game's assets).

	Positions follow Psych Engine: the stage gives each slot a base position and
	`position` from the character file is added on top (done in PlayState).
**/
class Character extends FlxSprite
{
	public static inline var DEFAULT_CHARACTER:String = "bf";

	/** Names of characters that were requested but not found this session (for the compatibility report). **/
	public static var missing:Array<String> = [];

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;

	// Data from the character file
	public var healthIcon:String = "face";

	/** "Character Float" trigger: drawn this far up / down (the character's place itself doesn't change). **/
	public var floatY:Float = 0;

	override public function draw():Void
	{
		if (floatY == 0)
		{
			super.draw();
			return;
		}
		y += floatY;
		super.draw();
		y -= floatY;
	}
	public var healthColor:Int = 0xFFA1A1A1;
	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var singDuration:Float = 4;
	public var imageFile:String = "";
	public var jsonScale:Float = 1;
	public var originalFlipX:Bool = false;

	/**
		Turned around by a Position Swap trigger: drawn mirrored, its left/right poses swap so they still
		point the way the arrow does on screen, and its offsets are mirrored to match.
	**/
	public var turned(default, null):Bool = false;
	var baseFrameW:Float = 0;
	var baseOffX:Float = 0;

	/** Note splash skin for this character ("" = default, "none" = off). **/
	public var noteSplash:String = "";

	/** True for characters that alternate danceLeft / danceRight (GF, Spooky Kids). **/
	public var danceIdle:Bool = false;

	/** `data` lets the character editor show unsaved changes; normally the file is loaded. **/
	public function new(x:Float, y:Float, ?character:String = DEFAULT_CHARACTER, ?isPlayer:Bool = false, ?data:CharacterFile)
	{
		animOffsets = new Map<String, Array<Dynamic>>();
		super(x, y);
		this.isPlayer = isPlayer;
		antialiasing = true;

		var json = data != null ? data : loadFile(character);
		if (json == null)
		{
			if (missing.indexOf(character) < 0)
				missing.push(character);
			trace('Character "$character" not found, using $DEFAULT_CHARACTER');
			character = DEFAULT_CHARACTER;
			json = loadFile(character);
		}
		curCharacter = character;
		applyFile(json);

		dance();
		baseFrameW = frameWidth;
		baseOffX = offset.x;
		if (isPlayer)
		{
			flipX = !flipX;
			// Player-side characters face the other way, so their left/right poses swap
			// (Boyfriend-type sheets are already drawn facing right).
			if (!curCharacter.startsWith('bf'))
			{
				swapFrames('singLEFT', 'singRIGHT');
				swapFrames('singLEFTmiss', 'singRIGHTmiss');
			}
		}
	}

	/** Read and parse characters/<name>.json, or null if missing/broken. **/
	public static function loadFile(name:String):CharacterFile
	{
		var raw = Paths.getText('characters/' + name + '.json');
		if (raw == null)
			return null;
		try
		{
			var f = fix(Json.parse(raw));
			if (f == null)
				ModNotices.problem('characters/$name.json is not a character file: Boyfriend is shown instead');
			return f;
		}
		catch (e:Dynamic)
		{
			ModNotices.problem('characters/$name.json has a mistake (' + ModNotices.why(e) + '): Boyfriend is shown instead');
			return null;
		}
	}

	/**
		A character file with every value usable: text where a number belongs, lists that aren't lists,
		empty entries and so on are fixed or dropped, so a mod's mistake can't crash the game. null = not a character at all.
	**/
	public static function fix(d:Dynamic):CharacterFile
	{
		if (d == null || !Reflect.isObject(d) || Std.is(d, String) || Std.is(d, Array))
			return null;
		inline function str(v:Dynamic):String
			return v == null ? null : Std.string(v);
		function num(v:Dynamic, def:Float):Float
			return stages.StageData.num(v, def);
		function pair(v:Dynamic):Array<Float>
			return v != null && Std.is(v, Array) && (v : Array<Dynamic>).length >= 2 ? [num(v[0], 0), num(v[1], 0)] : null;
		d.image = d.image == null ? "" : Std.string(d.image);
		var anims:Array<Dynamic> = [];
		if (d.animations != null && Std.is(d.animations, Array))
			for (a in (d.animations : Array<Dynamic>))
			{
				if (a == null || !Reflect.isObject(a) || Std.is(a, String) || Std.is(a, Array) || a.anim == null || a.name == null)
					continue;
				a.anim = Std.string(a.anim);
				a.name = Std.string(a.name);
				var fps = num(a.fps, 24);
				a.fps = fps > 0 ? fps : 24;
				a.loop = a.loop == true;
				if (a.indices != null)
					a.indices = Std.is(a.indices, Array) ? [for (i in (a.indices : Array<Dynamic>)) if (!Math.isNaN(num(i, Math.NaN))) Std.int(num(i, 0))] : null;
				a.offsets = pair(a.offsets);
				anims.push(a);
			}
		d.animations = anims;
		if (d.scale != null)
		{
			var s = num(d.scale, 1);
			d.scale = s > 0 ? s : 1;
		}
		if (d.sing_duration != null)
		{
			var s = num(d.sing_duration, 4);
			d.sing_duration = s > 0 ? s : 4;
		}
		d.healthicon = str(d.healthicon);
		d.position = pair(d.position);
		d.camera_position = pair(d.camera_position);
		if (d.healthbar_colors != null)
			d.healthbar_colors = Std.is(d.healthbar_colors, Array) && (d.healthbar_colors : Array<Dynamic>).length >= 3 ? [
				for (i in 0...3) Std.int(Math.max(0, Math.min(255, num(d.healthbar_colors[i], 0))))
			] : null;
		d.note_splash = str(d.note_splash);
		d.costume_of = str(d.costume_of);
		return cast d;
	}

	/** Characters whose spritesheet could not be loaded this session (for the compatibility report). **/
	public static var missingImages:Array<String> = [];

	function applyFile(json:CharacterFile):Void
	{
		imageFile = json.image;
		var f = json.image != null && json.image != "" ? loadFrames(json.image) : null;
		if (f == null && curCharacter != DEFAULT_CHARACTER)
		{
			// The picture or its animation data is missing: show Boyfriend instead of crashing
			if (missingImages.indexOf(curCharacter) < 0)
				missingImages.push(curCharacter);
			ModNotices.problem('Character $curCharacter: its picture "${json.image}" was not found: Boyfriend is shown instead');
			curCharacter = DEFAULT_CHARACTER;
			applyFile(loadFile(DEFAULT_CHARACTER));
			return;
		}
		frames = f;

		for (a in json.animations)
		{
			var fps = a.fps != null ? a.fps : 24;
			var loop = a.loop != null ? a.loop : false;
			if (a.indices != null && a.indices.length > 0)
				animation.addByIndices(a.anim, a.name, a.indices, "", fps, loop);
			else
				animation.addByPrefix(a.anim, a.name, fps, loop);
			if (animation.getByName(a.anim) == null)
				trace('Character $curCharacter: animation "${a.name}" not found in ${json.image}');
			var o = a.offsets != null && a.offsets.length >= 2 ? a.offsets : [0.0, 0.0];
			addOffset(a.anim, o[0], o[1]);
		}

		jsonScale = json.scale != null ? json.scale : 1;
		if (jsonScale != 1)
		{
			setGraphicSize(Std.int(width * jsonScale));
			updateHitbox();
		}
		singDuration = json.sing_duration != null ? json.sing_duration : 4;
		healthIcon = json.healthicon != null ? json.healthicon : curCharacter;
		if (json.position != null)
			positionArray = json.position;
		if (json.camera_position != null)
			cameraPosition = json.camera_position;
		originalFlipX = json.flip_x == true;
		flipX = originalFlipX;
		antialiasing = json.no_antialiasing != true;
		if (json.healthbar_colors != null && json.healthbar_colors.length >= 3)
			healthColor = 0xFF000000 | (json.healthbar_colors[0] << 16) | (json.healthbar_colors[1] << 8) | json.healthbar_colors[2];

		noteSplash = json.note_splash != null ? json.note_splash : "";
		danceIdle = animation.getByName('danceLeft') != null && animation.getByName('danceRight') != null;
		if (animation.getNameList().length == 0 && curCharacter != DEFAULT_CHARACTER)
		{
			// Not one pose could be made from the sheet: show Boyfriend instead of a frozen picture
			if (missingImages.indexOf(curCharacter) < 0)
				missingImages.push(curCharacter);
			ModNotices.problem('Character $curCharacter: none of its animations are in "${json.image}": Boyfriend is shown instead');
			animOffsets = new Map();
			curCharacter = DEFAULT_CHARACTER;
			applyFile(loadFile(DEFAULT_CHARACTER));
		}
	}

	/** Sparrow (png+xml) or packer (png+txt) atlas. "a,b" combines several sheets. **/
	public static function loadFrames(image:String):FlxAtlasFrames
	{
		var parts = image.split(",");
		var result:FlxAtlasFrames = null;
		for (p in parts)
		{
			p = p.trim();
			var f = Paths.getAtlas(p);
			if (result == null)
				result = f;
			else if (f != null)
				for (fr in f.frames)
					result.pushFrame(fr);
		}
		return result;
	}

	function swapFrames(a:String, b:String):Void
	{
		var A = animation.getByName(a), B = animation.getByName(b);
		if (A == null || B == null)
			return;
		var tmp = A.frames;
		A.frames = B.frames;
		B.frames = tmp;
	}

	override function update(elapsed:Float)
	{
		if (!isPlayer && animation.curAnim != null)
		{
			if (animation.curAnim.name.startsWith('sing'))
				holdTimer += elapsed;

			if (holdTimer >= Conductor.stepCrochet * singDuration * 0.001)
			{
				dance();
				holdTimer = 0;
			}
		}

		if (animation.curAnim != null && animation.curAnim.name == 'hairFall' && animation.curAnim.finished)
			playAnim('danceRight');

		super.update(elapsed);
	}

	private var danced:Bool = false;

	/** Idle on the beat: alternates left/right for dancing characters, otherwise plays "idle". **/
	public function dance()
	{
		if (debugMode)
			return;
		if (danceIdle)
		{
			if (animation.curAnim == null || !animation.curAnim.name.startsWith('hair'))
			{
				danced = !danced;
				playAnim(danced ? 'danceRight' : 'danceLeft');
			}
		}
		else if (animation.getByName('idle') != null)
			playAnim('idle');
	}

	/** Turn around (or back). The character stays where it is; only the way it faces changes. **/
	public function setTurned(v:Bool):Void
	{
		if (v == turned)
			return;
		// the pose the game asked for (undo the left/right swap of the old facing)
		var logical = animation.curAnim == null ? null : (turned ? mirrorName(animation.curAnim.name) : animation.curAnim.name);
		var frame = animation.curAnim == null ? 0 : animation.curAnim.curFrame;
		turned = v;
		flipX = !flipX;
		if (logical != null)
			playAnim(logical, true, false, frame);
	}

	static function mirrorName(n:String):String
	{
		if (n.startsWith('singLEFT'))
			return 'singRIGHT' + n.substr(8);
		if (n.startsWith('singRIGHT'))
			return 'singLEFT' + n.substr(9);
		return n;
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		var asked = AnimName;
		if (turned)
		{
			// Facing the other way: the left pose now points right on screen, so use the right pose for left
			var m = mirrorName(AnimName);
			if (m != AnimName && animation.getByName(m) != null)
				AnimName = m;
		}
		if (animation.getByName(AnimName) == null)
			return;
		animation.play(AnimName, Force, Reversed, Frame);

		var daOffset = animOffsets.get(AnimName);
		if (daOffset != null)
			offset.set(daOffset[0], daOffset[1]);
		else
			offset.set(0, 0);
		if (turned)
		{
			// Mirrored drawing: the frame flips around its own centre, so the offset that keeps the body
			// in place mirrors too (relative to the idle pose's frame width and offset)
			offset.x = (frameWidth - baseFrameW) - offset.x + 2 * baseOffX;
		}

		if (danceIdle)
		{
			// Keep the dance in step after a sing pose
			if (asked == 'singLEFT')
				danced = true;
			else if (asked == 'singRIGHT')
				danced = false;
			if (asked == 'singUP' || asked == 'singDOWN')
				danced = !danced;
		}
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}
}
