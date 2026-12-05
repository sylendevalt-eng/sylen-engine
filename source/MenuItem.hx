package;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;

class MenuItem extends FlxSpriteGroup
{
	public var targetY:Float = 0;
	public var week:FlxSprite;

	/** Base game week files and their pictures in campaign_menu_UI_assets. **/
	static var BASE:Map<String, String> = [
		"tutorial" => "tutorial selected",
		"week1" => "WEEK1 select",
		"week2" => "week2 select",
		"week3" => "Week 3 press",
		"week4" => "Week 4 press",
		"week5" => "week 5",
		"week6" => "Week 6"
	];

	public function new(x:Float, y:Float, w:WeekData)
	{
		super(x, y);
		week = new FlxSprite();
		var pic = 'storymenu/' + w.file;
		if (Paths.exists('images/' + pic + '.png'))
			week.loadGraphic(Paths.image(pic));
		else if (BASE.exists(w.file) && w.mod == "")
		{
			week.frames = Paths.getSparrowAtlas('campaign_menu_UI_assets');
			week.animation.addByPrefix('week', BASE.get(w.file), 24);
			week.animation.play('week');
			week.animation.pause();
		}
		else
		{
			// no picture: the week's name as text
			var name:Dynamic = Reflect.field(w.data, "weekName");
			var t = new flixel.text.FlxText(0, 0, 0, (name != null && name != "" ? Std.string(name) : w.file).toUpperCase(), 48);
			t.setFormat("assets/fonts/vcr.ttf", 48, 0xFFFFFFFF, CENTER, OUTLINE, 0xFF000000);
			t.borderSize = 3;
			t.updateHitbox();
			week.loadGraphic(t.graphic);
			t.destroy();
		}
		add(week);
		week.updateHitbox();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		y = FlxMath.lerp(y, (targetY * 120) + 480, 0.17);
	}
}
