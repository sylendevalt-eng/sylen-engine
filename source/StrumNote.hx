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
	/** A skin's own offsets per animation (static / pressed / confirm). **/
	var nudges:Map<String, Array<Float>> = new Map();


	/** Modchart change, applied only while drawing (see modchart.Modchart). **/
	public var mod:modchart.Modchart.ModState = null;

	override public function draw():Void
	{
		if (mod == null || mod.isPlain())
		{
			super.draw();
			return;
		}
		var saved = modchart.Modchart.push(this, mod);
		super.draw();
		modchart.Modchart.pop(this, saved);
	}

	public function new(x:Float, y:Float, lane:Int, keys:Int, pixel:Bool)
	{
		super(x, y);
		this.lane = lane;
		this.keys = keys;
		this.pixel = pixel;
		ID = lane;

		var skin = notes.NoteArt.NoteSkins.current();
		var size = NoteLayout.scale(keys) * notes.NoteArt.NoteSkins.scale(skin);
		if (this.pixel)
		{
			// One column per lane; rows: static, note, pressed, confirm 1, confirm 2
			var k = keys;
			loadGraphic(NoteLayout.pixelArrows(k), true, 17, 17);
			animation.add('static', [lane]);
			animation.add('pressed', [k + lane, 2 * k + lane], 12, false);
			animation.add('confirm', [3 * k + lane, 4 * k + lane], (k == 4 && lane == 2) ? 12 : 24, false);
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * size / 0.7));
			antialiasing = false;
		}
		else
		{
			NoteLayout.addStrumAnims(this, keys, lane);
			antialiasing = true;
			setGraphicSize(Std.int(width * size));
		}
		for (p in ["static", "press", "confirm"])
			nudges.set(p == "press" ? "pressed" : p, notes.NoteArt.NoteSkins.offset(skin, p));
		updateHitbox();
		scrollFactor.set();
		playAnim('static');
	}

	public function playAnim(name:String, force:Bool = false):Void
	{
		animation.play(name, force);
		// Pressed and confirm pictures are bigger than the resting arrow. Re-centre both the
		// offset and the scaling point, so the arrow stays exactly where it was (the base game
		// only nudged the confirm frame by 13 px, which was close but not exact).
		centerOffsets();
		centerOrigin();
		var n = nudges.get(name);
		if (n != null)
			offset.add(-n[0], -n[1]);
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
