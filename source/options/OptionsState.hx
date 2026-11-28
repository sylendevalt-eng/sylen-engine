package options;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

enum OptionKind
{
	TOGGLE;
	PERCENT;
	/** A number of milliseconds: Left/Right change it, Enter opens `open`. **/
	MS;
}

typedef OptionDef =
{
	var name:String;
	var desc:String;
	var kind:OptionKind;
	var get:Void->Dynamic;
	var set:Dynamic->Void;
	/** Screen opened with Enter (for MS options). **/
	@:optional var open:Void->Void;
}

typedef OptionCategory =
{
	var name:String;
	var options:Array<OptionDef>;
	/** If set, choosing the category runs this instead of listing options. **/
	@:optional var onOpen:Void->Void;
}

/**
	Options menu: a list of categories, each opening a list of settings.
	Left/Right (or Enter) changes the highlighted setting, Esc goes back.
	New categories and settings are added in `categories()`.
**/
class OptionsState extends MusicBeatState
{
	var cats:Array<OptionCategory>;
	var curCat:Int = -1;
	var curSel:Int = 0;
	var catItems:FlxTypedGroup<Alphabet>;
	var rows:Array<{name:FlxText, value:FlxText}> = [];
	var rowGroup:FlxTypedGroup<FlxText>;
	var descText:FlxText;
	var titleText:FlxText;

	static function categories():Array<OptionCategory>
	{
		return [
			{
				name: "Controls",
				options: [],
				onOpen: function()
				{
					ControlsState.returnTo = "options";
					FlxG.switchState(new ControlsState(4));
				}
			},
			{
				name: "Gameplay",
				options: [
					{
						name: "Note offset",
						desc: "Notes arrive this many ms later (+) or earlier (-) to match your speakers. ENTER: calibrate by tapping along.",
						kind: MS,
						get: function() return Settings.noteOffset,
						set: function(v) Settings.noteOffset = Std.int(Math.max(-500, Math.min(500, v))),
						open: function() FlxG.switchState(new NoteOffsetState())
					}
				]
			},
			{
				name: "Graphics",
				options: [
					{
						name: "Show FPS counter",
						desc: "Shows frames per second in the top-left corner.",
						kind: TOGGLE,
						get: function() return Settings.showFPS,
						set: function(v) Settings.showFPS = v
					},
					{
						name: "Player note splashes",
						desc: "A splash on your arrow when you hit a note with a SICK! rating.",
						kind: TOGGLE,
						get: function() return Settings.playerSplashes,
						set: function(v) Settings.playerSplashes = v
					}
				]
			},
			{
				name: "Audio",
				options: [
					{
						name: "Master volume",
						desc: "Volume of the whole game. (The - and + keys also change it.)",
						kind: PERCENT,
						get: function() return FlxG.sound.volume,
						set: function(v) FlxG.sound.volume = v
					}
				]
			}
		];
	}

	var startCat:Int;

	/** startCat: open this category straight away (-1 = the category list). **/
	public function new(startCat:Int = -1)
	{
		super();
		this.startCat = startCat;
	}

