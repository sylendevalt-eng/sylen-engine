package editors.stage;

import editors.AssetPicker;
import editors.ui.UI;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import haxe.Json;
import stages.StageData;
import stages.StageSprite;

using StringTools;

/**
	Stage editor (Stage 3): edit a stage file (stages/<name>.json, Psych Engine 1.0 format) visually.
	Objects are built with the same code as the game (StageData.makeSprite / applyProps), so what you
	see here is what the game shows.
**/
class StageEditorState extends MusicBeatState
{
	static inline var PX:Int = 316;
	static inline var PY:Int = 34;
	static inline var PW:Int = 956;
	static inline var PH:Int = 640;
	static inline var LIST_ROWS:Int = 12;
	static inline var ROW_H:Int = 18;
	static var CHAR_TYPES = ["gfGroup", "dadGroup", "boyfriendGroup", "gf", "dad", "boyfriend"];

	var stageName:String;
	var file:Dynamic;
	var path:String = null;
	var savedText:String = "";

	var camWorld:FlxCamera;
	var world:FlxTypedGroup<FlxSprite>;
	var overlay:FlxTypedGroup<FlxSprite>;
	/** One sprite per entry of file.objects (characters for the character slots). **/
	var sprites:Array<FlxSprite> = [];
	var missingImage:Array<Bool> = [];

	var previewChars = {bf: "bf", gf: "gf", dad: "dad"};

	var sel:Int = -1;
	var undoStack:Array<String> = [];
	var redoStack:Array<String> = [];

	var toast:UIToast;
	var tabButtons:Array<UIButton> = [];
	var tabGroups:Array<FlxSpriteGroup> = [];
	var curTab:Int = 0;
	var titleText:FlxText;
	var statusText:FlxText;

	// selection outline + resize handle (world camera)
	var outline:Array<FlxSprite> = [];
	var handle:FlxSprite;
	var gameFrame:Array<FlxSprite> = [];

	// Objects tab
	var listRows:Array<FlxText> = [];
	var listHl:FlxSprite;
	var listY:Float = 0;
	var listScroll:Int = 0;
	var nameField:UITextField;
	var typeText:FlxText;
	var imageField:UITextField;
	var imageLabel:FlxText;
	var xStep:UIStepper;
	var yStep:UIStepper;
	var sxStep:UIStepper;
	var syStep:UIStepper;
	var scrollX:UIStepper;
	var scrollY:UIStepper;
	// Look tab
	var alphaStep:UIStepper;
	var angleStep:UIStepper;
	var colorField:UITextField;
	var flipXCheck:UICheckbox;
	var flipYCheck:UICheckbox;
	var smoothCheck:UICheckbox;
	var visibleCheck:UICheckbox;
	// Anims tab
	var animDrop:UIDropdown;
	var animSel:Int = 0;
	var animName:UITextField;
	var animPrefix:UIDropdown;
	var animFps:UIStepper;
	var animLoop:UICheckbox;
	var animIndices:UITextField;
	var animOffX:UIStepper;
	var animOffY:UIStepper;
	var animFirst:UICheckbox;
	var animInfo:FlxText;
	// Stage tab
	var zoomStep:UIStepper;
	var dirField:UITextField;
	var pixelCheck:UICheckbox;
	var hideGfCheck:UICheckbox;
	var camSpeedStep:UIStepper;
	var bfField:UITextField;
	var gfField:UITextField;
	var dadField:UITextField;

	// mouse
	var dragMode:Int = 0; // 1 move, 2 resize, 3 pan
	var dragStart:FlxPoint = FlxPoint.get();
	var dragObjStart:FlxPoint = FlxPoint.get();
	var dragScaleStart:FlxPoint = FlxPoint.get();
	var dragSizeStart:FlxPoint = FlxPoint.get();
	var dragBefore:String = null;
	var panScreenStart:FlxPoint = FlxPoint.get();
	var panScrollStart:FlxPoint = FlxPoint.get();

	public function new(?name:String)
	{
		super();
		stageName = name == null || name == "" ? "stage" : name;
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;

		FlxG.camera.bgColor = UI.BG;
		camWorld = new FlxCamera(PX, PY, PW, PH);
		camWorld.bgColor = 0xFF2A2C33;
		var camUI = new FlxCamera(0, 0, FlxG.width, FlxG.height);
		camUI.bgColor = 0x00000000;
		FlxG.cameras.add(camWorld, false);
		FlxG.cameras.add(camUI, true);
		FlxG.cameras.setDefaultDrawTarget(FlxG.camera, false);

		world = new FlxTypedGroup<FlxSprite>();
		world.cameras = [camWorld];
		add(world);
		overlay = new FlxTypedGroup<FlxSprite>();
		overlay.cameras = [camWorld];
		add(overlay);
		for (i in 0...4)
		{
			var s = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
			s.color = UI.ACCENT;
			outline.push(s);
			overlay.add(s);
		}
		for (i in 0...4)
		{
			var s = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
			s.color = 0xFFFFC94D;
			s.alpha = 0.7;
			gameFrame.push(s);
			overlay.add(s);
		}
		handle = new FlxSprite().makeGraphic(12, 12, FlxColor.WHITE);
		handle.color = UI.ACCENT;
		overlay.add(handle);

		buildChrome();
		buildPanels();
		toast = new UIToast();
		add(toast);
		add(new UITooltip());

		openStage(stageName);
		super.create();
	}

	// =====================================================================
	// Layout
	// =====================================================================

	function buildChrome():Void
	{
		add(UI.rect(0, 0, FlxG.width, 26, UI.PANEL));
		add(UI.rect(0, 26, FlxG.width, 1, UI.BORDER));
		var menus:Array<{name:String, items:Void->Array<UIMenuItem>}> = [
			{name: "File", items: fileMenu},
			{name: "Edit", items: editMenu},
			{name: "View", items: viewMenu},
			{name: "Help", items: helpMenu}
		];
		var mx = 6;
		for (m in menus)
		{
			var w = m.name.length * 9 + 22;
			var make = m.items;
			var bx = mx;
			add(new UIButton(bx, 2, w, 22, m.name, function() new UIMenuPopup(bx, 26, make()).open()));
			mx += w + 2;
		}
		titleText = UI.text(300, 5, FlxG.width - 310, "", 12, UI.TEXT_QUIET);
		titleText.alignment = RIGHT;
		add(titleText);
		add(UI.box(8, PY, 302, 650, UI.PANEL, UI.BORDER));
		add(UI.box(PX - 1, PY - 1, PW + 2, PH + 2, 0x00000000, UI.BORDER));
		add(UI.text(12, 690, FlxG.width - 24,
			"Click: select · Drag: move · Corner square: resize (Alt = free) · Right-drag: pan · Wheel: zoom · Arrows: nudge (Shift ×10) · Del: delete · Ctrl+S: save",
			12, UI.TEXT));
		statusText = UI.text(12, 704, FlxG.width - 24, "", 11, UI.TEXT_QUIET);
		add(statusText);
	}

