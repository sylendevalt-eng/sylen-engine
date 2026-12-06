package editors.notes;

import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;
import notes.NoteArt;

using StringTools;

/**
	Note Skin Editor (Phase 3.6). A skin is images/noteskins/<name>.json:
	{"image": sheet, "scale": 1, "anims": {"left": {"static": "...", ...}}, "offsets": {"press": [x, y]},
	 "splash": "...", "pixelImage": "...", "pixelEnds": "..."}.
	Pick a sheet, check / change which animation is each part of each direction (the usual names are found by
	themselves), scale, offsets, splash and pixel version, with a live preview (4 and 7 keys).
	Saves with a backup in backups/noteskins/.
**/
class NoteSkinEditorState extends MusicBeatState
{
	static var DIRS = ["left", "down", "up", "right", "space"];
	static var DIR_LABELS = ["Left", "Down", "Up", "Right", "Middle"];
	static var PART_LABELS = ["Resting", "Pressed", "Lit up", "Note", "Hold", "Hold end"];

	/** Skin to open (set by the Note Editor after building one). **/
	public static var openName:String = null;

	var name:String = "myskin";
	var data:Dynamic;
	var savedText:String = "";
	var dir:Int = 0;
	var sheetPrefixes:Array<String> = [];

	var nameTxt:FlxText;
	var imageField:UITextField;
	var scaleStep:UIStepper;
	var splashField:UITextField;
	var pixelField:UITextField;
	var pixelEndsField:UITextField;
	var recolorCheck:UICheckbox;
	var refreshing:Bool = false;
	var dirButtons:Array<UIButton> = [];
	var partFields:Array<UITextField> = [];
	var partCounts:Array<FlxText> = [];
	var offX:Array<UIStepper> = [];
	var offY:Array<UIStepper> = [];
	var toast:UIToast;

	var preview:FlxTypedGroup<FlxSprite>;
	var prevStrums:Array<StrumNote> = [];
	var previewDirty:Bool = true;
	var t:Float = 0;

	static inline var PX = 480;

	public function new()
		super();

	/** The Note Editor: build a skin from separate pictures. **/
	public static function importPictures():Void
		FlxG.switchState(new NoteImportState());

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;
		NoteSkins.songSkin = null;
		PlayState.isPixelStage = false;

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		var tx = editors.EditorTabs.add(this, editors.EditorTabs.NOTES, 0, editors.EditorTabs.openNotes, confirmDiscard);
		nameTxt = UI.text(tx, 7, 420, "", 13, UI.TEXT, true);
		add(nameTxt);
		var bx = FlxG.width - 96;
		add(new UIButton(bx, 4, 88, 22, "Back (Esc)", back));
		bx -= 92;
		add(new UIButton(bx, 4, 88, 22, "Save As…", saveAs));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S"));
		bx -= 92;
		add(new UIButton(bx, 4, 88, 22, "Open…", openPicker));
		bx -= 72;
		add(new UIButton(bx, 4, 68, 22, "New", function() confirmDiscard(newSkin)));
		bx -= 128;
		add(new UIButton(bx, 4, 124, 22, "Use as my skin", function()
		{
			options.Settings.noteSkin = name;
			options.Settings.flush();
			toast.show("Your note skin is now \"" + name + "\" (save first to keep changes)", UI.GOOD, 3);
		}, "Pick this skin in Options → Notes"));

