package editors.menus;

import editors.AssetPicker.AssetLists;
import editors.notes.NoteTypeEditorState.ColorPopup;
import editors.ui.UI;
import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;

using StringTools;

/**
	Menus editor (final phase), four tabs:
	Main menu (button order / hiding, background, flash colour, version text) → data/mainmenu.json
	Title screen (logo, dancer, Press Enter, background, music, intro) → data/titlescreen.json, data/introText.txt
	Credits (sections, people, icons, roles, links, colours) → data/credits.txt of the mod you are working on
	Game over styles (dying character, sounds, music, zoom; which songs / characters use it) → data/gameover/<style>.json
	Everything saves into the mod you are working on.
**/
class MenusEditorState extends MusicBeatState
{
	public static var TABS = ["Main menu", "Title screen", "Credits", "Game over"];

	var tab:Int;
	var data:Dynamic;
	var savedText:String = "";
	var extraSaved:String = "";
	var titleTxt:FlxText;
	var binds:Array<Void->Void> = [];
	var refreshing:Bool = false;
	var toast:UIToast;
	var rows:FlxTypedGroup<FlxBasic>;
	var preview:FlxTypedGroup<FlxSprite>;
	var previewDirty:Bool = true;

	// title: random intro lines; credits: selected row; game over: style name
	var lines:Array<String> = [];
	var sel:Int = 0;
	var styleName:String = "default";
	var scroll:Int = 0;

	static inline var LX = 12;
	static inline var PX = 620;
	static inline var PY = 70;
	static inline var K = 0.5;

	public function new(tab:Int = 0, ?style:String)
	{
		super();
		this.tab = tab;
		if (style != null)
			styleName = style;
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		var tx = EditorTabs.add(this, TABS, tab, function(i) FlxG.switchState(new MenusEditorState(i)), confirmDiscard, 8, 4, 104);
		titleTxt = UI.text(tx, 7, 400, "", 13, UI.TEXT, true);
		add(titleTxt);
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S: saves into the mod you are working on"));
		bx -= 86;
		add(new UIButton(bx, 4, 82, 22, "Try it", tryIt, "Open the real menu (save first)"));

		add(UI.rect(0, 30, PX - 10, FlxG.height - 30, UI.PANEL_LIGHT));
		preview = new FlxTypedGroup<FlxSprite>();
		add(preview);
		rows = new FlxTypedGroup<FlxBasic>();

		switch (tab)
		{
			case 0:
				data = MenuData.mainMenu();
				buildMain();
			case 1:
				data = MenuData.title();
				lines = [for (l in MenuData.introLines()) l.join("--")];
				buildTitle();
			case 2:
				data = ownCredits();
				buildCredits();
			default:
				var names = MenuData.styleNames();
				if (names.indexOf(styleName) < 0)
					styleName = "default";
				data = MenuData.style(styleName);
				buildGameOver();
		}
		add(rows);
		savedText = snapshot();

		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		refresh();
		super.create();
	}

	// ------------------------------------------------------------------ shared helpers

	function snapshot():String
		return Json.stringify(data) + "|" + lines.join("\n") + "|" + styleName;

	function isDirty():Bool
		return snapshot() != savedText;

	function bind(f:Void->Void):Void
		binds.push(f);

	function field(k:String):Dynamic
		return Reflect.field(data, k);

	function setField(k:String, v:Dynamic):Void
	{
		Reflect.setField(data, k, v);
		changed();
	}

	function changed():Void
	{
		previewDirty = true;
		refresh();
	}

	function refresh():Void
	{
		refreshing = true;
		titleTxt.text = (tab == 3 ? "Style: " + styleName : TABS[tab]) + (isDirty() ? "  (not saved)" : "");
		for (b in binds)
			b();
		refreshing = false;
	}

	function label(x:Float, y:Float, t:String, w:Int = 130):Void
		add(UI.text(x, y + 3, w, t, 12, UI.TEXT));

	function heading(x:Float, y:Float, t:String):Void
		add(UI.text(x, y, 400, t, 13, UI.TEXT, true));

	function textRow(x:Float, y:Float, name:String, key:String, w:Int, tip:String):UITextField
	{
		label(x, y, name);
		var f:UITextField = null;
		f = new UITextField(x + 130, y, w, "", function(v)
		{
			if (!refreshing)
				setField(key, v);
		}, tip);
		add(f);
		bind(function()
		{
			var v:Dynamic = field(key);
			f.text = v == null ? "" : Std.string(v);
		});
		return f;
	}

	function numRow(x:Float, y:Float, name:String, key:String, step:Float, min:Float, max:Float, dec:Int, tip:String, ?w:Int = 110):Void
	{
		if (name != "")
			label(x, y, name);
		var st:UIStepper = null;
		st = new UIStepper(x + (name != "" ? 130 : 0), y, w, 0, step, min, max, dec, function(v)
		{
			if (!refreshing)
				setField(key, v);
		}, tip);
		add(st);
		bind(function()
		{
			var v:Dynamic = field(key);
			st.setValue(v == null ? 0 : v);
		});
	}