	inline function label(g:FlxSpriteGroup, x:Float, y:Float, t:String, ?quiet:Bool = true, w:Float = 280):FlxText
	{
		var l = UI.text(x, y, w, t, 12, quiet ? UI.TEXT_QUIET : UI.TEXT);
		g.add(l);
		return l;
	}

	function buildPanels():Void
	{
		var names = ["Objects", "Look", "Anims", "Stage"];
		for (i in 0...names.length)
		{
			var idx = i;
			var b = new UIButton(14 + i * 73, PY + 6, 71, 24, names[i], function() selectTab(idx), null, 11);
			tabButtons.push(b);
			add(b);
			var g = new FlxSpriteGroup();
			tabGroups.push(g);
			add(g);
		}
		buildObjectsTab(tabGroups[0]);
		buildLookTab(tabGroups[1]);
		buildAnimsTab(tabGroups[2]);
		buildStageTab(tabGroups[3]);
		selectTab(0);
	}

	function selectTab(i:Int):Void
	{
		curTab = i;
		for (k in 0...tabGroups.length)
		{
			tabGroups[k].visible = tabGroups[k].active = (k == i);
			tabButtons[k].toggled = (k == i);
		}
		refreshPanels();
	}

	function buildObjectsTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Layers (top of the list = furthest back)", true, 284);
		y += 18;
		listY = y;
		g.add(UI.box(x - 2, y - 2, 286, LIST_ROWS * ROW_H + 4, UI.INPUT_BG, UI.BORDER));
		listHl = UI.rect(x, y, 282, ROW_H, UI.BUTTON_HOVER);
		g.add(listHl);
		for (i in 0...LIST_ROWS)
		{
			var t = UI.text(x + 4, y + i * ROW_H + 1, 276, "", 11);
			t.wordWrap = false;
			listRows.push(t);
			g.add(t);
		}
		y += LIST_ROWS * ROW_H + 8;
		g.add(new UIButton(x, y, 68, 22, "+ Picture", function() addObject("sprite"), "Add a picture", 11));
		g.add(new UIButton(x + 71, y, 72, 22, "+ Animated", function() addObject("animatedSprite"), "Add an animated object (spritesheet)", 11));
		g.add(new UIButton(x + 146, y, 66, 22, "+ Square", function() addObject("square"), "Add a coloured rectangle", 11));
		g.add(new UIButton(x + 215, y, 67, 22, "Copy", duplicateObject, "Duplicate the selected object", 11));
		y += 26;
		g.add(new UIButton(x, y, 92, 22, "▲ Back", function() moveLayer(-1), "Move behind the object before it", 11));
		g.add(new UIButton(x + 95, y, 92, 22, "▼ Front", function() moveLayer(1), "Move in front of the object after it", 11));
		g.add(new UIButton(x + 190, y, 92, 22, "Delete", deleteObject, "Delete the selected object (characters can't be deleted)", 11));
		y += 32;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Name");
		nameField = new UITextField(x + 90, y - 2, 192, "", function(v) editObj("Name", function(o) o.name = v.trim()), "Name used by triggers and stage code");
		g.add(nameField);
		y += 26;
		typeText = label(g, x, y, "", true, 284);
		y += 34;
		imageLabel = label(g, x, y, "Picture", true, 88);
		imageField = new UITextField(x + 90, y - 2, 162, "", function(v) changeImage(v.trim()), "Picture from images/ (without .png), e.g. stageback or weeb/weebSky");
		g.add(imageField);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("image", imageField.text, changeImage), "Pick a picture"));
		y += 28;
		label(g, x, y, "X / Y");
		xStep = new UIStepper(x + 90, y - 2, 94, 0, 10, -99999, 99999, 0, function(v) setPos(v, null));
		yStep = new UIStepper(x + 188, y - 2, 94, 0, 10, -99999, 99999, 0, function(v) setPos(null, v));
		g.add(xStep);
		g.add(yStep);
		y += 28;
		label(g, x, y, "Size X / Y");
		sxStep = new UIStepper(x + 90, y - 2, 94, 1, 0.05, 0.01, 100, 2, function(v) editObj("Size", function(o) setArr(o, "scale", 0, v, 1)), "1 = the picture's own size");
		syStep = new UIStepper(x + 188, y - 2, 94, 1, 0.05, 0.01, 100, 2, function(v) editObj("Size", function(o) setArr(o, "scale", 1, v, 1)));
		g.add(sxStep);
		g.add(syStep);
		y += 28;
		label(g, x, y, "Parallax X / Y");
		scrollX = new UIStepper(x + 90, y - 2, 94, 1, 0.05, 0, 5, 2, function(v) editObj("Parallax", function(o) setArr(o, "scroll", 0, v, 1)),
			"How much it moves with the camera: 1 = normal, less = further away, 0 = fixed to the screen");
		scrollY = new UIStepper(x + 188, y - 2, 94, 1, 0.05, 0, 5, 2, function(v) editObj("Parallax", function(o) setArr(o, "scroll", 1, v, 1)));
		g.add(scrollX);
		g.add(scrollY);
	}

	function buildLookTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Opacity");
		alphaStep = new UIStepper(x + 110, y - 2, 172, 1, 0.1, 0, 1, 2, function(v) editObj("Opacity", function(o) o.alpha = v), "1 = solid, 0 = invisible");
		g.add(alphaStep);
		y += 28;
		label(g, x, y, "Angle");
		angleStep = new UIStepper(x + 110, y - 2, 172, 0, 5, -360, 360, 1, function(v) editObj("Angle", function(o) o.angle = v));
		g.add(angleStep);
		y += 28;
		label(g, x, y, "Colour (tint)");
		colorField = new UITextField(x + 110, y - 2, 172, "", function(v)
		{
			v = v.trim().replace("#", "").toUpperCase();
			if (v == "")
				v = "FFFFFF";
			if (!~/^[0-9A-F]{6}$/.match(v))
			{
				toast.show("Colours are 6 hex digits, like FF8080");
				refreshPanels();
				return;
			}
			editObj("Colour", function(o) o.color = "#" + v);
		}, "Hex colour, e.g. FF8080. FFFFFF = the picture's own colours. For squares: the square's colour.");
		g.add(colorField);
		y += 30;
		flipXCheck = new UICheckbox(x, y, "Flip horizontally", false, function(v) editObj("Flip", function(o) o.flipX = v));
		g.add(flipXCheck);
		y += 24;
		flipYCheck = new UICheckbox(x, y, "Flip vertically", false, function(v) editObj("Flip", function(o) o.flipY = v));
		g.add(flipYCheck);
		y += 24;
		smoothCheck = new UICheckbox(x, y, "Smooth pixels (off for pixel art)", true, function(v) editObj("Smoothing", function(o) o.antialiasing = v));
		g.add(smoothCheck);
		y += 24;
		visibleCheck = new UICheckbox(x, y, "Visible", true, function(v) editObj("Visible", function(o)
		{
			if (v)
				Reflect.deleteField(o, "visible");
			else
				o.visible = false;
		}), "Hidden objects can still be shown by triggers");
		g.add(visibleCheck);
	}

	function buildAnimsTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		animInfo = label(g, x, y, "", true, 284);
		y += 36;
		label(g, x, y, "Animation");
		animDrop = new UIDropdown(x + 100, y - 2, 182, [""], "", function(v)
		{
			var a = anims();
			for (i in 0...a.length)
				if (a[i].anim == v)
					animSel = i;
			playSelAnim();
			refreshPanels();
		});
		g.add(animDrop);
		y += 26;
		g.add(new UIButton(x, y, 90, 22, "Add", addAnim, null, 11));
		g.add(new UIButton(x + 96, y, 90, 22, "Delete", deleteAnim, null, 11));
		g.add(new UIButton(x + 192, y, 90, 22, "▶ Play", playSelAnim, "Play it on the object", 11));
		y += 32;
		label(g, x, y, "Name");
		animName = new UITextField(x + 100, y - 2, 182, "", function(v) editAnim("Animation name", function(a) a.anim = v.trim()),
			"Name used by the game (idle, danceLeft, danceRight…)");
		g.add(animName);
		y += 28;
		label(g, x, y, "Frames from");
		animPrefix = new UIDropdown(x + 100, y - 2, 182, [""], "", function(v) editAnim("Frames", function(a) a.name = v), "Animation in the spritesheet");
		g.add(animPrefix);
		y += 28;
		label(g, x, y, "Speed (FPS)");
		animFps = new UIStepper(x + 100, y - 2, 182, 24, 1, 1, 120, 0, function(v) editAnim("Speed", function(a) a.fps = Std.int(v)));
		g.add(animFps);
		y += 28;
		animLoop = new UICheckbox(x, y, "Loop", false, function(v) editAnim("Loop", function(a) a.loop = v));
		g.add(animLoop);
		animFirst = new UICheckbox(x + 120, y, "Starts with this", false, function(v) editObj("First animation", function(o) o.firstAnimation = anims()[animSel].anim));
		g.add(animFirst);
		y += 26;
		label(g, x, y, "Frame order");
		animIndices = new UITextField(x + 100, y - 2, 182, "", function(v)
		{
			var list = [for (p in v.split(",")) if (p.trim() != "" && Std.parseInt(p.trim()) != null) Std.parseInt(p.trim())];
			editAnim("Frame order", function(a) a.indices = list);
		}, "Optional: frame numbers, e.g. 0,1,2,3 (blank = all frames in order)");
		g.add(animIndices);
		y += 28;
		label(g, x, y, "Offset X / Y");
		animOffX = new UIStepper(x + 100, y - 2, 89, 0, 1, -2000, 2000, 0, function(v) editAnim("Offset", function(a) setArr(a, "offsets", 0, v, 0)));
		animOffY = new UIStepper(x + 193, y - 2, 89, 0, 1, -2000, 2000, 0, function(v) editAnim("Offset", function(a) setArr(a, "offsets", 1, v, 0)));
		g.add(animOffX);
		g.add(animOffY);
	}

	function buildStageTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Camera zoom");
		zoomStep = new UIStepper(x + 120, y - 2, 162, 0.9, 0.05, 0.05, 5, 2, function(v) editStage("Zoom", function() file.defaultZoom = v),
			"The stage's normal camera zoom (bigger = closer). The yellow box shows the game screen at this zoom.");
		g.add(zoomStep);
		y += 28;
		label(g, x, y, "Camera speed");
		camSpeedStep = new UIStepper(x + 120, y - 2, 162, 1, 0.1, 0.1, 10, 2, function(v) editStage("Camera speed", function() file.camera_speed = v),
			"How fast the camera follows (Psych setting)");
		g.add(camSpeedStep);
		y += 28;
		label(g, x, y, "Folder");
		dirField = new UITextField(x + 120, y - 2, 162, "", function(v) editStage("Folder", function() file.directory = v.trim()),
			"Psych's shared folder for this stage's files (blank = none)");
		g.add(dirField);
		y += 30;
		pixelCheck = new UICheckbox(x, y, "Pixel stage (Week 6 style notes and UI)", false, function(v) editStage("Pixel stage", function() file.isPixelStage = v));
		g.add(pixelCheck);
		y += 24;
		hideGfCheck = new UICheckbox(x, y, "Hide Girlfriend", false, function(v) editStage("Hide Girlfriend", function() file.hide_girlfriend = v));
		g.add(hideGfCheck);
		y += 34;
		g.add(UI.rect(x, y - 8, 280, 1, UI.BORDER));
		label(g, x, y, "Preview characters (not saved)", false);
		y += 22;
		bfField = charField(g, x, y, "Boyfriend", function(v) previewChars.bf = v);
		y += 28;
		gfField = charField(g, x, y, "Girlfriend", function(v) previewChars.gf = v);
		y += 28;
		dadField = charField(g, x, y, "Opponent", function(v) previewChars.dad = v);
		y += 34;
		label(g, x, y, "Drag the characters in the view to set where they stand. Their spots are saved in the stage.", true, 284);
	}

	function charField(g:FlxSpriteGroup, x:Float, y:Float, name:String, set:String->Void):UITextField
	{
		label(g, x, y, name);
		var f:UITextField = null;
		var apply = function(v:String)
		{
			set(v);
			rebuildWorld();
		};
		f = new UITextField(x + 120, y - 2, 132, "", function(v) apply(v.trim()));
		g.add(f);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("char", f.text, apply), "Pick a character"));
		return f;
	}

	// =====================================================================
	// Opening, building, saving
	// =====================================================================

	function openStage(name:String):Void
	{
		var key = "stages/" + name + ".json";
		var raw = Paths.getText(key);
		if (raw == null)
		{
			file = Json.parse(Json.stringify(StageData.dummy()));
			file.objects = [{type: "gfGroup", name: "gf"}, {type: "dadGroup", name: "dad"}, {type: "boyfriendGroup", name: "boyfriend"}];
			path = null;
			toast.show("New stage \"" + name + "\"", null, 2);
		}
		else
		{
			try
			{
				file = Json.parse(raw);
			}
			catch (e:Dynamic)
			{
				UIDialog.message("Couldn't open", "stages/" + name + ".json isn't valid JSON:\n" + Std.string(e));
				file = Json.parse(Json.stringify(StageData.dummy()));
			}
			path = Paths.resolve(key);
		}
		if (file.objects == null)
			file.objects = [];
		// Every stage needs the three character slots somewhere in its layers
		for (t in ["gfGroup", "dadGroup", "boyfriendGroup"])
		{
			var short = t.substr(0, t.length - 5);
			if (!Lambda.exists((file.objects : Array<Dynamic>), function(o) return o.type == t || o.type == short))
				(file.objects : Array<Dynamic>).push({type: t, name: short});
		}
		for (k in ["boyfriend", "girlfriend", "opponent"])
			if (Reflect.field(file, k) == null)
				Reflect.setField(file, k, k == "boyfriend" ? [770, 100] : (k == "girlfriend" ? [400, 130] : [100, 100]));
		if (file.defaultZoom == null)
			file.defaultZoom = 0.9;
		stageName = name;
		savedText = raw == null ? "" : Json.stringify(file);
		undoStack = [];
		redoStack = [];
		sel = -1;
		rebuildWorld();
		centerView();
		refreshPanels();
	}

	inline function objects():Array<Dynamic>
		return file.objects;

	static inline function isChar(o:Dynamic):Bool
		return CHAR_TYPES.indexOf(Std.string(o.type)) >= 0;

	static function charSlot(o:Dynamic):String
	{
		var t = Std.string(o.type);
		return t.startsWith("gf") ? "gf" : (t.startsWith("dad") ? "dad" : "boyfriend");
	}

	/** Stage file key for a character slot's position. **/
	static inline function posKey(slot:String):String
		return slot == "gf" ? "girlfriend" : (slot == "dad" ? "opponent" : "boyfriend");

	/** What an object needs to be built (same key = the sprite can be reused, only its settings change). **/
	function buildKey(o:Dynamic):String
	{
		if (isChar(o))
		{
			var slot = charSlot(o);
			return "char:" + slot + ":" + (slot == "gf" ? previewChars.gf : (slot == "dad" ? previewChars.dad : previewChars.bf));
		}
		return Std.string(o.type) + "|" + Std.string(o.image) + "|" + Json.stringify(o.animations) + "|" + Std.string(o.firstAnimation);
	}

	var spriteKeys:Array<String> = [];

	/**
		Make the view match the file (same code as the game). Objects that are still the same picture or
		character are reused and just moved/resized; only new ones are loaded. Loading big sheets again is
		slow on small PCs, so undo, redo, adding, deleting and reordering stay fast.
	**/
	function rebuildWorld():Void
	{
		var oldSprites = sprites, oldKeys = spriteKeys, oldMissing = missingImage;
		var used = [for (s in oldSprites) false];
		sprites = [];
		spriteKeys = [];
		missingImage = [];
		var objs = objects();
		for (i in 0...objs.length)
		{
			var o = objs[i];
			var key = buildKey(o);
			var reuse = -1;
			for (k in 0...oldSprites.length)
				if (!used[k] && oldKeys[k] == key)
				{
					reuse = k;
					break;
				}
			if (reuse >= 0)
			{
				used[reuse] = true;
				sprites.push(oldSprites[reuse]);
				missingImage.push(oldMissing[reuse]);
			}
			else
			{
				var made = makeObject(o); // pushes its own missingImage entry
				sprites.push(made);
			}
			spriteKeys.push(key);
			applyObject(i);
		}
		for (k in 0...oldSprites.length)
			if (!used[k] && oldSprites[k] != null)
			{
				world.remove(oldSprites[k], true);
				oldSprites[k].destroy();
			}
		// Draw order = file order
		world.clear();
		for (sp in sprites)
			world.add(sp);
		updateGameFrame();
	}

	function makeObject(o:Dynamic):FlxSprite
	{
		if (isChar(o))
		{
			missingImage.push(false);
			return makeChar(charSlot(o));
		}
		var s:FlxSprite = null;
		try
		{
			s = StageData.makeSprite(o);
		}
		catch (e:Dynamic)
			s = null;
		if (s == null)
		{
			// Missing picture: a grey stand-in so it can still be selected and fixed
			missingImage.push(true);
			var ph = new StageSprite(StageData.num(o.x, 0), StageData.num(o.y, 0));
			ph.makeGraphic(200, 200, 0x66FF4040);
			var scroll:Array<Float> = o.scroll;
			if (scroll != null)
				ph.scrollFactor.set(scroll[0], scroll[1]);
			return ph;
		}
		missingImage.push(false);
		return s;
	}

	function makeChar(slot:String):FlxSprite
	{
		var name = slot == "gf" ? previewChars.gf : (slot == "dad" ? previewChars.dad : previewChars.bf);
		var c:Character = slot == "boyfriend" ? new Boyfriend(0, 0, name) : new Character(0, 0, name);
		var p:Array<Float> = Reflect.field(file, posKey(slot));
		c.setPosition(p[0] + c.positionArray[0], p[1] + c.positionArray[1]);
		if (slot == "gf")
		{
			c.scrollFactor.set(0.95, 0.95);
			if (file.hide_girlfriend == true)
				c.alpha = 0.35; // still shown faintly here so it can be placed
		}
		c.dance();
		return c;
	}

	/** Re-apply one object's settings after a change (fast: no reloading). **/
	function applyObject(i:Int):Void
	{
		var o = objects()[i];
		var s = sprites[i];
		if (s == null)
			return;
		if (isChar(o))
		{
			var c:Character = cast s;
			var p:Array<Float> = Reflect.field(file, posKey(charSlot(o)));
			c.setPosition(p[0] + c.positionArray[0], p[1] + c.positionArray[1]);
			c.alpha = (charSlot(o) == "gf" && file.hide_girlfriend == true) ? 0.35 : 1; // hidden Girlfriend still shown faintly to place her
			return;
		}
		if (missingImage[i])
		{
			s.setPosition(StageData.num(o.x, 0), StageData.num(o.y, 0));
			return;
		}
		StageData.applyProps(s, o);
	}

	function stagePath():String
	{
		if (path != null && path.endsWith("/" + stageName + ".json"))
			return path;
		return "mods/stages/" + stageName + ".json";
	}

	function save():Void
	{
		#if sys
		var p = stagePath();
		try
		{
			var dir = p.substr(0, p.lastIndexOf("/"));
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			if (sys.FileSystem.exists(p) && !backedUp.exists(p))
			{
				if (!sys.FileSystem.exists("backups/stages"))
					sys.FileSystem.createDirectory("backups/stages");
				var stamp = DateTools.format(Date.now(), "%Y%m%d-%H%M%S");
				sys.io.File.saveContent("backups/stages/" + stageName + "_" + stamp + "_original.json", sys.io.File.getContent(p));
				backedUp.set(p, true);
			}
			sys.io.File.saveContent(p, Json.stringify(file, null, "\t"));
			path = p;
			savedText = Json.stringify(file);
			toast.show("Saved " + p, UI.GOOD, 2.5);
		}
		catch (e:Dynamic)
			UIDialog.message("Couldn't save", Std.string(e));
		#end
	}

	static var backedUp:Map<String, Bool> = new Map();

	function saveAs():Void
	{
		UIDialog.prompt("Save stage as", "Name for the stage (saved as mods/stages/<name>.json; a song uses it with stage = <name>).", stageName, function(t)
		{
			t = t.trim().replace(" ", "-");
			if (t == "")
				return;
			stageName = t;
			path = null;
			save();
		});
	}

	inline function isDirty():Bool
		return Json.stringify(file) != savedText;

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
		{
			then();
			return;
		}
		UIDialog.confirm("Unsaved changes", "Stage \"" + stageName + "\" has unsaved changes. They will be lost.", "Discard changes", then);
	}

	// =====================================================================
	// Editing (every change is one undo step)
	// =====================================================================

	function snapshot():String
		return Json.stringify({file: file, sel: sel});

	function pushUndo(before:String):Void
	{
		if (before == snapshot())
			return;
		undoStack.push(before);
		if (undoStack.length > 200)
			undoStack.shift();
		redoStack = [];
	}

	function restore(snap:String):Void
	{
		var o:Dynamic = Json.parse(snap);
		file = o.file;
		sel = o.sel;
		rebuildWorld();
		refreshPanels();
	}

	function undo():Void
	{
		if (undoStack.length == 0)
			return;
		redoStack.push(snapshot());
		var snap = undoStack.pop();
		restore(snap);
	}

	function redo():Void
	{
		if (redoStack.length == 0)
			return;
		undoStack.push(snapshot());
		restore(redoStack.pop());
	}

	inline function selObj():Dynamic
		return sel >= 0 && sel < objects().length ? objects()[sel] : null;

	/** Change the selected object's data and show it (no reload). **/
	function editObj(label:String, f:Dynamic->Void):Void
	{
		var o = selObj();
		if (o == null || isChar(o))
			return;
		var before = snapshot();
		f(o);
		pushUndo(before);
		applyObject(sel);
		refreshPanels();
	}

	function editStage(label:String, f:Void->Void):Void
	{
		var before = snapshot();
		f();
		pushUndo(before);
		for (i in 0...sprites.length)
			if (isChar(objects()[i]))
				sprites[i].alpha = (charSlot(objects()[i]) == "gf" && file.hide_girlfriend == true) ? 0.35 : 1;
		updateGameFrame();
		refreshPanels();
	}

	static function setArr(o:Dynamic, key:String, idx:Int, v:Float, def:Float):Void
	{
		var a:Array<Float> = Reflect.field(o, key);
		if (a == null)
		{
			a = [def, def];
			Reflect.setField(o, key, a);
		}
		a[idx] = v;
	}

	function setPos(x:Null<Float>, y:Null<Float>):Void
	{
		var o = selObj();
		if (o == null)
			return;
		var before = snapshot();
		if (isChar(o))
		{
			var p:Array<Float> = Reflect.field(file, posKey(charSlot(o)));
			if (x != null)
				p[0] = x;
			if (y != null)
				p[1] = y;
		}
		else
		{
			if (x != null)
				o.x = x;
			if (y != null)
				o.y = y;
		}
		pushUndo(before);
		applyObject(sel);
		refreshPanels();
	}

	function changeImage(img:String):Void
	{
		var o = selObj();
		if (o == null || isChar(o) || o.type == "square")
			return;
		var before = snapshot();
		o.image = img;
		if (o.type == "animatedSprite" && (o.animations == null || (o.animations : Array<Dynamic>).length == 0))
		{
			// Start with the sheet's first animation so something shows
			var p = sheetAnims(img);
			if (p.length > 1)
			{
				o.animations = [{anim: "idle", name: p[1], fps: 24, loop: true, indices: [], offsets: [0, 0]}];
				o.firstAnimation = "idle";
			}
		}
		pushUndo(before);
		replaceSprite(sel);
		refreshPanels();
	}

	/** Rebuild one object (new picture or animations). **/
	function replaceSprite(i:Int):Void
	{
		var old = sprites[i];
		var s = makeObject(objects()[i]);
		missingImage.splice(i, 1); // makeObject pushed one at the end
		missingImage.insert(i, missingImage.pop());
		var idx = world.members.indexOf(old);
		world.remove(old, true);
		old.destroy();
		world.insert(idx < 0 ? world.length : idx, s);
		sprites[i] = s;
		spriteKeys[i] = buildKey(objects()[i]);
	}

	function newObjectData(type:String):Dynamic
	{
		var cx = camWorld.scroll.x + PW / 2, cy = camWorld.scroll.y + PH / 2;
		var o:Dynamic = {
			type: type,
			name: type == "square" ? "square" + objects().length : "object" + objects().length,
			x: Math.round(cx - 100),
			y: Math.round(cy - 100),
			scale: type == "square" ? [200, 200] : [1, 1],
			scroll: [1, 1],
			alpha: 1,
			angle: 0,
			color: "#FFFFFF",
			antialiasing: true,
			flipX: false,
			flipY: false
		};
		if (type != "square")
			o.image = "";
		if (type == "animatedSprite")
		{
			o.animations = [];
			o.firstAnimation = "idle";
		}
		return o;
	}

	function addObject(type:String):Void
	{
		var before = snapshot();
		var o = newObjectData(type);
		var at = sel >= 0 ? sel + 1 : objects().length;
		objects().insert(at, o);
		sel = at;
		pushUndo(before);
		rebuildWorld();
		refreshPanels();
		if (type != "square")
			pick("image", "", changeImage);
	}

	function duplicateObject():Void
	{
		var o = selObj();
		if (o == null || isChar(o))
			return;
		var before = snapshot();
		var c:Dynamic = Json.parse(Json.stringify(o));
		c.name = (o.name == null ? "object" : o.name) + "-copy";
		c.x = StageData.num(o.x, 0) + 40;
		c.y = StageData.num(o.y, 0) + 40;
		objects().insert(sel + 1, c);
		sel++;
		pushUndo(before);
		rebuildWorld();
		refreshPanels();
	}

	function deleteObject():Void
	{
		var o = selObj();
		if (o == null)
			return;
		if (isChar(o))
		{
			toast.show("Characters can't be deleted (use Hide Girlfriend in the Stage tab)");
			return;
		}
		var before = snapshot();
		objects().splice(sel, 1);
		if (sel >= objects().length)
			sel = objects().length - 1;
		pushUndo(before);
		rebuildWorld();
		refreshPanels();
	}

	function moveLayer(dir:Int):Void
	{
		var to = sel + dir;
		if (sel < 0 || to < 0 || to >= objects().length)
			return;
		var before = snapshot();
		var a = objects();
		var t = a[sel];
		a[sel] = a[to];
		a[to] = t;
		// swap the sprites too (no reloading)
		var s = sprites[sel];
		sprites[sel] = sprites[to];
		sprites[to] = s;
		var m = missingImage[sel];
		missingImage[sel] = missingImage[to];
		missingImage[to] = m;
		var kk = spriteKeys[sel];
		spriteKeys[sel] = spriteKeys[to];
		spriteKeys[to] = kk;
		var ia = world.members.indexOf(sprites[sel]), ib = world.members.indexOf(sprites[to]);
		world.members[ia] = sprites[to];
		world.members[ib] = sprites[sel];
		sel = to;
		pushUndo(before);
		refreshPanels();
	}

	// ---- Animations (animated objects) ----

	function anims():Array<Dynamic>
	{
		var o = selObj();
		if (o == null || o.animations == null)
			return [];
		return o.animations;
	}

	function editAnim(label:String, f:Dynamic->Void):Void
	{
		var a = anims();
		if (animSel < 0 || animSel >= a.length)
			return;
		var before = snapshot();
		f(a[animSel]);
		pushUndo(before);
		replaceSprite(sel);
		playSelAnim();
		refreshPanels();
	}

	function addAnim():Void
	{
		var o = selObj();
		if (o == null || o.type != "animatedSprite")
			return;
		UIDialog.prompt("New animation", "Name (idle, danceLeft, danceRight…).", "idle", function(t)
		{
			t = t.trim();
			if (t == "")
				return;
			var before = snapshot();
			if (o.animations == null)
				o.animations = [];
			var p = sheetAnims(o.image);
			(o.animations : Array<Dynamic>).push({anim: t, name: p.length > 1 ? p[1] : "", fps: 24, loop: false, indices: [], offsets: [0, 0]});
			animSel = (o.animations : Array<Dynamic>).length - 1;
			pushUndo(before);
			replaceSprite(sel);
			refreshPanels();
		});
	}

	function deleteAnim():Void
	{
		var a = anims();
		if (animSel < 0 || animSel >= a.length)
			return;
		var before = snapshot();
		a.splice(animSel, 1);
		animSel = 0;
		pushUndo(before);
		replaceSprite(sel);
		refreshPanels();
	}

	function playSelAnim():Void
	{
		var a = anims();
		if (sel < 0 || animSel >= a.length)
			return;
		var s = sprites[sel];
		if (Std.isOfType(s, StageSprite))
			(cast s : StageSprite).playAnim(a[animSel].anim, true);
	}

	/** Animation names in a picture's spritesheet. **/
	static function sheetAnims(image:String):Array<String>
	{
		var out:Array<String> = [""];
		if (image == null || image == "")
			return out;
		try
		{
			var fr = Paths.getAtlas(image);
			if (fr != null)
				for (f in fr.frames)
				{
					var n = ~/\d+$/.replace(f.name, "");
					if (out.indexOf(n) < 0)
						out.push(n);
				}
		}
		catch (e:Dynamic) {}
		return out;
	}

	// =====================================================================
	// View: camera, selection outline, game frame
	// =====================================================================

	/** Look at the stage like the game does at the start: Girlfriend's camera spot at the stage zoom. **/
	function centerView():Void
	{
		var mid = gfCameraPoint();
		camWorld.zoom = StageData.num(file.defaultZoom, 0.9) * (PW / FlxG.width);
		camWorld.focusOn(mid);
	}

	function gfCameraPoint():FlxPoint
	{
		for (i in 0...objects().length)
			if (isChar(objects()[i]) && charSlot(objects()[i]) == "gf")
			{
				var c:Character = cast sprites[i];
				var m = c.getGraphicMidpoint();
				return FlxPoint.get(m.x + c.cameraPosition[0], m.y + c.cameraPosition[1]);
			}
		return FlxPoint.get(640, 360);
	}

	/** Yellow box: what the game screen (1280x720) shows at the stage's zoom, around Girlfriend's camera spot. **/
	function updateGameFrame():Void
	{
		if (sprites.length == 0)
			return;
		var z = StageData.num(file.defaultZoom, 0.9);
		var w = FlxG.width / z, h = FlxG.height / z;
		var c = gfCameraPoint();
		var t = 2 / camWorld.zoom;
		box(gameFrame, c.x - w / 2, c.y - h / 2, w, h, t);
	}

	static function box(s:Array<FlxSprite>, x:Float, y:Float, w:Float, h:Float, t:Float):Void
	{
		place(s[0], x, y, w, t);
		place(s[1], x, y + h - t, w, t);
		place(s[2], x, y, t, h);
		place(s[3], x + w - t, y, t, h);
	}

	static function place(s:FlxSprite, x:Float, y:Float, w:Float, h:Float):Void
	{
		s.setPosition(x, y);
		s.setGraphicSize(Std.int(Math.max(1, w)), Std.int(Math.max(1, h)));
		s.updateHitbox();
		s.setPosition(x, y);
	}

	/** Where an object appears, in the editor camera's world (parallax included). **/
	function visualRect(s:FlxSprite):{x:Float, y:Float, w:Float, h:Float}
	{
		return {
			x: s.x + camWorld.scroll.x * (1 - s.scrollFactor.x),
			y: s.y + camWorld.scroll.y * (1 - s.scrollFactor.y),
			w: s.width,
			h: s.height
		};
	}

	function updateOutline():Void
	{
		var s = sel >= 0 && sel < sprites.length ? sprites[sel] : null;
		for (o in outline)
			o.visible = s != null;
		handle.visible = s != null && !isChar(objects()[sel]);
		if (s == null)
			return;
		var r = visualRect(s);
		var t = 2 / camWorld.zoom;
		box(outline, r.x, r.y, r.w, r.h, t);
		var hs = 12 / camWorld.zoom;
		place(handle, r.x + r.w - hs / 2, r.y + r.h - hs / 2, hs, hs);
	}

	function worldMouse():FlxPoint
		return FlxG.mouse.getWorldPosition(camWorld);

	function hitTest(p:FlxPoint):Int
	{
		var i = objects().length - 1;
		while (i >= 0)
		{
			var s = sprites[i];
			if (s != null && s.visible && s.alpha > 0.05)
			{
				var r = visualRect(s);
				if (p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h)
					return i;
			}
			i--;
		}
		return -1;
	}

	// =====================================================================
	// Panels
	// =====================================================================

	function refreshPanels():Void
	{
		if (file == null || listRows.length == 0)
			return;
		titleText.text = stageName + " · " + (path == null ? "new (not saved yet)" : stagePath()) + " · " + (isDirty() ? "unsaved" : "saved");
		var objs = objects();
		var maxScroll = Std.int(Math.max(0, objs.length - LIST_ROWS));
		if (sel >= 0)
		{
			if (sel < listScroll)
				listScroll = sel;
			if (sel >= listScroll + LIST_ROWS)
				listScroll = sel - LIST_ROWS + 1;
		}
		if (listScroll > maxScroll)
			listScroll = maxScroll;
		for (i in 0...LIST_ROWS)
		{
			var k = i + listScroll;
			if (k < objs.length)
			{
				var o = objs[k];
				var t:String;
				if (isChar(o))
				{
					var slot = charSlot(o);
					t = "★ " + (slot == "gf" ? "Girlfriend" : (slot == "dad" ? "Opponent" : "Boyfriend"));
				}
				else
					t = (o.name != null && o.name != "" ? o.name : "(no name)") + "  ·  " + (o.type == "square" ? "square" : Std.string(o.image));
				listRows[i].text = (k + 1) + ". " + (t.length > 38 ? t.substr(0, 37) + "…" : t) + (missingImage[k] ? "  (missing!)" : "");
				listRows[i].color = missingImage[k] ? 0xFFFF6A6A : (k == sel ? UI.ACCENT : (isChar(o) ? 0xFFFFC94D : UI.TEXT));
			}
			else
				listRows[i].text = "";
		}
		listHl.visible = sel >= listScroll && sel < listScroll + LIST_ROWS;
		listHl.y = listY + (sel - listScroll) * ROW_H;

		var o = selObj();
		var ch = o != null && isChar(o);
		if (o == null)
			typeText.text = "Nothing selected: click an object in the view or the list.";
		else if (ch)
			typeText.text = "Character spot. Drag it in the view or set X / Y.";
		else
			typeText.text = switch (Std.string(o.type))
			{
				case "sprite": "Picture";
				case "animatedSprite": "Animated object (spritesheet)";
				case "square": "Coloured rectangle (Size = width / height in pixels)";
				default: Std.string(o.type);
			};
		if (o != null)
		{
			nameField.text = o.name == null ? "" : o.name;
			imageField.text = o.image == null ? "" : o.image;
			imageLabel.text = missingImage[sel] ? "Picture (missing!)" : "Picture";
			imageLabel.color = missingImage[sel] ? 0xFFFF6A6A : UI.TEXT_QUIET;
			if (ch)
			{
				var p:Array<Float> = Reflect.field(file, posKey(charSlot(o)));
				xStep.setValue(p[0]);
				yStep.setValue(p[1]);
			}
			else
			{
				xStep.setValue(StageData.num(o.x, 0));
				yStep.setValue(StageData.num(o.y, 0));
				var sc:Array<Float> = o.scale;
				sxStep.setValue(sc == null ? 1 : sc[0]);
				syStep.setValue(sc == null ? 1 : sc[1]);
				var sf:Array<Float> = o.scroll;
				scrollX.setValue(sf == null ? 1 : sf[0]);
				scrollY.setValue(sf == null ? 1 : sf[1]);
				alphaStep.setValue(StageData.num(o.alpha, 1));
				angleStep.setValue(StageData.num(o.angle, 0));
				colorField.text = o.color == null ? "FFFFFF" : Std.string(o.color).replace("#", "");
				flipXCheck.checked = o.flipX == true;
				flipYCheck.checked = o.flipY == true;
				smoothCheck.checked = o.antialiasing == true;
				visibleCheck.checked = o.visible != false;
			}
		}

		// Animations
		var a = anims();
		if (o == null || o.type != "animatedSprite")
			animInfo.text = "Select an animated object to edit its animations.";
		else
			animInfo.text = "Animations of \"" + o.name + "\". The game plays idle, or danceLeft / danceRight on the beat.";
		if (animSel >= a.length)
			animSel = 0;
		animDrop.setOptions(a.length > 0 ? [for (x in a) Std.string(x.anim)] : [""]);
		if (a.length > 0)
		{
			var an = a[animSel];
			animDrop.setSelected(an.anim);
			animName.text = an.anim;
			animPrefix.setOptions(sheetAnims(o.image));
			animPrefix.setSelected(an.name);
			animFps.setValue(StageData.num(an.fps, 24));
			animLoop.checked = an.loop == true;
			var ind:Array<Int> = an.indices;
			animIndices.text = ind == null ? "" : ind.join(",");
			var off:Array<Float> = an.offsets;
			animOffX.setValue(off == null ? 0 : off[0]);
			animOffY.setValue(off == null ? 0 : off[1]);
			animFirst.checked = o.firstAnimation == an.anim;
		}

		// Stage
		zoomStep.setValue(StageData.num(file.defaultZoom, 0.9));
		camSpeedStep.setValue(StageData.num(file.camera_speed, 1));
		dirField.text = file.directory == null ? "" : file.directory;
		pixelCheck.checked = file.isPixelStage == true;
		hideGfCheck.checked = file.hide_girlfriend == true;
		bfField.text = previewChars.bf;
		gfField.text = previewChars.gf;
		dadField.text = previewChars.dad;
	}

	function pick(kind:String, current:String, then:String->Void):Void
		AssetPickerPopup.show(kind, current, AssetLists.forKind(kind), then, FlxG.mouse.screenX - 170, FlxG.mouse.screenY - 40);

	// =====================================================================
	// Menus
	// =====================================================================

	function fileMenu():Array<UIMenuItem>
	{
		return [
			{label: "New stage", action: function() confirmDiscard(function() UIDialog.prompt("New stage", "Name for the new stage.", "my-stage", function(t)
			{
				t = t.trim().replace(" ", "-");
				if (t != "")
					openStage(t);
			}))},
			{label: "Open stage…", action: function() pick("stage", stageName, function(v) confirmDiscard(function() openStage(v)))},
			{label: "", separator: true},
			{label: "Save", shortcut: "Ctrl+S", action: save},
			{label: "Save as…", action: saveAs},
			{label: "", separator: true},
			{label: "Back to the editors", shortcut: "Esc", action: exitEditor}
		];
	}

	function editMenu():Array<UIMenuItem>
	{
		return [
			{label: "Undo", shortcut: "Ctrl+Z", action: undo, enabled: function() return undoStack.length > 0},
			{label: "Redo", shortcut: "Ctrl+Y", action: redo, enabled: function() return redoStack.length > 0},
			{label: "", separator: true},
			{label: "Duplicate object", action: duplicateObject},
			{label: "Delete object", shortcut: "Del", action: deleteObject}
		];
	}

	function viewMenu():Array<UIMenuItem>
	{
		return [
			{label: "Game view (stage zoom)", shortcut: "Home", action: centerView},
			{
				label: "Show game screen box",
				action: function() for (s in gameFrame) s.visible = !s.visible,
				checked: function() return gameFrame[0].visible
			}
		];
	}

	function helpMenu():Array<UIMenuItem>
	{
		return [
			{
				label: "How stages work",
				action: function() UIDialog.message("Stages",
					"A stage is stages/<name>.json (Psych Engine 1.0 format). A song uses it when its chart's stage is <name>.\n\n"
					+ "Layers are drawn top of the list first (furthest back). The ★ rows are where the characters are drawn.\n"
					+ "Parallax: how much an object moves with the camera (1 = normal, 0.5 = far away, 0 = stuck to the screen).\n"
					+ "The yellow box shows what the game screen shows at the stage's zoom.")
			}
		];
	}

	// =====================================================================
	// Input
	// =====================================================================

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var wasTyping = UI.typing;
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (UI.popup == null && !hadPopup && !UI.typing && !wasTyping)
			handleKeys();
		handleMouse();
		updateOutline();
		updateGameFrame();
		titleText.text = stageName + " · " + (path == null ? "new (not saved yet)" : stagePath()) + " · " + (isDirty() ? "unsaved" : "saved");
		var wm = worldMouse();
		statusText.text = "Mouse " + Math.round(wm.x) + ", " + Math.round(wm.y) + "   ·   Zoom " + Math.round(camWorld.zoom / (PW / FlxG.width) * 100) + "% of game";
		wm.put();
	}

	function handleKeys():Void
	{
		var k = FlxG.keys;
		if (k.pressed.CONTROL)
		{
			if (k.justPressed.Z)
				undo();
			if (k.justPressed.Y)
				redo();
			if (k.justPressed.S)
				save();
			if (k.justPressed.D)
				duplicateObject();
			return;
		}
		var step = k.pressed.SHIFT ? 10 : 1;
		var o = selObj();
		if (o != null)
		{
			var dx = (k.justPressed.LEFT ? -step : 0) + (k.justPressed.RIGHT ? step : 0);
			var dy = (k.justPressed.UP ? -step : 0) + (k.justPressed.DOWN ? step : 0);
			if (dx != 0 || dy != 0)
				nudge(dx, dy);
		}
		if (k.justPressed.DELETE)
			deleteObject();
		if (k.justPressed.HOME)
			centerView();
		if (k.justPressed.ESCAPE)
			exitEditor();
	}

	function nudge(dx:Float, dy:Float):Void
	{
		var o = selObj();
		var before = snapshot();
		if (isChar(o))
		{
			var p:Array<Float> = Reflect.field(file, posKey(charSlot(o)));
			p[0] += dx;
			p[1] += dy;
		}
		else
		{
			o.x = StageData.num(o.x, 0) + dx;
			o.y = StageData.num(o.y, 0) + dy;
		}
		pushUndo(before);
		applyObject(sel);
		refreshPanels();
	}

	function handleMouse():Void
	{
		var inView = UI.mouseIn(PX, PY, PW, PH) && UI.popup == null;
		var wm = worldMouse();

		// Layer list clicks
		if (tabGroups[0].visible && UI.popup == null && UI.mouseIn(18, listY, 282, LIST_ROWS * ROW_H))
		{
			if (FlxG.mouse.wheel != 0)
			{
				listScroll = Std.int(Math.max(0, listScroll - (FlxG.mouse.wheel > 0 ? 1 : -1)));
				refreshPanels();
			}
			if (FlxG.mouse.justPressed)
			{
				var k = listScroll + Std.int((FlxG.mouse.screenY - listY) / ROW_H);
				if (k < objects().length)
				{
					sel = k;
					animSel = 0;
					refreshPanels();
				}
			}
		}

		// Pan (right or middle drag) and zoom (wheel)
		if (inView && (FlxG.mouse.justPressedRight || FlxG.mouse.justPressedMiddle))
		{
			dragMode = 3;
			panScreenStart.set(FlxG.mouse.screenX, FlxG.mouse.screenY);
			panScrollStart.set(camWorld.scroll.x, camWorld.scroll.y);
		}
		if (dragMode == 3)
		{
			if (FlxG.mouse.pressedRight || FlxG.mouse.pressedMiddle)
				camWorld.scroll.set(panScrollStart.x - (FlxG.mouse.screenX - panScreenStart.x) / camWorld.zoom,
					panScrollStart.y - (FlxG.mouse.screenY - panScreenStart.y) / camWorld.zoom);
			else
				dragMode = 0;
		}
		if (inView && FlxG.mouse.wheel != 0)
		{
			var before = FlxG.mouse.getWorldPosition(camWorld);
			camWorld.zoom = Math.max(0.05, Math.min(4, camWorld.zoom * (FlxG.mouse.wheel > 0 ? 1.15 : 1 / 1.15)));
			var after = FlxG.mouse.getWorldPosition(camWorld);
			camWorld.scroll.x += before.x - after.x;
			camWorld.scroll.y += before.y - after.y;
			before.put();
			after.put();
		}

		// Select, move, resize
		if (inView && FlxG.mouse.justPressed && !UI.mouseOverUI)
		{
			var onHandle = handle.visible && wm.x >= handle.x && wm.x < handle.x + handle.width && wm.y >= handle.y && wm.y < handle.y + handle.height;
			if (onHandle)
			{
				dragMode = 2;
				dragBefore = snapshot();
				dragStart.set(wm.x, wm.y);
				var o = selObj();
				var sc:Array<Float> = o.scale;
				dragScaleStart.set(sc == null ? 1 : sc[0], sc == null ? 1 : sc[1]);
				dragSizeStart.set(sprites[sel].width, sprites[sel].height);
			}
			else
			{
				var hit = hitTest(wm);
				sel = hit;
				animSel = 0;
				if (hit >= 0)
				{
					dragMode = 1;
					dragBefore = snapshot();
					dragStart.set(wm.x, wm.y);
					var o = objects()[hit];
					if (isChar(o))
					{
						var p:Array<Float> = Reflect.field(file, posKey(charSlot(o)));
						dragObjStart.set(p[0], p[1]);
					}
					else
						dragObjStart.set(StageData.num(o.x, 0), StageData.num(o.y, 0));
				}
				refreshPanels();
			}
		}
		if (dragMode == 1 || dragMode == 2)
		{
			if (FlxG.mouse.pressed)
			{
				var dx = wm.x - dragStart.x, dy = wm.y - dragStart.y;
				var o = selObj();
				if (o != null && dragMode == 1)
				{
					var nx = Math.round(dragObjStart.x + dx), ny = Math.round(dragObjStart.y + dy);
					if (isChar(o))
					{
						var p:Array<Float> = Reflect.field(file, posKey(charSlot(o)));
						p[0] = nx;
						p[1] = ny;
					}
					else
					{
						o.x = nx;
						o.y = ny;
					}
					applyObject(sel);
				}
				else if (o != null && dragMode == 2)
				{
					var fx = (dragSizeStart.x + dx) / dragSizeStart.x, fy = (dragSizeStart.y + dy) / dragSizeStart.y;
					if (!FlxG.keys.pressed.ALT)
						fx = fy = Math.max(fx, fy); // keep the shape unless Alt is held
					fx = Math.max(0.01, fx);
					fy = Math.max(0.01, fy);
					var sx = Math.round(dragScaleStart.x * fx * 1000) / 1000, sy = Math.round(dragScaleStart.y * fy * 1000) / 1000;
					o.scale = [sx, sy];
					applyObject(sel);
				}
			}
			else
			{
				if (dragBefore != null)
					pushUndo(dragBefore);
				dragBefore = null;
				dragMode = 0;
				refreshPanels();
			}
		}
		wm.put();
	}

	function exitEditor():Void
	{
		confirmDiscard(function()
		{
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			editors.EditorHubState.back();
		});
	}
}
