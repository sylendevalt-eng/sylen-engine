package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
	"Reset the score of …?" with Yes / No (R in Freeplay and story mode). Left / right picks, Enter confirms,
	Esc cancels. onYes runs only on Yes.
**/
class ResetScoreSubState extends MusicBeatSubstate
{
	var onYes:Void->Void;
	var yes:Bool = false;
	var yesText:Alphabet;
	var noText:Alphabet;

	public function new(what:String, onYes:Void->Void)
	{
		super();
		this.onYes = onYes;
		var bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0.6;
		bg.scrollFactor.set();
		add(bg);
		var q = new Alphabet(0, 170, "Reset the score of", true, false);
		q.screenCenter(X);
		add(q);
		var name = new FlxText(0, 260, FlxG.width, what + "?", 32);
		name.setFormat("assets/fonts/vcr.ttf", 32, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		name.scrollFactor.set();
		add(name);
		yesText = new Alphabet(0, 400, "Yes", true, false);
		yesText.x = FlxG.width / 2 - 250;
		add(yesText);
		noText = new Alphabet(0, 400, "No", true, false);
		noText.x = FlxG.width / 2 + 150;
		add(noText);
		for (o in [q, yesText, noText])
			o.scrollFactor.set();
		pick(false);
	}

	function pick(v:Bool):Void
	{
		yes = v;
		yesText.alpha = v ? 1 : 0.5;
		noText.alpha = v ? 0.5 : 1;
		yesText.scale.set(v ? 1.15 : 1, v ? 1.15 : 1);
		noText.scale.set(v ? 1 : 1.15, v ? 1 : 1.15);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (controls.LEFT_P || controls.RIGHT_P)
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
			pick(!yes);
		}
		if (controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
		else if (controls.ACCEPT)
		{
			if (yes)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				onYes();
			}
			else
				FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
	}
}
