package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;

using StringTools;

/**
	Credits list from data/credits.txt (Psych Engine format; every mod's credits come first).
	Edit it with the Menus editor. Enter opens a person's link.
**/
class CreditsState extends MusicBeatState
{
	var credits:Array<MenuData.CreditLine>;
	var items:FlxTypedGroup<Alphabet>;
	var icons:Array<FlxSprite> = [];
	var cur:Int = 0;
	var desc:FlxText;
	var bg:FlxSprite;
	var colorTween:FlxTween;

	override function create()
	{
		credits = MenuData.allCredits();
		if (credits.filter(function(c) return !MenuData.isSection(c)).length == 0)
			credits.push({name: "Nobody yet", role: "", icon: ""});

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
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
			var c = credits[i];
			var title = MenuData.isSection(c);
			var a = new Alphabet(0, 70 * i + 30, c.name, title, false);
			a.isMenuItem = true;
			a.targetY = i;
			if (title)
				a.color = FlxColor.YELLOW;
			items.add(a);
			icons.push(title ? null : makeIcon(c.icon));
			if (icons[i] != null)
				add(icons[i]);
		}

		var box = new FlxSprite(0, FlxG.height - 70).makeGraphic(FlxG.width, 70, 0x99000000);
		add(box);
		desc = new FlxText(40, FlxG.height - 56, FlxG.width - 80, "", 24);
		desc.setFormat("assets/fonts/vcr.ttf", 24, FlxColor.WHITE, CENTER);
		add(desc);
		cur = -1;
		change(1);
		super.create();
	}

	/** Icon: images/credits/<name>.png, else a health icon with that name. **/
	public static function makeIcon(name:String):FlxSprite
	{
		if (name == null || name.trim() == "")
			return null;
		name = name.trim();
		if (Paths.exists('images/credits/' + name + '.png'))
		{
			var s = new FlxSprite().loadGraphic(Paths.image('credits/' + name));
			s.setGraphicSize(0, 110);
			s.updateHitbox();
			s.antialiasing = true;
			return s;
		}
		if (Paths.exists('images/icons/icon-' + name + '.png') || Paths.exists('images/icons/' + name + '.png'))
		{
			var h = new HealthIcon(name, false);
			h.scale.set(0.75, 0.75);
			h.updateHitbox();
			return h;
		}
		return null;
	}

	function change(d:Int):Void
	{
		if (d != 0 && cur >= 0)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		// Skip section titles
		var guard = 0;
		do
		{
			cur = (cur + d + credits.length) % credits.length;
			guard++;
		}
		while (MenuData.isSection(credits[cur]) && guard < credits.length + 1);
		for (i in 0...items.members.length)
		{
			items.members[i].targetY = i - cur;
			items.members[i].alpha = i == cur ? 1 : 0.6;
		}
		var c = credits[cur];
		desc.text = c.role == null ? "" : c.role;
		if (c.link != null && c.link != "")
			desc.text += "  (Enter: open link)";
		var col = MenuData.colorOf(c.color, 0xFF9271FD);
		if (colorTween != null)
			colorTween.cancel();
		colorTween = FlxTween.color(bg, 0.5, bg.color, col);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		for (i in 0...icons.length)
			if (icons[i] != null)
			{
				var a = items.members[i];
				icons[i].x = a.x + a.width + 10;
				icons[i].y = a.y + a.height / 2 - icons[i].height / 2;
				icons[i].alpha = a.alpha;
			}
		if (controls.UP_P)
			change(-1);
		if (controls.DOWN_P)
			change(1);
		if (controls.ACCEPT)
		{
			var link = credits[cur].link;
			if (link != null && link.startsWith("http"))
				FlxG.openURL(link);
		}
		if (controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			FlxG.switchState(new MainMenuState());
		}
	}
}
