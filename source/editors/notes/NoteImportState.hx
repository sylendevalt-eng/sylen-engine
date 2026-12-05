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
			"Only the Note pictures are needed. Missing parts are made for you: Resting = a grey copy, Pressed = a darker copy, Lit up = a brighter copy, Hold / Hold end = a strip in the note's colour. Middle is only used for 5, 7 and 9 keys (empty = the Up arrow, recoloured).",
			11, UI.TEXT_QUIET));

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
		var xml = ['<?xml version="1.0" encoding="utf-8"?>', '<TextureAtlas imagePath="$n.png">', '\t<!-- Made with the Claude Engine Note Editor -->'];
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
