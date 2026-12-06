package stages;

import flixel.FlxBasic;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import haxe.Json;

using StringTools;

/** Stage file (same fields as Psych Engine 1.0's stages/*.json). Extra SylenEngine fields are optional. **/
typedef StageFile =
{
	var directory:String;
	var defaultZoom:Float;
	@:optional var isPixelStage:Null<Bool>;
	@:optional var stageUI:String;
	var boyfriend:Array<Float>;
	var girlfriend:Array<Float>;
	var opponent:Array<Float>;
	@:optional var hide_girlfriend:Bool;
	@:optional var camera_boyfriend:Array<Float>;
	@:optional var camera_opponent:Array<Float>;
	@:optional var camera_girlfriend:Array<Float>;
	@:optional var camera_speed:Null<Float>;
	/** SylenEngine: camera zoom when looking at each character (missing or 0 = the stage's defaultZoom). **/
	@:optional var camera_boyfriend_zoom:Null<Float>;
	@:optional var camera_opponent_zoom:Null<Float>;
	@:optional var camera_girlfriend_zoom:Null<Float>;
	@:optional var objects:Array<Dynamic>;
	/** SylenEngine: named spots for Add Character, {"name": [x, y]}. **/
	@:optional var extra_spots:Dynamic;
}

class StageData
{
	/** Stages that were asked for but not found this session (for the compatibility report). **/
	public static var missing:Array<String> = [];

	/**
		Stage editor "Test this Stage": the unsaved stage, used instead of the file with that name
		until the test ends (null = normal).
	**/
	public static var testOverride:{name:String, file:StageFile} = null;

	public static function dummy():StageFile
	{
		return {
			directory: "",
			defaultZoom: 0.9,
			isPixelStage: false,
			boyfriend: [770, 100],
			girlfriend: [400, 130],
			opponent: [100, 100],
			hide_girlfriend: false,
			camera_boyfriend: [0, 0],
			camera_opponent: [0, 0],
			camera_girlfriend: [0, 0],
			camera_speed: 1,
			objects: []
		};
	}

	/** Stage used by the base-game songs when the chart doesn't name one. **/
	public static function vanillaSongStage(song:String):String
	{
		switch (Paths.formatSong(song))
		{
			case 'spookeez' | 'south' | 'monster':
				return 'spooky';
			case 'pico' | 'blammed' | 'philly' | 'philly-nice':
				return 'philly';
			case 'milf' | 'satin-panties' | 'high':
				return 'limo';
			case 'cocoa' | 'eggnog':
				return 'mall';
			case 'winter-horrorland':
				return 'mallEvil';
			case 'senpai' | 'roses':
				return 'school';
			case 'thorns':
				return 'schoolEvil';
		}
		return 'stage';
	}

	/** A number from a stage file value (text or number); missing or broken = def. **/
	public static function num(v:Dynamic, def:Float):Float
	{
		if (v == null)
			return def;
		var f = Std.is(v, Float) || Std.is(v, Int) ? (v : Float) : Std.parseFloat(Std.string(v));
		return Math.isNaN(f) || !Math.isFinite(f) ? def : f;
	}

	static function pair(v:Dynamic, def:Array<Float>):Array<Float>
	{
		if (v == null || !Std.is(v, Array) || (v : Array<Dynamic>).length < 2)
			return def;
		return [num(v[0], def[0]), num(v[1], def[1])];
	}

