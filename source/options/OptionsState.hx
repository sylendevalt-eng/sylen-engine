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
	/** A number: Left/Right change it by `step` (Shift: x10) between `min` and `max`. **/
	NUMBER;
	/** One of `choices`: Left/Right cycle through them. **/
	CHOICE;
	/** Enter opens `open` (a screen). **/
	ACTION;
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
	@:optional var step:Float;
	@:optional var min:Float;
	@:optional var max:Float;
	/** NUMBER: what 0 is shown as (e.g. "Chart"). **/
	@:optional var zeroLabel:String;
	@:optional var choices:Array<{label:String, value:Dynamic}>;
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
					},
					{
						name: "Downscroll",
						desc: "Arrows at the bottom of the screen; notes scroll down to them.",
						kind: TOGGLE,
						get: function() return Settings.downscroll,
						set: function(v) Settings.downscroll = v
					},
					{
						name: "Middlescroll",
						desc: "Your arrows in the middle of the screen. The opponent's arrows are hidden.",
						kind: TOGGLE,
						get: function() return Settings.middlescroll,
						set: function(v) Settings.middlescroll = v
					},
					{
						name: "Dialogue in Freeplay",
						desc: "Song dialogue (before and after songs) also plays in Freeplay. It always plays in story mode.",
						kind: TOGGLE,
						get: function() return Settings.freeplayDialogue,
						set: function(v) Settings.freeplayDialogue = v
					},
					{
						name: "Ghost tapping",
						desc: "Pressing a key when there's no note to hit doesn't count as a miss.",
						kind: TOGGLE,
						get: function() return Settings.ghostTapping,
						set: function(v) Settings.ghostTapping = v
					},
					{
						name: "Scroll speed",
						desc: "Your own note speed for every song. CHART = use each chart's own speed. (SHIFT: bigger steps)",
						kind: NUMBER,
						step: 0.1,
						min: 0,
						max: 5,
						zeroLabel: "CHART",
						get: function() return Settings.scrollSpeed,
						set: function(v) Settings.scrollSpeed = v
					},
					{
						name: "Hit window",
						desc: "How far from a note's time a press still counts. NORMAL is the original game.",
						kind: CHOICE,
						choices: [
							{label: "STRICT (133 ms)", value: 133},
							{label: "NORMAL (166 ms)", value: 166},
							{label: "LENIENT (200 ms)", value: 200}
						],
						get: function() return Settings.hitWindow,
						set: function(v) Settings.hitWindow = v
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
					},
					{
						name: "Flashing lights",
						desc: "Off = no lightning flashes or other bright flashing effects.",
						kind: TOGGLE,
						get: function() return Settings.flashingLights,
						set: function(v) Settings.flashingLights = v
					},
					{
						name: "Camera zoom on beat",
						desc: "The camera bumps in on the beat (and on \"Add Camera Zoom\" events).",
						kind: TOGGLE,
						get: function() return Settings.camZooms,
						set: function(v) Settings.camZooms = v
					},
					{
						name: "Camera follows notes",
						desc: "The camera leans a little toward the direction of the note being sung.",
						kind: TOGGLE,
						get: function() return Settings.cameraOnNote,
						set: function(v) Settings.cameraOnNote = v
					},
					{
						name: "Low-end mode",
						desc: "For slow PCs: no stage animations, no note splashes, no smoothing, no camera zoom bumps.",
						kind: TOGGLE,
						get: function() return Settings.lowEnd,
						set: function(v) Settings.lowEnd = v
					}
				]
			},
			{
				name: "Notes",
				options: [
					{
						name: "Note skin",
						desc: "How the arrows look. Default, Pixel, Circles, Bars, or any skin in images/noteskins.",
						kind: CHOICE,
						choices: [for (n in notes.NoteArt.NoteSkins.list()) {label: n.toUpperCase(), value: n}],
						get: function() return Settings.noteSkin,
						set: function(v)
						{
							Settings.noteSkin = v;
							notes.NoteArt.NoteArt.clearCache();
						}
					},
					{
						name: "Always use my skin",
						desc: "On: your skin is used even when a song or mod sets its own. Off: songs with their own skin use it.",
						kind: TOGGLE,
						get: function() return Settings.alwaysMySkin,
						set: function(v) Settings.alwaysMySkin = v
					},
					{
						name: "Recolour all skins",
						desc: "Off: your note colours only change the default and pixel skins; other skins keep their own colours. On: every skin gets your colours.",
						kind: TOGGLE,
						get: function() return Settings.recolorAllSkins,
						set: function(v)
						{
							Settings.recolorAllSkins = v;
							notes.NoteArt.NoteArt.clearCache();
						}
					},
					{
						name: "Colour preset",
						desc: "Note colours made for colour blindness (Protanopia, Deuteranopia, Tritanopia), High contrast or Monochrome. Default = the original colours. Replaces your own colours.",
						kind: CHOICE,
						choices: [for (p in notes.NoteArt.NoteColors.PRESETS) {label: p.name.toUpperCase(), value: p.name}],
						get: function() return Settings.colorPreset,
						set: function(v) notes.NoteArt.NoteColors.applyPreset(v)
					},
					{
						name: "Note colours",
						desc: "Open the note colour editor: every lane of every key count, with a live preview.",
						kind: ACTION,
						get: null,
						set: function(v) {},
						open: function() FlxG.switchState(new editors.notes.NoteColorsState("options"))
					}
				]
			},
			{
				name: "HUD",
				options: [
					{
						name: "Health icons",
						desc: "Stationary: Boyfriend's icon stays at the right end of the health bar, the opponent's at the left. Legacy: they slide along the bar.",
						kind: CHOICE,
						choices: [{label: "STATIONARY", value: true}, {label: "LEGACY", value: false}],
						get: function() return Settings.stationaryIcons,
						set: function(v) Settings.stationaryIcons = v
					},
					{
						name: "Health bar style",
						desc: "Modern: each side in its character's colour. Legacy: the original red and green bar.",
						kind: CHOICE,
						choices: [{label: "MODERN", value: true}, {label: "LEGACY", value: false}],
						get: function() return Settings.modernHealthBar,
						set: function(v) Settings.modernHealthBar = v
					},
					{
						name: "Judgement counter",
						desc: "Shows how many Sick, Good, Bad and Shit hits and misses you have, on the left side during songs.",
						kind: CHOICE,
						choices: [{label: "OFF", value: false}, {label: "ON", value: true}],
						get: function() return Settings.judgementCounter,
						set: function(v) Settings.judgementCounter = v
					},
					{
						name: "Icon bop",
						desc: "How the health icons bounce on the beat. Psych: a smooth bounce. Classic: the original game's quick bump. Custom: the settings below.",
						kind: CHOICE,
						choices: [
							{label: "PSYCH", value: "psych"},
							{label: "CLASSIC", value: "classic"},
							{label: "NONE", value: "none"},
							{label: "CUSTOM", value: "custom"}
						],
						get: function() return hud.IconBop.style(),
						set: function(v) Settings.iconBop = v
					},
					{
						name: "Custom bop size",
						desc: "Custom icon bop: how much bigger the icons get on the beat (%).",
						kind: NUMBER,
						step: 5,
						min: 0,
						max: 100,
						get: function() return Settings.bopSize,
						set: function(v) Settings.bopSize = Std.int(v)
					},
					{
						name: "Custom bop every",
						desc: "Custom icon bop: bop every how many beats (1 = every beat, 2 = every other beat...).",
						kind: NUMBER,
						step: 1,
						min: 1,
						max: 8,
						get: function() return Settings.bopEvery,
						set: function(v) Settings.bopEvery = Std.int(v)
					},
					{
						name: "Custom bop speed",
						desc: "Custom icon bop: how fast the icons shrink back (1 = slow, 20 = very fast).",
						kind: NUMBER,
						step: 1,
						min: 1,
						max: 20,
						get: function() return Settings.bopSpeed,
						set: function(v) Settings.bopSpeed = Std.int(v)
					},
					{
						name: "Custom bop tilt",
						desc: "Custom icon bop: the icons tilt left and right by this many degrees on each bop (0 = no tilt).",
						kind: NUMBER,
						step: 5,
						min: 0,
						max: 45,
						get: function() return Settings.bopTilt,
						set: function(v) Settings.bopTilt = Std.int(v)
					},
					{
						name: "Always use my HUD",
						desc: "On: mods' and songs' own HUD layouts are ignored and your layout is always used.",
						kind: CHOICE,
						choices: [{label: "OFF", value: false}, {label: "ON", value: true}],
						get: function() return Settings.alwaysMyHud,
						set: function(v) Settings.alwaysMyHud = v
					},
					{
						name: "Song credit card",
						desc: "Shows the song's name, artist and charter when a song starts.",
						kind: CHOICE,
						choices: [{label: "ON", value: true}, {label: "OFF", value: false}],
						get: function() return Settings.songCard,
						set: function(v) Settings.songCard = v
					},
					{
						name: "HUD layout",
						desc: "Open the HUD Layout Editor: move and resize the health bar, score, time bar and the rest, with a live preview.",
						kind: ACTION,
						get: null,
						set: function(v) {},
						open: function() FlxG.switchState(new editors.hud.HudEditorState("options"))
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
	var startName:String = null;

	/** startCat: a category's number, or open one by name with startName (e.g. "HUD"). **/
	public function new(startCat:Int = -1, ?startName:String)
	{
		super();
		this.startCat = startCat;
		this.startName = startName;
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
		if (startName != null)
			for (i in 0...cats.length)
				if (cats[i].name == startName)
					startCat = i;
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

	static inline var VISIBLE = 9;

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
		var v:Dynamic = o.get == null ? null : o.get();
		return switch (o.kind)
		{
			case TOGGLE: v ? "< ON >" : "< OFF >";
			case PERCENT: "< " + Math.round(v * 100) + "% >";
			case MS: "< " + (v > 0 ? "+" : "") + v + " ms >";
			case NUMBER: "< " + (v == 0 && o.zeroLabel != null ? o.zeroLabel : Std.string(Math.round(v * 100) / 100)) + " >";
			case CHOICE:
				var label = Std.string(v);
				for (c in o.choices)
					if (c.value == v)
						label = c.label;
				"< " + label + " >";
			case ACTION: "[ Enter ]";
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
			// long pages scroll: at most VISIBLE rows, the chosen one kept in view
			var top = Std.int(Math.max(0, Math.min(curSel - Std.int(VISIBLE / 2), rows.length - VISIBLE)));
			for (k in 0...rows.length)
			{
				var shown = k >= top && k < top + VISIBLE;
				rows[k].name.visible = rows[k].value.visible = shown;
				rows[k].name.y = rows[k].value.y = 130 + (k - top) * 56;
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
			case NUMBER:
				var v:Float = o.get();
				v = Math.round((v + d * o.step * (FlxG.keys.pressed.SHIFT ? 10 : 1)) * 100) / 100;
				o.set(Math.max(o.min, Math.min(o.max, v)));
			case ACTION:
				return;
			case CHOICE:
				var i = 0;
				for (k in 0...o.choices.length)
					if (o.choices[k].value == o.get())
						i = k;
				o.set(o.choices[(i + d + o.choices.length) % o.choices.length].value);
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
				if ((o.kind == MS || o.kind == ACTION) && o.open != null)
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
