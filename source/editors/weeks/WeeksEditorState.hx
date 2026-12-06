package editors.weeks;

import editors.AssetPicker.AssetLists;
import editors.AssetPicker.AssetPickerPopup;
import editors.notes.NoteTypeEditorState.ColorPopup;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;

using StringTools;

/**
	Weeks & Freeplay editor (final phase): story weeks and their songs (weeks/<name>.json, Psych Engine format).
	Week: name, story text, difficulties, locking (week before / locked / hidden until unlocked), hide in story mode
	or Freeplay, background, title picture, the three menu characters. Songs: name, Freeplay icon and colour, order.
	Menu characters: picked from the list, made from a game character's own spritesheet, or imported from a sheet;
	size, place and flip are set on the live preview of the story menu.
	Saves into the mod you are working on (the game's own weeks are copied there).
**/
class WeeksEditorState extends MusicBeatState
{
	var weeks:Array<WeekData> = [];
	var file:String = "";
	var data:Dynamic;
	var savedText:String = "";
	var mod:String = "";

	var titleTxt:FlxText;
	var listGroup:FlxSpriteGroup;
	var songGroup:FlxTypedGroup<flixel.FlxBasic>;
	var binds:Array<Void->Void> = [];
	var refreshing:Bool = false;
	var toast:UIToast;
	var charDrops:Array<UIDropdown> = [];
	var charSel:Int = 0;

	// preview
	var preview:FlxTypedGroup<FlxSprite>;
	var previewDirty:Bool = true;

	static inline var LW = 210;
	static inline var MX = 218;
	static inline var MW = 470;
	static inline var PX = 700;
	static inline var K = 0.44;

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		titleTxt = UI.text(12, 7, 600, "", 13, UI.TEXT, true);
		add(titleTxt);
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S: saves the week in the mod you are working on"));
		bx -= 116;
		add(new UIButton(bx, 4, 112, 22, "Story menu", function() confirmDiscard(function() FlxG.switchState(new StoryMenuState())),
			"Look at it in the real story menu"));
		bx -= 100;
		add(new UIButton(bx, 4, 96, 22, "New week", function() confirmDiscard(newWeek)));

		add(UI.rect(0, 30, LW, FlxG.height - 30, UI.PANEL_LIGHT));
		add(UI.text(10, 38, LW - 20, "Weeks (menu order)", 13, UI.TEXT, true));
		listGroup = new FlxSpriteGroup();
		add(listGroup);
		add(UI.rect(MX - 4, 30, MW + 8, FlxG.height - 30, UI.PANEL_LIGHT));
		buildFields();

