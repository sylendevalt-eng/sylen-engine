package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/** Credits list. Edit `credits` below (title rows have an empty role). **/
class CreditsState extends MusicBeatState
{
	static var credits:Array<{name:String, role:String}> = [
		{name: "Claude Engine", role: ""},
		{name: "SylenPaws", role: "Creator and director of Claude Engine"},
		{name: "Claude", role: "Programming (AI assistant by Anthropic)"},
		{name: "Friday Night Funkin", role: ""},
		{name: "ninjamuffin99", role: "Programmer of Friday Night Funkin'"},
		{name: "PhantomArcade", role: "Animator of Friday Night Funkin'"},
		{name: "evilsk8r", role: "Artist of Friday Night Funkin'"},
		{name: "Kawai Sprite", role: "Composer of Friday Night Funkin'"},
		{name: "Thanks to", role: ""},
		{name: "HaxeFlixel", role: "The game framework Claude Engine is built on"},
		{name: "Psych Engine", role: "Chart and mod formats Claude Engine is compatible with"}
	];

	var items:FlxTypedGroup<Alphabet>;
	var cur:Int = 1;
	var desc:FlxText;

	override function create()
	{
		var bg = new FlxSprite().loadGraphic('assets/images/menuDesat.png');
		bg.color = 0xFF9271FD;
		bg.setGraphicSize(Std.int(bg.width * 1.1));
		bg.updateHitbox();
		bg.screenCenter();
		bg.antialiasing = true;
		add(bg);

		items = new FlxTypedGroup<Alphabet>();
		add(items);
		for (i in 0...credits.length)
		{
			var title = credits[i].role == "";
			var a = new Alphabet(0, 70 * i + 30, credits[i].name, title, false);
			a.isMenuItem = true;
			a.targetY = i;
			if (title)
				a.color = FlxColor.YELLOW;
			items.add(a);
		}

		var box = new FlxSprite(0, FlxG.height - 70).makeGraphic(FlxG.width, 70, 0x99000000);
		add(box);
		desc = new FlxText(40, FlxG.height - 56, FlxG.width - 80, "", 24);
		desc.setFormat("assets/fonts/vcr.ttf", 24, FlxColor.WHITE, CENTER);
		add(desc);
		change(0);
		super.create();
	}

	function change(d:Int):Void
	{
		if (d != 0)
			FlxG.sound.play('assets/sounds/scrollMenu' + TitleState.soundExt, 0.4);
		// Skip title rows
		do
		{
			cur = (cur + d + credits.length) % credits.length;
			if (d == 0)
				d = 1;
		}
		while (credits[cur].role == "");
		for (i in 0...items.members.length)
		{
			items.members[i].targetY = i - cur;
			items.members[i].alpha = i == cur ? 1 : 0.6;
		}
		desc.text = credits[cur].role;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (controls.UP_P)
			change(-1);
		if (controls.DOWN_P)
			change(1);
		if (controls.BACK)
		{
			FlxG.sound.play('assets/sounds/cancelMenu' + TitleState.soundExt);
			FlxG.switchState(new MainMenuState());
		}
	}
}
