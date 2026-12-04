package hud;

import flixel.FlxSprite;
import options.Settings;

/**
	The health icons' beat bop (Options -> HUD).
	psych: 20% bigger, eases back smoothly. classic: the original game's bump (+30 px, halves every frame).
	none: no bop. custom: your size, every N beats, shrink-back speed and an optional left/right tilt.
**/
class IconBop
{
	public var mult:Float = 1;
	public var angle:Float = 0;

	var tiltSign:Int = 1;

	public function new() {}

	public static function style():String
		return Settings.iconBop == null ? "psych" : Settings.iconBop;

	public function beat(curBeat:Int):Void
	{
		switch (style())
		{
			case "none":
				return;
			case "classic":
				mult = 1.2;
			case "custom":
				var every = Std.int(Math.max(1, Settings.bopEvery));
				if (curBeat % every != 0)
					return;
				mult = 1 + Math.max(0, Settings.bopSize) / 100;
				if (Settings.bopTilt != 0)
				{
					angle = Settings.bopTilt * tiltSign;
					tiltSign = -tiltSign;
				}
			default:
				mult = 1.2;
		}
	}

	public function update(elapsed:Float):Void
	{
		var speed:Float = switch (style())
		{
			case "classic": 41.6; // the original halves the extra size every frame at 60 fps
			case "custom": Math.max(1, Settings.bopSpeed);
			default: 9;
		};
		var k = Math.exp(-elapsed * speed);
		mult = 1 + (mult - 1) * k;
		angle *= k;
		if (Math.abs(mult - 1) < 0.001)
			mult = 1;
		if (Math.abs(angle) < 0.05)
			angle = 0;
	}

	/** Size and tilt the icon (150 px wide frames at normal size). **/
	public function apply(icon:FlxSprite):Void
	{
		icon.setGraphicSize(Std.int(icon.frameWidth * mult));
		icon.updateHitbox();
		icon.angle = angle;
	}
}