		preview = new FlxTypedGroup<FlxSprite>();
		add(preview);
		buildCharacterPanel();

		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		weeks = WeekData.load();
		openWeek(weeks.length > 1 ? weeks[1].file : (weeks.length > 0 ? weeks[0].file : null));
		super.create();
	}

	// ------------------------------------------------------------------ helpers

	function bind(f:Void->Void):Void
		binds.push(f);

	function field(name:String):Dynamic
		return Reflect.field(data, name);

	function setField(name:String, v:Dynamic):Void
	{
		Reflect.setField(data, name, v);
		changed();
	}

	function changed():Void
	{
		previewDirty = true;
		refresh();
	}

	function label(x:Float, y:Float, t:String, w:Int = 120):Void
		add(UI.text(x, y + 3, w, t, 12, UI.TEXT));

	// ------------------------------------------------------------------ fields

	function buildFields():Void
	{
		var x = MX + 8, fx = MX + 120, y = 40.0;
		label(x, y, "File name");
		var ff:UITextField = null;
		ff = new UITextField(fx, y, 150, "", function(v)
		{
			if (refreshing)
				return;
			v = Paths.formatSong(v.trim());
			if (v == "" || v == file)
				return refresh();
			file = v;
			savedText = "";
			buildList();
			changed();
			toast.show("Renamed: saving makes weeks/" + v + ".json (the old file is kept)", UI.TEXT, 3);
		}, "The week's file name (weeks/<name>.json); also the title picture's name");
		add(ff);
		bind(function() ff.text = file);
		add(UI.text(fx + 158, y + 3, 190, "", 11, UI.TEXT_QUIET));
		y += 28;
		function textRow(name:String, key:String, tip:String, w:Int = 330)
		{
			label(x, y, name);
			var f:UITextField = null;
			f = new UITextField(fx, y, w, "", function(v)
			{
				if (!refreshing)
					setField(key, v.trim());
			}, tip);
			add(f);
			bind(function()
			{
				var v:Dynamic = field(key);
				f.text = v == null ? "" : Std.string(v);
			});
			y += 28;
		}
		textRow("Week name", "weekName", "Shown as the week's title when it has no title picture (e.g. Week 1)");
		textRow("Story text", "storyName", "The text at the top right of the story menu (e.g. DADDY DEAREST)");
		textRow("Difficulties", "difficulties", "Comma-separated, e.g. Easy, Normal, Hard (empty = Easy, Normal, Hard)");
		label(x, y, "Background");
		var bgf:UITextField = null;
		bgf = new UITextField(fx, y, 150, "", function(v)
		{
			if (!refreshing)
				setField("weekBackground", v.trim());
		}, "images/menubackgrounds/menu_<name>.png (empty or missing = the yellow strip)");
		add(bgf);
		bind(function() bgf.text = field("weekBackground") == null ? "" : field("weekBackground"));
		add(new UIButton(fx + 156, y, 86, 22, "Picture…", function() importPicture("menubackgrounds/menu_", function(n) setField("weekBackground", n)),
			"Use a PNG as the background (copied into your mod)"));
		add(new UIButton(fx + 248, y, 82, 22, "Title pic…", function() importPicture("storymenu/", null, file),
			"Use a PNG as the week's title picture (storymenu/<file>.png)"));
		y += 32;
		label(x, y, "Week before");
		var wb:UIDropdown = null;
		wb = new UIDropdown(fx, y, 150, ["(none)"], "(none)", function(v)
		{
			if (!refreshing)
				setField("weekBefore", v == "(none)" ? "" : v);
		}, "The week that must be beaten to unlock this one");
		add(wb);
		bind(function()
		{
			wb.setOptions(["(none)"].concat([for (w in weeks) if (w.file != file) w.file]));
			var v:Dynamic = field("weekBefore");
			wb.setSelected(v == null || v == "" ? "(none)" : v);
		});
		function check(cx:Float, cy:Float, text:String, key:String, invert:Bool, tip:String)
		{
			var c:UICheckbox = null;
			c = new UICheckbox(cx, cy, text, false, function(v)
			{
				if (!refreshing)
					setField(key, invert ? !v : v);
			}, tip);
			add(c);
			bind(function()
			{
				var v:Dynamic = field(key);
				c.checked = invert ? v == false : v == true;
			});
		}
		check(fx + 160, y + 2, "Locked at the start", "startUnlocked", true, "Locked until the week before is beaten");
		y += 26;
		check(x, y, "Hidden until unlocked", "hiddenUntilUnlocked", false, "Not shown in the story menu while locked");
		check(x + 170, y, "Hide in story mode", "hideStoryMode", false, "Only in Freeplay");
		check(x + 320, y, "Hide in Freeplay", "hideFreeplay", false, "Only in story mode");
		y += 34;

		add(UI.text(x, y, 300, "Songs (name · Freeplay icon · colour)", 13, UI.TEXT, true));
		add(new UIButton(MX + MW - 120, y - 3, 120, 22, "Add a song…", addSong, "Add one of the game's songs"));
		y += 24;
		songGroup = new FlxTypedGroup<flixel.FlxBasic>();
		add(songGroup);
		songY = y;
	}

	var songY:Float = 0;

	function buildSongRows():Void
	{
		for (m in songGroup.members)
			if (m != null)
				m.destroy();
		songGroup.clear();
		var list:Array<Dynamic> = field("songs");
		if (list == null)
			return;
		var x = MX + 8, y = songY;
		var icons = [for (f in AssetLists.files("images/icons", ".png")) f.name.startsWith("icon-") ? f.name.substr(5) : f.name];
		for (i in 0...list.length)
		{
			var ii = i;
			var s:Array<Dynamic> = list[i];
			var nf = new UITextField(x, y, 150, Std.string(s[0]), function(v)
			{
				if (!refreshing && v.trim() != "")
				{
					s[0] = v.trim();
					changed();
				}
			}, "The song's name (its folder in data/ and songs/)");
			songGroup.add(nf);
			var cur = s.length > 1 && s[1] != null ? Std.string(s[1]) : "face";
			var idd = new UIDropdown(x + 156, y, 110, icons.indexOf(cur) >= 0 ? icons : [cur].concat(icons), cur, function(v)
			{
				s[1] = v;
				changed();
			}, "Freeplay icon");
			songGroup.add(idd);
			var rgb:Array<Dynamic> = s.length > 2 && Std.isOfType(s[2], Array) ? s[2] : [146, 113, 253];
			var sw = UI.box(x + 272, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
			sw.color = FlxColor.fromRGB(Std.int(rgb[0]), Std.int(rgb[1]), Std.int(rgb[2]));
			songGroup.add(sw);
			songGroup.add(new UIButton(x + 298, y, 44, 22, "Pick", function()
			{
				new ColorPopup(FlxColor.fromRGB(Std.int(rgb[0]), Std.int(rgb[1]), Std.int(rgb[2])), function(c)
				{
					while (s.length < 3)
						s.push(s.length == 1 ? "face" : null);
					s[2] = [c.red, c.green, c.blue];
					buildSongRows();
					changed();
				}).open();
			}, "Freeplay background colour"));
			songGroup.add(new UIButton(x + 346, y, 26, 22, "↑", function() moveSong(ii, -1)));
			songGroup.add(new UIButton(x + 374, y, 26, 22, "↓", function() moveSong(ii, 1)));
			songGroup.add(new UIButton(x + 402, y, 26, 22, "✕", function()
			{
				list.splice(ii, 1);
				buildSongRows();
				changed();
			}, "Take this song out of the week"));
			y += 26;
			if (y > FlxG.height - 30)
				break;
		}
	}

	function moveSong(i:Int, d:Int):Void
	{
		var list:Array<Dynamic> = field("songs");
		var j = i + d;
		if (j < 0 || j >= list.length)
			return;
		var t = list[i];
		list[i] = list[j];
		list[j] = t;
		buildSongRows();
		changed();
	}

	function addSong():Void
	{
		new UIListPopup(MX + 100, 300, 260, editors.chart.ChartEditorState.listGameSongs(), "", function(v)
		{
			var list:Array<Dynamic> = field("songs");
			if (list == null)
			{
				list = [];
				Reflect.setField(data, "songs", list);
			}
			var name = v.split("-").map(function(p) return p.charAt(0).toUpperCase() + p.substr(1)).join("-");
			list.push([name, "face", [146, 113, 253]]);
			buildSongRows();
			changed();
		}).open();
	}

	/** Copy a PNG into the working mod under images/<prefix><name>.png. **/
	function importPicture(prefix:String, then:String->Void, ?fixedName:String):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var name = fixedName != null ? fixedName : Paths.formatSong(path.substr(path.lastIndexOf("/") + 1).replace(".png", ""));
			var dest = Paths.savePath("images/" + prefix + name + ".png");
			var dir = haxe.io.Path.directory(dest);
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			sys.io.File.copy(path, dest);
			var cached = FlxG.bitmap.get(Paths.image(prefix + name));
			if (cached != null)
				FlxG.bitmap.remove(cached);
			if (then != null)
				then(name);
			previewDirty = true;
			toast.show("Copied to " + dest, UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a PNG");
		#end
	}

	// ------------------------------------------------------------------ characters

	function buildCharacterPanel():Void
	{
		var x = PX, y = 400.0;
		add(UI.text(x, y, 400, "Menu characters (opponent · player · girlfriend)", 13, UI.TEXT, true));
		y += 24;
		var slots = ["Opponent", "Player", "Girlfriend"];
		for (i in 0...3)
		{
			var ii = i;
			add(UI.text(x, y + 3, 90, slots[i], 12, UI.TEXT));
			var d:UIDropdown = null;
			d = new UIDropdown(x + 90, y, 180, ["(none)"].concat(MenuCharacters.list()), "(none)", function(v)
			{
				if (refreshing)
					return;
				var chars = weekChars();
				chars[ii] = v == "(none)" ? "" : v;
				charSel = ii;
				changed();
			}, "Who stands in this spot");
			add(d);
			charDrops.push(d);
			bind(function()
			{
				var c = weekChars()[ii];
				d.setOptions(["(none)"].concat(MenuCharacters.list()));
				d.setSelected(c == null || c == "" ? "(none)" : c);
			});
			add(new UIButton(x + 276, y, 60, 22, "Edit", function()
			{
				charSel = ii;
				editMenuChar();
			}, "Size, place, flip and animations (file-based characters)"));
			y += 26;
		}
		y += 6;
		add(new UIButton(x, y, 186, 24, "From a game character…", fromCharacter,
			"Use a character's own spritesheet (not the outline) for the picked spot"));
		add(new UIButton(x + 192, y, 186, 24, "Import a spritesheet…", importSheet, "Use your own Sparrow sheet (.png + .xml) for the picked spot"));
		y += 34;
		var hint = UI.text(x, y, FlxG.width - PX - 10, "", 11, UI.TEXT_QUIET);
		add(hint);
		bind(function() hint.text = "Picked spot: " + slots[charSel] + ". The game's outlined characters (bf, gf, dad, spooky, pico, mom, parents-christmas, senpai) can't be changed; make a file-based one with the buttons above.");
	}

	function weekChars():Array<String>
	{
		var c:Array<String> = field("weekCharacters");
		if (c == null)
		{
			c = ["dad", "bf", "gf"];
			Reflect.setField(data, "weekCharacters", c);
		}
		while (c.length < 3)
			c.push("");
		return c;
	}

	/** A menu character made from a game character's own spritesheet. **/
	function fromCharacter():Void
	{
		var chars = [for (c in AssetLists.files("characters", ".json")) c.name];
		new UIListPopup(PX + 20, 200, 260, chars, "", function(c)
		{
			var raw = Paths.getText('characters/' + c + '.json');
			if (raw == null)
				return;
			var d:Dynamic = null;
			try
			{
				d = Json.parse(chart.ChartIO.cleanJson(raw));
			}
			catch (e:Dynamic) {}
			if (d == null || !Reflect.isObject(d))
			{
				toast.show(c + ".json has a mistake in it", UI.DANGER, 3);
				return;
			}
			var anims:Array<Dynamic> = Std.is(d.animations, Array) ? [for (a in (d.animations : Array<Dynamic>)) if (a != null && Reflect.isObject(a)) a] : [];
			function prefixOf(names:Array<String>):String
			{
				for (n in names)
					for (a in anims)
						if (a.anim == n)
							return a.name;
				return anims.length > 0 ? anims[0].name : "";
			}
			var file:MenuCharacters.MenuCharFile = {
				image: d.image,
				scale: 0.55,
				position: [0, 30],
				idle_anim: prefixOf(["idle", "danceLeft"]),
				confirm_anim: prefixOf(["hey", "singUP", "idle"]),
				flipX: charSel == 1 && d.flip_x == true
			};
			var name = c + "-menu";
			var p = MenuCharacters.save(name, file);
			weekChars()[charSel] = name;
			changed();
			toast.show("Menu character \"" + name + "\" made from " + c + " (" + p + "). Press Edit to size and place it.", UI.GOOD, 4);
		}).open();
	}

	/** A menu character from your own Sparrow sheet. **/
	function importSheet():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var base = path.substr(0, path.length - 4);
			if (!path.toLowerCase().endsWith(".png") || !sys.FileSystem.exists(base + ".xml"))
			{
				UIDialog.message("Could not use this picture", "Choose a .png with an .xml file of the same name next to it (a Sparrow sheet).");
				return;
			}
			var name = Paths.formatSong(base.substr(base.lastIndexOf("/") + 1));
			var dir = Paths.savePath("images/menucharacters/");
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			sys.io.File.copy(path, dir + name + ".png");
			sys.io.File.copy(base + ".xml", dir + name + ".xml");
			var prefixes = sheetPrefixes(dir + name + ".xml");
			var file:MenuCharacters.MenuCharFile = {
				image: name,
				scale: 1,
				position: [0, 0],
				idle_anim: prefixes.length > 0 ? prefixes[0] : "",
				confirm_anim: prefixes.length > 1 ? prefixes[1] : (prefixes.length > 0 ? prefixes[0] : ""),
				flipX: false
			};
			MenuCharacters.save(name, file);
			NoteLayout.forgetSheet("menucharacters/" + name);
			weekChars()[charSel] = name;
			changed();
			editMenuChar();
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a character sheet (.png with .xml)");
		#end
	}

	public static function sheetPrefixes(xmlPath:String):Array<String>
	{
		var out:Array<String> = [];
		#if sys
		try
		{
			var x = Xml.parse(sys.io.File.getContent(xmlPath)).firstElement();
			for (s in x.elementsNamed("SubTexture"))
			{
				var n = s.get("name");
				var p = ~/[0-9]+$/.replace(n, "");
				if (out.indexOf(p) < 0)
					out.push(p);
			}
		}
		catch (e:Dynamic) {}
		#end
		return out;
	}

	function editMenuChar():Void
	{
		var name = weekChars()[charSel];
		if (name == null || name == "")
		{
			toast.show("Pick a character for this spot first", UI.DANGER, 3);
			return;
		}
		var file = MenuCharacters.load(name);
		if (file == null)
		{
			toast.show("\"" + name + "\" is one of the game's outlined characters: use the buttons below to make your own", UI.DANGER, 4);
			return;
		}
		new MenuCharPopup(name, file, function()
		{
			previewDirty = true;
		}).open();
	}

	// ------------------------------------------------------------------ list / open / save

	function buildList():Void
	{
		for (m in listGroup.members)
			if (m != null)
				m.destroy();
		listGroup.clear();
		var y = 62.0;
		var names = [for (w in weeks) w.file];
		if (file != null && names.indexOf(file) < 0)
			names.push(file);
		for (n in names)
		{
			var nn = n;
			var w = weeks.filter(function(x) return x.file == n)[0];
			var tag = w == null ? " · new" : (w.mod == "" ? "" : " · " + w.mod);
			var own = w != null && w.mod != "" && w.mod == Paths.workingMod();
			var b = new UIButton(6, y, own ? LW - 64 : LW - 12, 22, n + tag, function() if (nn != file) confirmDiscard(function() openWeek(nn)));
			b.toggled = n == file;
			listGroup.add(b);
			if (own)
			{
				listGroup.add(new UIButton(LW - 56, y, 24, 22, "↑", function() moveWeek(nn, -1), "Move up in the menus (your mod's weeks)"));
				listGroup.add(new UIButton(LW - 30, y, 24, 22, "↓", function() moveWeek(nn, 1), "Move down in the menus (your mod's weeks)"));
			}
			y += 24;
			if (y > FlxG.height - 30)
				break;
		}
	}

	/** Reorder the working mod's weeks (its weeks/weekList.txt). Story mode and Freeplay follow this order. **/
	function moveWeek(n:String, d:Int):Void
	{
		var wm = Paths.workingMod();
		var order = [for (w in weeks) if (w.mod == wm) w.file];
		var i = order.indexOf(n), j = i + d;
		if (i < 0 || j < 0 || j >= order.length)
			return;
		order[i] = order[j];
		order[j] = n;
		#if sys
		var dir = Paths.savePath("weeks/");
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(dir + "weekList.txt", order.join("\n") + "\n");
		#end
		weeks = WeekData.load();
		buildList();
	}

	function openWeek(n:String):Void
	{
		weeks = WeekData.load();
		var w = n == null ? null : weeks.filter(function(x) return x.file == n)[0];
		if (w == null)
		{
			newWeek();
			return;
		}
		file = w.file;
		mod = w.mod;
		data = Json.parse(Json.stringify(w.data));
		savedText = Json.stringify(data);
		buildList();
		buildSongRows();
		changed();
	}

	function newWeek():Void
	{
		var n = "week" + (weeks.length + 1), i = 2;
		while (weeks.filter(function(x) return x.file == n).length > 0)
			n = "myweek" + (i++);
		file = n;
		mod = Paths.workingMod();
		data = {
			songs: ([(["Bopeebo", "dad", [175, 102, 206]] : Array<Dynamic>)] : Array<Dynamic>),
			weekCharacters: ["dad", "bf", "gf"],
			weekBackground: "stage",
			weekBefore: "",
			storyName: "My week",
			weekName: "My Week",
			startUnlocked: true,
			hiddenUntilUnlocked: false,
			hideStoryMode: false,
			hideFreeplay: false,
			difficulties: ""
		};
		savedText = "";
		buildList();
		buildSongRows();
		changed();
	}

	function isDirty():Bool
		return Json.stringify(data) != savedText;

	function refresh():Void
	{
		refreshing = true;
		titleTxt.text = "Weeks & Freeplay  ·  " + file + (isDirty() ? "  (not saved)" : "");
		for (b in binds)
			b();
		refreshing = false;
	}

	function save():Void
	{
		var p = Paths.saveTarget(Paths.resolve('weeks/' + file + '.json'), 'weeks/' + file + '.json');
		#if sys
		var dir = haxe.io.Path.directory(p);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/weeks"))
				sys.FileSystem.createDirectory("backups/weeks");
			sys.io.File.copy(p, "backups/weeks/" + file + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".json");
		}
		sys.io.File.saveContent(p, Json.stringify(data, null, "\t"));
		// keep the mod's week order file up to date
		var listPath = dir + "/weekList.txt";
		var order = sys.FileSystem.exists(listPath) ? [for (l in sys.io.File.getContent(listPath).split("\n")) if (l.trim() != "") l.trim()] : [];
		if (order.indexOf(file) < 0)
		{
			order.push(file);
			sys.io.File.saveContent(listPath, order.join("\n") + "\n");
		}
		#end
		savedText = Json.stringify(data);
		weeks = WeekData.load();
		buildList();
		refresh();
		toast.show("Saved " + p, UI.GOOD);
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to the week \"" + file + "\" are not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function() FlxG.switchState(new editors.EditorHubState()));

	// ------------------------------------------------------------------ preview

	function buildPreview():Void
	{
		for (m in preview.members)
			if (m != null)
				m.destroy();
		preview.clear();
		previewDirty = false;
		var px = PX, py = 56.0;
		var w = FlxG.width * K, h = 720 * K;
		preview.add(new FlxSprite(px, py).makeGraphic(Std.int(w), Std.int(h), 0xFF000000));
		var bgName:Dynamic = field("weekBackground");
		var bgKey = bgName != null && bgName != "" ? 'menubackgrounds/menu_' + bgName : null;
		var strip = new FlxSprite(px, py + 56 * K);
		if (bgKey != null && Paths.exists('images/' + bgKey + '.png'))
			strip.loadGraphic(Paths.image(bgKey));
		else
			strip.makeGraphic(16, 16, 0xFFF9CF51);
		strip.setGraphicSize(Std.int(w), Std.int(400 * K));
		strip.updateHitbox();
		preview.add(strip);
		var chars = weekChars();
		for (slot in 0...3)
		{
			var name = chars[slot];
			if (name == null || name == "")
				continue;
			var spr:FlxSprite = null;
			var sx = (FlxG.width * 0.25) * (1 + slot) - 150, sy = 70.0;
			var file = MenuCharacters.load(name);
			if (file != null)
			{
				spr = MenuCharacters.make(file);
				if (spr != null)
				{
					var pos = file.position != null && file.position.length >= 2 ? file.position : [0.0, 0.0];
					sx += pos[0];
					sy += pos[1];
				}
			}
			if (spr == null && MenuCharacters.BUILT_IN.indexOf(name) >= 0)
			{
				var c = new MenuCharacter(sx, name);
				c.antialiasing = true;
				var k = slot == 1 ? 0.9 : (slot == 0 ? 1.0 : 0.5);
				if (slot == 0)
				{
					var opp:Map<String, Array<Float>> = [
						"parents-christmas" => [200, 200, 0.99],
						"senpai" => [130, 0, 1.4],
						"mom" => [100, 200, 1],
						"dad" => [120, 200, 1]
					];
					var o = opp.exists(name) ? opp.get(name) : [100.0, 100.0, 1.0];
					c.setGraphicSize(Std.int(c.width * 0.5 * o[2]));
					c.updateHitbox();
					sx -= o[0] * 0.5;
					sy -= o[1] * 0.5;
					c.flipX = name == 'pico';
				}
				else
				{
					c.setGraphicSize(Std.int(c.width * k));
					c.updateHitbox();
					if (slot == 1)
						sx -= 80;
				}
				spr = c;
			}
			if (spr == null)
				continue;
			spr.scale.set(spr.scale.x * K, spr.scale.y * K);
			spr.updateHitbox();
			spr.x = px + sx * K;
			spr.y = py + sy * K;
			preview.add(spr);
		}
		var title = new FlxText(px, py + 470 * K, w, "", 18);
		var wn:Dynamic = field("weekName");
		title.setFormat("assets/fonts/vcr.ttf", 18, 0xFFFFFFFF, CENTER);
		title.text = (wn != null ? Std.string(wn) : file).toUpperCase();
		var pic = 'storymenu/' + file;
		if (Paths.exists('images/' + pic + '.png'))
		{
			var tp = new FlxSprite().loadGraphic(Paths.image(pic));
			tp.setGraphicSize(Std.int(tp.width * K));
			tp.updateHitbox();
			tp.x = px + (w - tp.width) / 2;
			tp.y = py + 466 * K;
			preview.add(tp);
		}
		else
			preview.add(title);
		var story = new FlxText(px, py + 4, w - 6, "", 12);
		var sn:Dynamic = field("storyName");
		story.setFormat("assets/fonts/vcr.ttf", 12, 0xFFB0B0B0, RIGHT);
		story.text = (sn != null ? Std.string(sn) : "").toUpperCase();
		preview.add(story);
		// cover anything sticking out above the preview, then the label on top
		preview.add(new FlxSprite(px, 30).makeGraphic(Std.int(w) + 20, Std.int(py - 30), UI.BG));
		preview.add(UI.text(px, 38, w, "Preview of the story menu", 11, UI.TEXT_QUIET));
		var tracks = new FlxText(px, py + 500 * K, w * 0.3, "", 12);
		tracks.setFormat("assets/fonts/vcr.ttf", 12, 0xFFE55777, CENTER);
		var list:Array<Dynamic> = field("songs");
		tracks.text = "TRACKS\n\n" + (list == null ? "" : [for (s in list) Std.string(s[0]).toUpperCase()].join("\n"));
		preview.add(tracks);
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (previewDirty && data != null)
			buildPreview();
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			// click a character in the preview to pick its spot
			if (FlxG.mouse.justPressed && FlxG.mouse.screenX > PX && FlxG.mouse.screenY < 56 + 400 * K + 56 * K)
				charSel = Std.int(Math.max(0, Math.min(2, Math.floor((FlxG.mouse.screenX - PX) / (FlxG.width * K) * 4) - 0)));
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
			if (FlxG.mouse.justPressed)
				refresh();
		}
	}
}

