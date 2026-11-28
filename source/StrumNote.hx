package;

import flixel.FlxSprite;

/**
	One receptor arrow at the top (or bottom) of the screen.
	Animations: "static", "pressed" (key down, no note) and "confirm" (note hit, the glow).
	`resetTimer` returns the arrow to "static" by itself - used for the opponent's glow,
	which has nobody releasing a key.
**/
class StrumNote extends FlxSprite
{
	public var lane:Int;
	public var keys:Int;
	public var pixel:Bool;

	/** Seconds until the arrow goes back to "static" (0 = stays as it is). **/
	public var resetTimer:Float = 0;

	public function new(x:Float, y:Float, lane:Int, keys:Int, pixel:Bool)
	{
		super(x, y);
		this.lane = lane;
		this.keys = keys;
		this.pixel = pixel;
		ID = lane;

		if (this.pixel)
		{
			// One column per lane; rows: static, note, pressed, confirm 1, confirm 2
			var k = keys;
			if (k == 4)
				loadGraphic(Paths.image('weeb/pixelUI/arrows-pixels'), true, 17, 17);
			else
				loadGraphic(NoteLayout.pixelArrows(k), true, 17, 17);
			animation.add('static', [lane]);
			animation.add('pressed', [k + lane, 2 * k + lane], 12, false);
			animation.add('confirm', [3 * k + lane, 4 * k + lane], (k == 4 && lane == 2) ? 12 : 24, false);
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * NoteLayout.scale(k) / 0.7));
			antialiasing = false;
		}
		else
		{
			NoteLayout.addStrumAnims(this, keys, lane);
			antialiasing = true;
			setGraphicSize(Std.int(width * NoteLayout.scale(keys)));
		}
		updateHitbox();
		scrollFactor.set();
		playAnim('static');
	}

	public function playAnim(name:String, force:Bool = false):Void
	{
		animation.play(name, force);
		centerOffsets();
		// The base FNF confirm frames are drawn 13px off-centre (same fix as the base game).
		if (name == 'confirm' && !pixel && NoteLayout.usesBaseArt(keys))
		{
			offset.x -= 13;
			offset.y -= 13;
		}
	}

	public inline function current():String
		return animation.curAnim == null ? '' : animation.curAnim.name;

	override function update(elapsed:Float)
	{
		if (resetTimer > 0)
		{
			resetTimer -= elapsed;
			if (resetTimer <= 0)
			{
				resetTimer = 0;
				playAnim('static');
			}
		}
		super.update(elapsed);
	}
}
