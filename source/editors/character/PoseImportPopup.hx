package editors.character;

import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import openfl.display.BitmapData;
import openfl.geom.Point;
import openfl.geom.Rectangle;

using StringTools;

typedef PoseFrame =
{
	var file:String;
	var group:String;
	var order:Int;
	/** Picture cut down to its visible pixels. **/
	var bmp:BitmapData;
	/** Where the visible part was inside the original picture. **/
	var trimX:Int;
	var trimY:Int;
	var fullW:Int;
	var fullH:Int;
	/** Where the visible part goes on the shared canvas (after lining up). **/
	var px:Float;
	var py:Float;
}

/**
	Make a character from separate PNG pictures (one per pose or animation frame).

	Pictures are grouped into animations by file name: "idle_1.png", "idle_2.png" → idle;
	"left.png" → singLEFT. Each frame is lined up automatically (by its feet, or kept where it
	was if all pictures share one canvas), can be dragged by hand, and everything is packed
	into one spritesheet (PNG + Sparrow XML) in mods/images/characters/.
**/
class PoseImportPopup extends UIPopup
{
	static inline var W:Int = 1000;
	static inline var H:Int = 600;
	static inline var VX:Int = 300; // preview area inside the popup
	static inline var VY:Int = 50;
	static inline var VW:Int = 680;
	static inline var VH:Int = 470;

	var poses:Array<PoseFrame> = [];
	var groups:Array<String> = [];
	var charName:String;
	var onDone:{image:String, anims:Array<Dynamic>}->Void;
	var x0:Int;
	var y0:Int;
	var cur:Int = 0;
	var mode:String;

	var groupText:FlxText;
	var frameText:FlxText;
	var preview:FlxSprite;
	var ghostSpr:FlxSprite;
	var scaleView:Float = 1;
	var dragging:Bool = false;
	var dragFrom:Point = new Point();
	var dragOrig:Point = new Point();
	var modeBtn:UIButton;
	var errors:Array<String> = [];

	public function new(paths:Array<String>, charName:String, onDone:{image:String, anims:Array<Dynamic>}->Void)
	{
		super();
		this.charName = charName;
		this.onDone = onDone;
		closeOnOutsideClick = false;
		x0 = Std.int((FlxG.width - W) / 2);
		y0 = Std.int((FlxG.height - H) / 2);
		px = 0;
		py = 0;
		pw = FlxG.width;
		ph = FlxG.height;
		loadPictures(paths);

		add(UI.rect(0, 0, FlxG.width, FlxG.height, 0xAA000000));
		add(UI.box(x0, y0, W, H, UI.PANEL, UI.ACCENT));
		add(UI.text(x0 + 16, y0 + 12, W - 32, "Import poses: " + poses.length + " pictures → " + groups.length + " animations", 15, UI.TEXT, true));
		groupText = UI.text(x0 + 16, y0 + 50, 270, "", 12, UI.TEXT);
		add(groupText);
		add(UI.box(x0 + VX, y0 + VY, VW, VH, 0xFF2A2C33, UI.BORDER));

		ghostSpr = new FlxSprite();
		ghostSpr.alpha = 0.35;
		ghostSpr.color = 0xFF66AAFF;
		add(ghostSpr);
		preview = new FlxSprite();
		add(preview);

		var by = y0 + H - 70;
		frameText = UI.text(x0 + VX, by - 4, 400, "", 12);
		add(frameText);
		add(btn(x0 + VX + 410, by - 8, 34, "◀", function() select(cur - 1), "Previous picture"));
		add(btn(x0 + VX + 448, by - 8, 34, "▶", function() select(cur + 1), "Next picture"));
		add(btn(x0 + VX + 490, by - 8, 190, "Line up all again", function()
		{
			autoAlign();
			refresh();
		}, "Throw away hand adjustments and line up every picture automatically"));
		add(UI.text(x0 + 16, by - 4, 120, "Line up by", 12, UI.TEXT_QUIET));
		modeBtn = btn(x0 + 100, by - 8, 186, modeLabel(), function()
		{
			mode = mode == "feet" ? "centre" : (mode == "centre" ? "keep" : "feet");
			modeBtn.setText(modeLabel());
			autoAlign();
			refresh();
		}, "How pictures of different sizes are lined up (click to change): feet, centre, or where they were in the picture");
		add(modeBtn);
		add(UI.text(x0 + 16, by + 24, W - 300, "Drag the picture (or use the arrow keys) to fix its position. The faded blue pose is the first picture of the first animation.", 11, UI.TEXT_QUIET));
		add(btn(x0 + W - 296, y0 + H - 38, 130, "Cancel", close, null));
		add(btn(x0 + W - 160, y0 + H - 38, 144, "Create spritesheet", create, "Pack the pictures into mods/images/characters/" + charName + ".png and .xml"));

		autoAlign();
		refresh();
		if (errors.length > 0)
			UIDialog.message("Some pictures were skipped", errors.join("\n"));
	}

