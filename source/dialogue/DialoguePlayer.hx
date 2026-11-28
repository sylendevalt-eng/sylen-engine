package dialogue;

import dialogue.DialogueData;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.text.FlxTypeText;
import flixel.group.FlxSpriteGroup;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;

using StringTools;

/** One speaker's portrait, with an animation pair (talking / done) per expression. **/
class DialoguePortrait extends FlxSprite
{
	public var file:PortraitFile;
	public var talking:Bool = false;

	var curExpr:String = "";

	public function new(file:PortraitFile)
	{
		super();
		frames = Paths.getSparrowAtlas(file.sheetKey());
		applyFile(file);
	}

	/** Use (new) settings from the file; the picture stays loaded (same image). **/
	public function applyFile(file:PortraitFile):Void
	{
		this.file = file;
		curExpr = "";
		for (n in animation.getNameList())
			animation.remove(n);
		for (a in file.animations)
		{
			var once = a.once == true;
			if (a.loop_name != "")
				animation.addByPrefix(a.anim + "-talk", a.loop_name, 24, !once);
			if (a.idle_name != "")
				animation.addByPrefix(a.anim + "-idle", a.idle_name, 24, !once);
		}
		antialiasing = !file.no_antialiasing;
		scale.set(file.scale, file.scale);
		offset.set(0, 0);
		// Size from the first talking frame, so every expression sits in the same place
		var first = file.animations.length > 0 ? file.animations[0] : null;
		if (first != null && animation.getByName(first.anim + "-talk") != null)
			animation.play(first.anim + "-talk");
		updateHitbox();
		baseOffX = offset.x;
		baseOffY = offset.y;
		place();
	}

	/** updateHitbox's correction for the scale; each expression's own offset is added to it. **/
	var baseOffX:Float = 0;
	var baseOffY:Float = 0;

	/** left / center / right, plus the file's offset. **/
	public function place():Void
	{
		var w = frameWidth * file.scale;
		var bx = switch (file.dialogue_pos)
		{
			case "left": 40.0;
			case "right": FlxG.width - w - 40;
			default: (FlxG.width - w) / 2;
		};
		x = bx + file.position[0];
		y = 40 + file.position[1];
	}

	public function talk(expression:String, restart:Bool):Void
	{
		var a = file.anim(expression);
		if (a == null)
			return;
		var name = a.anim + "-talk";
		if (animation.getByName(name) == null)
			return;
		if (!restart && curExpr == a.anim && a.once == true)
			return; // Week 6 portraits: the entrance plays once per appearance
		curExpr = a.anim;
		animation.play(name, true);
		offset.set(baseOffX + a.loop_offsets[0], baseOffY + a.loop_offsets[1]);
		talking = true;
	}

	public function stopTalking():Void
	{
		talking = false;
		var a = file.anim(curExpr);
		if (a == null || a.once == true)
			return;
		var name = a.anim + "-idle";
		if (animation.getByName(name) != null)
		{
			animation.play(name, true);
			offset.set(baseOffX + a.idle_offsets[0], baseOffY + a.idle_offsets[1]);
		}
	}
}

/**
	Plays a song's dialogue (or shows one line in the dialogue editor). The same code is used by the
	game and the editor's preview, so what you see there is what plays.
**/
class DialoguePlayer extends FlxSpriteGroup
{
	public var file:DialogueFile;
	public var finishThing:Void->Void;
	/** Editor preview: no input, no music, no fading in. **/
	public var previewMode:Bool;

	var bgFade:FlxSprite;
	var box:FlxSprite;
	var face:FlxSprite;
	var text:FlxTypeText;
	var dropText:FlxText;
	var hand:FlxSprite;
	var portraits:Map<String, DialoguePortrait> = new Map();
	var portraitLayer:FlxSpriteGroup;

	public var cur(default, null):Int = -1;

	var opened:Bool = false;
	var ending:Bool = false;
	var typing:Bool = false;
	var pixel:Bool;
	var boxBaseX:Float = 0;
	var shakeTime:Float = 0;

	/** Missing portraits / sheets, shown in the editor. **/
	public var problems(default, null):Array<String> = [];

	/**
		Inside an editor window (a smaller, zoomed camera): everything moves with the camera instead of
		being fixed to the screen. Call after creating the player.
	**/
	public function useEditorCamera():Void
		scrollFactor.set(1, 1);