/** Settings of a file-based menu character: picture, animations, size, place, flip. **/
class MenuCharPopup extends UIPopup
{
	var name:String;
	var file:MenuCharacters.MenuCharFile;
	var onDone:Void->Void;

	public function new(name:String, file:MenuCharacters.MenuCharFile, onDone:Void->Void)
	{
		super();
		this.name = name;
		this.file = file;
		this.onDone = onDone;
		pw = 420;
		ph = 300;
		px = (FlxG.width - pw) / 2;
		py = (FlxG.height - ph) / 2;
		add(UI.box(px, py, Std.int(pw), Std.int(ph), UI.PANEL, UI.BORDER));
		add(UI.text(px + 14, py + 10, pw - 28, "Menu character: " + name, 13, UI.TEXT, true));
		var x = px + 14, fx = px + 130, y = py + 40;
		function lbl(t:String)
			add(UI.text(x, y + 3, 110, t, 12, UI.TEXT));
		var prefixes:Array<String> = [];
		var key = MenuCharacters.imageKey(file);
		var xml = Paths.resolve('images/' + key + '.xml');
		if (xml != null)
			prefixes = WeeksEditorState.sheetPrefixes(xml);
		if (prefixes.length == 0)
			prefixes = [file.idle_anim];
		lbl("Picture");
		add(UI.text(fx, y + 3, 270, file.image, 11, UI.TEXT_QUIET));
		y += 28;
		lbl("Idle animation");
		add(new UIDropdown(fx, y, 270, prefixes, prefixes.indexOf(file.idle_anim) >= 0 ? file.idle_anim : prefixes[0], function(v) file.idle_anim = v));
		y += 28;
		lbl("When picked");
		var conf = file.confirm_anim != null ? file.confirm_anim : file.idle_anim;
		add(new UIDropdown(fx, y, 270, prefixes, prefixes.indexOf(conf) >= 0 ? conf : prefixes[0], function(v) file.confirm_anim = v,
			"Played when the week is picked"));
		y += 28;
		lbl("Size");
		add(new UIStepper(fx, y, 110, file.scale != null ? file.scale : 1, 0.05, 0.1, 4, 2, function(v) file.scale = v));
		y += 28;
		if (file.position == null || file.position.length < 2)
			file.position = [0, 0];
		lbl("Move X / Y");
		add(new UIStepper(fx, y, 110, file.position[0], 10, -1000, 1000, 0, function(v) file.position[0] = v));
		add(new UIStepper(fx + 120, y, 110, file.position[1], 10, -1000, 1000, 0, function(v) file.position[1] = v));
		y += 28;
		add(new UICheckbox(x, y + 2, "Flip (face the other way)", file.flipX == true, function(v) file.flipX = v));
		add(new UIButton(px + pw - 196, py + ph - 34, 90, 24, "Save", function()
		{
			MenuCharacters.save(name, file);
			close();
			onDone();
		}));
		add(new UIButton(px + pw - 100, py + ph - 34, 86, 24, "Cancel", close));
	}
}
