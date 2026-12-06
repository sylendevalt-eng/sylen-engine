package;

import openfl.display.Sprite;
import openfl.events.Event;
import openfl.text.TextField;
import openfl.text.TextFormat;

/**
	Small notes in the bottom-left corner when a mod file has a mistake ("characters/x.json has a mistake:
	Bf is used instead"). Shown on every screen, each message once per session, a few seconds each.
	Everything shown is also in logs/warnings.log.
**/
class ModNotices extends Sprite
{
	static var instance:ModNotices;
	static var seen:Map<String, Bool> = new Map();
	static var queue:Array<String> = [];

	static inline var SHOW_SECS = 6.0;
	static inline var MAX_ON_SCREEN = 3;

	var boxes:Array<{box:Sprite, life:Float}> = [];
	var last:Float = 0;

	public function new()
	{
		super();
		instance = this;
		mouseEnabled = mouseChildren = false;
		addEventListener(Event.ENTER_FRAME, tick);
	}

	/** Tell the player about a problem in a mod file (once per session). **/
	public static function problem(msg:String):Void
	{
		if (msg == null || seen.exists(msg))
			return;
		seen.set(msg, true);
		trace("Mod file problem: " + msg);
		queue.push(msg);
		if (queue.length > 20)
			queue.shift();
	}

	/** Shortens a parser error ("Invalid char 0 at position 31") to something readable. **/
	public static function why(e:Dynamic):String
	{
		var s = Std.string(e);
		if (s.indexOf("Invalid char") >= 0 || s.indexOf("Unclosed") >= 0 || s.indexOf("Unexpected") >= 0)
			return "cut off, or a missing , \" } or ]";
		return s.length > 90 ? s.substr(0, 90) + "…" : s;
	}

	function tick(_):Void
	{
		var now = haxe.Timer.stamp();
		var dt = last == 0 ? 0 : Math.min(now - last, 0.25);
		last = now;
		while (queue.length > 0 && boxes.length < MAX_ON_SCREEN)
			boxes.push({box: make(queue.shift()), life: SHOW_SECS});
		var y = (stage != null ? stage.stageHeight : 720) - 10.0;
		var i = boxes.length - 1;
		while (i >= 0)
		{
			var b = boxes[i];
			b.life -= dt;
			if (b.life <= 0)
			{
				removeChild(b.box);
				boxes.splice(i, 1);
			}
			else
			{
				b.box.alpha = Math.min(1, b.life / 0.5);
				y -= b.box.height + 6;
				b.box.x = 10;
				b.box.y = y;
			}
			i--;
		}
		// keep the notes above the game (and the FPS counter)
		if (parent != null && parent.getChildIndex(this) != parent.numChildren - 1)
			parent.setChildIndex(this, parent.numChildren - 1);
	}

	function make(msg:String):Sprite
	{
		var s = new Sprite();
		var t = new TextField();
		t.defaultTextFormat = new TextFormat("_sans", 13, 0xFFFFE08A);
		t.selectable = false;
		t.multiline = t.wordWrap = true;
		t.width = 560;
		t.text = "! " + msg;
		t.height = t.textHeight + 6;
		t.x = 8;
		t.y = 4;
		s.graphics.beginFill(0x000000, 0.78);
		s.graphics.drawRoundRect(0, 0, t.width + 16, t.height + 8, 8, 8);
		s.graphics.endFill();
		s.graphics.beginFill(0xFFFFB020, 1);
		s.graphics.drawRect(0, 0, 3, t.height + 8);
		s.graphics.endFill();
		s.addChild(t);
		addChild(s);
		return s;
	}
}
