package editors.notes;

import editors.AssetPicker.AssetLists;
import editors.AssetPicker.AssetPickerPopup;
import editors.notes.NoteColorsState.ColorSlider;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;
import notes.NoteArt;
import notes.NoteTypes;

using StringTools;

/**
	Note Type Editor (Phase 3.8): make and change note types (custom_notetypes/<name>.json).
	Left: the list of types (built-in ones are read-only; "Make a copy" turns one into your own).
	Middle: settings in tabs (Basics, Look, Splash, On hit, On miss).
	Right: notes of the type scrolling to the arrows, with Hit and Miss buttons that show what happens.
	"Test in a song" plays a song where some notes become this type.
**/
class NoteTypeEditorState extends MusicBeatState
{
	/** Type to open, and unsaved work kept while testing in a song. **/
	public static var openName:String = null;
	static var session:{name:String, data:String, saved:String, path:String} = null;

	var name:String = "";
	var data:Dynamic;
	var savedText:String = "";
	var filePath:String = null;
	var readOnly:Bool = false;

	var nameTxt:FlxText;
	var roTxt:FlxText;
	var listGroup:FlxSpriteGroup;
	var tabs:Array<FlxSpriteGroup> = [];
	var tabButtons:Array<UIButton> = [];
	var tab:Int = 0;
	var binds:Array<Void->Void> = [];
	var toast:UIToast;
	var refreshing:Bool = false;

	// preview
	var preview:FlxTypedGroup<FlxSprite>;
	var strums:Array<StrumNote> = [];
	var moving:Array<{spr:FlxSprite, lane:Int, start:Float, hold:Bool}> = [];
	var splashes:FlxTypedGroup<NoteSplash>;
	var previewDirty:Bool = true;
	var clock:Float = 0;
	var healthBg:FlxSprite;
	var healthFill:FlxSprite;
	var health:Float = 1;
	var scoreShown:Int = 0;
	var logTxt:FlxText;
	var flashSpr:FlxSprite;

	static inline var LX = 0;
	static inline var LW = 220;
	static inline var MX = 230;
	static inline var MW = 470;
	static inline var PX = 712;
	static inline var KEYS = 4;