	function colorRow(x:Float, y:Float, name:String, key:String, def:Int, clearable:Bool, tip:String):Void
	{
		label(x, y, name);
		var sw = UI.box(x + 130, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
		add(sw);
		add(new UIButton(x + 158, y, 50, 22, "Pick", function()
		{
			new ColorPopup(MenuData.colorOf(field(key), def), function(c) setField(key, "#" + c.toHexString(false, false))).open();
		}, tip));
		if (clearable)
			add(new UIButton(x + 212, y, 50, 22, "None", function() setField(key, ""), "No colour"));
		bind(function()
		{
			var v:String = field(key);
			sw.color = v == null || v == "" ? 0xFF555555 : MenuData.colorOf(v, def);
		});
	}

	/** Copy a picture (and its .xml when there is one) into the working mod: images/<folder><name>. **/
	function importPicture(folder:String, then:String->Void, sheetOk:Bool = true):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			if (!path.toLowerCase().endsWith(".png"))
				return;
			var base = path.substr(0, path.length - 4);
			var name = Paths.formatSong(base.substr(base.lastIndexOf("/") + 1));
			var dest = Paths.savePath("images/" + folder + name);
			var dir = haxe.io.Path.directory(dest);
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			sys.io.File.copy(path, dest + ".png");
			if (sheetOk && sys.FileSystem.exists(base + ".xml"))
				sys.io.File.copy(base + ".xml", dest + ".xml");
			var cached = FlxG.bitmap.get(Paths.image(folder + name));
			if (cached != null)
				FlxG.bitmap.remove(cached);
			then(folder + name);
			toast.show("Copied to " + dest + ".png", UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a PNG (with its .xml for an animated sheet)");
		#end
	}

	function clearRows():Void
	{
		for (m in rows.members)
			if (m != null)
				m.destroy();
		rows.clear();
	}

	/** Put a sprite into the preview at game position (x, y), scaled down. **/
	function pv(spr:FlxSprite, x:Float, y:Float):FlxSprite
	{
		spr.scale.set(spr.scale.x * K, spr.scale.y * K);
		spr.updateHitbox();
		spr.x = PX + x * K;
		spr.y = PY + y * K;
		preview.add(spr);
		return spr;
	}

	function clearPreview():Void
	{
		for (m in preview.members)
			if (m != null)
				m.destroy();
		preview.clear();
		previewDirty = false;
	}

	function previewFrame():Void
	{
		// cover anything outside the preview box
		var w = Std.int(FlxG.width * K), h = Std.int(FlxG.height * K);
		preview.add(new FlxSprite(PX - 10, 30).makeGraphic(FlxG.width - PX + 10, PY - 30, UI.BG));
		preview.add(new FlxSprite(PX - 10, PY + h).makeGraphic(FlxG.width - PX + 10, FlxG.height - PY - h, UI.BG));
		preview.add(new FlxSprite(PX + w, PY).makeGraphic(FlxG.width - PX - w, h, UI.BG));
		preview.add(new FlxSprite(0, 30).makeGraphic(PX - 10, FlxG.height - 30, UI.PANEL_LIGHT));
		preview.add(new FlxSprite(PX - 10, PY).makeGraphic(10, h, UI.BG));
		preview.add(UI.text(PX, 44, w, "Preview", 11, UI.TEXT_QUIET));
	}

	function writeFile(path:String, content:String):Void
	{
		#if sys
		var dir = haxe.io.Path.directory(path);
		if (dir != "" && !sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(path))
		{
			if (!sys.FileSystem.exists("backups/menus"))
				sys.FileSystem.createDirectory("backups/menus");
			sys.io.File.copy(path, "backups/menus/" + haxe.io.Path.withoutDirectory(path) + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S"));
		}
		sys.io.File.saveContent(path, content);
		#end
	}

	// ------------------------------------------------------------------ main menu

	function buildMain():Void
	{
		heading(LX, 40, "Buttons (top to bottom)");
		buildMainRows();
		var y = 200.0;
		heading(LX, y, "Look");
		y += 26;
		textRow(LX, y, "Background", "background", 220, "Picture in images/ (e.g. menuBG)");
		add(new UIButton(LX + 356, y, 84, 22, "Picture…", function() importPicture("", function(n) setField("background", n), false),
			"Use your own PNG as the background"));
		y += 28;
		colorRow(LX, y, "Tint", "backgroundColor", 0xFFFFFFFF, true, "Colour the background picture");
		y += 28;
		colorRow(LX, y, "Flash colour", "flashColor", 0xFFFD719B, false, "The colour the background flashes when you pick a button");
		y += 28;
		textRow(LX, y, "Version text", "versionText", 440, "Bottom-left text; {engine} and {fnf} become the version numbers");
		y += 26;
		add(UI.text(LX + 130, y, 440, "{engine} and {fnf} become the version numbers. Buttons use images/mainmenu/menu_<name>.png when it exists.", 11,
			UI.TEXT_QUIET));
	}

	function buildMainRows():Void
	{
		clearRows();
		var list:Array<MenuData.MenuButton> = field("buttons");
		var y = 66.0;
		for (i in 0...list.length)
		{
			var b = list[i], ii = i;
			rows.add(UI.text(LX, y + 3, 140, b.id.toUpperCase(), 12, UI.TEXT));
			rows.add(new UICheckbox(LX + 150, y + 2, "Shown", b.hidden != true, function(v)
			{
				b.hidden = !v;
				if (list.filter(function(x) return x.hidden != true).length == 0)
				{
					b.hidden = false;
					toast.show("At least one button has to be shown", UI.DANGER);
					buildMainRows();
				}
				changed();
			}));
			rows.add(new UIButton(LX + 250, y, 26, 22, "↑", function() moveIn(list, ii, -1, buildMainRows)));
			rows.add(new UIButton(LX + 278, y, 26, 22, "↓", function() moveIn(list, ii, 1, buildMainRows)));
			y += 28;
		}
	}

	function moveIn(list:Array<Dynamic>, i:Int, d:Int, rebuild:Void->Void):Void
	{
		var j = i + d;
		if (j < 0 || j >= list.length)
			return;
		var t = list[i];
		list[i] = list[j];
		list[j] = t;
		rebuild();
		changed();
	}

	function previewMain():Void
	{
		var d:MenuData.MainMenuData = data;
		var key = Paths.exists('images/' + d.background + '.png') ? d.background : 'menuBG';
		var bg = new FlxSprite().loadGraphic(Paths.image(key));
		bg.setGraphicSize(Std.int(bg.width * 1.1));
		bg.updateHitbox();
		bg.antialiasing = true;
		if (d.backgroundColor != null && d.backgroundColor != "")
			bg.color = MenuData.colorOf(d.backgroundColor, 0xFFFFFFFF);
		pv(bg, (FlxG.width - bg.width) / 2, (FlxG.height - bg.height) / 2);
		var shown = [for (b in d.buttons) if (b.hidden != true) b.id];
		var gap = shown.length <= 4 ? 165.0 : 660.0 / shown.length;
		var tex = Paths.getSparrowAtlas('FNF_main_menu_assets');
		for (i in 0...shown.length)
		{
			var it = new FlxSprite();
			var own = 'mainmenu/menu_' + shown[i];
			it.frames = Paths.exists('images/' + own + '.png') ? Paths.getSparrowAtlas(own) : tex;
			it.animation.addByPrefix('idle', shown[i] + (i == 0 ? " white" : " basic"), 24);
			it.animation.play('idle');
			it.updateHitbox();
			it.antialiasing = true;
			pv(it, (FlxG.width - it.width) / 2, 40 + i * gap);
		}
		var v = new FlxText(0, 0, 0, d.versionText.replace("{engine}", CoolUtil.ENGINE_VERSION).replace("{fnf}", "0.2.7.1"), 16);
		v.setFormat("VCR OSD Mono", 16, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
		pv(v, 5, FlxG.height - 18);
	}

	// ------------------------------------------------------------------ title screen

	function buildTitle():Void
	{
		var y = 40.0;
		heading(LX, y, "Logo");
		y += 24;
		textRow(LX, y, "Picture", "logo", 200, "Picture or animated sheet in images/ (e.g. logoBumpin)");
		add(new UIButton(LX + 336, y, 84, 22, "Import…", function() importPicture("title/", function(n) setField("logo", n)),
			"Use your own PNG (with its .xml for an animated logo)"));
		y += 28;
		textRow(LX, y, "Animation", "logoAnim", 200, "Animation name in the sheet (plays on every beat)");
		add(new UICheckbox(LX + 340, y + 2, "Bump on beats", false, function(v) if (!refreshing) setField("logoBump", v),
			"For a still picture: grows a little on every beat"));
		bindCheck(LX + 340, y + 2, "logoBump");
		y += 28;
		label(LX, y, "X / Y / size");
		numRow(LX + 130, y, "", "logoX", 10, -2000, 2000, 0, "Logo X");
		numRow(LX + 246, y, "", "logoY", 10, -2000, 2000, 0, "Logo Y");
		numRow(LX + 362, y, "", "logoScale", 0.05, 0.05, 5, 2, "Logo size");
		y += 36;

		heading(LX, y, "Dancer");
		y += 24;
		label(LX, y, "Who");
		var dd:UIDropdown = null;
		dd = new UIDropdown(LX + 130, y, 200, ["Girlfriend (the game's)", "Your picture or sheet", "Nobody"], "Girlfriend (the game's)", function(v)
		{
			if (!refreshing)
				setField("dancer", v.startsWith("Girl") ? "gf" : (v.startsWith("Your") ? "own" : "none"));
		});
		add(dd);
		bind(function() dd.setSelected(field("dancer") == "own" ? "Your picture or sheet" : (field("dancer") == "none" ? "Nobody" : "Girlfriend (the game's)")));
		y += 28;
		textRow(LX, y, "Picture", "dancerImage", 200, "Your dancer's picture or sheet in images/");
		add(new UIButton(LX + 336, y, 84, 22, "Import…", function() importPicture("title/", function(n)
		{
			Reflect.setField(data, "dancer", "own");
			setField("dancerImage", n);
		}), "Use your own PNG (with its .xml to animate)"));
		y += 28;
		textRow(LX, y, "Animation", "dancerAnim", 200, "Animation name in your sheet (plays on every beat)");
		y += 28;
		label(LX, y, "X / Y / size");
		numRow(LX + 130, y, "", "dancerX", 10, -2000, 2000, 0, "Dancer X");
		numRow(LX + 246, y, "", "dancerY", 10, -2000, 2000, 0, "Dancer Y");
		numRow(LX + 362, y, "", "dancerScale", 0.05, 0.05, 5, 2, "Dancer size");
		y += 36;

		heading(LX, y, "Press Enter text, background and music");
		y += 24;
		textRow(LX, y, "Press Enter", "enterImage", 200, "Picture or sheet (animations \"Press Enter to Begin\" / \"ENTER PRESSED\")");
		add(new UIButton(LX + 336, y, 84, 22, "Import…", function() importPicture("title/", function(n) setField("enterImage", n))));
		y += 28;
		label(LX, y, "Its X / Y");
		numRow(LX + 130, y, "", "enterX", 10, -2000, 2000, 0, "Press Enter X");
		numRow(LX + 246, y, "", "enterY", 10, -2000, 2000, 0, "Press Enter Y");
		y += 28;
		colorRow(LX, y, "Background", "backgroundColor", 0xFF000000, false, "Background colour");
		add(new UIButton(LX + 214, y, 84, 22, "Picture…", function() importPicture("title/", function(n) setField("background", n), false),
			"A background picture (stretched over the screen)"));
		add(new UIButton(LX + 302, y, 60, 22, "None", function() setField("background", ""), "No background picture"));
		y += 28;
		label(LX, y, "Music");
		var mus = [for (m in AssetLists.files("music", ".ogg")) m.name];
		var md:UIDropdown = null;
		md = new UIDropdown(LX + 130, y, 200, mus, "freakyMenu", function(v) if (!refreshing) setField("music", v), "Menu music (music/ folder)");
		add(md);
		bind(function() md.setSelected(field("music")));
		label(LX + 346, y, "BPM", 40);
		numRow(LX + 380, y, "", "bpm", 1, 20, 400, 1, "The music's speed (the logo and dancer move to it)", 100);
		y += 36;
		heading(LX, y, "Intro");
		y += 24;
		add(new UIButton(LX, y, 190, 24, "Intro steps…", function() new IntroPopup(this).open(),
			"What shows on each beat before the title (text, picture, end)"));
		add(new UIButton(LX + 196, y, 190, 24, "Random lines…", function() new LinesPopup(this).open(),
			"The funny lines picked at random for the intro ({random1} / {random2})"));
	}

	function bindCheck(x:Float, y:Float, key:String):Void
	{
		// find the checkbox just added at (x, y) and keep it in step with the data
		var c:UICheckbox = null;
		for (m in members)
			if (Std.isOfType(m, UICheckbox) && cast(m, UICheckbox).x == x && cast(m, UICheckbox).y == y)
				c = cast m;
		if (c != null)
			bind(function() c.checked = field(key) == true);
	}

	function previewTitle():Void
	{
		var d:MenuData.TitleData = data;
		var bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFFFFFFFF);
		bg.color = MenuData.colorOf(d.backgroundColor, 0xFF000000);
		pv(bg, 0, 0);
		if (d.background != null && d.background != "" && Paths.exists('images/' + d.background + '.png'))
		{
			var p = new FlxSprite().loadGraphic(Paths.image(d.background));
			p.setGraphicSize(FlxG.width, FlxG.height);
			p.updateHitbox();
			pv(p, 0, 0);
		}
		if (d.dancer == "gf")
		{
			var g = new FlxSprite();
			g.frames = Paths.getSparrowAtlas('gfDanceTitle');
			g.animation.addByPrefix('a', 'gfDance', 24);
			g.animation.play('a');
			g.antialiasing = true;
			g.scale.set(d.dancerScale, d.dancerScale);
			g.updateHitbox();
			pv(g, d.dancerX, d.dancerY);
		}
		else if (d.dancer == "own")
			pv(TitleState.makeTitleSprite(d.dancerImage, d.dancerAnim, 0, 0, d.dancerScale), d.dancerX, d.dancerY);
		pv(TitleState.makeTitleSprite(d.logo, d.logoAnim, 0, 0, d.logoScale), d.logoX, d.logoY);
		pv(TitleState.makeTitleSprite(d.enterImage, "Press Enter to Begin", 0, 0, 1), d.enterX, d.enterY);
	}

	// ------------------------------------------------------------------ credits

	function ownCredits():Array<MenuData.CreditLine>
	{
		var p = Paths.savePath("data/credits.txt");
		#if sys
		if (sys.FileSystem.exists(p))
			return MenuData.parseCredits(sys.io.File.getContent(p));
		#end
		return [];
	}

	function buildCredits():Void
	{
		heading(LX, 40, "Your mod's credits");
		add(new UIButton(LX + 320, 38, 120, 22, "Add a person", function() addCredit(false)));
		add(new UIButton(LX + 444, 38, 120, 22, "Add a section", function() addCredit(true), "A title row, e.g. \"Artists\""));
		buildCreditRows();

		var x = PX, y = 440.0;
		heading(x, y, "Selected");
		y += 26;
		function credRow(name:String, key:String, tip:String)
		{
			label(x, y, name);
			var f:UITextField = null;
			f = new UITextField(x + 130, y, 400, "", function(v)
			{
				var c = cur();
				if (refreshing || c == null)
					return;
				Reflect.setField(c, key, v.trim());
				buildCreditRows();
				changed();
			}, tip);
			add(f);
			bind(function()
			{
				var c = cur();
				var v:Dynamic = c == null ? null : Reflect.field(c, key);
				f.text = v == null ? "" : Std.string(v);
				f.visible = c != null && (key == "name" || !MenuData.isSection(c));
			});
			y += 28;
		}
		credRow("Name", "name", "The name (or the section's title)");
		credRow("Role", "role", "What they did (shown at the bottom)");
		credRow("Link", "link", "A web page (Enter opens it), e.g. https://...");
		credRow("Icon", "icon", "Picture in images/credits/ or a health icon name (e.g. bf)");
		add(new UIButton(x + 536, y - 28, 84, 22, "Picture…", function()
		{
			if (cur() == null || MenuData.isSection(cur()))
				return;
			importPicture("credits/", function(n)
			{
				cur().icon = n.substr(8);
				buildCreditRows();
				changed();
			}, false);
		}, "Use a PNG as the icon (copied to images/credits/)"));
		label(x, y, "Colour");
		var sw = UI.box(x + 130, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
		add(sw);
		add(new UIButton(x + 158, y, 50, 22, "Pick", function()
		{
			var c = cur();
			if (c == null || MenuData.isSection(c))
				return;
			new ColorPopup(MenuData.colorOf(c.color, 0xFF9271FD), function(col)
			{
				c.color = col.toHexString(true, false).substr(1);
				changed();
			}).open();
		}, "The background colour while they are picked"));
		bind(function()
		{
			var c = cur();
			sw.color = c == null ? 0xFF555555 : MenuData.colorOf(c.color, 0xFF9271FD);
		});
	}

	function cur():MenuData.CreditLine
	{
		var list:Array<MenuData.CreditLine> = data;
		return sel >= 0 && sel < list.length ? list[sel] : null;
	}

	function addCredit(section:Bool):Void
	{
		var list:Array<MenuData.CreditLine> = data;
		list.insert(sel + 1 > list.length ? list.length : sel + 1, section ? {name: "New section"} : {
			name: "Someone",
			icon: "",
			role: "What they did",
			link: "",
			color: ""
		});
		sel = Std.int(Math.min(sel + 1, list.length - 1));
		buildCreditRows();
		changed();
	}

	function buildCreditRows():Void
	{
		clearRows();
		var list:Array<MenuData.CreditLine> = data;
		var y = 68.0;
		var max = Std.int((FlxG.height - 80) / 24);
		if (scroll > list.length - max)
			scroll = Std.int(Math.max(0, list.length - max));
		if (list.length == 0)
			rows.add(UI.text(LX, y, 560, "No credits in your mod yet. The game's credits are always shown after yours.", 12, UI.TEXT_QUIET));
		for (i in scroll...list.length)
		{
			if (y > FlxG.height - 30)
				break;
			var c = list[i], ii = i;
			var sec = MenuData.isSection(c);
			var b = new UIButton(LX + (sec ? 0 : 16), y, sec ? 470 : 454, 22, sec ? "— " + c.name + " —" : c.name + (c.role != null && c.role != "" ? "  ·  " + c.role : ""),
				function()
				{
					sel = ii;
					buildCreditRows();
					changed();
				});
			b.toggled = i == sel;
			rows.add(b);
			rows.add(new UIButton(LX + 474, y, 26, 22, "↑", function()
			{
				if (ii > 0)
					sel = ii - 1;
				moveIn(list, ii, -1, buildCreditRows);
			}));
			rows.add(new UIButton(LX + 502, y, 26, 22, "↓", function()
			{
				if (ii < list.length - 1)
					sel = ii + 1;
				moveIn(list, ii, 1, buildCreditRows);
			}));
			rows.add(new UIButton(LX + 530, y, 26, 22, "✕", function()
			{
				list.splice(ii, 1);
				if (sel >= list.length)
					sel = list.length - 1;
				buildCreditRows();
				changed();
			}, "Remove"));
			y += 24;
		}
	}

	function previewCredits():Void
	{
		var c = cur();
		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.setGraphicSize(Std.int(bg.width * 1.1));
		bg.updateHitbox();
		bg.color = c == null ? 0xFF9271FD : MenuData.colorOf(c.color, 0xFF9271FD);
		pv(bg, (FlxG.width - bg.width) / 2, (FlxG.height - bg.height) / 2);
		if (c == null)
			return;
		var sec = MenuData.isSection(c);
		var a = new Alphabet(0, 0, c.name == "" ? " " : c.name, sec, false);
		if (sec)
			a.color = FlxColor.YELLOW;
		pv(a, 90, 300);
		if (!sec)
		{
			var ic = CreditsState.makeIcon(c.icon);
			if (ic != null)
				pv(ic, 90 + a.width / K + 10, 300 + a.height / K / 2 - ic.height / 2);
			var t = new FlxText(0, 0, FlxG.width - 80, (c.role == null ? "" : c.role), 24);
			t.setFormat("assets/fonts/vcr.ttf", 24, FlxColor.WHITE, CENTER);
			pv(new FlxSprite().makeGraphic(FlxG.width, 70, 0x99000000), 0, FlxG.height - 70);
			pv(t, 40, FlxG.height - 56);
		}
	}

	// ------------------------------------------------------------------ game over

	function buildGameOver():Void
	{
		heading(LX, 40, "Styles");
		add(new UIButton(LX + 200, 38, 110, 22, "New style…", function()
		{
			UIDialog.prompt("New game over style", "Name of the style:", "my-style", function(n)
			{
				n = Paths.formatSong(n.trim());
				if (n == "")
					return;
				confirmDiscard(function()
				{
					var st = MenuData.style("default");
					writeFile(Paths.savePath("data/gameover/" + n + ".json"), Json.stringify(st, null, "\t"));
					FlxG.switchState(new MenusEditorState(3, n));
				});
			});
		}));
		var y = 68.0;
		for (n in MenuData.styleNames())
		{
			var nn = n;
			var b = new UIButton(LX, y, 300, 22, n + (MenuData.BUILT_IN_STYLES.indexOf(n) >= 0 ? "  (built in)" : ""), function()
			{
				if (nn != styleName)
					confirmDiscard(function() FlxG.switchState(new MenusEditorState(3, nn)));
			});
			b.toggled = n == styleName;
			add(b);
			y += 24;
			if (y > 300)
				break;
		}

		var x = LX;
		y = 330;
		heading(x, y, "This style");
		y += 26;
		label(x, y, "Dying character");
		var chars = [for (c in AssetLists.files("characters", ".json")) c.name];
		var cd:UIDropdown = null;
		cd = new UIDropdown(x + 130, y, 220, chars, "bf", function(v) if (!refreshing) setField("character", v),
			"Needs firstDeath, deathLoop and deathConfirm animations");
		add(cd);
		bind(function() cd.setSelected(field("character")));
		y += 28;
		var sounds = ["(none)"].concat([for (s in AssetLists.files("sounds", ".ogg")) s.name]);
		var music = ["(none)"].concat([for (s in AssetLists.files("music", ".ogg")) s.name]);
		function soundRow(name:String, key:String, list:Array<String>, isMusic:Bool, tip:String)
		{
			label(x, y, name);
			var d:UIDropdown = null;
			d = new UIDropdown(x + 130, y, 220, list, list[0], function(v) if (!refreshing) setField(key, v == "(none)" ? "" : v), tip);
			add(d);
			add(new UIButton(x + 356, y, 50, 22, "▶", function()
			{
				var v:String = field(key);
				if (v != null && v != "")
					FlxG.sound.play(isMusic ? Paths.music(v) : Paths.sound(v));
			}, "Listen"));
			bind(function()
			{
				var v:String = field(key);
				d.setSelected(v == null || v == "" ? "(none)" : v);
			});
			y += 28;
		}
		soundRow("Death sound", "deathSound", sounds, false, "Plays when the player dies (sounds/ folder)");
		soundRow("Loop music", "loopMusic", music, true, "Loops while waiting (music/ folder)");
		soundRow("Retry sound", "retrySound", music, true, "Plays when you press Enter to retry (music/ folder)");
		numRow(x, y, "Music BPM", "bpm", 1, 20, 400, 1, "Speed of the loop music");
		y += 28;
		numRow(x, y, "Camera zoom", "zoom", 0.05, 0.3, 3, 2, "How close the camera is (1 = normal)");
		y += 28;
		function listRow(name:String, key:String, tip:String)
		{
			label(x, y, name);
			var f:UITextField = null;
			f = new UITextField(x + 130, y, 440, "", function(v)
			{
				if (refreshing)
					return;
				var l = [for (p in v.split(",")) if (p.trim() != "") p.trim()];
				setField(key, l.length == 0 ? null : l);
			}, tip);
			add(f);
			bind(function()
			{
				var v:Array<String> = field(key);
				f.text = v == null ? "" : v.join(", ");
			});
			y += 28;
		}
		listRow("Used for songs", "songs", "Song names, separated by commas (these songs use this style)");
		listRow("Used for players", "characters", "Player characters, separated by commas (they use this style in every song)");
		add(UI.text(x + 130, y, 440, "Otherwise: \"pixel\" on pixel stages, \"default\" everywhere else.", 11, UI.TEXT_QUIET));
	}

	function previewGameOver():Void
	{
		pv(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF000000), 0, 0);
		var name:String = field("character");
		var ch:Character = null;
		try
		{
			ch = new Character(0, 0, name, true);
		}
		catch (e:Dynamic) {}
		if (ch == null)
			return;
		if (ch.animation.getByName('firstDeath') != null)
			ch.playAnim('firstDeath');
		var z:Null<Float> = field("zoom");
		if (z == null || z <= 0)
			z = 1;
		ch.scale.set(ch.scale.x * z, ch.scale.y * z);
		ch.updateHitbox();
		ch.offset.set(ch.offset.x * K, ch.offset.y * K);
		pv(ch, (FlxG.width - ch.width) / 2, (FlxG.height - ch.height) / 2);
		if (ch.animation.getByName('firstDeath') == null)
			preview.add(UI.text(PX + 10, PY + 10, 600, "This character has no firstDeath animation", 12, UI.DANGER));
	}

	// ------------------------------------------------------------------ save / try / leave

	function save():Void
	{
		var p = "";
		switch (tab)
		{
			case 0:
				p = Paths.saveTarget(Paths.resolve("data/mainmenu.json"), "data/mainmenu.json");
				writeFile(p, Json.stringify(data, null, "\t"));
			case 1:
				p = Paths.saveTarget(Paths.resolve("data/titlescreen.json"), "data/titlescreen.json");
				writeFile(p, Json.stringify(data, null, "\t"));
				writeFile(Paths.saveTarget(Paths.resolve("data/introText.txt"), "data/introText.txt"), lines.join("\n") + "\n");
			case 2:
				p = Paths.savePath("data/credits.txt");
				writeFile(p, MenuData.creditsText(data));
			default:
				p = Paths.saveTarget(Paths.resolve("data/gameover/" + styleName + ".json"), "data/gameover/" + styleName + ".json");
				var copy = Reflect.copy(data);
				writeFile(p, Json.stringify(copy, null, "\t"));
		}
		savedText = snapshot();
		refresh();
		toast.show("Saved " + p, UI.GOOD);
	}

	function tryIt():Void
	{
		if (isDirty())
		{
			UIDialog.message("Save first", "Save your changes first: the real menu reads the saved files.");
			return;
		}
		switch (tab)
		{
			case 0:
				FlxG.switchState(new MainMenuState());
			case 1:
				TitleState.replayIntro();
				FlxG.switchState(new TitleState());
			case 2:
				FlxG.switchState(new CreditsState());
			default:
				toast.show("Die in a song to see it (the style is picked by song and player)", UI.TEXT, 4);
		}
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your changes on this tab are not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function() FlxG.switchState(new editors.EditorHubState()));

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (previewDirty)
		{
			clearPreview();
			switch (tab)
			{
				case 0:
					previewMain();
				case 1:
					previewTitle();
				case 2:
					previewCredits();
				default:
					previewGameOver();
			}
			previewFrame();
		}
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			if (tab == 2 && FlxG.mouse.wheel != 0 && FlxG.mouse.screenX < PX)
			{
				scroll = Std.int(Math.max(0, scroll - FlxG.mouse.wheel));
				buildCreditRows();
			}
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
			if (FlxG.mouse.justPressed)
				refresh();
		}
	}