	function btn(x:Float, y:Float, w:Int, t:String, f:Void->Void, tip:String):UIButton
	{
		var b = new UIButton(x, y, w, 26, t, f, tip);
		b.setPopupOwner(this);
		return b;
	}

	function modeLabel():String
		return mode == "centre" ? "Centre" : (mode == "keep" ? "Keep picture positions" : "Feet (bottom centre)");

	// ---------------------------------------------------------------- loading

	function loadPictures(paths:Array<String>):Void
	{
		var re = ~/^(.*?)[\s_\-\.]*(\d+)$/;
		paths.sort(function(a, b) return a.toLowerCase() < b.toLowerCase() ? -1 : 1);
		var sizes:Map<String, Bool> = new Map();
		for (p in paths)
		{
			var file = p.substr(p.lastIndexOf("/") + 1);
			var base = file.substr(0, file.lastIndexOf("."));
			var group = base, order = 0;
			if (re.match(base) && re.matched(1) != "")
			{
				group = re.matched(1);
				order = Std.parseInt(re.matched(2));
			}
			var bmp:BitmapData = null;
			#if sys
			bmp = BitmapData.fromFile(p);
			#end
			if (bmp == null)
			{
				errors.push(file + ": not a readable PNG picture");
				continue;
			}
			var r = bmp.getColorBoundsRect(0xFF000000, 0x00000000, false);
			if (r.width <= 0 || r.height <= 0)
			{
				errors.push(file + ": the picture is completely transparent");
				continue;
			}
			var trimmed = new BitmapData(Std.int(r.width), Std.int(r.height), true, 0);
			trimmed.copyPixels(bmp, r, new Point(0, 0));
			sizes.set(bmp.width + "x" + bmp.height, true);
			poses.push({
				file: file,
				group: animName(group),
				order: order,
				bmp: trimmed,
				trimX: Std.int(r.x),
				trimY: Std.int(r.y),
				fullW: bmp.width,
				fullH: bmp.height,
				px: 0,
				py: 0
			});
			bmp.dispose();
		}
		poses.sort(function(a, b) return a.group == b.group ? a.order - b.order : (a.group < b.group ? -1 : 1));
		// idle first, so it is the reference pose
		poses.sort(function(a, b) return (a.group == "idle" ? 0 : 1) - (b.group == "idle" ? 0 : 1));
		for (f in poses)
			if (groups.indexOf(f.group) < 0)
				groups.push(f.group);
		// Same-size pictures were drawn on one canvas: keep their positions
		mode = Lambda.count(sizes) == 1 ? "keep" : "feet";
	}

	/** Turn a file name into a game animation name where it is obviously one. **/
	static function animName(g:String):String
	{
		var l = g.toLowerCase().replace(" ", "").replace("_", "").replace("-", "");
		var map = [
			"idle" => "idle", "left" => "singLEFT", "down" => "singDOWN", "up" => "singUP", "right" => "singRIGHT", "singleft" => "singLEFT",
			"singdown" => "singDOWN", "singup" => "singUP", "singright" => "singRIGHT", "leftmiss" => "singLEFTmiss", "downmiss" => "singDOWNmiss",
			"upmiss" => "singUPmiss", "rightmiss" => "singRIGHTmiss", "missleft" => "singLEFTmiss", "missdown" => "singDOWNmiss", "missup" => "singUPmiss",
			"missright" => "singRIGHTmiss", "singleftmiss" => "singLEFTmiss", "singdownmiss" => "singDOWNmiss", "singupmiss" => "singUPmiss",
			"singrightmiss" => "singRIGHTmiss", "hey" => "hey", "danceleft" => "danceLeft", "danceright" => "danceRight"
		];
		return map.exists(l) ? map.get(l) : g;
	}

	// ---------------------------------------------------------------- lining up

	/** Point of a frame (in its trimmed picture) that should be in the same place for every pose. **/
	function anchor(f:PoseFrame):Point
	{
		return switch (mode)
		{
			// Centre of mass of all visible pixels (arms and props barely move it)
			case "centre": centreOfMass(f.bmp, 0);
			// Original canvas corner: pictures drawn on one canvas stay where they were drawn
			case "keep": new Point(-f.trimX, -f.trimY);
			// Feet: middle of the visible pixels in the bottom rows, at the very bottom
			default:
				var feet = centreOfMass(f.bmp, Std.int(Math.max(4, f.bmp.height * 0.08)));
				new Point(feet.x, f.bmp.height);
		}
	}