		add(UI.rect(0, 30, PX - 10, FlxG.height - 30, UI.PANEL_LIGHT));
		var x = 16, y = 42;
		label(x, y, "Sheet");
		imageField = new UITextField(x + 90, y - 2, 270, "", function(v) edit(function() data.image = v.trim()), "The skin's picture (images/ name, with its .xml next to it)");
		add(imageField);
		add(new UIButton(x + 364, y - 2, 30, 22, "…", function() pickAsset("image", function(v) edit(function() data.image = v)), "Pick a picture"));
		add(new UIButton(x + 398, y - 2, 52, 22, "File…", chooseSheetFile, "Choose a .png (with its .xml) from your computer; it is copied into mods/images/noteskins"));
		y += 30;
		label(x, y, "Size");
		scaleStep = new UIStepper(x + 90, y - 2, 140, 1, 0.05, 0.1, 5, 2, function(v) edit(function() data.scale = v), "Size compared to the default arrows");
		add(scaleStep);
		y += 34;
		label(x, y, "Direction");
		for (d in 0...5)
		{
			var dd = d;
			var b = new UIButton(x + 90 + d * 72, y - 3, 68, 22, DIR_LABELS[d], function()
			{
				dir = dd;
				refresh();
			}, d == 4 ? "The middle note (5, 7 and 9 keys). Leave empty to use the Up arrow, recoloured." : null);
			add(b);
			dirButtons.push(b);
		}
		y += 30;
		for (p in 0...6)
		{
			var pp = p;
			label(x, y, PART_LABELS[p]);
			var f = new UITextField(x + 90, y - 2, 230, "", function(v) setPart(pp, v.trim()), "Animation name (the start of the frame names in the sheet)");
			add(f);
			partFields.push(f);
			add(new UIButton(x + 324, y - 2, 30, 22, "…", function() pickPart(pp), "Pick from the sheet's animations"));
			var c = UI.text(x + 360, y + 1, 90, "", 11, UI.TEXT_QUIET);
			add(c);
			partCounts.push(c);
			y += 28;
		}
		add(new UIButton(x + 90, y - 2, 230, 22, "Use the usual names", function() edit(function()
		{
			if (data.anims != null)
				Reflect.deleteField(data.anims, DIRS[dir]);
		}), "Forget this direction's own names: the usual Psych / FNF names are used"));
		y += 34;
		add(UI.rect(x, y - 8, PX - 40, 1, UI.BORDER));
		label(x, y, "Offsets (x / y)", true);
		y += 22;
		var offParts = ["static", "press", "confirm", "note"];
		for (k in 0...4)
		{
			var part = offParts[k];
			label(x, y, PART_LABELS[k]);
			var sx = new UIStepper(x + 90, y - 2, 120, 0, 1, -300, 300, 0, function(v) setOffset(part, 0, v), "Moves this part (all directions)");
			var sy = new UIStepper(x + 216, y - 2, 120, 0, 1, -300, 300, 0, function(v) setOffset(part, 1, v));
			add(sx);
			add(sy);
			offX.push(sx);
			offY.push(sy);
			y += 28;
		}
		y += 8;
		add(UI.rect(x, y - 8, PX - 40, 1, UI.BORDER));
		label(x, y, "Splash");
		splashField = new UITextField(x + 90, y - 2, 270, "", function(v) edit(function() setOrDelete("splash", v)), "Splash picture (empty = the default splashes)");
		add(splashField);
		add(new UIButton(x + 364, y - 2, 30, 22, "…", function() pickAsset("image", function(v) edit(function() data.splash = v))));
		y += 28;
		label(x, y, "Pixel arrows");
		pixelField = new UITextField(x + 90, y - 2, 270, "", function(v) edit(function() setOrDelete("pixelImage", v)),
			"Pixel version (4 columns x 5 rows of 17 px). Empty = the Week 6 pixel arrows on pixel stages.");
		add(pixelField);
		add(new UIButton(x + 364, y - 2, 30, 22, "…", function() pickAsset("image", function(v) edit(function() data.pixelImage = v))));
		y += 28;
		label(x, y, "Pixel holds");
		pixelEndsField = new UITextField(x + 90, y - 2, 270, "", function(v) edit(function() setOrDelete("pixelEnds", v)), "Pixel holds (4 columns x 2 rows of 7 x 6 px)");
		add(pixelEndsField);
		add(new UIButton(x + 364, y - 2, 30, 22, "…", function() pickAsset("image", function(v) edit(function() data.pixelEnds = v))));
		y += 30;
		recolorCheck = new UICheckbox(x, y, "Follows your note colours", false, function(v)
		{
			if (!refreshing)
				edit(function() if (v) data.recolor = true else Reflect.deleteField(data, "recolor"));
		}, "Tick if the arrows are drawn in the normal FNF colours (purple, blue, green, red): your note colours then apply to this skin");
		add(recolorCheck);