	// used by the popups
	public function introSteps():Array<MenuData.IntroStep>
		return field("intro");

	public function introLines():Array<String>
		return lines;

	public function setIntroLines(l:Array<String>):Void
	{
		lines = l;
		changed();
	}

	public function touched():Void
		changed();
}

/** The title screen intro: what shows on each beat. **/
class IntroPopup extends UIPopup
{
	var owner:MenusEditorState;
	var made:Array<FlxSprite> = [];

	static var ACTIONS = ["show", "add", "clear", "picture", "hidepicture", "end"];
	static var NAMES = [
		"show" => "Show text", "add" => "Add a line", "clear" => "Clear text", "picture" => "Show picture", "hidepicture" => "Hide picture",
		"end" => "End intro"
	];

	public function new(owner:MenusEditorState)
	{
		super();
		this.owner = owner;
		pw = 640;
		ph = 660;
		px = (FlxG.width - pw) / 2;
		py = (FlxG.height - ph) / 2;
		add(UI.box(px, py, Std.int(pw), Std.int(ph), UI.PANEL, UI.BORDER));
		add(UI.text(px + 14, py + 10, pw - 28, "Intro steps (beat · what · text). In text, | starts a new line; {random1} / {random2} are the random lines.", 12,
			UI.TEXT));
		build();
		add(new UIButton(px + 14, py + ph - 34, 110, 24, "Add a step", function()
		{
			var s = owner.introSteps();
			var last = s.length > 0 ? s[s.length - 1].beat : 0;
			s.push({beat: last + 1, action: "add", text: "text"});
			build();
			owner.touched();
		}));
		add(new UIButton(px + 130, py + ph - 34, 140, 24, "Back to the game's", function()
		{
			var s = owner.introSteps();
			s.splice(0, s.length);
			for (st in MenuData.defaultIntro())
				s.push(st);
			build();
			owner.touched();
		}));
		add(new UIButton(px + pw - 100, py + ph - 34, 86, 24, "Done", close));
	}