	/** Average position of visible pixels; only the bottom `rows` rows if rows > 0. **/
	static function centreOfMass(b:BitmapData, rows:Int):Point
	{
		var sx = 0.0, sy = 0.0, n = 0;
		var y0 = rows > 0 ? b.height - rows : 0;
		var step = b.width * b.height > 400000 ? 2 : 1;
		var y = y0;
		while (y < b.height)
		{
			var x = 0;
			while (x < b.width)
			{
				if ((b.getPixel32(x, y) >>> 24) > 40)
				{
					sx += x;
					sy += y;
					n++;
				}
				x += step;
			}
			y += step;
		}
		return n == 0 ? new Point(b.width / 2, b.height / 2) : new Point(sx / n, sy / n);
	}

	/** Estimate every frame's place so that all anchors meet at the same point. **/
	function autoAlign():Void
	{
		for (f in poses)
		{
			var a = anchor(f);
			f.px = -a.x;
			f.py = -a.y;
		}
	}

	// ---------------------------------------------------------------- preview

	function select(i:Int):Void
	{
		if (poses.length == 0)
			return;
		cur = (i + poses.length) % poses.length;
		refresh();
	}

	function refresh():Void
	{
		if (poses.length == 0)
		{
			frameText.text = "No usable pictures.";
			return;
		}
		// Fit all poses in the preview
		var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
		for (f in poses)
		{
			minX = Math.min(minX, f.px);
			minY = Math.min(minY, f.py);
			maxX = Math.max(maxX, f.px + f.bmp.width);
			maxY = Math.max(maxY, f.py + f.bmp.height);
		}
		scaleView = Math.min(1.5, Math.min((VW - 40) / (maxX - minX), (VH - 40) / (maxY - minY)));
		var ox = x0 + VX + VW / 2 - (minX + maxX) / 2 * scaleView;
		var oy = y0 + VY + VH / 2 - (minY + maxY) / 2 * scaleView;
		show(ghostSpr, poses[0], ox, oy);
		ghostSpr.visible = cur != 0;
		show(preview, poses[cur], ox, oy);
		var f = poses[cur];
		frameText.text = f.group + "  ·  picture " + (cur + 1) + " of " + poses.length + "  (" + f.file + ")";
		var lines = [];
		for (g in groups)
		{
			var n = 0;
			for (fr in poses)
				if (fr.group == g)
					n++;
			lines.push((g == f.group ? "▶ " : "   ") + g + "  (" + n + " frame" + (n == 1 ? "" : "s") + ")");
		}
		groupText.text = "Animations found:\n\n" + lines.join("\n") + "\n\nRename pictures like idle_1.png,\nleft.png, up_2.png to name them.";
	}

	function show(s:FlxSprite, f:PoseFrame, ox:Float, oy:Float):Void
	{
		s.loadGraphic(f.bmp);
		s.origin.set(0, 0);
		s.scale.set(scaleView, scaleView);
		s.x = ox + f.px * scaleView;
		s.y = oy + f.py * scaleView;
		s.antialiasing = true;
	}

	override function update(elapsed:Float)
	{
		UI.mouseOverUI = true;
		super.update(elapsed);
		if (closed || poses.length == 0)
			return;
		var f = poses[cur];
		var inView = UI.mouseIn(x0 + VX, y0 + VY, VW, VH);
		if (FlxG.mouse.justPressed && inView)
		{
			dragging = true;
			dragFrom.setTo(FlxG.mouse.screenX, FlxG.mouse.screenY);
			dragOrig.setTo(f.px, f.py);
		}
		if (dragging)
		{
			f.px = Math.round(dragOrig.x + (FlxG.mouse.screenX - dragFrom.x) / scaleView);
			f.py = Math.round(dragOrig.y + (FlxG.mouse.screenY - dragFrom.y) / scaleView);
			preview.x = ghostSpr.x + (f.px - poses[0].px) * scaleView;
			preview.y = ghostSpr.y + (f.py - poses[0].py) * scaleView;
			if (FlxG.mouse.justReleased)
			{
				dragging = false;
				refresh();
			}
		}
		if (!UI.typing)
		{
			var step = FlxG.keys.pressed.SHIFT ? 10 : 1;
			var dx = (FlxG.keys.justPressed.LEFT ? -1 : 0) + (FlxG.keys.justPressed.RIGHT ? 1 : 0);
			var dy = (FlxG.keys.justPressed.UP ? -1 : 0) + (FlxG.keys.justPressed.DOWN ? 1 : 0);
			if (dx != 0 || dy != 0)
			{
				f.px += dx * step;
				f.py += dy * step;
				refresh();
			}
			if (FlxG.keys.justPressed.COMMA)
				select(cur - 1);
			if (FlxG.keys.justPressed.PERIOD)
				select(cur + 1);
			if (FlxG.keys.justPressed.ESCAPE)
				close();
		}
	}