	public function new(?open:String)
	{
		super();
		if (open != null)
			openName = open;
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;
		NoteSkins.songSkin = null;
		PlayState.isPixelStage = false;
		NoteTypes.clearCache();

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		var tx = editors.EditorTabs.add(this, editors.EditorTabs.NOTES, 2, editors.EditorTabs.openNotes, confirmDiscard);
		nameTxt = UI.text(tx, 7, 360, "", 13, UI.TEXT, true);
		add(nameTxt);
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 118;
		add(new UIButton(bx, 4, 114, 22, "Test in a song", testInSong, "Play a song where some notes become this type"));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S"));
		bx -= 108;
		add(new UIButton(bx, 4, 104, 22, "Make a copy", makeCopy, "A new type with these settings that you can change"));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "New", function() confirmDiscard(newType)));

		// list
		add(UI.rect(LX, 30, LW, FlxG.height - 30, UI.PANEL_LIGHT));
		add(UI.text(LX + 12, 40, LW - 20, "Note types", 13, UI.TEXT, true));
		listGroup = new FlxSpriteGroup();
		add(listGroup);

		// settings
		add(UI.rect(MX, 30, MW, FlxG.height - 30, UI.PANEL_LIGHT));
		var names = ["Basics", "Look", "Splash", "On hit", "On miss"];
		for (i in 0...names.length)
		{
			var ii = i;
			var b = new UIButton(MX + 10 + i * 91, 40, 87, 24, names[i], function() showTab(ii));
			add(b);
			tabButtons.push(b);
		}
		roTxt = UI.text(MX + 12, 72, MW - 24, "Built in: read-only. Press \"Make a copy\" to make your own version.", 11, 0xFFFFC060);
		add(roTxt);
		for (i in 0...names.length)
		{
			var g = new FlxSpriteGroup();
			tabs.push(g);
			add(g);
		}
		buildBasics(tabs[0]);
		buildLook(tabs[1]);
		buildSplash(tabs[2]);
		buildEffect(tabs[3], true);
		buildEffect(tabs[4], false);

		// preview
		add(UI.text(PX, 40, FlxG.width - PX - 10, "Preview (4 keys, your note skin)", 12, UI.TEXT_QUIET));
		preview = new FlxTypedGroup<FlxSprite>();
		add(preview);
		splashes = new FlxTypedGroup<NoteSplash>();
		add(splashes);
		healthBg = UI.rect(PX + 40, 600, 480, 14, 0xFF000000);
		add(healthBg);
		healthFill = UI.rect(PX + 42, 602, 476, 10, 0xFF66FF33);
		add(healthFill);
		add(UI.text(PX + 40, 582, 300, "Health", 11, UI.TEXT_QUIET));
		add(new UIButton(PX + 40, 628, 110, 26, "Hit", function() simulate(true), "What happens when the player hits this note"));
		add(new UIButton(PX + 158, 628, 110, 26, "Miss", function() simulate(false), "What happens when the player misses it"));
		add(new UIButton(PX + 276, 628, 110, 26, "Reset health", function()
		{
			health = 1;
			scoreShown = 0;
			logTxt.text = "";
		}));
		logTxt = UI.text(PX + 40, 662, 520, "", 12, UI.TEXT);
		add(logTxt);
		flashSpr = new FlxSprite(PX, 30).makeGraphic(FlxG.width - PX, FlxG.height - 30, FlxColor.WHITE);
		flashSpr.alpha = 0;
		add(flashSpr);

		toast = new UIToast();
		add(toast);
		add(new UITooltip());

		if (session != null)
		{
			name = session.name;
			data = Json.parse(session.data);
			savedText = session.saved;
			filePath = session.path;
			readOnly = data.builtIn == true;
			session = null;
			afterLoad();
		}
		else if (openName != null)
		{
			openType(openName);
			openName = null;
		}
		else
			openType("Heal Note");
		showTab(0);
		super.create();
	}

	// ------------------------------------------------------------------ fields

	function row(g:FlxSpriteGroup, y:Float, text:String):Void
		g.add(UI.text(MX + 14, y + 3, 150, text, 12, UI.TEXT));

	function bind(f:Void->Void):Void
		binds.push(f);

	/** Get / set a nested field like "hit.health"; null or "" removes it. **/
	function getF(path:String):Dynamic
	{
		var o:Dynamic = data;
		var parts = path.split(".");
		for (i in 0...parts.length)
		{
			if (o == null)
				return null;
			o = Reflect.field(o, parts[i]);
		}
		return o;
	}

	function setF(path:String, v:Dynamic):Void
	{
		if (readOnly)
		{
			toast.show("Built-in types can't be changed: press \"Make a copy\"", UI.DANGER, 3);
			refresh();
			return;
		}
		var parts = path.split(".");
		var o:Dynamic = data;
		for (i in 0...parts.length - 1)
		{
			var n:Dynamic = Reflect.field(o, parts[i]);
			if (n == null)
			{
				n = {};
				Reflect.setField(o, parts[i], n);
			}
			o = n;
		}
		var last = parts[parts.length - 1];
		if (v == null || (Std.isOfType(v, String) && (v : String) == ""))
			Reflect.deleteField(o, last);
		else
			Reflect.setField(o, last, v);
		// tidy empty objects
		if (parts.length > 1)
		{
			var parent:Dynamic = Reflect.field(data, parts[0]);
			if (parent != null && Reflect.fields(parent).length == 0)
				Reflect.deleteField(data, parts[0]);
		}
		changed();
	}

	function textField(g:FlxSpriteGroup, x:Float, y:Float, w:Int, path:String, tip:String, numeric:Bool = false):UITextField
	{
		var f:UITextField = null;
		f = new UITextField(x, y, w, "", function(v)
		{
			if (refreshing)
				return;
			v = v.trim();
			if (numeric)
			{
				var n = Std.parseFloat(v);
				setF(path, v == "" || Math.isNaN(n) ? null : n);
			}
			else
				setF(path, v);
		}, tip, numeric);
		g.add(f);
		bind(function()
		{
			var v:Dynamic = getF(path);
			f.text = v == null ? "" : Std.string(v);
		});
		return f;
	}

	function dropField(g:FlxSpriteGroup, x:Float, y:Float, w:Int, path:String, labels:Array<String>, values:Array<Dynamic>, tip:String):UIDropdown
	{
		var d:UIDropdown = null;
		d = new UIDropdown(x, y, w, labels, labels[0], function(v)
		{
			if (refreshing)
				return;
			var i = labels.indexOf(v);
			setF(path, i >= 0 ? values[i] : null);
		}, tip);
		g.add(d);
		bind(function()
		{
			var v:Dynamic = getF(path);
			var i = values.indexOf(v);
			d.setSelected(labels[i >= 0 ? i : 0]);
		});
		return d;
	}

	function checkField(g:FlxSpriteGroup, x:Float, y:Float, text:String, path:String, defaultValue:Bool, tip:String):UICheckbox
	{
		var c:UICheckbox = null;
		c = new UICheckbox(x, y, text, defaultValue, function(v)
		{
			if (refreshing)
				return;
			setF(path, v == defaultValue ? null : v);
		}, tip);
		g.add(c);
		bind(function()
		{
			var v:Dynamic = getF(path);
			c.checked = v == null ? defaultValue : v == true;
		});
		return c;
	}

	function colorField(g:FlxSpriteGroup, x:Float, y:Float, path:String, tip:String):Void
	{
		var swatch = UI.box(x, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
		g.add(swatch);
		var f = textField(g, x + 28, y, 100, path, tip + " (#RRGGBB, empty = none)");
		g.add(new UIButton(x + 134, y, 50, 22, "Pick…", function()
		{
			var cur:Dynamic = getF(path);
			new ColorPopup(NoteTypes.colorOf(cur, 0xFF2BF5C0), function(c) setF(path, "#" + c.toHexString(false, false))).open();
		}));
		bind(function()
		{
			var v:Dynamic = getF(path);
			swatch.color = v == null || v == "" ? 0xFF202020 : NoteTypes.colorOf(v);
			swatch.alpha = v == null || v == "" ? 0.5 : 1;
		});
	}

	function pictureField(g:FlxSpriteGroup, x:Float, y:Float, w:Int, path:String, tip:String):Void
	{
		textField(g, x, y, w, path, tip);
		g.add(new UIButton(x + w + 4, y, 30, 22, "…", function()
		{
			var cur:Dynamic = getF(path);
			AssetPickerPopup.show("image", cur == null ? "" : cur, AssetLists.forKind("image"), function(v) setF(path, v));
		}, "Pick a picture"));
	}

	// ------------------------------------------------------------------ tabs

	function buildBasics(g:FlxSpriteGroup):Void
	{
		var y = 96.0, x = MX + 170;
		row(g, y, "Name");
		var nf:UITextField = null;
		nf = new UITextField(x, y, 270, "", function(v)
		{
			if (refreshing)
				return;
			rename(v.trim());
		}, "The type's name: charts use this name (Psych names match by name too)");
		g.add(nf);
		bind(function() nf.text = name);
		y += 32;
		row(g, y, "Description");
		textField(g, x, y, 270, "description", "Shown in the chart editor");
		y += 32;
		row(g, y, "Kind");
		dropField(g, x, y, 200, "kind", ["Must hit", "Must avoid", "Optional (bonus)"], [null, "avoid", "optional"],
			"Must hit: missing it is a miss. Must avoid: don't press it. Optional: a bonus if you hit it, nothing if you don't");
		y += 32;
		row(g, y, "Chart editor tag");
		textField(g, x, y, 100, "tag", "Short text drawn on these notes in the chart editor (empty = from the name)");
		y += 36;
		checkField(g, MX + 14, y, "Opponent hits it", "opponentHits", true, "Off: these notes pass the opponent without being hit");
		y += 28;
		checkField(g, MX + 14, y, "Fades out before reaching the arrows (ghost note)", "fade", false, "The note disappears a little before it should be hit");
		y += 40;
		g.add(UI.text(MX + 14, y, MW - 28,
			"Files: custom_notetypes/<name>.json. In a mod folder it works for that mod; in the engine's own folder for every song. A file with a built-in name replaces the built-in type.",
			10, UI.TEXT_QUIET));
	}

	function buildLook(g:FlxSpriteGroup):Void
	{
		var y = 96.0, x = MX + 170;
		row(g, y, "Look");
		dropField(g, x, y, 200, "look.mode", ["Normal arrows", "Recolour", "Tint (darker)", "Own pictures", "Label on the arrow"],
			[null, "recolor", "tint", "pictures", "label"], "How the notes look");
		y += 32;
		row(g, y, "Colour");
		colorField(g, x, y, "look.color", "Recolour / tint colour; also used where a picture is missing");
		y += 32;
		row(g, y, "Hold colour");
		colorField(g, x, y, "look.holdColor", "Colour of the holds (empty = the colour above)");
		y += 36;
		g.add(UI.text(MX + 14, y, MW - 28, "Own pictures: a sheet with \"note\" (or one per direction: \"note left\" …).", 10, UI.TEXT_QUIET));
		y += 18;
		row(g, y, "Picture");
		pictureField(g, x, y, 200, "look.image", "Main picture (images/ key)");
		g.add(new UIButton(x + 238, y, 56, 22, "PNGs…", importPngs, "Make the picture from separate PNGs (one for all directions, or left / down / up / right)"));
		y += 32;
		row(g, y, "On Circles");
		pictureField(g, x, y, 200, "look.skins.circles", "Picture for the Circles skin, or #RRGGBB to recolour (empty = main picture)");
		y += 32;
		row(g, y, "On Bars");
		pictureField(g, x, y, 200, "look.skins.bars", "Picture for the Bars skin, or #RRGGBB to recolour (empty = main picture)");
		y += 32;
		row(g, y, "Other skins");
		pictureField(g, x, y, 200, "look.skins.*", "Every other skin: a picture or #RRGGBB (empty = main picture)");
		y += 32;
		row(g, y, "Pixel stages");
		pictureField(g, x, y, 200, "look.pixelImage", "17 x 17 pixel notes: one, or four in a row (empty = recoloured pixel arrows)");
		y += 36;
		row(g, y, "Label text");
		textField(g, x, y, 100, "look.label", "Text drawn on the arrow (Label look)");
		y += 32;
		row(g, y, "Label colour");
		colorField(g, x, y, "look.labelColor", "Colour of the label text");
	}

	function buildSplash(g:FlxSpriteGroup):Void
	{
		var y = 96.0, x = MX + 170;
		row(g, y, "Splash when hit");
		dropField(g, x, y, 200, "splash.mode", ["Normal", "None", "Recoloured", "Hurt splash", "Own picture"], [null, "none", "recolor", "hurt", "image"],
			"The burst over the arrow when the note is hit");
		y += 32;
		row(g, y, "Colour");
		colorField(g, x, y, "splash.color", "Colour for a recoloured splash");
		y += 32;
		row(g, y, "Picture");
		pictureField(g, x, y, 200, "splash.image", "Splash sheet (images/ key) with the usual splash animation names");
	}

	function buildEffect(g:FlxSpriteGroup, hit:Bool):Void
	{
		var p = hit ? "hit." : "miss.";
		var y = 96.0, x = MX + 170;
		g.add(UI.text(MX + 14, y, MW - 28, hit ? "When the player hits it:" : "When the player misses it (must-hit notes only):", 12, UI.TEXT, true));
		y += 26;
		row(g, y, "Health (% of bar)");
		textField(g, x, y, 80, p + "health", (hit ? "+ heals, - hurts. Empty = normal (+1.15)" : "Empty = normal (-2.375). 0 = no change"), true);
		y += 30;
		if (hit)
		{
			row(g, y, "Extra score");
			textField(g, x, y, 80, p + "score", "Added to the score (+ or -)", true);
			y += 30;
		}
		checkField(g, MX + 14, y, hit ? "Counts for accuracy, rating and combo" : "Counts as a miss", p + "counts", true,
			hit ? "Off: no rating pops up and accuracy is not changed" : "Off: not added to misses or accuracy");
		y += 28;
		row(g, y, "Sound");
		var sounds = [for (s in AssetLists.files("sounds", ".ogg")) s.name];
		dropField(g, x, y, 200, p + "sound", ["(normal)", "(none)"].concat(sounds), [null, ""].concat(cast sounds), "Sound to play");
		g.add(new UIButton(x + 206, y, 50, 22, "Play", function()
		{
			var s:Dynamic = getF(p + "sound");
			if (s != null && s != "")
				FlxG.sound.play(Paths.sound(s));
		}));
		y += 30;
		row(g, y, "Volume");
		var vol = new UIStepper(x, y, 110, 1, 0.1, 0, 1, 1, function(v)
		{
			if (!refreshing)
				setF(p + "volume", v == 1 ? null : v);
		});
		g.add(vol);
		bind(function()
		{
			var v:Dynamic = getF(p + "volume");
			vol.setValue(v == null ? 1 : v);
		});
		y += 30;
		row(g, y, "Animation");
		if (hit)
			dropField(g, x, y, 150, p + "anim", ["Sing", "Sing (alt)", "None", "Hey!", "Miss pose", "Custom"], [null, "alt", "none", "hey", "miss", "custom"],
				"What the singer does");
		else
			dropField(g, x, y, 150, p + "anim", ["(no change)", "Miss pose", "Hey!", "Custom"], [null, "miss", "hey", "custom"], "What Boyfriend does");
		textField(g, x + 156, y, 114, p + "animName", "Animation name for Custom");
		y += 30;
		if (hit)
		{
			row(g, y, "Who");
			var whoLabels:Array<String> = ["The singer", "Girlfriend", "Singer + Girlfriend"];
			var whoValues:Array<Dynamic> = [null, "gf", "both"];
			// an added character (Add Character trigger) by its name
			for (c in editors.AssetPicker.AssetLists.files("characters", ".json"))
			{
				whoLabels.push(c.name);
				whoValues.push(c.name);
			}
			dropField(g, x, y, 150, p + "who", whoLabels, whoValues, "Who animates: the side's singer, Girlfriend, or a character added with Add Character (by its name)");
			y += 30;
		}
		row(g, y, "Camera shake");
		dropField(g, x, y, 150, p + "shake", ["None", "Small", "Medium", "Big"], [null, 0.01, 0.02, 0.03], "Shake the screen");
		y += 30;
		row(g, y, "Screen flash");
		colorField(g, x, y, p + "flash", "Flash colour");
		y += 30;
		row(g, y, "Run event");
		var evs:Array<String> = editors.chart.ChartDefs.SUPPORTED_IN_GAME.copy();
		dropField(g, x, y, 200, p + "event", ["(none)"].concat(evs), [null].concat(cast evs), "A chart event to run (like a Stage Effect or a Countdown)");
		y += 30;
		row(g, y, "Event values");
		textField(g, x, y, 132, p + "value1", "Value 1 of the event");
		textField(g, x + 138, y, 132, p + "value2", "Value 2 of the event");
		y += 32;
		checkField(g, MX + 14, y, hit ? "Hitting it is game over" : "Missing it is game over", p + "gameOver", false, "Ends the song at once (not in Practice Mode)");
	}

	function showTab(i:Int):Void
	{
		tab = i;
		for (n in 0...tabs.length)
		{
			tabs[n].visible = tabs[n].active = n == i;
			tabButtons[n].toggled = n == i;
		}
	}

	// ------------------------------------------------------------------ data

	function newType():Void
	{
		name = uniqueName("My Note");
		data = {kind: null, look: {mode: "recolor", color: "#FF8800"}};
		Reflect.deleteField(data, "kind");
		savedText = "";
		filePath = null;
		readOnly = false;
		afterLoad();
	}

	function uniqueName(base:String):String
	{
		var all = NoteTypes.list();
		var n = base, i = 2;
		while (all.indexOf(n) >= 0)
			n = base + " " + (i++);
		return n;
	}

	function openType(n:String):Void
	{
		NoteTypes.clearCache();
		var t = NoteTypes.get(n);
		if (t == null)
		{
			newType();
			return;
		}
		name = n;
		readOnly = t.builtIn == true;
		filePath = t.file;
		data = Json.parse(Json.stringify(t));
		Reflect.deleteField(data, "name");
		Reflect.deleteField(data, "file");
		savedText = canon(data);
		afterLoad();
	}

	function afterLoad():Void
	{
		buildList();
		refresh();
		previewDirty = true;
	}

	function isDirty():Bool
		return !readOnly && canon(data) != savedText;

	/** The settings as text with the fields in a fixed order (to compare). **/
	public static function canon(d:Dynamic):String
	{
		if (d == null)
			return "null";
		if (Std.isOfType(d, Array))
			return "[" + [for (x in (d : Array<Dynamic>)) canon(x)].join(",") + "]";
		if (Reflect.isObject(d) && !Std.isOfType(d, String))
		{
			var keys = Reflect.fields(d);
			keys.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
			return "{" + [for (k in keys) Json.stringify(k) + ":" + canon(Reflect.field(d, k))].join(",") + "}";
		}
		return Json.stringify(d);
	}

	function changed():Void
	{
		refresh();
		previewDirty = true;
	}

	function refresh():Void
	{
		refreshing = true;
		nameTxt.text = name + (readOnly ? "  (built in)" : "") + (isDirty() ? "  (not saved)" : "");
		roTxt.visible = readOnly;
		for (b in binds)
			b();
		refreshing = false;
	}

	function buildList():Void
	{
		for (m in listGroup.members)
			if (m != null)
				m.destroy();
		listGroup.clear();
		var y = 64.0;
		var all = NoteTypes.list();
		if (all.indexOf(name) < 0 && name != "")
			all.push(name);
		for (n in all)
		{
			var nn = n;
			var t = NoteTypes.get(n);
			var label = n + (t != null && t.builtIn == true ? "  ·  built in" : "");
			var b = new UIButton(LX + 8, y, LW - 16, 24, label, function() if (nn != name) confirmDiscard(function() openType(nn)));
			b.toggled = n == name;
			listGroup.add(b);
			y += 27;
			if (y > FlxG.height - 30)
				break;
		}
	}

	function rename(v:String):Void
	{
		if (v == "" || v == name)
		{
			refresh();
			return;
		}
		if (readOnly)
		{
			toast.show("Built-in types can't be renamed: press \"Make a copy\"", UI.DANGER, 3);
			refresh();
			return;
		}
		if (NoteTypes.list().indexOf(v) >= 0)
		{
			toast.show("There is already a type called \"" + v + "\"", UI.DANGER, 3);
			refresh();
			return;
		}
		name = v;
		filePath = null; // saved as a new file; the old one stays
		savedText = "";
		buildList();
		changed();
		toast.show("Renamed: saving makes a new file (the old file is kept)", UI.TEXT, 3);
	}

	function makeCopy():Void
	{
		var copyName = uniqueName(name + " copy");
		var d:Dynamic = Json.parse(Json.stringify(data));
		Reflect.deleteField(d, "builtIn");
		confirmDiscard(function()
		{
			name = copyName;
			data = d;
			readOnly = false;
			filePath = null;
			savedText = "";
			afterLoad();
			toast.show("Copy made: change it, then Save", UI.GOOD);
		});
	}

	function save():Void
	{
		if (readOnly)
		{
			toast.show("Built-in types can't be saved: press \"Make a copy\"", UI.DANGER, 3);
			return;
		}
		#if sys
		var p = Paths.saveTarget(filePath, "custom_notetypes/" + name + ".json");
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/notetypes"))
				sys.FileSystem.createDirectory("backups/notetypes");
			var stamp = DateTools.format(Date.now(), "%Y%m%d-%H%M%S");
			sys.io.File.copy(p, "backups/notetypes/" + name + "-" + stamp + ".json");
		}
		var t:NoteTypeData = cast Json.parse(Json.stringify(data));
		t.name = name;
		NoteTypes.save(t, p);
		filePath = p;
		savedText = canon(data);
		NoteTypes.clearCache();
		buildList();
		refresh();
		toast.show("Saved " + p, UI.GOOD);
		#end
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to \"" + name + "\" are not saved.", "Discard", then);
	}

	/** Build the picture from separate PNGs: one for every direction, or files named left / down / up / right. **/
	function importPngs():Void
	{
		if (readOnly)
		{
			toast.show("Built-in types can't be changed: press \"Make a copy\"", UI.DANGER, 3);
			return;
		}
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelectMultiple.add(function(paths:Array<String>)
		{
			var pics:Array<{name:String, bmp:openfl.display.BitmapData}> = [];
			for (p in paths)
			{
				p = p.replace("\\", "/");
				if (!p.toLowerCase().endsWith(".png"))
					continue;
				var low = p.substr(p.lastIndexOf("/") + 1).toLowerCase();
				var dir = "";
				for (d in ["left", "down", "up", "right", "middle"])
					if (low.indexOf(d) >= 0)
						dir = d;
				pics.push({name: dir == "" ? "note" : "note " + dir, bmp: openfl.display.BitmapData.fromFile(p)});
			}
			if (pics.length == 0)
				return;
			if (pics.length > 1)
				pics = [for (p in pics) if (p.name != "note") p];
			var w = 0, h = 0;
			for (p in pics)
			{
				w += p.bmp.width + 2;
				h = Std.int(Math.max(h, p.bmp.height + 2));
			}
			var sheet = new openfl.display.BitmapData(w, h, true, 0);
			var xml = '<?xml version="1.0" encoding="utf-8"?>\n<TextureAtlas imagePath="x.png">\n';
			var x = 0;
			for (p in pics)
			{
				sheet.copyPixels(p.bmp, p.bmp.rect, new openfl.geom.Point(x + 1, 1));
				xml += '\t<SubTexture name="${p.name}0000" x="${x + 1}" y="1" width="${p.bmp.width}" height="${p.bmp.height}"/>\n';
				x += p.bmp.width + 2;
			}
			xml += "</TextureAtlas>\n";
			var file = name.toLowerCase().replace(" ", "-");
			var dest = Paths.savePath("images/notetypes/");
			if (!sys.FileSystem.exists(dest))
				sys.FileSystem.createDirectory(dest);
			sys.io.File.saveBytes(dest + file + ".png", sheet.encode(sheet.rect, new openfl.display.PNGEncoderOptions()));
			sys.io.File.saveContent(dest + file + ".xml", xml.replace("x.png", file + ".png"));
			NoteLayout.forgetSheet("notetypes/" + file);
			setF("look.mode", "pictures");
			setF("look.image", "notetypes/" + file);
			toast.show("Picture made: " + dest + file + ".png", UI.GOOD, 3);
		});
		fd.browse(lime.ui.FileDialogType.OPEN_MULTIPLE, "png", null, "Choose PNGs (one for all directions, or left / down / up / right)");
		#end
	}

	// ------------------------------------------------------------------ preview

	function typeData():NoteTypeData
	{
		var t:NoteTypeData = cast Json.parse(Json.stringify(data));
		t.name = "__editing__" + name + "#" + Std.random(1000000);
		return t;
	}

	var previewType:NoteTypeData;

	function buildPreview():Void
	{
		previewType = typeData();
		for (s in preview.members)
			if (s != null)
				s.destroy();
		preview.clear();
		strums = [];
		moving = [];
		var sp = 120.0;
		var x0 = PX + (FlxG.width - PX - sp * KEYS) / 2;
		for (l in 0...KEYS)
		{
			var s = new StrumNote(x0 + l * sp, 90, l, KEYS, false);
			s.playAnim('static');
			preview.add(s);
			strums.push(s);
		}
		previewDirty = false;
	}

	function spawnNote(lane:Int, hold:Bool):Void
	{
		var st = strums[lane];
		var parts = hold ? ["holdend", "hold", "scroll"] : ["scroll"];
		for (p in parts)
		{
			var n = new FlxSprite();
			NoteLayout.addNoteAnims(n, KEYS, lane);
			NoteTypes.dress(n, previewType, KEYS, lane);
			n.animation.play(p);
			n.setGraphicSize(Std.int(n.frameWidth * NoteLayout.scale(KEYS)), p == "hold" ? 90 : 0);
			n.updateHitbox();
			if (p != "scroll")
				n.alpha = 0.6;
			preview.add(n);
			moving.push({spr: n, lane: lane, start: clock, hold: p != "scroll"});
		}
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (previewDirty)
			buildPreview();
		preview.visible = UI.popup == null || !Std.isOfType(UI.popup, ColorPopup);
		var before = clock;
		clock += elapsed;
		// a note every 0.5 s, lanes in turn; every third one with a hold
		if (Std.int(clock / 0.5) != Std.int(before / 0.5))
		{
			var i = Std.int(clock / 0.5);
			spawnNote(i % KEYS, i % 3 == 2);
		}
		var travel = 1.3, startY = 470.0;
		var fade = data != null && data.fade == true;
		for (m in moving.copy())
		{
			var k = (clock - m.start) / travel;
			var st = strums[m.lane];
			var headY = startY + (st.y - startY) * k;
			var s = m.spr;
			if (s.animation.curAnim != null && s.animation.curAnim.name == "scroll")
				s.y = headY;
			else if (s.animation.curAnim != null && s.animation.curAnim.name == "hold")
				s.y = headY + st.height / 2;
			else
				s.y = headY + st.height / 2 + 90;
			s.x = st.x + (st.width - s.width) / 2;
			if (!fade && k < 0.12)
				s.alpha = (m.hold ? 0.6 : 1) * k / 0.12;
			else if (!fade)
				s.alpha = m.hold ? 0.6 : 1;
			if (fade)
			{
				var ahead = (1 - k) * travel;
				s.alpha = Math.max(0, Math.min(1, (ahead - 0.25) / 0.35)) * (m.hold ? 0.6 : 1);
			}
			if (k >= 1 && s.animation.curAnim != null && s.animation.curAnim.name == "scroll")
			{
				s.visible = false;
			}
			if (k >= 1.35)
			{
				moving.remove(m);
				preview.remove(s, true);
				s.destroy();
			}
		}
		for (st in strums)
			if (st.current() == "confirm" && st.animation.curAnim != null && st.animation.curAnim.finished)
				st.playAnim("static");
		healthFill.scale.x = Math.max(0.001, health / 2);
		healthFill.updateHitbox();
		healthFill.x = PX + 42;
		if (flashSpr.alpha > 0)
			flashSpr.alpha = Math.max(0, flashSpr.alpha - elapsed * 2.5);

		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
		}
	}

	/** Show what a hit or a miss does. **/
	function simulate(hit:Bool):Void
	{
		var t = previewType;
		var kind = NoteTypes.kindOf(t);
		var fx:NoteTypeEffect = hit ? t.hit : t.miss;
		var lane = FlxG.random.int(0, KEYS - 1);
		var out:Array<String> = [];
		if (!hit && kind != "hit")
		{
			logTxt.text = "Miss: nothing happens (" + (kind == "avoid" ? "must-avoid" : "optional") + " note)";
			return;
		}
		var counts = fx == null || fx.counts != false;
		var h:Float = fx != null && fx.health != null ? fx.health : (hit ? NoteTypes.HIT_HEALTH : NoteTypes.MISS_HEALTH);
		health = Math.max(0, Math.min(2, health + h / 50));
		out.push((h >= 0 ? "+" : "") + (Math.round(h * 100) / 100) + "% health");
		if (hit)
		{
			out.push(counts ? "rating + combo" : "no rating");
			if (fx != null && fx.score != null)
				out.push((fx.score >= 0 ? "+" : "") + fx.score + " score");
			var mode = t.splash != null && t.splash.mode != null ? t.splash.mode : "normal";
			if (mode != "none")
			{
				var sp = splashes.recycle(NoteSplash);
				var col:Null<FlxColor> = mode == "recolor" ? NoteTypes.colorOf(t.splash.color) : NoteArt.shownColor(KEYS, lane);
				sp.setup(strums[lane], NoteLayout.splashColor(KEYS, lane), mode == "hurt", mode == "image" ? t.splash.image : null, 1, col);
				sp.cameras = [FlxG.camera];
				splashes.add(sp);
			}
			if (kind != "avoid")
				strums[lane].playAnim("confirm", true);
		}
		else
			out.push(counts ? "counts as a miss" : "not counted as a miss");
		if (fx != null)
		{
			if (fx.sound != null && fx.sound != "" && Paths.exists('sounds/' + fx.sound + '.ogg'))
			{
				FlxG.sound.play(Paths.sound(fx.sound), fx.volume != null ? fx.volume : 1);
				out.push("sound");
			}
			if (fx.anim != null)
				out.push("anim: " + (fx.anim == "custom" ? fx.animName : fx.anim) + (fx.who != null ? " (" + fx.who + ")" : ""));
			if (fx.shake != null && fx.shake > 0)
			{
				FlxG.camera.shake(fx.shake * 0.5, 0.25);
				out.push("shake");
			}
			if (fx.flash != null && fx.flash != "")
			{
				var c = NoteTypes.colorOf(fx.flash);
				flashSpr.color = c;
				flashSpr.alpha = c.alphaFloat < 0.05 ? 1 : c.alphaFloat;
				out.push("flash");
			}
			if (fx.event != null && fx.event != "")
				out.push("event: " + fx.event);
			if (fx.gameOver == true)
			{
				health = 0;
				out.push("GAME OVER");
			}
		}
		logTxt.text = (hit ? "Hit: " : "Miss: ") + out.join("  ·  ");
	}

	// ------------------------------------------------------------------ leaving

	function testInSong():Void
	{
		var songs = editors.chart.ChartEditorState.listGameSongs();
		new UIListPopup(PX + 20, 60, 300, songs, "bopeebo", function(song)
		{
			try
			{
				PlayState.SONG = Song.loadFromJson(song, song);
			}
			catch (e:Dynamic)
			{
				UIDialog.message("Could not load the song", Std.string(e));
				return;
			}
			// The test type: saved settings are not needed, the editor's ones are used
			var t:NoteTypeData = cast Json.parse(Json.stringify(data));
			t.name = name;
			NoteTypes.testType = t;
			var i = 0;
			for (sec in PlayState.SONG.notes)
				for (raw in sec.sectionNotes)
				{
					var n:Array<Dynamic> = cast raw;
					if (i % 3 == 1)
					{
						while (n.length < 4)
							n.push(n.length == 2 ? 0 : "");
						n[3] = name;
					}
					i++;
				}
			session = {name: name, data: Json.stringify(data), saved: savedText, path: filePath};
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = 1;
			PlayState.noteTypeEditorReturn = true;
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			FlxG.switchState(new PlayState());
		}).open();
	}

	function back():Void
	{
		confirmDiscard(function()
		{
			NoteTypes.clearCache();
			FlxG.switchState(new editors.EditorHubState());
		});
	}
}

