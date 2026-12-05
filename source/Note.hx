package;

import flixel.FlxSprite;

using StringTools;

/**
	A note (or one piece of a hold) scrolling towards the strum line.
	Horizontal position comes from its lane's strum: PlayState sets x = strum.x + offsetX every frame.
	Art and size depend on the song's key count (see NoteLayout).
**/
class Note extends FlxSprite
{
	public var strumTime:Float = 0;

	public var mustPress:Bool = false;
	public var noteData:Int = 0;
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;
	public var wasGoodHit:Bool = false;
	public var prevNote:Note;

	public var sustainLength:Float = 0;
	public var isSustainNote:Bool = false;

	public var noteScore:Float = 1;

	/** Psych-style note type ("" = normal). Kept even when Claude Engine has no special behaviour for it. **/
	public var noteType:String = "";

	/** The note type's settings (null = normal note). **/
	public var typeData:notes.NoteTypes.NoteTypeData = null;

	/** Fades out before reaching the arrows (ghost note type). **/
	public var fades:Bool = false;

	/** Key count of the song this note belongs to. **/
	public var keys:Int = 4;

	/** Distance from the strum's left edge (hold pieces are centred under the arrow). **/
	public var offsetX:Float = 0;

	/** Lane spacing for 4 keys (112). Use NoteLayout.spacing(keys) for other key counts. **/
	public static var swagWidth:Float = 160 * 0.7;
	public static var PURP_NOTE:Int = 0;
	public static var GREEN_NOTE:Int = 2;
	public static var BLUE_NOTE:Int = 1;
	public static var RED_NOTE:Int = 3;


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

	public function new(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?keys:Int = -1, ?type:String = "")
	{
		super();

		if (prevNote == null)
			prevNote = this;

		this.keys = keys > 0 ? keys : PlayState.keyCount;
		this.prevNote = prevNote;
		isSustainNote = sustainNote;

		// MAKE SURE ITS DEFINITELY OFF SCREEN?
		y -= 2000;
		this.strumTime = strumTime;

		this.noteData = noteData;
		noteType = type == null ? "" : type;
		typeData = notes.NoteTypes.NoteTypes.get(noteType);
		if (noteType != "" && typeData == null)
			notes.NoteTypes.NoteTypes.reportMissing(noteType);
		fades = typeData != null && typeData.fade == true;

		var pixel = notes.NoteArt.NoteSkins.usePixel();
		var skin = notes.NoteArt.NoteSkins.current();
		var noteScale = NoteLayout.scale(this.keys) * notes.NoteArt.NoteSkins.scale(skin);

		if (pixel)
		{
			var k = this.keys;
			var typeArrows = notes.NoteTypes.NoteTypes.pixelArrows(typeData, k);
			loadGraphic(typeArrows != null ? typeArrows : NoteLayout.pixelArrows(k), true, 17, 17);
			animation.add('scroll', [k + noteData]);
			if (isSustainNote)
			{
				var typeEnds = notes.NoteTypes.NoteTypes.pixelEnds(typeData, k);
				loadGraphic(typeEnds != null ? typeEnds : NoteLayout.pixelEnds(k), true, 7, 6);
				animation.add('holdend', [k + noteData]);
				animation.add('hold', [noteData]);
			}
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * noteScale / 0.7));
			updateHitbox();
		}
		else
		{
			NoteLayout.addNoteAnims(this, this.keys, noteData);
			var typeFrames = notes.NoteTypes.NoteTypes.frames(typeData, this.keys);
			if (typeFrames != null)
			{
				frames = typeFrames;
				animation.addByPrefix('scroll', 'L$noteData note');
				animation.addByPrefix('hold', 'L$noteData hold');
				animation.addByPrefix('holdend', 'L$noteData end');
			}
			setGraphicSize(Std.int(width * noteScale));
			updateHitbox();
			antialiasing = true;
		}
		var nudge = notes.NoteArt.NoteSkins.offset(skin, "note"); // a skin's own note offset

		animation.play('scroll');
		var look = notes.NoteTypes.NoteTypes.lookOn(typeData, pixel);
		if (look.mode == "tint" && look.color != null)
			color = look.color;
		if (nudge != null && !isSustainNote)
		{
			offsetX += nudge[0];
			offset.y -= nudge[1];
		}

		if (isSustainNote && prevNote != null)
		{
			noteScore * 0.2;
			alpha = 0.6;

			// Centre the hold under the arrow: half the arrow's width minus half the hold's width.
			var headWidth = width;
			animation.play('holdend');
			updateHitbox();
			offsetX = headWidth / 2 - width / 2;

			if (pixel)
				offsetX += 30 * noteScale / 0.7;

			if (prevNote.isSustainNote)
			{
				prevNote.animation.play('hold');
				var stretch = Conductor.stepCrochet / 100 * 1.5 * PlayState.SONG.speed;
				stretch *= 0.7 / noteScale; // keep holds the same length on smaller arrows
				prevNote.scale.y *= stretch;
				prevNote.updateHitbox();
			}
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (mustPress)
		{
			if (isSustainNote && typeData != null && typeData.kind == "avoid")
			{
				// Holds of must-avoid notes are never hit: the head hurts once, the rest passes
				canBeHit = false;
				return;
			}
			// The * 0.5 us so that its easier to hit them too late, instead of too early
			if (strumTime > Conductor.songPosition - Conductor.safeZoneOffset
				&& strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * 0.5))
			{
				canBeHit = true;
			}
			else
				canBeHit = false;

			if (strumTime < Conductor.songPosition - Conductor.safeZoneOffset)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (strumTime <= Conductor.songPosition && notes.NoteTypes.NoteTypes.opponentHits(typeData))
			{
				wasGoodHit = true;
			}
		}

		if (tooLate)
		{
			if (alpha > 0.3)
				alpha = 0.3;
		}
	}
}