	// ---------------------------------------------------------------- packing

	/** Pack all poses into one PNG + Sparrow XML and hand the animations to the editor. **/
	function create():Void
	{
		if (poses.length == 0)
			return;
		// Shared canvas: every frame keeps its lined-up place inside it
		var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
		for (f in poses)
		{
			minX = Math.min(minX, f.px);
			minY = Math.min(minY, f.py);
			maxX = Math.max(maxX, f.px + f.bmp.width);
			maxY = Math.max(maxY, f.py + f.bmp.height);
		}
		var canvasW = Std.int(Math.ceil(maxX - minX)), canvasH = Std.int(Math.ceil(maxY - minY));

		// Shelf packing, tallest first
		var order = [for (i in 0...poses.length) i];
		order.sort(function(a, b) return poses[b].bmp.height - poses[a].bmp.height);
		var maxW = 4096, pad = 2;
		var place:Array<Point> = [for (i in 0...poses.length) null];
		var x = 0, y = 0, shelfH = 0, sheetW = 0;
		for (i in order)
		{
			var b = poses[i].bmp;
			if (x + b.width > maxW)
			{
				x = 0;
				y += shelfH + pad;
				shelfH = 0;
			}
			place[i] = new Point(x, y);
			x += b.width + pad;
			shelfH = Std.int(Math.max(shelfH, b.height));
			sheetW = Std.int(Math.max(sheetW, x));
		}
		var sheetH = y + shelfH;
		if (sheetH > 8192)
		{
			UIDialog.message("Too big", "The pictures don't fit in one 4096×8192 spritesheet. Use smaller pictures or fewer poses.");
			return;
		}
		var sheet = new BitmapData(sheetW, sheetH, true, 0);
		var xml = new StringBuf();
		xml.add('<?xml version="1.0" encoding="utf-8"?>\n<TextureAtlas imagePath="' + charName + '.png">\n');
		xml.add('\t<!-- Made by the Claude Engine character editor from ' + poses.length + ' pictures -->\n');
		var counters:Map<String, Int> = new Map();
		for (i in 0...poses.length)
		{
			var f = poses[i];
			var b = f.bmp;
			sheet.copyPixels(b, b.rect, place[i]);
			var n = counters.exists(f.group) ? counters.get(f.group) : 0;
			counters.set(f.group, n + 1);
			var name = f.group + "_" + StringTools.lpad(Std.string(n), "0", 4);
			// frameX/frameY place the picture inside the shared canvas (that is the lining up)
			var fx = -Math.round(f.px - minX), fy = -Math.round(f.py - minY);
			xml.add('\t<SubTexture name="$name" x="${Std.int(place[i].x)}" y="${Std.int(place[i].y)}" width="${b.width}" height="${b.height}" frameX="$fx" frameY="$fy" frameWidth="$canvasW" frameHeight="$canvasH"/>\n');
		}
		xml.add('</TextureAtlas>\n');

		#if sys
		try
		{
			var dir = Paths.savePath("images/characters/");
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			var png = sheet.encode(sheet.rect, new openfl.display.PNGEncoderOptions());
			sys.io.File.saveBytes(dir + charName + ".png", png);
			sys.io.File.saveContent(dir + charName + ".xml", xml.toString());
			// A changed picture with the same name must be reloaded
			FlxG.bitmap.removeByKey(dir + charName + ".png");
		}
		catch (e:Dynamic)
		{
			UIDialog.message("Could not save the spritesheet", Std.string(e));
			return;
		}
		#end
		sheet.dispose();

		var anims:Array<Dynamic> = [];
		for (g in groups)
			anims.push({
				anim: g,
				name: g + "_",
				fps: 24,
				loop: false,
				indices: [],
				offsets: [0, 0]
			});
		var result = {image: "characters/" + charName, anims: anims};
		close();
		onDone(result);
	}

	override function destroy()
	{
		for (f in poses)
			if (f.bmp != null)
				f.bmp.dispose();
		poses = [];
		super.destroy();
	}
}