	/**
		A stage file with every value usable: wrong types (text for numbers, lists that aren't), missing
		positions and entries that aren't objects are fixed or dropped, so a mod's mistake can't crash the game.
	**/
	public static function fix(d:Dynamic):StageFile
	{
		var f:Dynamic = d != null && Reflect.isObject(d) && !Std.is(d, String) && !Std.is(d, Array) ? d : dummy();
		var z = num(f.defaultZoom, 0.9);
		f.defaultZoom = z > 0 ? z : 0.9;
		f.directory = f.directory == null ? "" : Std.string(f.directory);
		f.boyfriend = pair(f.boyfriend, [770, 100]);
		f.girlfriend = pair(f.girlfriend, [400, 130]);
		f.opponent = pair(f.opponent, [100, 100]);
		for (k in ["camera_boyfriend", "camera_opponent", "camera_girlfriend"])
			Reflect.setField(f, k, pair(Reflect.field(f, k), [0, 0]));
		for (k in ["camera_speed", "camera_boyfriend_zoom", "camera_opponent_zoom", "camera_girlfriend_zoom"])
			if (Reflect.field(f, k) != null)
				Reflect.setField(f, k, num(Reflect.field(f, k), k == "camera_speed" ? 1 : 0));
		if (f.stageUI != null && !Std.is(f.stageUI, String))
			f.stageUI = Std.string(f.stageUI);
		var objs:Array<Dynamic> = [];
		if (f.objects != null && Std.is(f.objects, Array))
			for (o in (f.objects : Array<Dynamic>))
			{
				if (o == null || !Reflect.isObject(o) || Std.is(o, String) || Std.is(o, Array))
					continue;
				for (k in ["type", "name", "image", "animation", "color", "blend"])
					if (Reflect.field(o, k) != null && !Std.is(Reflect.field(o, k), String))
						Reflect.setField(o, k, Std.string(Reflect.field(o, k)));
				for (k in ["x", "y", "alpha", "angle"])
					if (Reflect.field(o, k) != null)
						Reflect.setField(o, k, num(Reflect.field(o, k), k == "alpha" ? 1 : 0));
				for (k in ["scale", "scroll"])
				{
					var v:Dynamic = Reflect.field(o, k);
					if (v == null)
						continue;
					if (Std.is(v, Array))
						Reflect.setField(o, k, pair(v, [1, 1]));
					else if (Math.isNaN(num(v, Math.NaN)))
						Reflect.deleteField(o, k);
					else
						Reflect.setField(o, k, num(v, 1));
				}
				objs.push(o);
			}
		f.objects = objs;
		return cast f;
	}

	/** Load stages/<name>.json (mods first). Missing or broken files fall back to the default stage. **/
	public static function getFile(name:String):StageFile
	{
		if (testOverride != null && testOverride.name == name)
		{
			return fix(Json.parse(Json.stringify(testOverride.file)));
		}
		var raw = Paths.getText('stages/' + name + '.json');
		if (raw != null)
		{
			try
			{
				return fix(Json.parse(raw));
			}
			catch (e:Dynamic)
			{
				ModNotices.problem('stages/$name.json has a mistake (' + ModNotices.why(e) + '): the default stage is used');
			}
		}
		if (missing.indexOf(name) < 0)
			missing.push(name);
		trace('Stage "$name" not found, using the default stage');
		var fallback = Paths.getText('stages/stage.json');
		if (fallback != null)
			try
			{
				return fix(Json.parse(fallback));
			}
			catch (e:Dynamic) {}
		return dummy();
	}

	/**
		Create the stage's objects in order. `placeCharacter` is called where the file puts
		the gf / dad / boyfriend layers. Returns the objects by name. `charGroups` (optional) gets the
		trigger groups of each character slot ("gf" / "dad" / "boyfriend").
	**/
	public static function buildObjects(objects:Array<Dynamic>, add:FlxBasic->Void, placeCharacter:String->Void,
			?charGroups:Map<String, Array<String>>, ?onObject:FlxSprite->String->Dynamic->Void):Map<String, StageSprite>
	{
		var made:Map<String, StageSprite> = new Map();
		for (data in objects)
		{
			var type:String = data.type;
			switch (type)
			{
				case 'gf' | 'gfGroup' | 'dad' | 'dadGroup' | 'boyfriend' | 'boyfriendGroup':
					var slot = type.startsWith('gf') ? 'gf' : (type.startsWith('dad') ? 'dad' : 'boyfriend');
					if (charGroups != null)
						charGroups.set(slot, groupsOf(data));
					if (onObject != null)
						onObject(null, slot, data);
					placeCharacter(slot);
				case 'sprite' | 'animatedSprite' | 'square':
					var spr = makeSprite(data);
					if (spr == null)
						continue;
					add(spr);
					spr.groups = groupsOf(data);
					if (onObject != null)
						onObject(spr, data.name, data);
					var name:String = data.name;
					if (name != null && name != "")
						made.set(name, spr);
					else if (spr.groups.length > 0)
						made.set("_object" + Lambda.count(made), spr); // unnamed but grouped: still reachable by its groups
				default:
					trace('Stage object "${data.name}": unknown type "$type"');
			}
		}
		return made;
	}

