package;

using StringTools;

import flixel.FlxSprite;

/**
	Health icon from images/icons/icon-<name>.png (mods first): a 300×150 picture with the
	normal face on the left and the losing face on the right, or a single 150×150 face.
	Missing icons fall back to icon-face.
**/
class HealthIcon extends FlxSprite
{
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
		var frameCount = width >= height * 2 ? 2 : 1;
		loadGraphic(g, true, Std.int(width / frameCount), Std.int(height));
		animation.add(name, frameCount == 2 ? [0, 1] : [0, 0], 0, false, isPlayer);
		animation.play(name);
		antialiasing = !name.endsWith('-pixel');
		char = name;
	}
}