	function put(s:FlxSprite):Void
	{
		made.push(s);
		add(s);
	}

	function build():Void
	{
		for (m in made)
		{
			remove(m, true);
			m.destroy();
		}
		made = [];
		var s = owner.introSteps();
		var y = py + 50;
		for (i in 0...s.length)
		{
			if (y > py + ph - 64)
				break;
			var st = s[i], ii = i;
			var b = new UIStepper(px + 14, y, 90, st.beat, 1, 0, 999, 0, function(v)
			{
				st.beat = Std.int(v);
				owner.touched();
			}, "Beat");
			put(b);
			var d = new UIDropdown(px + 110, y, 130, [for (a in ACTIONS) NAMES.get(a)], NAMES.get(st.action), function(v)
			{
				for (a in ACTIONS)
					if (NAMES.get(a) == v)
						st.action = a;
				owner.touched();
			});
			put(d);
			var f = new UITextField(px + 246, y, 340, st.text == null ? "" : st.text.replace("\n", "|"), function(v)
			{
				st.text = v.replace("|", "\n");
				owner.touched();
			}, "Text (for Show text / Add a line)");
			put(f);
			put(new UIButton(px + 592, y, 30, 22, "✕", function()
			{
				s.splice(ii, 1);
				build();
				owner.touched();
			}));
			y += 26;
		}
	}
}

