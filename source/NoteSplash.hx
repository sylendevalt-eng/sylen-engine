package;

import flixel.FlxG;
import flixel.FlxSprite;

/**
	The burst shown over a strum arrow when a note is hit (classic Week 7 style).
	Splashes are pooled: PlayState recycles finished ones instead of creating new sprites.
	Sheets: images/noteSplashes (normal) and images/HURTnoteSplashes (Hurt notes);
	each has "note splash <colour> 1" and "... 2" for purple, blue, green, red.
**/
class NoteSplash extends FlxSprite
{
	public static var COLORS:Array<String> = ['purple', 'blue', 'green', 'red'];

	var skin:String = "";

	public function new()
	{
		super();
		loadSkin('noteSplashes');
	}

	function loadSkin(name:String):Void
	{
		if (skin == name)
			return;
		skin = name;
		frames = Paths.getSparrowAtlas(name);
		for (c in 0...COLORS.length)
			for (v in 1...3)
				animation.addByPrefix('note' + c + '-' + v, 'note splash ' + COLORS[c] + ' ' + v, 24, false);
		antialiasing = true;
	}

	/**
		Show a splash centred on a strum arrow.
		colorIndex picks the colour (0 purple, 1 blue, 2 green, 3 red; larger lane counts wrap around).
	**/
	public function setup(strum:FlxSprite, colorIndex:Int, hurt:Bool = false, ?customSkin:String):Void
	{
		var want = hurt ? 'HURTnoteSplashes' : 'noteSplashes';
		if (!hurt && customSkin != null && customSkin != "" && Paths.exists('images/' + customSkin + '.png'))
			want = customSkin;
		loadSkin(want);
		var anim = 'note' + (colorIndex % COLORS.length) + '-' + FlxG.random.int(1, 2);
		animation.play(anim, true);
		if (animation.curAnim != null)
			animation.curAnim.frameRate = 24 + FlxG.random.int(-2, 2);
		// Same placement as the official Week 7 / Psych splashes (made for this art)
		setPosition(strum.x - Note.swagWidth * 0.95, strum.y - Note.swagWidth);
		offset.set(10, 10);
		alpha = 0.6;
		scrollFactor.set();
		cameras = strum.cameras;
	}

	override function update(elapsed:Float)
	{
		if (animation.curAnim != null && animation.curAnim.finished)
			kill();
		super.update(elapsed);
	}
}