	public function new(file:DialogueFile, previewMode:Bool = false)
	{
		super();
		this.file = file;
		this.previewMode = previewMode;
		pixel = file.box.startsWith("pixel");
		scrollFactor.set();

		bgFade = new FlxSprite(-200, -200).makeGraphic(Std.int(FlxG.width * 1.3), Std.int(FlxG.height * 1.3), pixel ? 0xFFB3DFD8 : FlxColor.BLACK);
		bgFade.alpha = previewMode ? (pixel ? 0.7 : 0.5) : 0;
		add(bgFade);

		portraitLayer = new FlxSpriteGroup();
		add(portraitLayer);
		for (l in file.lines)
			portrait(l.portrait);

		makeBox();

		if (!previewMode)
		{
			if (file.music != null && file.music != "" && Paths.exists("music/" + file.music + Paths.SOUND_EXT))
			{
				FlxG.sound.playMusic(Paths.music(file.music), 0);
				FlxG.sound.music.fadeIn(1, 0, 0.8);
			}
			if (file.box == "pixel-angry")
				FlxG.sound.play(Paths.sound('ANGRY_TEXT_BOX'));
			FlxTween.tween(bgFade, {alpha: pixel ? 0.7 : 0.5}, pixel ? 4.1 : 0.5);
		}
	}

	/**
		Editor: use another (edited) copy of the dialogue without rebuilding anything; portraits that
		are already loaded are kept (loading big sheets again is slow on small PCs).
	**/
	public function setFile(f:DialogueFile):Void
	{
		file = f;
		problems = [];
		for (n in [for (k in portraits.keys()) k])
			if (portraits.get(n) == null)
				portraits.remove(n); // look for missing ones again (they may exist now)
		for (l in file.lines)
			portrait(l.portrait);
	}

	/**
		Editor: a portrait's file changed. Same picture: the settings are applied to the loaded portrait
		(fast). New picture: it is loaded again the next time it's shown.
	**/
	public function dropPortrait(name:String):Void
	{
		var p = portraits.get(name);
		var f = PortraitFile.load(name);
		if (p != null && f != null && f.image == p.file.image)
		{
			var vis = p.visible;
			p.applyFile(f);
			p.visible = vis;
			return;
		}
		if (p != null)
		{
			portraitLayer.remove(p, true);
			p.destroy();
		}
		portraits.remove(name);
	}

	function portrait(name:String):DialoguePortrait
	{
		if (name == null || name == "")
			return null;
		if (portraits.exists(name))
			return portraits.get(name);
		var f = PortraitFile.load(name);
		var p:DialoguePortrait = null;
		if (f == null)
			problems.push("Portrait \"" + name + "\" not found (images/dialogue/" + name + ".json)");
		else
		{
			try
			{
				p = new DialoguePortrait(f);
				p.visible = false;
				portraitLayer.add(p);
			}
			catch (e:Dynamic)
			{
				problems.push("Portrait \"" + name + "\": its picture \"" + f.image + "\" couldn't be loaded");
				p = null;
			}
		}
		portraits.set(name, p);
		return p;
	}

	function makeBox():Void
	{
		box = new FlxSprite(-20, 45);
		if (pixel)
		{
			var sheet = "weeb/pixelUI/dialogueBox-pixel", prefix = "Text Box Appear", hold = 4;
			if (file.box == "pixel-angry")
			{
				sheet = "weeb/pixelUI/dialogueBox-senpaiMad";
				prefix = "SENPAI ANGRY IMPACT SPEECH";
			}
			else if (file.box == "pixel-evil")
			{
				sheet = "weeb/pixelUI/dialogueBox-evil";
				prefix = "Spirit Textbox spawn";
				hold = 11;
			}
			box.frames = Paths.getSparrowAtlas(sheet);
			box.animation.addByPrefix('open', prefix, 24, false);
			box.animation.addByIndices('normal', prefix, [hold], "", 24);
			// Sized on the opening frame exactly like the game, then (preview) straight to the open box
			box.animation.play('open');
			box.setGraphicSize(Std.int(box.width * PlayState.daPixelZoom * 0.9));
			box.updateHitbox();
			if (previewMode)
				box.animation.play('normal');
			box.screenCenter(X);
			if (file.box == "pixel-evil")
			{
				face = new FlxSprite(320, 170).loadGraphic(Paths.image('weeb/spiritFaceForward'));
				face.setGraphicSize(Std.int(face.width * 6));
				add(face);
			}
		}
		else
		{
			// Normal box: a rounded white panel along the bottom of the screen
			var w = FlxG.width - 120, h = 210;
			var bmp = new BitmapData(w, h, true, 0);
			var r = 24;
			roundRect(bmp, 0, 0, w, h, r, 0xFF000000);
			roundRect(bmp, 6, 6, w - 12, h - 12, r - 6, 0xFFFFFFFF);
			box.loadGraphic(bmp);
			box.setPosition(60, FlxG.height - h - 30);
		}
		boxBaseX = box.x;
		add(box);

		if (pixel)
		{
			dropText = new FlxText(242, 502, Std.int(FlxG.width * 0.6), "", 32);
			dropText.font = 'Pixel Arial 11 Bold';
			dropText.color = file.box == "pixel-evil" ? FlxColor.BLACK : 0xFFD89494;
			add(dropText);
			text = new FlxTypeText(240, 500, Std.int(FlxG.width * 0.6), "", 32);
			text.font = 'Pixel Arial 11 Bold';
			text.color = file.box == "pixel-evil" ? FlxColor.WHITE : 0xFF3F2021;
			hand = new FlxSprite(FlxG.width * 0.9, FlxG.height * 0.9).loadGraphic(Paths.image('weeb/pixelUI/hand_textbox'));
		}
		else
		{
			text = new FlxTypeText(box.x + 40, box.y + 30, Std.int(box.width - 80), "", 34);
			text.font = "assets/fonts/vcr.ttf";
			text.color = FlxColor.BLACK;
			hand = new FlxSprite(box.x + box.width - 60, box.y + box.height - 50).makeGraphic(24, 24, FlxColor.BLACK);
		}
		add(text);
		add(hand);
		hand.visible = false;
	}

