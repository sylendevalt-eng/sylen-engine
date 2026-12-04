package hud;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import haxe.Json;

using StringTools;

/**
	Countdown styles (Phase 3.9): the 3-2-1-Go pictures, sounds and movement.

	Files: data/countdowns/<name>.json. "Normal" and "Pixel" are built in. A song picks a style with
	"countdownStyle" in its chart (Song tab); empty = automatic (Pixel on pixel stages, otherwise Normal).
**/
typedef CountdownStep =
{
	/** images/ key (empty = no picture on this step). **/
	@:optional var image:String;
	/** sounds/ key (empty = silent). **/
	@:optional var sound:String;
}

typedef CountdownStyle =
{
	@:optional var name:String;
	/** Four steps: 3, 2, 1, Go. **/
	var steps:Array<CountdownStep>;
	/** "slide" (the original: slides down and fades), "pop" (grows in then fades), "fade", "none". **/
	@:optional var motion:String;
	@:optional var scale:Null<Float>;
	@:optional var x:Null<Float>;
	@:optional var y:Null<Float>;
	/** Pixel art: blown up 6x with sharp pixels. **/
	@:optional var pixel:Null<Bool>;
	@:optional var volume:Null<Float>;
	@:optional var builtIn:Null<Bool>;
	@:optional var file:String;
}

class Countdowns
{
	public static var BUILT_IN = ["Normal", "Pixel"];
	public static var MOTIONS = ["slide", "pop", "fade", "none"];
	public static var MOTION_NAMES = ["Slide down (original)", "Pop", "Fade", "None"];
	public static var STEP_NAMES = ["3", "2", "1", "Go"];

	public static function builtIn(name:String):CountdownStyle
	{
		return switch (name)
		{
			case "Normal":
				{
					name: name, builtIn: true, motion: "slide", pixel: false,
					steps: [{sound: "intro3"}, {image: "ready", sound: "intro2"}, {image: "set", sound: "intro1"}, {image: "go", sound: "introGo"}]
				};
			case "Pixel":
				{
					name: name, builtIn: true, motion: "slide", pixel: true,
					steps: [
						{sound: "intro3-pixel"},
						{image: "weeb/pixelUI/ready-pixel", sound: "intro2-pixel"},
						{image: "weeb/pixelUI/set-pixel", sound: "intro1-pixel"},
						{image: "weeb/pixelUI/date-pixel", sound: "introGo-pixel"}
					]
				};
			default: null;
		};
	}

	public static function get(name:String):CountdownStyle
	{
		if (name == null || name == "")
			return null;
		var raw = Paths.getText('data/countdowns/' + name + '.json');
		if (raw != null)
		{
			try
			{
				var c:CountdownStyle = Json.parse(chart.ChartIO.cleanJson(raw));
				c.name = name;
				c.builtIn = false;
				c.file = Paths.resolve('data/countdowns/' + name + '.json');
				while (c.steps == null || c.steps.length < 4)
				{
					if (c.steps == null)
						c.steps = [];
					c.steps.push({});
				}
				return c;
			}
			catch (e:Dynamic)
			{
				trace('countdown $name: bad file ($e)');
			}
		}
		return builtIn(name);
	}

	public static function list():Array<String>
	{
		var out = BUILT_IN.copy();
		for (f in editors.AssetPicker.AssetLists.files("data/countdowns", ".json"))
			if (out.indexOf(f.name) < 0)
				out.push(f.name);
		return out;
	}

	/** The style a song uses (missing styles fall back to automatic, with a warning). **/
	public static function forSong(wanted:String, pixelStage:Bool, ?warn:String->Void):CountdownStyle
	{
		if (wanted != null && wanted != "")
		{
			var c = get(wanted);
			if (c != null)
				return c;
			if (warn != null)
				warn('Countdown style "$wanted" not found: the normal one is used');
		}
		return builtIn(pixelStage ? "Pixel" : "Normal");
	}

	/** Show one step's picture (added to `add`, drawn on `cams`) and play its sound. **/
	public static function playStep(c:CountdownStyle, step:Int, crochetMs:Float, sound:Bool, add:FlxSprite->Void, ?cams:Array<flixel.FlxCamera>,
			?warn:String->Void):Void
	{
		if (step < 0 || step > 3)
			return;
		var s = c.steps[step];
		if (s == null)
			return;
		var vol = c.volume != null ? c.volume : 0.6;
		if (sound && s.sound != null && s.sound != "")
		{
			if (Paths.exists('sounds/' + s.sound + '.ogg'))
				FlxG.sound.play(Paths.sound(s.sound), vol);
			else if (warn != null)
				warn('Countdown sound "${s.sound}" not found');
		}
		if (s.image == null || s.image == "")
			return;
		var key = s.image.endsWith(".png") ? s.image.substr(0, s.image.length - 4) : s.image;
		if (!Paths.exists('images/' + key + '.png'))
		{
			if (warn != null)
				warn('Countdown picture "$key" not found');
			return;
		}
		var spr = new FlxSprite().loadGraphic(Paths.image(key));
		spr.scrollFactor.set();
		var k = (c.pixel == true ? PlayState.daPixelZoom : 1) * (c.scale != null ? c.scale : 1);
		spr.setGraphicSize(Std.int(spr.width * k));
		spr.updateHitbox();
		spr.antialiasing = c.pixel != true;
		spr.screenCenter();
		spr.x += c.x != null ? c.x : 0;
		spr.y += c.y != null ? c.y : 0;
		if (cams != null)
			spr.cameras = cams;
		add(spr);
		var dur = crochetMs / 1000;
		var done = function(_) spr.destroy();
		switch (c.motion)
		{
			case "pop":
				var sx = spr.scale.x, sy = spr.scale.y;
				spr.scale.set(sx * 0.6, sy * 0.6);
				FlxTween.tween(spr.scale, {x: sx, y: sy}, dur * 0.35, {ease: FlxEase.backOut});
				FlxTween.tween(spr, {alpha: 0}, dur * 0.4, {startDelay: dur * 0.6, onComplete: done});
			case "fade":
				FlxTween.tween(spr, {alpha: 0}, dur, {ease: FlxEase.quadIn, onComplete: done});
			case "none":
				new flixel.util.FlxTimer().start(dur * 0.9, function(_) spr.destroy());
			default:
				FlxTween.tween(spr, {y: spr.y + 100, alpha: 0}, dur, {ease: FlxEase.cubeInOut, onComplete: done});
		}
	}

	public static function save(c:CountdownStyle, path:String):Void
	{
		#if sys
		var copy:Dynamic = Json.parse(Json.stringify(c));
		for (f in ["name", "file", "builtIn"])
			Reflect.deleteField(copy, f);
		var dir = haxe.io.Path.directory(path);
		if (dir != "" && !sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(path, Json.stringify(copy, null, "\t"));
		#end
	}
}
