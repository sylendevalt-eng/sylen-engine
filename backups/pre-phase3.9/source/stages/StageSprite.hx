package stages;

import flixel.FlxSprite;

/**
	A sprite placed by a stage file. Knows its animation offsets and how to dance
	(danceLeft/danceRight alternate, otherwise "idle"), so stage behaviours and,
	later, triggers can drive any piece of a stage by name.
**/
class StageSprite extends FlxSprite
{
	public var animOffsets:Map<String, Array<Float>> = new Map();

	/** Added to dance animation names, e.g. "-scared" plays danceLeft-scared. **/
	public var danceSuffix:String = "";

	/** Trigger groups this object belongs to (stage file field "groups": [1, 2] or ["sky"]). **/
	public var groups:Array<String> = [];

	var danceDir:Bool = false;

	public function addOffset(anim:String, x:Float, y:Float):Void
		animOffsets.set(anim, [x, y]);

	public function playAnim(name:String, force:Bool = false):Void
	{
		if (animation.getByName(name) == null)
			return;
		animation.play(name, force);
		var o = animOffsets.get(name);
		if (o != null)
			offset.set(o[0], o[1]);
	}

	public function dance():Void
	{
		// Low-end mode: stage objects stay still (saves animation work every beat)
		if (options.Settings.lowEnd && animation.curAnim != null)
			return;
		var l = 'danceLeft' + danceSuffix, r = 'danceRight' + danceSuffix;
		if (animation.getByName(l) != null && animation.getByName(r) != null)
		{
			danceDir = !danceDir;
			playAnim(danceDir ? r : l, true);
		}
		else if (animation.getByName('idle') != null)
			playAnim('idle', true);
	}
}