	override function create()
	{
		cats = categories();
		var bg = new FlxSprite().loadGraphic('assets/images/menuDesat.png');
		bg.color = 0xFFea71fd;
		bg.setGraphicSize(Std.int(bg.width * 1.1));
		bg.updateHitbox();
		bg.screenCenter();
		bg.antialiasing = true;
		add(bg);

		catItems = new FlxTypedGroup<Alphabet>();
		add(catItems);
		for (i in 0...cats.length)
		{
			var a = new Alphabet(0, 0, cats[i].name, true, false);
			a.screenCenter(X);
			a.y = FlxG.height / 2 - cats.length * 45 + i * 90;
			catItems.add(a);
		}

		rowGroup = new FlxTypedGroup<FlxText>();
		add(rowGroup);

		titleText = new FlxText(0, 30, FlxG.width, "", 40);
		titleText.setFormat("assets/fonts/vcr.ttf", 40, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		titleText.borderSize = 2;
		add(titleText);

		var box = new FlxSprite(0, FlxG.height - 70).makeGraphic(FlxG.width, 70, 0x99000000);
		add(box);
		descText = new FlxText(40, FlxG.height - 56, FlxG.width - 80, "", 20);
		descText.setFormat("assets/fonts/vcr.ttf", 20, FlxColor.WHITE, CENTER);
		add(descText);

		showCategories();
		if (startCat >= 0 && startCat < cats.length)
			openCategory(startCat);
		super.create();
	}

	function showCategories():Void
	{
		curCat = -1;
		catItems.visible = true;
		rowGroup.clear();
		rows = [];
		titleText.text = "OPTIONS";
		changeSel(0);
	}

	function openCategory(i:Int):Void
	{
		curCat = i;
		catItems.visible = false;
		titleText.text = cats[i].name.toUpperCase();
		rowGroup.clear();
		rows = [];
		var opts = cats[i].options;
		for (k in 0...opts.length)
		{
			var y = 130 + k * 56;
			var n = new FlxText(120, y, 700, opts[k].name, 32);
			n.setFormat("assets/fonts/vcr.ttf", 32, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
			n.borderSize = 2;
			var v = new FlxText(FlxG.width - 520, y, 400, "", 32);
			v.setFormat("assets/fonts/vcr.ttf", 32, FlxColor.WHITE, RIGHT, OUTLINE, FlxColor.BLACK);
			v.borderSize = 2;
			rowGroup.add(n);
			rowGroup.add(v);
			rows.push({name: n, value: v});
		}
		curSel = 0;
		changeSel(0);
	}

	function valueText(o:OptionDef):String
	{
		var v:Dynamic = o.get();
		return switch (o.kind)
		{
			case TOGGLE: v ? "< ON >" : "< OFF >";
			case PERCENT: "< " + Math.round(v * 100) + "% >";
			case MS: "< " + (v > 0 ? "+" : "") + v + " ms >";
		}
	}

	function changeSel(d:Int):Void
	{
		var count = curCat < 0 ? cats.length : cats[curCat].options.length;
		if (d != 0)
			FlxG.sound.play('assets/sounds/scrollMenu' + TitleState.soundExt, 0.4);
		curSel = (curSel + d + count) % count;
		if (curCat < 0)
		{
			for (i in 0...catItems.members.length)
				catItems.members[i].alpha = i == curSel ? 1 : 0.6;
			descText.text = "Choose a category. More settings arrive in later updates.";
		}
		else
		{
			var opts = cats[curCat].options;
			for (k in 0...rows.length)
			{
				rows[k].value.text = valueText(opts[k]);
				var c = k == curSel ? FlxColor.YELLOW : FlxColor.WHITE;
				rows[k].name.color = c;
				rows[k].value.color = c;
			}
			descText.text = opts[curSel].desc;
		}
	}

	function changeValue(d:Int):Void
	{
		var o = cats[curCat].options[curSel];
		switch (o.kind)
		{
			case TOGGLE:
				o.set(!o.get());
			case PERCENT:
				var v:Float = o.get();
				v = Math.round((v + d * 0.1) * 10) / 10;
				o.set(Math.max(0, Math.min(1, v)));
			case MS:
				var v:Int = o.get();
				o.set(v + d * (FlxG.keys.pressed.SHIFT ? 10 : 1));
		}
		Settings.flush();
		FlxG.sound.play('assets/sounds/scrollMenu' + TitleState.soundExt, 0.4);
		changeSel(0);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (controls.UP_P)
			changeSel(-1);
		if (controls.DOWN_P)
			changeSel(1);
		if (curCat < 0)
		{
			if (controls.ACCEPT)
			{
				FlxG.sound.play('assets/sounds/confirmMenu' + TitleState.soundExt);
				if (cats[curSel].onOpen != null)
					cats[curSel].onOpen();
				else
					openCategory(curSel);
			}
			else if (controls.BACK)
			{
				FlxG.sound.play('assets/sounds/cancelMenu' + TitleState.soundExt);
				FlxG.switchState(new MainMenuState());
			}
		}
		else
		{
			var o = cats[curCat].options[curSel];
			if (controls.LEFT_P)
				changeValue(-1);
			if (controls.RIGHT_P)
				changeValue(1);
			if (controls.ACCEPT)
			{
				if (o.kind == MS && o.open != null)
				{
					FlxG.sound.play('assets/sounds/confirmMenu' + TitleState.soundExt);
					o.open();
					return;
				}
				if (o.kind != MS)
					changeValue(1);
			}
			if (controls.BACK)
			{
				FlxG.sound.play('assets/sounds/cancelMenu' + TitleState.soundExt);
				var c = curCat;
				showCategories();
				curSel = c;
				changeSel(0);
			}
		}
	}
}
