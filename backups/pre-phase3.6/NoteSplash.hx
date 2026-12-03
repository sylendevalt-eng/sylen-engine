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

	function loadSkin(name:String, ?letter:String, baseIndex:Int = 0):Void
	{
		var id = letter == null ? name : name + "#" + letter;
		if (skin == id)
			return;
		skin = id;
		var f = letter == null ? null : NoteLayout.recoloredSplash(name, letter, baseIndex);
		frames = f != null ? f : Paths.getSparrowAtlas(name);
		for (c in 0...COLORS.length)
			for (v in 1...3)
				animation.addByPrefix('note' + c + '-' + v, 'note splash ' + COLORS[c] + ' ' + v, 24, false);
		antialiasing = true;
	}

	/**
		Show a splash centred on a strum arrow.
		colorIndex picks the colour (0 purple, 1 blue, 2 green, 3 red; larger lane counts wrap around).
	**/
	public function setup(strum:FlxSprite, colorIndex:Int, hurt:Bool = false, ?customSkin:String, size:Float = 1, ?letter:String):Void
	{
		var want = hurt ? 'HURTnoteSplashes' : 'noteSplashes';
		if (!hurt && customSkin != null && customSkin != "" && Paths.exists('images/' + customSkin + '.png'))
			want = customSkin;
		// Extra colours (E-I) recolour the splash to match the note; hurt splashes keep their look.
		loadSkin(want, hurt ? null : letter, colorIndex % COLORS.length);
		var anim = 'note' + (colorIndex % COLORS.length) + '-' + FlxG.random.int(1, 2);
		animation.play(anim, true);
		if (animation.curAnim != null)
			animation.curAnim.frameRate = 24 + FlxG.random.int(-2, 2);
		// Same placement as the official Week 7 / Psych splashes (made for this art)
		scale.set(1, 1);
		setPosition(strum.x - Note.swagWidth * 0.95, strum.y - Note.swagWidth);
		offset.set(10, 10);
		if (size != 1)
		{
			// Smaller arrows (more keys): shrink the splash around the arrow's centre.
			// 107 x 110 is the size of a normal 4-key arrow, which the placement above was made for.
			var cx = strum.x + strum.width / 2, cy = strum.y + strum.height / 2;
			var sx = strum.x - Note.swagWidth * 0.95 - 10 + frameWidth / 2 - (strum.x + 107.1 / 2);
			var sy = strum.y - Note.swagWidth - 10 + frameHeight / 2 - (strum.y + 109.9 / 2);
			scale.set(size, size);
			offset.set(0, 0);
			setPosition(cx + sx * size - frameWidth / 2, cy + sy * size - frameHeight / 2);
		}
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
