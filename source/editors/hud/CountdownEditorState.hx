package editors.hud;

import editors.AssetPicker.AssetLists;
import editors.AssetPicker.AssetPickerPopup;
import editors.ui.UI;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import haxe.Json;
import hud.Countdowns;

using StringTools;

/**
	Countdown Editor (Phase 3.9): countdown styles (data/countdowns/<name>.json).
	Each style: a picture and a sound for 3, 2, 1 and Go, how the pictures move, size, position, pixel look.
	Normal and Pixel are built in (read-only; "Make a copy"). Songs pick a style in the chart editor's Song tab.
**/
class CountdownEditorState extends MusicBeatState
{
	var name:String;
	var data:CountdownStyle;
	var savedText:String = "";
	var readOnly:Bool = false;
	var filePath:String = null;

	var titleTxt:FlxText;
	var roTxt:FlxText;
	var listGroup:FlxSpriteGroup;
	var binds:Array<Void->Void> = [];
	var refreshing:Bool = false;
	var toast:UIToast;
	var beatTime:Float = 0;
	var step:Int = -1;
	var looping:Bool = true;

	static inline var LW = 200;
	static inline var MX = 210;
	static inline var MW = 480;
	static inline var PX = 700;
	static inline var CROCHET = 600.0;
	static inline var PREVIEW_ZOOM = 0.44;

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;

