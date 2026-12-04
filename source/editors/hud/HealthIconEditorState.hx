package editors.hud;

import editors.AssetPicker.AssetLists;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.ui.FlxBar;
import flixel.util.FlxColor;
import haxe.Json;
import hud.IconBop;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;

using StringTools;

/**
	Health Icon Editor (Phase 3.9): make and change health icons (images/icons/icon-<name>.png).
	An icon has a normal face, a losing face (health below 20%) and an optional winning face (above 80%),
	each 150 x 150. Faces come from PNGs; the preview shows the icon on the health bar with a health slider.
	"Use for character" sets a character's icon; "Use icon colour" sets its health bar colour from the icon.
**/
class HealthIconEditorState extends MusicBeatState
{
	var name:String = "";
	var faces:Array<BitmapData> = [null, null, null];
	var pixel:Bool = false;
	var dirty:Bool = false;

	var titleTxt:FlxText;
	var listGroup:FlxSpriteGroup;
	var faceSprites:Array<FlxSprite> = [];
	var faceNote:Array<FlxText> = [];
	var pixelCheck:UICheckbox;
	var charDrop:UIDropdown;
	var toast:UIToast;

	// preview
	var barBG:FlxSprite;
	var bar:FlxBar;
	var icon:FlxSprite;
	var other:HealthIcon;
	var health:Float = 1;
	var auto:Bool = true;
	var healthStep:UIStepper;
	var bop:IconBop = new IconBop();
	var t:Float = 0;
	var beatNo:Int = -1;

	static inline var LW = 220;
	static inline var FACE = 150;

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
		add(new UIButton(bx, 4, 68, 22, "Save", save, "Ctrl+S: mods/images/icons/icon-<name>.png"));
		bx -= 92;
		add(new UIButton(bx, 4, 88, 22, "New icon…", function() confirmDiscard(newIcon)));

		add(UI.rect(0, 30, LW, FlxG.height - 30, UI.PANEL_LIGHT));
		add(UI.text(12, 40, LW - 20, "Icons", 13, UI.TEXT, true));
		listGroup = new FlxSpriteGroup();
		add(listGroup);

		var names = ["Normal", "Losing (below 20%)", "Winning (above 80%)"];
		for (i in 0...3)
		{
			var ii = i;
			var x = LW + 30 + i * 200;
			add(UI.text(x, 50, 190, names[i], 12, UI.TEXT, true));
			add(UI.box(x, 72, FACE + 8, FACE + 8, 0xFF101114, UI.BORDER));
			var spr = new FlxSprite(x + 4, 76);
			faceSprites.push(spr);
			add(spr);
			var note = UI.text(x + 4, 76 + FACE / 2 - 8, FACE, "", 11, UI.TEXT_QUIET);
			note.alignment = CENTER;
			faceNote.push(note);
			add(note);
			add(new UIButton(x, 238, 100, 24, "From PNG…", function() importFace(ii), "Any size: it is fitted into 150 x 150"));
			if (i > 0)
				add(new UIButton(x + 106, 238, 52, 24, "Clear", function()
				{
					faces[ii] = null;
					changed();
				}, i == 1 ? "No losing face: the normal one is used" : "No winning face"));
		}
		pixelCheck = new UICheckbox(LW + 30, 278, "Pixel art (sharp pixels, no smoothing)", false, function(v)
		{
			pixel = v;
			changed();
		}, "For pixel icons like bf-pixel");
		add(pixelCheck);

		var y = 320;
		add(UI.text(LW + 30, y, 600, "Characters", 13, UI.TEXT, true));
		y += 26;
		var chars = [for (c in AssetLists.files("characters", ".json")) c.name];
		charDrop = new UIDropdown(LW + 30, y, 200, chars, chars.length > 0 ? chars[0] : "", null, "A character");
		add(charDrop);
		add(new UIButton(LW + 238, y, 150, 24, "Use for character", linkToChar, "Set this icon as the character's health icon"));
		add(new UIButton(LW + 394, y, 150, 24, "Use icon colour", colourToChar, "Set the character's health bar colour from this icon"));

