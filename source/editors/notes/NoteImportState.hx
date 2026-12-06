package editors.notes;

import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;
import openfl.display.BitmapData;
import openfl.display.PNGEncoderOptions;
import openfl.geom.ColorTransform;
import openfl.geom.Point;
import openfl.geom.Rectangle;

using StringTools;

/**
	Note Editor (Phase 3.6): build a note skin from separate PNG pictures, no sprite sheet needed.
	One cell per direction (Left, Down, Up, Right, Middle) and part (Resting, Pressed, Lit up, Note, Hold,
	Hold end). Click a cell to choose its picture(s) (several = an animation, in name order), or use
	"Pick many…" to sort a whole folder by the words in the file names (left / down / up / right / middle,
	resting / press / confirm / note / hold / end).
	Missing parts are made from the others (resting = a grey note, hold = a strip in the note's colour…).
	"Build skin…" writes mods/images/noteskins/<name>.png + .xml + .json and opens it in the Note Skin Editor.
**/
class NoteImportState extends MusicBeatState
{
	static var DIRS = ["left", "down", "up", "right", "space"];
	static var DIR_LABELS = ["Left", "Down", "Up", "Right", "Middle"];
	static var PARTS = ["static", "press", "confirm", "note", "hold", "end"];
	static var PART_LABELS = ["Resting", "Pressed", "Lit up", "Note", "Hold", "Hold end"];

	/** picked[dir][part] = file paths **/
	var picked:Array<Array<Array<String>>> = [for (d in 0...5) [for (p in 0...6) []]];
	var thumbs:Array<Array<FlxSprite>> = [];
	var counts:Array<Array<FlxText>> = [];
	var toast:UIToast;

	static inline var CX = 150;
	static inline var CY = 90;
	static inline var CW = 170;
	static inline var CH = 110;

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		var tx = editors.EditorTabs.add(this, editors.EditorTabs.NOTES, 1, editors.EditorTabs.openNotes, function(go) go());
		add(UI.text(tx, 7, 400, "Build a skin from PNG pictures", 13, UI.TEXT, true));
		add(new UIButton(FlxG.width - 96, 4, 88, 22, "Back (Esc)", back));
		add(new UIButton(FlxG.width - 236, 4, 136, 22, "Build skin…", buildPrompt, "Make the skin (sheet + data) and open it in the Note Skin Editor"));
		add(new UIButton(FlxG.width - 360, 4, 120, 22, "Pick many…", pickMany, "Choose many pictures; they are sorted by the words in their names"));
		add(new UIButton(FlxG.width - 626, 4, 172, 22, "Use a template drawing…", useTemplate,
			"A drawing made on templates/note-skin-template.png (or the pixel one): its boxes fill the cells below"));
		add(new UIButton(FlxG.width - 450, 4, 86, 22, "Clear all", function()
		{
			picked = [for (d in 0...5) [for (p in 0...6) []]];
			refresh();
		}));

		for (p in 0...6)
			add(UI.text(CX + p * CW, CY - 26, CW - 10, PART_LABELS[p], 13, UI.TEXT, true));
		for (d in 0...5)
		{
			add(UI.text(16, CY + d * CH + 40, CX - 20, DIR_LABELS[d] + (d == 4 ? "\n(optional)" : ""), 13, UI.TEXT, true));
			var trow = [], crow = [];
			for (p in 0...6)
			{
				var dd = d, pp = p;
				var cell = new UIButton(CX + p * CW, CY + d * CH, CW - 10, CH - 10, "", function() pickCell(dd, pp),
					"Click to choose the " + PART_LABELS[p].toLowerCase() + " picture(s) for " + DIR_LABELS[d] + ". Several pictures = an animation.");
				add(cell);
				var th = new FlxSprite(CX + p * CW + 8, CY + d * CH + 8);
				th.visible = false;
				add(th);
				trow.push(th);
				var c = UI.text(CX + p * CW + 6, CY + d * CH + CH - 30, CW - 22, "", 11, UI.TEXT_QUIET);
				add(c);
				crow.push(c);
			}
			thumbs.push(trow);
			counts.push(crow);
		}
		add(UI.text(16, FlxG.height - 46, FlxG.width - 32,
			"Only the Note pictures are needed. Missing parts are made for you: Resting = a grey copy, Pressed = a darker copy, Lit up = a brighter copy, Hold / Hold end = a strip in the note's colour. One Pressed / Lit up picture gets a small squish / pop. Middle is only for 5, 7 and 9 keys (empty = the Up arrow, recoloured).",
			11, UI.TEXT_QUIET));