	static function roundRect(b:BitmapData, x:Int, y:Int, w:Int, h:Int, r:Int, c:Int):Void
	{
		b.fillRect(new Rectangle(x + r, y, w - 2 * r, h), c);
		b.fillRect(new Rectangle(x, y + r, w, h - 2 * r), c);
		for (dy in 0...r)
		{
			var off = Std.int(r - Math.sqrt(r * r - (r - dy - 0.5) * (r - dy - 0.5)));
			b.fillRect(new Rectangle(x + off, y + dy, w - 2 * off, 1), c);
			b.fillRect(new Rectangle(x + off, y + h - 1 - dy, w - 2 * off, 1), c);
		}
	}

	static inline function lineText(l:DialogueLine):String
		return l.text.replace("\\n", "\n");

	/** Show line `i`. instant = the whole text at once (editor preview). **/
	public function showLine(i:Int, instant:Bool = false):Void
	{
		if (i < 0 || i >= file.lines.length)
			return;
		var prev = cur;
		cur = i;
		var l = file.lines[i];
		var speaker = portrait(l.portrait);
		var changed = prev < 0 || file.lines[prev].portrait != l.portrait;
		for (p in portraits)
			if (p != null && p != speaker)
			{
				p.visible = false;
				p.talking = false;
			}
		if (speaker != null)
		{
			var appear = !speaker.visible;
			speaker.visible = true;
			speaker.talk(l.expression, appear || changed);
		}

		// Box state: angry shakes the box
		box.x = boxBaseX;
		if (l.boxState == "angry" && !instant)
			shakeTime = 0.25;
		if (!pixel)
			box.color = l.boxState == "angry" ? 0xFFFFD0D0 : FlxColor.WHITE;

		var snd = l.sound != null && l.sound != "" ? l.sound : "pixelText";
		text.sounds = Paths.exists("sounds/" + snd + Paths.SOUND_EXT) ? [FlxG.sound.load(Paths.sound(snd), 0.6)] : null;
		hand.visible = false;
		if (instant)
		{
			text.sounds = null;
			text.resetText(lineText(l));
			text.start(0.001, true); // the text box only shows text once typing started: start it and finish at once
			text.skip();
			onTyped();
		}
		else
		{
			text.resetText(lineText(l));
			typing = true;
			text.start(l.speed > 0 ? l.speed : 0.04, true);
		}
	}

	function onTyped():Void
	{
		typing = false;
		hand.visible = true;
		for (p in portraits)
			if (p != null && p.visible)
				p.stopTalking();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (shakeTime > 0)
		{
			shakeTime -= elapsed;
			box.x = shakeTime > 0 ? boxBaseX + FlxG.random.float(-10, 10) : boxBaseX;
		}
		// Finished typing? (checked here: the text box's own "complete" signal isn't reliable after skip())
		if (typing && cur >= 0 && text.text == lineText(file.lines[cur]))
			onTyped();
		if (dropText != null)
		{
			dropText.text = text.text;
			dropText.alpha = text.alpha;
		}
		if (!opened)
		{
			if (previewMode || box.animation.curAnim == null || box.animation.curAnim.name != 'open' || box.animation.curAnim.finished)
			{
				if (pixel && box.animation.curAnim != null)
					box.animation.play('normal');
				opened = true;
				if (!previewMode)
					showLine(0);
			}
			return;
		}
		if (previewMode || ending)
			return;
		if (FlxG.keys.justPressed.ANY)
		{
			if (typing)
			{
				// First press finishes the line; the next one moves on
				text.skip();
				return;
			}
			FlxG.sound.play(Paths.sound('clickText'), 0.8);
			if (cur + 1 < file.lines.length)
				showLine(cur + 1);
			else
				finish();
		}
	}

	/** Fade out, then call finishThing (once). **/
	public function finish():Void
	{
		if (ending)
			return;
		ending = true;
		hand.visible = false;
		if (!previewMode && file.music != null && file.music != "" && FlxG.sound.music != null)
			FlxG.sound.music.fadeOut(1.2, 0);
		for (o in members)
			if (o != null)
				FlxTween.tween(o, {alpha: 0}, 1);
		new flixel.util.FlxTimer().start(1.2, function(_)
		{
			if (finishThing != null)
				finishThing();
			kill();
		});
	}
}