	/** An object's trigger groups (stage file field "groups": [1, 2] or ["sky"]). **/
	public static function groupsOf(data:Dynamic):Array<String>
	{
		if (data == null)
			return [];
		var g:Dynamic = Reflect.field(data, "groups");
		if (g == null || !Std.isOfType(g, Array))
			return [];
		return [for (x in (g : Array<Dynamic>)) if (Std.string(x).trim() != "") Std.string(x).trim()];
	}

	/** Camera zoom for a character (0 boyfriend, 1 opponent, 2 girlfriend): its own, or the stage's. **/
	public static function charZoom(f:StageFile, target:Int):Float
	{
		var key = target == 0 ? "camera_boyfriend_zoom" : (target == 1 ? "camera_opponent_zoom" : "camera_girlfriend_zoom");
		var z = num(Reflect.field(f, key), 0);
		return (Math.isNaN(z) || z <= 0) ? num(f.defaultZoom, 0.9) : z;
	}

	/** Make one picture / animated / square object (null if its picture is missing). Used by the game and the stage editor. **/
	public static function makeSprite(data:Dynamic):StageSprite
	{
		var spr = new StageSprite(num(data.x, 0), num(data.y, 0));
		var type:String = data.type;
		if (type == 'square')
		{
			spr.makeGraphic(1, 1, FlxColor.WHITE);
		}
		else
		{
			var image:String = data.image;
			if (image == null || !Paths.exists('images/' + image + '.png'))
			{
				trace('Stage object "${data.name}": image "$image" not found');
				return null;
			}
			if (type == 'sprite')
				spr.loadGraphic(Paths.image(image));
			else
			{
				spr.frames = Paths.getAtlas(image);
				var anims:Array<Dynamic> = data.animations;
				if (anims != null)
					for (a in anims)
					{
						var fps:Int = a.fps != null ? a.fps : 24;
						var loop:Bool = a.loop == true;
						var indices:Array<Int> = a.indices;
						if (indices != null && indices.length > 0)
							spr.animation.addByIndices(a.anim, a.name, indices, "", fps, loop);
						else
							spr.animation.addByPrefix(a.anim, a.name, fps, loop);
						var o:Array<Float> = a.offsets;
						if (o != null && o.length >= 2)
							spr.addOffset(a.anim, o[0], o[1]);
						if (spr.animation.curAnim == null || data.firstAnimation == a.anim)
							spr.playAnim(a.anim, true);
					}
			}
		}
		applyProps(spr, data);
		return spr;
	}

	/**
		Position, size, parallax, colour, flips… from the object's data. Used when the stage is built and
		by the stage editor after each change, so both always look the same.
	**/
	public static function applyProps(spr:FlxSprite, data:Dynamic):Void
	{
		spr.setPosition(num(data.x, 0), num(data.y, 0));
		spr.antialiasing = data.antialiasing == true;
		spr.flipX = data.flipX == true;
		spr.flipY = data.flipY == true;
		var scale:Array<Float> = data.scale;
		if (scale != null && (scale[0] != 1 || scale[1] != 1))
		{
			spr.scale.set(scale[0], scale[1]);
			spr.updateHitbox();
		}
		else if (spr.scale.x != 1 || spr.scale.y != 1)
		{
			// back to normal size (only happens in the editor; a fresh object is already 1)
			spr.scale.set(1, 1);
			spr.updateHitbox();
		}
		var scroll:Array<Float> = data.scroll;
		if (scroll != null)
			spr.scrollFactor.set(scroll[0], scroll[1]);
		else
			spr.scrollFactor.set(1, 1);
		spr.color = 0xFFFFFFFF;
		if (data.color != null)
		{
			var c = FlxColor.fromString(Std.string(data.color));
			if (c != null)
				spr.color = c;
		}
		spr.alpha = num(data.alpha, 1);
		spr.angle = num(data.angle, 0);
		spr.visible = data.visible != false;
	}

}