		#if sys
		// tests: CLAUDE_TEMPLATE=<drawing.png> fills the cells from a template drawing
		var tt = Sys.getEnv("CLAUDE_TEMPLATE");
		if (tt != null && tt != "")
		{
			var img = load(tt);
			if (img != null)
				trace("Template: " + cutTemplate(img) + " boxes used");
		}
		#end
		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		refresh();
		super.create();

		#if sys
		// Test hook: CLAUDE_NOTEIMPORT=<folder>:<name> picks every PNG in the folder and builds the skin
		var hook = Sys.getEnv("CLAUDE_NOTEIMPORT");
		if (hook != null && hook.indexOf(":") > 0)
		{
			var dir = hook.substr(0, hook.lastIndexOf(":")), n = hook.substr(hook.lastIndexOf(":") + 1);
			var files = [for (f in sys.FileSystem.readDirectory(dir)) if (f.toLowerCase().endsWith(".png")) dir + "/" + f];
			sortFiles(files);
			refresh();
			build(n);
		}
		#end
	}

	function refresh():Void
	{
		for (d in 0...5)
			for (p in 0...6)
			{
				var list = picked[d][p];
				var th = thumbs[d][p];
				if (list.length == 0)
				{
					th.visible = false;
					counts[d][p].text = p == 3 && d < 4 ? "needed" : "auto";
					counts[d][p].color = p == 3 && d < 4 ? UI.WARN : UI.TEXT_QUIET;
					continue;
				}
				var b = load(list[0]);
				if (b != null)
				{
					th.loadGraphic(b);
					var sc = Math.min((CW - 26) / b.width, (CH - 44) / b.height);
					th.setGraphicSize(Std.int(b.width * sc), Std.int(b.height * sc));
					th.updateHitbox();
					th.visible = true;
				}
				counts[d][p].text = list.length + " picture" + (list.length == 1 ? "" : "s");
				counts[d][p].color = UI.GOOD;
			}
	}

	static function load(path:String):BitmapData
	{
		#if sys
		try
		{
			return BitmapData.fromFile(path);
		}
		catch (e:Dynamic)
		{
			return null;
		}
		#else
		return null;
		#end
	}

	function pickCell(d:Int, p:Int):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelectMultiple.add(function(paths:Array<String>)
		{
			var l = [for (x in paths) x.replace("\\", "/")];
			l.sort(function(a, b) return a < b ? -1 : 1);
			picked[d][p] = l;
			refresh();
		});
		fd.browse(lime.ui.FileDialogType.OPEN_MULTIPLE, "png", null, "Pictures for " + DIR_LABELS[d] + " · " + PART_LABELS[p]);
		#end
	}

	// ---- the drawing template (templates/note-skin-template.png, made by tools/note_template.py) ----
	// Each layout: picture size, slot size, zoom (pixel art), box sizes per column and the cell each column fills
	// (0 Resting, 1 Pressed, 2 Lit up, 3 Note, 4 Hold, 5 Hold end). Must match tools/note_template.py.
	// The first version (6 columns, one Pressed / Lit up frame) still works.
	static var T_LAYOUTS:Array<{w:Int, h:Int, slot:Int, zoom:Int, boxes:Array<Array<Int>>, parts:Array<Int>}> = [
		{w: 2250, h: 1440, slot: 260, zoom: 1, parts: [0, 1, 1, 2, 2, 3, 4, 5],
			boxes: [[160, 160], [160, 160], [160, 160], [240, 240], [240, 240], [160, 160], [50, 44], [50, 64]]},
		{w: 1930, h: 1240, slot: 220, zoom: 10, parts: [0, 1, 1, 2, 2, 3, 4, 5],
			boxes: [[17, 17], [17, 17], [17, 17], [17, 17], [17, 17], [17, 17], [7, 6], [7, 6]]},
		{w: 1730, h: 1440, slot: 260, zoom: 1, parts: [0, 1, 2, 3, 4, 5], boxes: [[160, 160], [160, 160], [240, 240], [160, 160], [50, 44], [50, 64]]},
		{w: 1490, h: 1240, slot: 220, zoom: 10, parts: [0, 1, 2, 3, 4, 5], boxes: [[17, 17], [17, 17], [17, 17], [17, 17], [7, 6], [7, 6]]}
	];

	/** The pictures came from a pixel-art template (resized without smoothing). **/
	var pixelArt = false;

	function useTemplate():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			var img = load(path.replace("\\", "/"));
			if (img == null)
				return;
			var n = cutTemplate(img);
			if (n < 0)
			{
				UIDialog.message("Not a template drawing",
					"This picture isn't the size of the note skin template (" + img.width + " × " + img.height
					+ "). Draw on templates/note-skin-template.png or note-skin-pixel-template.png and keep their size.");
				return;
			}
			refresh();
			toast.show(n == 0 ? "Nothing was drawn in the boxes" : n + " boxes used" + (pixelArt ? " (pixel art, made bigger)" : "") + ". Check them, then Build skin…",
				n == 0 ? UI.DANGER : UI.GOOD, 4);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose your drawing on the note skin template");
		#end
	}

	/** Cut each box of a template drawing into its own picture and put them in the cells (two Pressed /
		Lit up boxes = a 2-frame animation). Returns how many boxes had something, or -1 when it isn't a template. **/
	function cutTemplate(img:BitmapData):Int
	{
		var L = null;
		for (t in T_LAYOUTS)
			if (t.w == img.width && t.h == img.height)
				L = t;
		if (L == null)
			return -1;
		var used = 0;
		#if sys
		var pixel = L.zoom > 1;
		pixelArt = pixel;
		var slot = L.slot, zoom = L.zoom, left = 150, top = 80;
		var dir = "cache/template-parts/" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + "/";
		sys.FileSystem.createDirectory(dir);
		for (r in 0...5)
		{
			var found:Array<Array<String>> = [for (p in 0...6) []];
			for (c in 0...L.boxes.length)
			{
				var bw = L.boxes[c][0], bh = L.boxes[c][1];
				var w = bw * zoom, h = bh * zoom;
				var x0 = left + c * slot + Std.int((slot - w) / 2), y0 = top + r * slot + Std.int((slot - h) / 2);
				// read the box (pixel art: the middle of each square)
				var part = new BitmapData(bw, bh, true, 0);
				for (y in 0...bh)
					for (x in 0...bw)
						part.setPixel32(x, y, img.getPixel32(x0 + x * zoom + Std.int(zoom / 2), y0 + y * zoom + Std.int(zoom / 2)));
				// a plain background colour (the corners) is removed
				var bg:FlxColor = part.getPixel32(0, 0);
				if (bg.alpha > 0)
					for (y in 0...bh)
						for (x in 0...bw)
						{
							var p:FlxColor = part.getPixel32(x, y);
							if (Math.abs(p.red - bg.red) + Math.abs(p.green - bg.green) + Math.abs(p.blue - bg.blue) < 40)
								part.setPixel32(x, y, 0);
						}
				// trim the empty edges; an empty box stays empty (made for you)
				var b = part.getColorBoundsRect(0xFF000000, 0x00000000, false);
				if (b.width < 1 || b.height < 1)
					continue;
				var cut = new BitmapData(Std.int(b.width), Std.int(b.height), true, 0);
				cut.copyPixels(part, b, new Point(0, 0));
				if (pixel)
				{
					// pixel art at the size of the normal arrows, without blurring
					var k = 9;
					var big = new BitmapData(cut.width * k, cut.height * k, true, 0);
					for (y in 0...cut.height)
						for (x in 0...cut.width)
							big.fillRect(new Rectangle(x * k, y * k, k, k), cut.getPixel32(x, y));
					cut = big;
				}
				var pt = L.parts[c];
				var file = dir + DIRS[r] + "-" + PARTS[pt] + "-" + found[pt].length + ".png";
				sys.io.File.saveBytes(file, cut.encode(cut.rect, new PNGEncoderOptions()));
				found[pt].push(file);
				used++;
			}
			for (p in 0...6)
				if (found[p].length > 0)
					picked[r][p] = found[p];
		}
		#end
		return used;
	}

	function pickMany():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelectMultiple.add(function(paths:Array<String>)
		{
			var n = sortFiles([for (x in paths) x.replace("\\", "/")]);
			refresh();
			toast.show(n + " picture" + (n == 1 ? "" : "s") + " sorted by their names", UI.GOOD, 3);
		});
		fd.browse(lime.ui.FileDialogType.OPEN_MULTIPLE, "png", null, "Choose all the note pictures");
		#end
	}

	/** Put pictures in cells by the words in their names. Returns how many found a place. **/
	function sortFiles(files:Array<String>):Int
	{
		files.sort(function(a, b) return a < b ? -1 : 1);
		var used = 0;
		for (f in files)
		{
			var n = f.substr(f.lastIndexOf("/") + 1).toLowerCase();
			var d = n.indexOf("left") >= 0 ? 0 : (n.indexOf("down") >= 0 ? 1 : (n.indexOf("up") >= 0 ? 2 : (n.indexOf("right") >= 0 ? 3 : ((n.indexOf("middle") >= 0
				|| n.indexOf("space") >= 0 || n.indexOf("center") >= 0) ? 4 : -1))));
			if (d < 0)
				continue;
			var p = if (n.indexOf("end") >= 0 || n.indexOf("tail") >= 0) 5 else if (n.indexOf("hold") >= 0 || n.indexOf("sustain") >= 0) 4 else
				if (n.indexOf("confirm") >= 0 || n.indexOf("hit") >= 0 || n.indexOf("lit") >= 0 || n.indexOf("glow") >= 0) 2 else
				if (n.indexOf("press") >= 0) 1 else if (n.indexOf("static") >= 0 || n.indexOf("rest") >= 0 || n.indexOf("idle") >= 0 || n.indexOf("strum") >= 0) 0 else 3;
			picked[d][p].push(f);
			used++;
		}
		return used;
	}

	function buildPrompt():Void
	{
		for (d in 0...4)
			if (picked[d][3].length == 0)
			{
				UIDialog.message("Pictures missing", "Each of Left, Down, Up and Right needs at least its Note picture.");
				return;
			}
		UIDialog.prompt("Build skin", "Name for the new skin (saved in mods/images/noteskins).", "myskin", function(v)
		{
			v = v.trim().replace(" ", "-");
			if (v == "" || notes.NoteArt.NoteSkins.BUILTIN.indexOf(v) >= 0)
			{
				toast.show("Pick another name", UI.DANGER);
				return;
			}
			build(v);
		});
	}

	// ---- building the sheet ----

	static function tinted(b:BitmapData, rm:Float, gm:Float, bm:Float, grey:Bool = false):BitmapData
	{
		var c = b.clone();
		if (grey)
		{
			for (y in 0...c.height)
				for (x in 0...c.width)
				{
					var p:FlxColor = c.getPixel32(x, y);
					if (p.alpha == 0)
						continue;
					var l = Std.int((p.red * 0.3 + p.green * 0.59 + p.blue * 0.11) * 0.75 + 40);
					c.setPixel32(x, y, FlxColor.fromRGB(l, l + 8, l + 14, p.alpha));
				}
		}
		c.colorTransform(c.rect, new ColorTransform(rm, gm, bm, 1));
		return c;
	}

	/** A copy at another size (the automatic pop / squish of a single frame). **/
	static function scaled(b:BitmapData, f:Float, smooth:Bool):BitmapData
	{
		var c = new BitmapData(Std.int(Math.max(1, Math.round(b.width * f))), Std.int(Math.max(1, Math.round(b.height * f))), true, 0);
		var m = new openfl.geom.Matrix();
		m.scale(c.width / b.width, c.height / b.height);
		c.draw(b, m, null, null, null, smooth);
		return c;
	}

	static function strip(colour:FlxColor, end:Bool):BitmapData
	{
		var b = new BitmapData(50, end ? 64 : 44, true, 0);
		b.fillRect(new Rectangle(8, 0, 34, end ? 56 : 44), 0xFF000000);
		b.fillRect(new Rectangle(14, 0, 22, end ? 50 : 44), colour);
		return b;
	}

	function build(n:String):Void
	{
		#if sys
		var frames:Array<{name:String, bmp:BitmapData}> = [];
		var hasSpace = picked[4][3].length > 0;
		var colourNames = ["purple", "blue", "green", "red", "white"];
		for (d in 0...(hasSpace ? 5 : 4))
		{
			var D = DIRS[d];
			var notePics = [for (f in picked[d][3]) load(f)];
			var main = notePics[0];
			var noteColour = notes.NoteArt.NoteArt.dominantOf(main);
			function pics(p:Int, make:Void->Array<BitmapData>):Array<BitmapData>
			{
				var l = [for (f in picked[d][p]) load(f)].filter(function(b) return b != null);
				return l.length > 0 ? l : make();
			}
			var stat = pics(0, function() return [tinted(main, 1, 1, 1, true)]);
			var press = pics(1, function() return [tinted(stat[0], 0.8, 0.8, 0.8)]);
			var confirm = pics(2, function() return [tinted(main, 1.25, 1.25, 1.25)]);
			// one frame only: a small automatic squish (pressed) / pop (lit up) before it
			if (press.length == 1)
				press = [scaled(press[0], 0.9, !pixelArt), press[0]];
			if (confirm.length == 1)
				confirm = [scaled(confirm[0], 1.1, !pixelArt), confirm[0]];
			var hold = pics(4, function() return [strip(noteColour, false)]);
			var end = pics(5, function() return [strip(noteColour, true)]);
			var names = [
				"arrow" + D.toUpperCase(),
				D + " press",
				D + " confirm",
				colourNames[d],
				colourNames[d] + " hold piece",
				d == 0 ? "pruple end hold" : colourNames[d] + " hold end"
			];
			var lists = [stat, press, confirm, notePics, hold, end];
			for (p in 0...6)
				for (i in 0...lists[p].length)
					frames.push({name: names[p] + StringTools.lpad(Std.string(i), "0", 4), bmp: lists[p][i]});
		}
		// Shelf packing; frames of one animation are centred in their biggest picture's box
		var W = 2048, x = 0, y = 0, rowH = 0;
		var spots:Array<{x:Int, y:Int}> = [];
		for (f in frames)
		{
			if (x + f.bmp.width + 2 > W)
			{
				x = 0;
				y += rowH + 2;
				rowH = 0;
			}
			spots.push({x: x, y: y});
			x += f.bmp.width + 2;
			rowH = Std.int(Math.max(rowH, f.bmp.height));
		}
		var sheet = new BitmapData(W, y + rowH + 2, true, 0);
		var boxes:Map<String, {w:Int, h:Int}> = new Map();
		for (f in frames)
		{
			var anim = ~/\d+$/.replace(f.name, "");
			var b = boxes.get(anim);
			boxes.set(anim, {w: Std.int(Math.max(b == null ? 0 : b.w, f.bmp.width)), h: Std.int(Math.max(b == null ? 0 : b.h, f.bmp.height))});
		}
		var xml = ['<?xml version="1.0" encoding="utf-8"?>', '<TextureAtlas imagePath="$n.png">', '\t<!-- Made with the SylenEngine Note Editor -->'];
		for (i in 0...frames.length)
		{
			var f = frames[i], s = spots[i];
			sheet.copyPixels(f.bmp, f.bmp.rect, new Point(s.x, s.y));
			var box = boxes.get(~/\d+$/.replace(f.name, ""));
			var fx = -Std.int((box.w - f.bmp.width) / 2), fy = -Std.int((box.h - f.bmp.height) / 2);
			xml.push('\t<SubTexture name="${f.name}" x="${s.x}" y="${s.y}" width="${f.bmp.width}" height="${f.bmp.height}" frameX="$fx" frameY="$fy" frameWidth="${box.w}" frameHeight="${box.h}"/>');
		}
		xml.push('</TextureAtlas>');
		var dest = Paths.savePath("images/noteskins/");
		if (!sys.FileSystem.exists(dest))
			sys.FileSystem.createDirectory(dest);
		sys.io.File.saveBytes(dest + n + ".png", sheet.encode(sheet.rect, new PNGEncoderOptions()));
		sys.io.File.saveContent(dest + n + ".xml", xml.join("\n") + "\n");
		var json:Dynamic = {image: "noteskins/" + n, scale: 1};
		if (hasSpace)
			json.anims = {
				space: {
					"static": "arrowSPACE",
					press: "space press",
					confirm: "space confirm",
					note: "white0",
					hold: "white hold piece",
					end: "white hold end"
				}
			};
		sys.io.File.saveContent(dest + n + ".json", Json.stringify(json, null, "\t"));
		notes.NoteArt.NoteSkins.clearCache();
		trace('Note Editor: built $dest$n.png (${frames.length} frames)');
		NoteSkinEditorState.openName = n;
		FlxG.switchState(new NoteSkinEditorState());
		#end
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		super.update(elapsed);
		if (UI.popup == null && !UI.typing && FlxG.keys.justPressed.ESCAPE)
			back();
	}

	function back():Void
		FlxG.switchState(new editors.EditorHubState());
}