		// preview
		y = 420;
		add(UI.text(LW + 30, y, 600, "Preview (opponent on the left, this icon on the right)", 12, UI.TEXT_QUIET));
		barBG = new FlxSprite(0, 520).loadGraphic(Paths.image('healthBar'));
		barBG.x = LW + (FlxG.width - LW - barBG.width) / 2;
		add(barBG);
		bar = new FlxBar(barBG.x + 4, barBG.y + 4, RIGHT_TO_LEFT, Std.int(barBG.width - 8), Std.int(barBG.height - 8), this, 'health', 0, 2);
		bar.createFilledBar(0xFFAF66CE, 0xFF31B0D1);
		add(bar);
		other = new HealthIcon('dad', false);
		add(other);
		icon = new FlxSprite();
		add(icon);
		add(UI.text(LW + 30, 610, 120, "Health", 12, UI.TEXT));
		healthStep = new UIStepper(LW + 100, 607, 110, 1, 0.1, 0, 2, 1, function(v)
		{
			auto = false;
			health = v;
		}, "0 = about to lose, 2 = full");
		add(healthStep);
		var ac:UICheckbox = null;
		ac = new UICheckbox(LW + 224, 610, "Swing by itself", true, function(v) auto = v);
		add(ac);

		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		openIcon("bf");
		super.create();
	}

	// ------------------------------------------------------------------ data

	function iconKey(n:String):String
	{
		if (Paths.exists('images/icons/icon-' + n + '.png'))
			return 'icons/icon-' + n;
		if (Paths.exists('images/icons/' + n + '.png'))
			return 'icons/' + n;
		return null;
	}

	function buildList():Void
	{
		for (m in listGroup.members)
			if (m != null)
				m.destroy();
		listGroup.clear();
		var all:Array<String> = [];
		for (f in AssetLists.files("images/icons", ".png"))
		{
			var n = f.name.startsWith("icon-") ? f.name.substr(5) : f.name;
			if (all.indexOf(n) < 0)
				all.push(n);
		}
		if (all.indexOf(name) < 0)
			all.push(name);
		all.sort(function(a, b) return a < b ? -1 : 1);
		var y = 64.0;
		for (n in all)
		{
			var nn = n;
			var b = new UIButton(8, y, LW - 16, 22, n, function() if (nn != name) confirmDiscard(function() openIcon(nn)));
			b.toggled = n == name;
			listGroup.add(b);
			y += 24;
			if (y > FlxG.height - 30)
				break;
		}
	}

	function openIcon(n:String):Void
	{
		name = n;
		faces = [null, null, null];
		var key = iconKey(n);
		if (key != null)
		{
			var bmp = BitmapData.fromFile(Paths.resolve('images/' + key + '.png'));
			if (bmp == null)
				bmp = openfl.Assets.getBitmapData(Paths.image(key));
			if (bmp != null)
			{
				var count = bmp.width >= bmp.height * 3 ? 3 : (bmp.width >= bmp.height * 2 ? 2 : 1);
				var w = Std.int(bmp.width / count);
				for (i in 0...count)
				{
					var f = new BitmapData(w, bmp.height, true, 0);
					f.copyPixels(bmp, new Rectangle(i * w, 0, w, bmp.height), new openfl.geom.Point(0, 0));
					faces[i] = fit(f, n.endsWith("-pixel"));
				}
			}
			var raw = Paths.getText('images/' + key + '.json');
			pixel = n.endsWith("-pixel") || (raw != null && raw.indexOf('"pixel"') >= 0 && raw.indexOf('true') >= 0);
		}
		else
			pixel = false;
		dirty = false;
		buildList();
		changed(false);
	}

	/** A face fitted into 150 x 150 (centred, keeping its shape). **/
	function fit(src:BitmapData, sharp:Bool):BitmapData
	{
		var out = new BitmapData(FACE, FACE, true, 0);
		var k = Math.min(FACE / src.width, FACE / src.height);
		if (src.width == FACE && src.height == FACE)
			k = 1;
		var m = new Matrix();
		m.scale(k, k);
		m.translate((FACE - src.width * k) / 2, (FACE - src.height * k) / 2);
		out.draw(src, m, null, null, null, !sharp);
		return out;
	}

	function changed(mark:Bool = true):Void
	{
		if (mark)
			dirty = true;
		titleTxt.text = "Health Icon Editor  ·  " + name + (dirty ? "  (not saved)" : "");
		pixelCheck.checked = pixel;
		for (i in 0...3)
		{
			var f = faces[i];
			faceSprites[i].visible = f != null;
			if (f != null)
			{
				faceSprites[i].loadGraphic(f);
				faceSprites[i].antialiasing = !pixel;
			}
			faceNote[i].text = f == null ? (i == 1 ? "(uses the normal face)" : (i == 2 ? "(none)" : "(empty)")) : "";
		}
		rebuildPreviewIcon();
	}

	function sheet():BitmapData
	{
		var count = faces[2] != null ? 3 : 2;
		var out = new BitmapData(FACE * count, FACE, true, 0);
		for (i in 0...count)
		{
			var f = faces[i] != null ? faces[i] : faces[0];
			if (f != null)
				out.copyPixels(f, f.rect, new openfl.geom.Point(i * FACE, 0));
		}
		return out;
	}

	function rebuildPreviewIcon():Void
	{
		if (faces[0] == null)
		{
			icon.visible = false;
			return;
		}
		icon.visible = true;
		var count = faces[2] != null ? 3 : 2;
		icon.loadGraphic(sheet(), true, FACE, FACE);
		icon.animation.add("i", count == 3 ? [0, 1, 2] : [0, 1], 0, false, true);
		icon.animation.play("i");
		icon.antialiasing = !pixel;
	}

	function newIcon():Void
	{
		UIDialog.prompt("New icon", "Name (the file becomes icons/icon-<name>.png; use the character's name to match it):", "my-icon", function(v)
		{
			v = v.trim().toLowerCase().replace(" ", "-");
			if (v == "")
				return;
			name = v;
			faces = [null, null, null];
			pixel = v.endsWith("-pixel");
			buildList();
			changed();
			toast.show("New icon: add a normal face from a PNG", UI.TEXT, 3);
		});
	}

	function importFace(i:Int):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			var bmp = BitmapData.fromFile(path);
			if (bmp == null)
			{
				toast.show("Could not read that picture", UI.DANGER, 3);
				return;
			}
			faces[i] = fit(bmp, pixel);
			changed();
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a PNG for this face");
		#end
	}

	function save():Void
	{
		if (faces[0] == null)
		{
			toast.show("Add a normal face first", UI.DANGER, 3);
			return;
		}
		#if sys
		var dir = "mods/images/icons/";
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		var p = dir + "icon-" + name + ".png";
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/icons"))
				sys.FileSystem.createDirectory("backups/icons");
			sys.io.File.copy(p, "backups/icons/icon-" + name + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".png");
		}
		var s = sheet();
		sys.io.File.saveBytes(p, s.encode(s.rect, new openfl.display.PNGEncoderOptions()));
		var side = dir + "icon-" + name + ".json";
		if (pixel && !name.endsWith("-pixel"))
			sys.io.File.saveContent(side, '{"pixel": true}\n');
		else if (sys.FileSystem.exists(side))
			sys.io.File.saveContent(side, '{"pixel": false}\n');
		// forget the cached picture so the game shows the new one
		var cached = FlxG.bitmap.get(Paths.image('icons/icon-' + name));
		if (cached != null)
			FlxG.bitmap.remove(cached);
		dirty = false;
		buildList();
		changed(false);
		toast.show("Saved " + p, UI.GOOD);
		#end
	}

	// ------------------------------------------------------------------ characters

	/** Change fields of a character file (saved in mods/characters; the game's own file is never changed). **/
	function editChar(c:String, change:Dynamic->Void, done:String):Void
	{
		#if sys
		var raw = Paths.getText('characters/' + c + '.json');
		if (raw == null)
		{
			toast.show("Character file not found", UI.DANGER, 3);
			return;
		}
		var d:Dynamic;
		try
		{
			d = Json.parse(chart.ChartIO.cleanJson(raw));
		}
		catch (e:Dynamic)
		{
			toast.show("The character file could not be read", UI.DANGER, 3);
			return;
		}
		change(d);
		var src = Paths.resolve('characters/' + c + '.json');
		var p = src != null && src.startsWith("mods/") ? src : "mods/characters/" + c + ".json";
		if (sys.FileSystem.exists(p))
		{
			if (!sys.FileSystem.exists("backups/characters"))
				sys.FileSystem.createDirectory("backups/characters");
			sys.io.File.copy(p, "backups/characters/" + c + "-" + DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".json");
		}
		var dir = haxe.io.Path.directory(p);
		if (!sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(p, Json.stringify(d, null, "\t"));
		toast.show(done + " (" + p + ")", UI.GOOD, 3);
		#end
	}

	function linkToChar():Void
	{
		var c = charDrop.selected;
		if (c == null || c == "")
			return;
		if (dirty || iconKey(name) == null)
		{
			toast.show("Save the icon first", UI.DANGER, 3);
			return;
		}
		editChar(c, function(d) d.healthicon = name, c + " now uses the icon \"" + name + "\"");
	}

	function colourToChar():Void
	{
		var c = charDrop.selected;
		if (c == null || c == "" || faces[0] == null)
			return;
		var col = mainColour(faces[0]);
		editChar(c, function(d) d.healthbar_colors = [col.red, col.green, col.blue], c + "'s health bar colour set from the icon");
	}

	/** The icon's most common strong colour (skipping outlines, white and see-through pixels). **/
	public static function mainColour(b:BitmapData):FlxColor
	{
		var counts:Map<Int, Int> = new Map();
		var best = 0xFF808080, bestN = 0;
		for (y in 0...b.height)
			for (x in 0...b.width)
			{
				var p:FlxColor = b.getPixel32(x, y);
				if (p.alpha < 200 || p.brightness < 0.25 || (p.saturation < 0.2 && p.brightness > 0.85))
					continue;
				var k = ((p.red >> 4) << 8) | ((p.green >> 4) << 4) | (p.blue >> 4);
				var n = (counts.exists(k) ? counts.get(k) : 0) + 1 + Std.int(p.saturation * 2);
				counts.set(k, n);
				if (n > bestN)
				{
					bestN = n;
					best = p;
				}
			}
		return best;
	}

	// ------------------------------------------------------------------ loop

	function confirmDiscard(then:Void->Void):Void
	{
		if (!dirty)
			then();
		else
			UIDialog.confirm("Not saved", "Your changes to the icon \"" + name + "\" are not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function() FlxG.switchState(new editors.EditorHubState()));

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		t += elapsed;
		if (auto)
		{
			health = 1 + Math.sin(t * 0.8) * 0.95;
			healthStep.setValue(Math.round(health * 10) / 10);
		}
		var b = Std.int(t / 0.6);
		if (b != beatNo)
		{
			beatNo = b;
			bop.beat(b);
		}
		bop.update(elapsed);
		// place like the game's stationary icons
		bop.apply(other);
		if (icon.visible)
		{
			bop.apply(icon);
			icon.y = bar.y - icon.height / 2;
			icon.x = bar.x + bar.width - 26 + 75 - 20 - icon.width / 2;
			if (icon.animation.curAnim != null)
				icon.animation.curAnim.curFrame = if (health < 0.4) 1 else if (health > 1.6 && faces[2] != null) 2 else 0;
		}
		other.y = bar.y - other.height / 2;
		other.x = bar.x - (150 - 26) + 75 + 20 - other.width / 2;
		other.setMood(2 - health);
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
				save();
		}
	}
}
