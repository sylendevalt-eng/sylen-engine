package;

using StringTools;

import flixel.FlxSprite;

/**
	Health icon from images/icons/icon-<name>.png (mods first): a 300×150 picture with the
	normal face on the left and the losing face on the right, a 450×150 one with a winning face
	third (Psych style), or a single 150×150 face. Missing icons fall back to icon-face.
	icon-<name>.json next to it can say {"pixel": true} (sharp pixels; names ending in -pixel are too).
**/
class HealthIcon extends FlxSprite
{
	/** 1, 2 (normal + losing) or 3 (+ winning). **/
	public var frameCount:Int = 1;

	/** Show the face for how things are going: health 0-2 for this side. **/
	public function setMood(sideHealth:Float):Void
	{
		if (animation.curAnim == null)
			return;
		animation.curAnim.curFrame = if (sideHealth < 0.4) 1 else if (sideHealth > 1.6 && frameCount == 3) 2 else 0;
	}

	static function isPixel(key:String):Bool
	{
		var raw = Paths.getText('images/' + key + '.json');
		if (raw == null)
			return false;
		try
		{
			var d:Dynamic = haxe.Json.parse(raw);
			return d.pixel == true;
		}
		catch (e:Dynamic)
			return false;
	}

	public var char(default, null):String = "";

	var isPlayer:Bool;

	public function new(char:String = 'bf', isPlayer:Bool = false)
	{
		super();
		this.isPlayer = isPlayer;
		changeIcon(char);
		scrollFactor.set();
	}

	public function changeIcon(name:String):Void
	{
		if (name == char)
			return;
		var key = 'icons/icon-' + name;
		if (!Paths.exists('images/' + key + '.png'))
		{
			// Psych also accepts icons/<name>.png
			key = Paths.exists('images/icons/' + name + '.png') ? 'icons/' + name : 'icons/icon-face';
		}
		var g = Paths.image(key);
		loadGraphic(g);
		frameCount = width >= height * 3 ? 3 : (width >= height * 2 ? 2 : 1);
		loadGraphic(g, true, Std.int(width / frameCount), Std.int(height));
		animation.add(name, frameCount == 3 ? [0, 1, 2] : (frameCount == 2 ? [0, 1] : [0, 0]), 0, false, isPlayer);
		animation.play(name);
		antialiasing = !(name.endsWith('-pixel') || isPixel(key));
		char = name;
	}
}