		add(UI.text(PX + 10, 40, 600, "Preview (4 keys and 7 keys; your colours apply if the skin is recoloured)", 12, UI.TEXT_QUIET));
		preview = new FlxTypedGroup<FlxSprite>();
		add(preview);

		toast = new UIToast();
		add(toast);
		add(new UITooltip());

		if (openName != null)
		{
			openSkin(openName);
			openName = null;
		}
		else
			newSkin();
		super.create();
	}

	function label(x:Float, y:Float, s:String, bold:Bool = false):Void
		add(UI.text(x, y, 200, s, 12, bold ? UI.TEXT : UI.TEXT_QUIET, bold));

	function setOrDelete(field:String, v:String):Void
	{
		v = v.trim();
		if (v == "")
			Reflect.deleteField(data, field);
		else
			Reflect.setField(data, field, v);
	}

	// ---- skin data ----

	function newSkin():Void
	{
		name = "myskin";
		data = {image: "NOTE_assets", scale: 1};
		savedText = "";
		afterLoad();
	}

	function openSkin(n:String):Void
	{
		var raw = Paths.getText('images/noteskins/' + n + '.json');
		if (raw == null)
		{
			// a built-in or a plain sheet: start a new skin from it
			var s = NoteSkins.load(n);
			name = n == "default" || n == "pixel" ? n + "-copy" : n;
			data = {image: s.image != null ? s.image : "NOTE_assets", scale: 1};
			if (s.pixel == true)
				data.pixel = true;
			savedText = "";
		}
		else
		{
			name = n;
			try
			{
				data = Json.parse(chart.ChartIO.cleanJson(raw));
				if (data == null || !Reflect.isObject(data) || Std.is(data, Array))
					throw "it is not a {…} list of settings";
				savedText = Json.stringify(data);
			}
			catch (e:Dynamic)
			{
				// keep the broken file as it is; start from the defaults (saving writes a working file)
				data = {image: "NOTE_assets", scale: 1};
				savedText = "";
				UIDialog.message("Can't read this skin", n + ".json has a mistake in it (" + Std.string(e)
					+ "). The editor starts from the default settings; saving replaces the file.");
			}
		}
		afterLoad();
	}

	function afterLoad():Void
	{
		readPrefixes();
		refresh();
		previewDirty = true;
	}

	function isDirty():Bool
		return Json.stringify(data) != savedText;

	function edit(f:Void->Void):Void
	{
		f();
		readPrefixes();
		refresh();
		previewDirty = true;
	}

	function partKey(p:Int):String
		return NoteArt.PARTS[p];

	function setPart(p:Int, v:String):Void
	{
		edit(function()
		{
			if (data.anims == null)
				data.anims = {};
			var d:Dynamic = Reflect.field(data.anims, DIRS[dir]);
			if (d == null)
			{
				d = {};
				Reflect.setField(data.anims, DIRS[dir], d);
			}
			if (v == "")
				Reflect.deleteField(d, partKey(p));
			else
				Reflect.setField(d, partKey(p), v);
		});
	}

	function setOffset(part:String, axis:Int, v:Float):Void
	{
		edit(function()
		{
			if (data.offsets == null)
				data.offsets = {};
			var o:Array<Float> = Reflect.field(data.offsets, part);
			if (o == null)
			{
				o = [0, 0];
				Reflect.setField(data.offsets, part, o);
			}
			o[axis] = v;
			if (o[0] == 0 && o[1] == 0)
				Reflect.deleteField(data.offsets, part);
		});
	}

	/** Animation names found in the sheet (frame names without their numbers). **/
	function readPrefixes():Void
	{
		sheetPrefixes = [];
		var f = NoteLayout.sheetFrames(data.image != null ? data.image : "NOTE_assets");
		if (f == null)
			return;
		var seen:Map<String, Bool> = new Map();
		for (fr in f.frames)
			if (fr.name != null)
			{
				var n = ~/\d+$/.replace(fr.name, "");
				if (!seen.exists(n))
				{
					seen.set(n, true);
					sheetPrefixes.push(n);
				}
			}
		sheetPrefixes.sort(function(a, b) return a.toLowerCase() < b.toLowerCase() ? -1 : 1);
	}

	function skinData():NoteSkinData
	{
		var s:NoteSkinData = cast Json.parse(Json.stringify(data));
		s.name = "__editing__" + name;
		return s;
	}

	function refresh():Void
	{
		nameTxt.text = "Skin: " + name + (isDirty() ? "  (not saved)" : "");
		imageField.text = data.image != null ? data.image : "";
		scaleStep.setValue(data.scale != null ? data.scale : 1);
		splashField.text = data.splash != null ? data.splash : "";
		pixelField.text = data.pixelImage != null ? data.pixelImage : "";
		pixelEndsField.text = data.pixelEnds != null ? data.pixelEnds : "";
		refreshing = true;
		recolorCheck.checked = data.recolor == true;
		refreshing = false;
		for (d in 0...5)
			dirButtons[d].toggled = d == dir;
		var names:Dynamic = NoteSkins.partNames(skinData(), dir);
		var f = NoteLayout.sheetFrames(data.image != null ? data.image : "NOTE_assets");
		for (p in 0...6)
		{
			var n:String = names == null ? "" : Reflect.field(names, partKey(p));
			partFields[p].text = n == null ? "" : n;
			var count = 0;
			if (f != null && n != null && n != "")
				for (fr in f.frames)
					if (fr.name != null && fr.name.startsWith(n))
						count++;
			partCounts[p].text = names == null ? "uses Up" : (count == 0 ? "not found!" : count + " frame" + (count == 1 ? "" : "s"));
			partCounts[p].color = names == null ? UI.TEXT_QUIET : (count == 0 ? UI.DANGER : UI.GOOD);
		}
		var offParts = ["static", "press", "confirm", "note"];
		for (k in 0...4)
		{
			var o:Array<Float> = data.offsets == null ? null : Reflect.field(data.offsets, offParts[k]);
			offX[k].setValue(o == null ? 0 : o[0]);
			offY[k].setValue(o == null ? 0 : o[1]);
		}
	}

	// ---- pickers ----

	function pickAsset(kind:String, then:String->Void):Void
		editors.AssetPicker.AssetPickerPopup.show(kind, "", editors.AssetPicker.AssetLists.forKind(kind), then);

	function pickPart(p:Int):Void
	{
		if (sheetPrefixes.length == 0)
		{
			toast.show("The sheet has no animations (check its name)", UI.DANGER);
			return;
		}
		new UIListPopup(FlxG.mouse.screenX - 100, FlxG.mouse.screenY, 300, sheetPrefixes, partFields[p].text, function(v) setPart(p, v)).open();
	}

	function openPicker():Void
	{
		confirmDiscard(function() new UIListPopup(FlxG.mouse.screenX - 150, 40, 300, NoteSkins.list(), name, openSkin).open());
	}

	function chooseSheetFile():Void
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
			var file = base.substr(base.lastIndexOf("/") + 1);
			var dest = Paths.savePath("images/noteskins/");
			if (!sys.FileSystem.exists(dest))
				sys.FileSystem.createDirectory(dest);
			sys.io.File.copy(path, dest + file + ".png");
			sys.io.File.copy(base + ".xml", dest + file + ".xml");
			edit(function() data.image = "noteskins/" + file);
			toast.show("Sheet copied to " + dest + file + ".png", UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a note sheet (.png with .xml)");
		#end
	}

	// ---- saving ----

	function path():String
	{
		#if sys
		for (root in [Paths.saveRoot() + "images/noteskins/", "mods/images/noteskins/", "assets/images/noteskins/"])
			if (sys.FileSystem.exists(root + name + ".json"))
				return Paths.saveTarget(root + name + ".json", "images/noteskins/" + name + ".json");
		#end
		return Paths.savePath("images/noteskins/" + name + ".json");
	}

	function save():Void
	{
		if (name == "default" || name == "pixel")
		{
			saveAs();
			return;
		}
		#if sys
		var p = path();
		var dir = p.substr(0, p.lastIndexOf("/"));
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/noteskins"))
				sys.FileSystem.createDirectory("backups/noteskins");
			var stamp = DateTools.format(Date.now(), "%Y%m%d-%H%M%S");
			sys.io.File.copy(p, "backups/noteskins/" + name + "-" + stamp + ".json");
		}
		sys.io.File.saveContent(p, Json.stringify(data, null, "\t"));
		savedText = Json.stringify(data);
		NoteSkins.clearCache();
		NoteArt.clearCache();
		refresh();
		toast.show("Saved " + p, UI.GOOD);
		#end
	}

	function saveAs():Void
	{
		UIDialog.prompt("Save skin as", "Name for the skin (saved as mods/images/noteskins/<name>.json).", name == "default" || name == "pixel" ? "myskin" : name,
			function(v)
			{
				v = v.trim().replace(" ", "-");
				if (v == "" || NoteSkins.BUILTIN.indexOf(v) >= 0 && v != "circles" && v != "bars")
				{
					toast.show("Pick another name", UI.DANGER);
					return;
				}
				name = v;
				save();
			});
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty() || savedText == "" && Json.stringify(data) == Json.stringify({image: "NOTE_assets", scale: 1}))
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to \"" + name + "\" are not saved.", "Discard", then);
	}

	// ---- preview ----

	function buildPreview():Void
	{
		NoteSkins.previewSkin = skinData();
		NoteArt.version++;
		NoteArt.clearCache();
		for (s in preview.members)
			if (s != null)
				s.destroy();
		preview.clear();
		prevStrums = [];
		var rows = [4, 7];
		for (r in 0...2)
		{
			var k = rows[r];
			var sp = Math.min(110, (FlxG.width - PX - 40) / k);
			var x0 = PX + 20 + ((FlxG.width - PX - 40) - sp * k) / 2;
			var y = 80 + r * 330;
			for (l in 0...k)
			{
				var s = new StrumNote(x0 + l * sp, y, l, k, data.pixel == true);
				var sc = Math.min(1, sp / 125);
				s.scale.scale(sc);
				s.updateHitbox();
				s.playAnim('static');
				preview.add(s);
				prevStrums.push(s);
				// a note and its hold below
				var n = new FlxSprite();
				NoteLayout.addNoteAnims(n, k, l);
				n.animation.play('scroll');
				n.setGraphicSize(Std.int(n.frameWidth * NoteLayout.scale(k) * NoteSkins.scale(NoteSkins.previewSkin) * sc));
				n.updateHitbox();
				n.setPosition(s.x + (s.width - n.width) / 2, y + 130);
				var h = new FlxSprite();
				NoteLayout.addNoteAnims(h, k, l);
				h.animation.play('hold');
				h.setGraphicSize(Std.int(h.frameWidth * NoteLayout.scale(k) * sc), 80);
				h.updateHitbox();
				h.alpha = 0.6;
				h.setPosition(s.x + (s.width - h.width) / 2, n.y + n.height / 2);
				var e = new FlxSprite();
				NoteLayout.addNoteAnims(e, k, l);
				e.animation.play('holdend');
				e.setGraphicSize(Std.int(e.frameWidth * NoteLayout.scale(k) * sc));
				e.updateHitbox();
				e.alpha = 0.6;
				e.setPosition(s.x + (s.width - e.width) / 2, h.y + h.height);
				preview.add(h);
				preview.add(e);
				preview.add(n);
			}
		}
		previewDirty = false;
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
		// Strums take turns: pressed, lit up, resting
		t += elapsed;
		var step = Std.int(t / 0.35);
		for (i in 0...prevStrums.length)
		{
			var s = prevStrums[i];
			var phase = (step + i) % 6;
			var want = phase == 0 ? "pressed" : (phase == 1 ? "confirm" : "static");
			if (s.current() != want)
				s.playAnim(want, true);
		}
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
		}
	}

	function back():Void
	{
		confirmDiscard(function()
		{
			NoteSkins.previewSkin = null;
			NoteArt.version++;
			NoteArt.clearCache();
			FlxG.switchState(new editors.EditorHubState());
		});
	}

	override function destroy()
	{
		NoteSkins.previewSkin = null;
		super.destroy();
	}
}
