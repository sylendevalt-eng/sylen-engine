package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
	A plain "Loading…" screen with the song's name, shown while PlayState loads (instead of a black screen).
	It draws one frame, then starts loading the song; the picture stays up until the song is ready.
**/
class LoadingState extends FlxState
{
	var frames:Int = 0;

	/** Use instead of FlxG.switchState(new PlayState()). **/
	public static function go():Void
		FlxG.switchState(new LoadingState());

	override function create()
	{
		super.create();
		FlxG.camera.bgColor = FlxColor.BLACK;
		var name = PlayState.SONG != null && PlayState.SONG.song != null ? Std.string(PlayState.SONG.song) : "";
		var title = new FlxText(0, 0, FlxG.width - 80, name, 40);
		title.setFormat("assets/fonts/vcr.ttf", 40, FlxColor.WHITE, RIGHT, OUTLINE, FlxColor.BLACK);
		title.x = 40;
		title.y = FlxG.height - 120;
		add(title);
		var sub = new FlxText(40, FlxG.height - 70, FlxG.width - 80, "Loading...", 20);
		sub.setFormat("assets/fonts/vcr.ttf", 20, 0xFFB0B0C0, RIGHT);
		add(sub);
		var bar = new FlxSprite(FlxG.width - 260, FlxG.height - 40).makeGraphic(220, 4, 0xFF6A6A80);
		add(bar);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		// two frames: the first draws this screen, the second starts the (slow) loading
		if (++frames == 2)
			FlxG.switchState(new PlayState());
	}
}