/** The random intro lines (data/introText.txt): "first part--second part". **/
class LinesPopup extends UIPopup
{
	var owner:MenusEditorState;
	var made:Array<FlxSprite> = [];
	var lines:Array<String>;

	public function new(owner:MenusEditorState)
	{
		super();
		this.owner = owner;
		lines = owner.introLines().copy();
		pw = 560;
		ph = 660;
		px = (FlxG.width - pw) / 2;
		py = (FlxG.height - ph) / 2;
		add(UI.box(px, py, Std.int(pw), Std.int(ph), UI.PANEL, UI.BORDER));
		add(UI.text(px + 14, py + 10, pw - 28, "Random intro lines: first part -- second part (one pair is picked each time)", 12, UI.TEXT));
		build();
		add(new UIButton(px + 14, py + ph - 34, 110, 24, "Add a line", function()
		{
			lines.push("first part--second part");
			build();
			owner.setIntroLines(lines.copy());
		}));
		add(new UIButton(px + pw - 100, py + ph - 34, 86, 24, "Done", close));
	}

	function put(s:FlxSprite):Void
	{
		made.push(s);
		add(s);
	}

	function build():Void
	{
		for (m in made)
		{
			remove(m, true);
			m.destroy();
		}
		made = [];
		var y = py + 40;
		for (i in 0...lines.length)
		{
			if (y > py + ph - 64)
				break;
			var ii = i;
			put(new UITextField(px + 14, y, 490, lines[i], function(v)
			{
				lines[ii] = v;
				owner.setIntroLines(lines.copy());
			}));
			put(new UIButton(px + 510, y, 30, 22, "✕", function()
			{
				lines.splice(ii, 1);
				build();
				owner.setIntroLines(lines.copy());
			}));
			y += 26;
		}
	}
}