/** Colour picker popup: hue / saturation / brightness sliders and a hex box. **/
class ColorPopup extends UIPopup
{
	var picked:FlxColor;
	var sliders:Array<ColorSlider> = [];
	var hex:UITextField;
	var swatch:FlxSprite;
	var onPick:FlxColor->Void;

	public function new(start:FlxColor, onPick:FlxColor->Void)
	{
		super();
		this.onPick = onPick;
		picked = start;
		pw = 360;
		ph = 210;
		px = (FlxG.width - pw) / 2;
		py = (FlxG.height - ph) / 2;
		add(UI.box(px, py, Std.int(pw), Std.int(ph), UI.PANEL, UI.BORDER));
		add(UI.text(px + 14, py + 10, 200, "Colour", 13, UI.TEXT, true));
		swatch = UI.box(px + pw - 70, py + 10, 56, 40, 0xFFFFFFFF, UI.BORDER);
		add(swatch);
		var names = ["Hue", "Saturation", "Brightness"];
		for (i in 0...3)
		{
			var ii = i;
			add(UI.text(px + 14, py + 62 + i * 32, 90, names[i], 12, UI.TEXT));
			var s = new ColorSlider(px + 110, py + 60 + i * 32, 200, i, function(v, done) slid(ii, v));
			s.popupOwner = this;
			add(s);
			sliders.push(s);
		}
		hex = new UITextField(px + 110, py + 160, 100, "", function(v)
		{
			var c = FlxColor.fromString("#" + v.replace("#", "").trim());
			if (c != null)
			{
				picked = c;
				show();
			}
		});
		add(hex);
		add(UI.text(px + 14, py + 162, 90, "Hex", 12, UI.TEXT));
		add(new UIButton(px + pw - 150, py + ph - 34, 66, 24, "OK", function()
		{
			close();
			onPick(picked);
		}));
		add(new UIButton(px + pw - 78, py + ph - 34, 66, 24, "Cancel", close));
		show();
	}

	function slid(which:Int, v:Float):Void
	{
		var h = sliders[0].value * 360, s = sliders[1].value, b = sliders[2].value;
		picked = FlxColor.fromHSB(h, s, b);
		show(false);
	}

	function show(setSliders:Bool = true):Void
	{
		if (setSliders)
		{
			sliders[0].setValue(picked.hue / 360);
			sliders[1].setValue(picked.saturation);
			sliders[2].setValue(picked.brightness);
		}
		for (s in sliders)
			s.setHue(sliders[0].value * 360, sliders[1].value, sliders[2].value);
		swatch.color = picked;
		hex.text = picked.toHexString(false, false);
	}
}
