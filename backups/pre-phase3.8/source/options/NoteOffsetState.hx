package options;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
	Options > Gameplay > Note offset > calibrate.

	A click plays on every beat (120 BPM) while arrows scroll to the strum like in a song.
	Tap Space on every click: after 8 taps the measured offset is used, and the arrows
	move to match. Left/Right fine-tunes by 1 ms (Shift: 10). Enter saves, Esc cancels.

	The offset means: notes arrive this many ms later (positive) or earlier (negative),
	to make up for speakers or headphones that play sound late. (Replaces the base
	game's hidden latency test screen.)
**/
class NoteOffsetState extends MusicBeatState
{
	static inline var BEAT:Float = 500; // 120 BPM
	static inline var LOOP:Float = 16000; // offsetClicks.ogg is 32 beats long
	static inline var NEEDED:Int = 8;

	var offset:Int;
	var startOffset:Int;
	var taps:Array<Float> = [];

	var loops:Int = 0;
	var lastMusicTime:Float = 0;
	var clock:Float = 0;

	var strum:StrumNote;
	var notesGrp:FlxTypedGroup<Note>;
	var nextBeat:Int = 0;
	var lastFlashBeat:Int = -1;

	var offsetText:FlxText;
	var tapText:FlxText;
	var helpText:FlxText;

	override function create()
	{
		startOffset = offset = Settings.noteOffset;
		PlayState.isPixelStage = false;
		Conductor.changeBPM(120);

		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFF3B3F6E;
		bg.setGraphicSize(Std.int(bg.width * 1.1));
		bg.updateHitbox();
		bg.screenCenter();
		bg.antialiasing = true;
		add(bg);

		strum = new StrumNote(170, 80, 1, 4, false);
		add(strum);

		notesGrp = new FlxTypedGroup<Note>();
		add(notesGrp);

		add(txt(420, 150, 820, "NOTE OFFSET", 40));
		offsetText = txt(420, 220, 820, "", 32);
		add(offsetText);
		tapText = txt(420, 290, 820, "", 22);
		add(tapText);

		var box = new FlxSprite(0, FlxG.height - 90).makeGraphic(FlxG.width, 90, 0x99000000);
		add(box);
		helpText = txt(40, FlxG.height - 80, FlxG.width - 80,
			"SPACE: tap on every click    LEFT/RIGHT: change by 1 ms (SHIFT: 10)    R: back to 0\nENTER: save and go back    ESC: cancel", 18);
		add(helpText);

		FlxG.sound.playMusic(Paths.sound('offsetClicks'), 1, true);
		refresh();
		super.create();
	}

	function txt(x:Float, y:Float, w:Float, s:String, size:Int):FlxText
	{
		var t = new FlxText(x, y, w, s, size);
		t.setFormat("assets/fonts/vcr.ttf", size, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		t.borderSize = 2;
		return t;
	}

	function refresh():Void
	{
		offsetText.text = "Offset: " + (offset > 0 ? "+" : "") + offset + " ms";
		var tapLine:String;
		if (taps.length == 0)
			tapLine = "Tap SPACE on every click you hear (not on the arrows). After " + NEEDED + " taps your offset is set for you.";
		else if (taps.length < NEEDED)
			tapLine = "Taps: " + taps.length + " / " + NEEDED + "   (keep going)";
		else
			tapLine = "Taps: " + taps.length + "   Measured: " + (measured() > 0 ? "+" : "") + measured()
				+ " ms (used). Keep tapping to refine, or fine-tune with LEFT/RIGHT.";
		tapText.text = tapLine;
	}

	/** Middle value of how late (positive) or early each tap was, compared with the nearest click. **/
	function measured():Int
	{
		var sorted = taps.copy();
		sorted.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
		var mid = sorted.length >> 1;
		var m = sorted.length % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
		return Math.round(m);
	}

	function setOffset(v:Int):Void
	{
		offset = Std.int(Math.max(-500, Math.min(500, v)));
		refresh();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		var music = FlxG.sound.music;
		if (music == null)
			return;

		// Continuous time across the looping click track
		var mt = music.time;
		if (mt < lastMusicTime - LOOP / 2)
			loops++;
		lastMusicTime = mt;
		var audioTime = loops * LOOP + mt;
		clock = audioTime - offset; // same rule as in songs: notes arrive `offset` ms later

		// Taps are measured against the clicks themselves (the audio), not the arrows
		if (FlxG.keys.justPressed.SPACE)
		{
			var d = audioTime - Math.round(audioTime / BEAT) * BEAT;
			taps.push(d);
			if (taps.length > 32)
				taps.shift();
			if (taps.length >= NEEDED)
				setOffset(measured());
			else
				refresh();
			strum.playAnim('pressed', true);
			strum.resetTimer = 0.1;
		}
		var step = FlxG.keys.pressed.SHIFT ? 10 : 1;
		if (FlxG.keys.justPressed.LEFT)
		{
			taps = [];
			setOffset(offset - step);
		}
		if (FlxG.keys.justPressed.RIGHT)
		{
			taps = [];
			setOffset(offset + step);
		}
		if (FlxG.keys.justPressed.R)
		{
			taps = [];
			setOffset(0);
		}
		if (FlxG.keys.justPressed.ENTER)
		{
			Settings.noteOffset = offset;
			Settings.flush();
			FlxG.sound.play(Paths.sound('confirmMenu'));
			leave();
			return;
		}
		if (FlxG.keys.justPressed.ESCAPE)
		{
			Settings.noteOffset = startOffset;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			leave();
			return;
		}

		// Arrows: one per beat, scrolling up to the strum like in a song
		while (nextBeat * BEAT < clock + 2000)
		{
			var n = new Note(nextBeat * BEAT, 1, null, false, 4);
			n.mustPress = false;
			notesGrp.add(n);
			nextBeat++;
		}
		notesGrp.forEachAlive(function(n:Note)
		{
			n.x = strum.x + n.offsetX;
			n.y = strum.y - (clock - n.strumTime) * 0.45;
			if (n.strumTime <= clock)
			{
				var b = Math.round(n.strumTime / BEAT);
				if (b != lastFlashBeat)
				{
					lastFlashBeat = b;
					strum.playAnim('confirm', true);
					strum.resetTimer = 0.15;
				}
				n.kill();
				notesGrp.remove(n, true);
				n.destroy();
			}
		});
	}

	function leave():Void
	{
		FlxG.sound.music.stop();
		FlxG.sound.playMusic(Paths.music('freakyMenu'));
		FlxG.switchState(new OptionsState(1));
	}
}