		// preview on the right: a stage picture, the countdown drawn at 0.44x size
		add(UI.rect(PX, 40, FlxG.width - PX - 10, 420, 0xFF000000));
		var stageBack = new FlxSprite().loadGraphic(Paths.image('stageback'));
		stageBack.setGraphicSize(FlxG.width - PX - 10, 420);
		stageBack.updateHitbox();
		stageBack.setPosition(PX, 40);
		add(stageBack);
		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		var tx = editors.EditorTabs.add(this, editors.EditorTabs.HUD, 0, editors.EditorTabs.openHud, confirmDiscard);
		titleTxt = UI.text(tx, 7, 400, "", 13, UI.TEXT, true);
		add(titleTxt);
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S"));
		bx -= 108;
		add(new UIButton(bx, 4, 104, 22, "Make a copy", makeCopy));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "New", function() confirmDiscard(newStyle)));

		add(UI.rect(0, 30, LW, FlxG.height - 30, UI.PANEL_LIGHT));
		add(UI.text(12, 40, LW - 20, "Countdown styles", 13, UI.TEXT, true));
		listGroup = new FlxSpriteGroup();
		add(listGroup);
		add(UI.rect(MX - 4, 30, MW + 4, FlxG.height - 30, UI.PANEL_LIGHT));
		roTxt = UI.text(MX + 8, 40, MW - 20, "Built in: read-only. Press \"Make a copy\" to make your own version.", 11, 0xFFFFC060);
		add(roTxt);
		buildFields();

		add(UI.text(PX, 470, FlxG.width - PX - 10, "Preview: the countdown at 100 BPM, again and again.", 11, UI.TEXT_QUIET));
		add(new UIButton(PX, 494, 120, 24, "Play once", function()
		{
			looping = false;
			restart();
		}));
		var lc:UICheckbox = null;
		lc = new UICheckbox(PX + 132, 497, "Loop", true, function(v)
		{
			looping = v;
			if (v)
				restart();
		});
		add(lc);
		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		openStyle("Normal");
		super.create();
	}

	// ------------------------------------------------------------------ fields

	function bind(f:Void->Void):Void
		binds.push(f);

	function edit(f:Void->Void):Void
	{
		if (readOnly)
		{
			toast.show("Built-in styles can't be changed: press \"Make a copy\"", UI.DANGER, 3);
			refresh();
			return;
		}
		f();
		refresh();
	}

	function buildFields():Void
	{
		var x = MX + 8, y = 64.0, fx = MX + 130;
		function label(t:String)
			add(UI.text(x, y + 3, 120, t, 12, UI.TEXT));
		label("Name");
		var nf:UITextField = null;
		nf = new UITextField(fx, y, 220, "", function(v)
		{
			if (refreshing)
				return;
			v = v.trim();
			if (v == "" || v == name)
				return refresh();
			if (readOnly)
				return edit(function() {});
			if (Countdowns.list().indexOf(v) >= 0)
			{
				toast.show("There is already a style called \"" + v + "\"", UI.DANGER, 3);
				return refresh();
			}
			name = v;
			filePath = null;
			savedText = "";
			buildList();
			refresh();
		}, "The style's name (songs pick it by this name)");
		add(nf);
		bind(function() nf.text = name);
		y += 32;
		label("Movement");
		var md:UIDropdown = null;
		md = new UIDropdown(fx, y, 220, Countdowns.MOTION_NAMES, Countdowns.MOTION_NAMES[0], function(v)
		{
			if (!refreshing)
				edit(function() data.motion = Countdowns.MOTIONS[Countdowns.MOTION_NAMES.indexOf(v)]);
		}, "How each picture moves");
		add(md);
		bind(function()
		{
			var i = Countdowns.MOTIONS.indexOf(data.motion);
			md.setSelected(Countdowns.MOTION_NAMES[i < 0 ? 0 : i]);
		});
		y += 32;
		label("Size");
		var sz = new UIStepper(fx, y, 100, 1, 0.05, 0.1, 5, 2, function(v)
		{
			if (!refreshing)
				edit(function() data.scale = v == 1 ? null : v);
		}, "1 = the picture's own size (pixel styles: 6x)");
		add(sz);
		var px:UICheckbox = null;
		px = new UICheckbox(fx + 116, y + 2, "Pixel art (6x, sharp)", false, function(v)
		{
			if (!refreshing)
				edit(function() data.pixel = v ? true : null);
		}, "For small pixel pictures, like the Week 6 ones");
		add(px);
		bind(function()
		{
			sz.setValue(data.scale != null ? data.scale : 1);
			px.checked = data.pixel == true;
		});
		y += 32;
		label("Move X / Y");
		var sx = new UIStepper(fx, y, 100, 0, 10, -1280, 1280, 0, function(v)
		{
			if (!refreshing)
				edit(function() data.x = v == 0 ? null : v);
		}, "Pixels right of the centre");
		var sy = new UIStepper(fx + 110, y, 100, 0, 10, -720, 720, 0, function(v)
		{
			if (!refreshing)
				edit(function() data.y = v == 0 ? null : v);
		}, "Pixels below the centre");
		add(sx);
		add(sy);
		bind(function()
		{
			sx.setValue(data.x != null ? data.x : 0);
			sy.setValue(data.y != null ? data.y : 0);
		});
		y += 32;
		label("Volume");
		var vol = new UIStepper(fx, y, 100, 0.6, 0.1, 0, 1, 1, function(v)
		{
			if (!refreshing)
				edit(function() data.volume = v == 0.6 ? null : v);
		});
		add(vol);
		bind(function() vol.setValue(data.volume != null ? data.volume : 0.6));
		y += 44;

		var sounds = [for (s in AssetLists.files("sounds", ".ogg")) s.name];
		for (i in 0...4)
		{
			var ii = i;
			add(UI.text(x, y, 120, "Step " + Countdowns.STEP_NAMES[i], 13, UI.TEXT, true));
			y += 24;
			label("Picture");
			var pf:UITextField = null;
			pf = new UITextField(fx, y, 220, "", function(v)
			{
				if (!refreshing)
					edit(function() data.steps[ii].image = v.trim() == "" ? null : v.trim());
			}, "images/ key (empty = no picture on this step)");
			add(pf);
			add(new UIButton(fx + 226, y, 30, 22, "…", function()
			{
				var cur = data.steps[ii].image;
				AssetPickerPopup.show("image", cur == null ? "" : cur, AssetLists.forKind("image"), function(v) edit(function() data.steps[ii].image = v));
			}));
			bind(function() pf.text = data.steps[ii].image == null ? "" : data.steps[ii].image);
			y += 28;
			label("Sound");
			var sd:UIDropdown = null;
			sd = new UIDropdown(fx, y, 220, ["(none)"].concat(sounds), "(none)", function(v)
			{
				if (!refreshing)
					edit(function() data.steps[ii].sound = v == "(none)" ? null : v);
			}, "Sound on this step");
			add(sd);
			add(new UIButton(fx + 226, y, 50, 22, "Play", function()
			{
				var snd = data.steps[ii].sound;
				if (snd != null && Paths.exists('sounds/' + snd + '.ogg'))
					FlxG.sound.play(Paths.sound(snd), data.volume != null ? data.volume : 0.6);
			}));
			bind(function() sd.setSelected(data.steps[ii].sound == null ? "(none)" : data.steps[ii].sound));
			y += 36;
		}
	}

	function refresh():Void
	{
		refreshing = true;
		titleTxt.text = name + (readOnly ? "  (built in)" : "") + (isDirty() ? "  (not saved)" : "");
		roTxt.visible = readOnly;
		for (b in binds)
			b();
		refreshing = false;
	}

	function isDirty():Bool
		return !readOnly && Json.stringify(data) != savedText;

	function buildList():Void
	{
		for (m in listGroup.members)
			if (m != null)
				m.destroy();
		listGroup.clear();
		var y = 64.0;
		var all = Countdowns.list();
		if (all.indexOf(name) < 0)
			all.push(name);
		for (n in all)
		{
			var nn = n;
			var b = new UIButton(8, y, LW - 16, 24, n + (Countdowns.BUILT_IN.indexOf(n) >= 0 ? "  ·  built in" : ""), function() if (nn != name)
				confirmDiscard(function() openStyle(nn)));
			b.toggled = n == name;
			listGroup.add(b);
			y += 27;
		}
	}

	function openStyle(n:String):Void
	{
		var c = Countdowns.get(n);
		if (c == null)
			return;
		name = n;
		readOnly = c.builtIn == true;
		filePath = c.file;
		data = Json.parse(Json.stringify(c));
		for (f in ["name", "file", "builtIn"])
			Reflect.deleteField(data, f);
		savedText = Json.stringify(data);
		buildList();
		refresh();
		restart();
	}

	function uniqueName(base:String):String
	{
		var all = Countdowns.list();
		var n = base, i = 2;
		while (all.indexOf(n) >= 0)
			n = base + " " + (i++);
		return n;
	}

	function newStyle():Void
	{
		name = uniqueName("My Countdown");
		data = Json.parse(Json.stringify(Countdowns.builtIn("Normal")));
		for (f in ["name", "file", "builtIn"])
			Reflect.deleteField(data, f);
		data.motion = "pop";
		readOnly = false;
		filePath = null;
		savedText = "";
		buildList();
		refresh();
		restart();
	}

	function makeCopy():Void
	{
		var copy = Json.stringify(data);
		var n = uniqueName(name + " copy");
		confirmDiscard(function()
		{
			name = n;
			data = Json.parse(copy);
			readOnly = false;
			filePath = null;
			savedText = "";
			buildList();
			refresh();
			toast.show("Copy made: change it, then Save", UI.GOOD);
		});
	}

	function save():Void
	{
		if (readOnly)
		{
			toast.show("Built-in styles can't be saved: press \"Make a copy\"", UI.DANGER, 3);
			return;
		}
		var p = Paths.saveTarget(filePath, "data/countdowns/" + name + ".json");
		#if sys
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/countdowns"))
				sys.FileSystem.createDirectory("backups/countdowns");
			sys.io.File.copy(p, "backups/countdowns/" + name + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".json");
		}
		#end
		Countdowns.save(data, p);
		filePath = p;
		savedText = Json.stringify(data);
		buildList();
		refresh();
		toast.show("Saved " + p, UI.GOOD);
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to \"" + name + "\" are not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function()
		{
			FlxG.switchState(new editors.EditorHubState());
		});

	// ------------------------------------------------------------------ preview

	function restart():Void
	{
		beatTime = 0;
		step = -1;
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (data != null && step < 6)
		{
			beatTime += elapsed * 1000;
			var s = Std.int(beatTime / CROCHET);
			if (s != step)
			{
				step = s;
				var st:CountdownStyle = cast data;
				if (step >= 0 && step <= 3)
					Countdowns.playStep(st, step, CROCHET, true, function(spr)
					{
						// shrink into the preview box, keeping the place relative to the screen centre
						var cx = spr.x + spr.width / 2 - FlxG.width / 2, cy = spr.y + spr.height / 2 - FlxG.height / 2;
						spr.scale.scale(PREVIEW_ZOOM);
						spr.updateHitbox();
						spr.x = PX + (FlxG.width - PX - 10) / 2 + cx * PREVIEW_ZOOM - spr.width / 2;
						spr.y = 40 + 210 + cy * PREVIEW_ZOOM - spr.height / 2;
						add(spr);
					}, null, function(w) toast.show(w, UI.DANGER, 3));
				if (step == 5 && looping)
					restart();
			}
		}
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
		}
	}
}
