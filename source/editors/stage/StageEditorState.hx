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
import scene.SongScene;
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
	var fxCheck:Array<UICheckbox> = [];
	var fxAmount:Array<UIStepper> = [];
	var fxSpeed:Array<UIStepper> = [];
	var fxFreq:Array<UIStepper> = [];
	/** Dave & Bambi effects running on the view's objects (live preview). **/
	var fx:effects.DaveEffects;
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
	var dirField:UITextField;
	var pixelCheck:UICheckbox;
	var hideGfCheck:UICheckbox;
	var bfField:UITextField;
	var gfField:UITextField;
	var dadField:UITextField;

	// Camera tab
	var zoomStep:UIStepper;
	var camSpeedStep:UIStepper;
	var camOffX:Array<UIStepper> = [];
	var camOffY:Array<UIStepper> = [];
	var camZoomStep:Array<UIStepper> = [];
	var groupsField:UITextField;

	// Parallax preview (off = every layer stays where it is placed, on = layers move like in the game)
	var parallaxOn:Bool = false;
	var parallaxButton:UIButton;

	// Camera markers (0 Boyfriend, 1 opponent, 2 Girlfriend): drawn in the world camera, draggable
	static var MARKER_NAMES = ["Boyfriend", "Opponent", "Girlfriend"];
	static var MARKER_COLORS = [0xFF31A2FD, 0xFFC46BFF, 0xFFFF5C8A];
	static var MARKER_KEYS = ["camera_boyfriend", "camera_opponent", "camera_girlfriend"];
	var markerParts:Array<Array<FlxSprite>> = [];
	var markerLabels:Array<FlxText> = [];
	var showMarkers:Bool = true;
	/** Which camera spot the yellow game box shows (2 = Girlfriend = where songs start). **/
	var frameTarget:Int = 2;
	var dragMarker:Int = -1;

	// Trigger groups: outlines on the members of the group being shown
	var groupShown:String = null;
	var groupBoxes:Array<Array<FlxSprite>> = [];

	/** The editor as it was before "Test this Stage" (restored when the test ends). **/
	static var session:Dynamic = null;

	// mouse
	var dragMode:Int = 0; // 1 move, 2 resize, 3 pan, 4 camera marker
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
		if (name != null && name != "")
			session = null; // opening a stage by name: start fresh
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

		fx = new effects.DaveEffects(options.Settings.lowEnd);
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
		for (t in 0...3)
		{
			var parts = [];
			for (k in 0...4)
			{
				var s = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
				s.color = k == 3 ? 0xFF000000 : MARKER_COLORS[t];
				parts.push(s);
			}
			// draw order: black backing square, then the cross, then the centre
			overlay.add(parts[3]);
			overlay.add(parts[0]);
			overlay.add(parts[1]);
			overlay.add(parts[2]);
			markerParts.push(parts);
			var l = new FlxText(0, 0, 0, MARKER_NAMES[t] + " camera", 14);
			l.setBorderStyle(OUTLINE, 0xFF000000, 2);
			l.color = MARKER_COLORS[t];
			markerLabels.push(l);
			overlay.add(l);
		}

		buildChrome();
		buildPanels();
		toast = new UIToast();
		add(toast);
		add(new UITooltip());

		if (session != null && stageName == "stage")
			restoreSession();
		else
			openStage(stageName);
		session = null;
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
		mx += 16;
		parallaxButton = new UIButton(mx, 2, 116, 22, "Parallax: off", toggleParallax,
			"Off: layers stay where they are placed (easier to line up). On: layers move at their parallax speeds like in the game (P).", 11);
		add(parallaxButton);
		mx += 120;
		add(new UIButton(mx, 2, 128, 22, "▶ Test this Stage", testStage, "Play a song on this stage, unsaved changes included", 11));
		titleText = UI.text(300, 5, FlxG.width - 310, "", 12, UI.TEXT_QUIET);
		titleText.alignment = RIGHT;
		add(titleText);
		add(UI.box(8, PY, 302, 650, UI.PANEL, UI.BORDER));
		add(UI.box(PX - 1, PY - 1, PW + 2, PH + 2, 0x00000000, UI.BORDER));
		add(UI.text(12, 690, FlxG.width - 24,
			"Click: select · Drag: move · Corner: resize (Alt = free) · Right-drag: pan · Wheel: zoom · Arrows: nudge · 1/2/3: camera views · P: parallax · Ctrl+S: save",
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
		var names = ["Objects", "Look", "Anims", "Camera", "Stage"];
		for (i in 0...names.length)
		{
			var idx = i;
			var b = new UIButton(14 + i * 58, PY + 6, 56, 24, names[i], function() selectTab(idx), null, 11);
			tabButtons.push(b);
			add(b);
			var g = new FlxSpriteGroup();
			tabGroups.push(g);
			add(g);
		}
		buildObjectsTab(tabGroups[0]);
		buildLookTab(tabGroups[1]);
		buildAnimsTab(tabGroups[2]);
		buildCameraTab(tabGroups[3]);
		buildStageTab(tabGroups[4]);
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
		y += 34;
		g.add(UI.rect(x, y - 8, 280, 1, UI.BORDER));
		label(g, x, y, "Groups");
		groupsField = new UITextField(x + 90, y - 2, 162, "", function(v) setGroups([for (p in v.split(",")) if (p.trim() != "") p.trim()]),
			"Groups this object is in, separated by commas (e.g. sky, front). A trigger aimed at a group moves / changes all its objects.");
		g.add(groupsField);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", groupsMenu, "Join / leave groups, make, rename or show a group"));
		y += 26;
		label(g, x, y, "Characters can be in groups too. Triggers use group names like object names.", true, 284);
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
		y += 34;
		g.add(UI.rect(x, y - 8, 280, 1, UI.BORDER));
		label(g, x, y, "Effects (Dave & Bambi style)", false);
		y += 22;
		for (k in 0...effects.DaveEffects.TYPES.length)
		{
			var type = effects.DaveEffects.TYPES[k];
			var cb = new UICheckbox(x, y, effects.DaveEffects.NAMES[k], false, function(v) editFx(type, v ? "on" : "off", 0),
				k == 0 ? "The wavy 3D background (D&B addGlitchEffect)" : (k == 1 ? "Colours scramble" : "Glitchy dark outline"));
			g.add(cb);
			fxCheck.push(cb);
			var am = new UIStepper(x + 150, y - 2, 132, 0.1, 0.01, 0, 5, 3, function(v) editFx(type, "amount", v), "Strength (D&B backgrounds: 0.1)");
			g.add(am);
			fxAmount.push(am);
			y += 26;
			label(g, x + 18, y, "Speed / Freq.", true, 100);
			var sp = new UIStepper(x + 110, y - 2, 84, 2, 0.5, -50, 50, 2, function(v) editFx(type, "speed", v), "How fast the waves move (negative = the other way)");
			var fq = new UIStepper(x + 198, y - 2, 84, 2, 0.5, 0, 100, 2, function(v) editFx(type, "frequency", v), "How many waves (D&B stages: 2, 6 or 9)");
			g.add(sp);
			g.add(fq);
			fxSpeed.push(sp);
			fxFreq.push(fq);
			y += 30;
		}
		label(g, x, y - 4, "Triggers can change these during a song (Stage Effect event).", true, 284);
	}

	static function fxEntry(o:Dynamic, type:String):Dynamic
	{
		var list:Array<Dynamic> = o == null ? null : Reflect.field(o, "effects");
		if (list != null)
			for (e in list)
				if (effects.DaveEffects.typeOf(e.type) == type)
					return e;
		return null;
	}

	/** Change an effect on the selected object (characters too). **/
	function editFx(type:String, what:String, v:Float):Void
	{
		var o = selObj();
		if (o == null)
			return;
		var before = snapshot();
		var list:Array<Dynamic> = Reflect.field(o, "effects");
		if (list == null)
		{
			list = [];
			o.effects = list;
		}
		var e = fxEntry(o, type);
		var d = effects.DaveEffects.DEFAULTS.get(type);
		if (what == "off")
		{
			if (e != null)
				list.remove(e);
		}
		else
		{
			if (e == null)
			{
				e = {type: type, amount: d[0], speed: d[1], frequency: d[2]};
				list.push(e);
			}
			if (what != "on")
				Reflect.setField(e, what, v);
		}
		if (list.length == 0)
			Reflect.deleteField(o, "effects");
		pushUndo(before);
		applyObject(sel);
		refreshPanels();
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
		y += 44;
		g.add(new UIButton(x, y, 282, 24, "Extra spots (for Add Character)…", function()
		{
			var cx = camWorld.scroll.x + camWorld.width / 2, cy = camWorld.scroll.y + camWorld.height / 2;
			new ExtraSpotsPopup(file, function(label, f) editStage(label, f), Math.round(cx), Math.round(cy)).open();
		}, "Named places where the Add Character trigger can put more characters"));
	}

	function buildCameraTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Stage zoom");
		zoomStep = new UIStepper(x + 120, y - 2, 162, 0.9, 0.05, 0.05, 5, 2, function(v) editStage("Zoom", function() file.defaultZoom = v),
			"The stage's normal camera zoom (bigger = closer). Used for every character whose own zoom is 0.");
		g.add(zoomStep);
		y += 28;
		label(g, x, y, "Camera speed");
		camSpeedStep = new UIStepper(x + 120, y - 2, 162, 1, 0.1, 0.1, 10, 2, function(v) editStage("Camera speed", function() file.camera_speed = v),
			"How fast the camera follows (Psych setting)");
		g.add(camSpeedStep);
		y += 34;
		for (t in 0...3)
		{
			var tt = t;
			g.add(UI.rect(x, y - 8, 280, 1, UI.BORDER));
			var head = label(g, x, y, MARKER_NAMES[t] + " camera", false, 180);
			head.color = MARKER_COLORS[t];
			g.add(new UIButton(x + 196, y - 3, 86, 22, "Look", function() centerView(tt), "Show what the game shows when the camera is on " + MARKER_NAMES[t]
				+ " (key " + (t == 1 ? 1 : (t == 2 ? 2 : 3)) + ")", 11));
			y += 26;
			label(g, x, y, "Offset X / Y");
			var sx = new UIStepper(x + 100, y - 2, 89, 0, 10, -9999, 9999, 0, function(v) setCamOffset(tt, v, null),
				"Moves this camera spot (also by dragging its cross in the view)");
			var sy = new UIStepper(x + 193, y - 2, 89, 0, 10, -9999, 9999, 0, function(v) setCamOffset(tt, null, v));
			g.add(sx);
			g.add(sy);
			camOffX.push(sx);
			camOffY.push(sy);
			y += 28;
			label(g, x, y, "Zoom");
			var z = new UIStepper(x + 100, y - 2, 182, 0, 0.05, 0, 5, 2, function(v) setCamZoom(tt, v),
				"Camera zoom when looking at " + MARKER_NAMES[t] + ". 0 = the stage zoom. Character Camera triggers use this unless they set their own zoom.");
			g.add(z);
			camZoomStep.push(z);
			y += 36;
		}
		label(g, x, y - 6, "Character Camera triggers start from these spots and zooms; a trigger's own offset is added on top and its own zoom replaces this one.", true, 284);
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
		groupShown = null;
		frameTarget = 2;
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
				fx.remove(oldSprites[k]);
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
		}
		else if (missingImage[i])
			s.setPosition(StageData.num(o.x, 0), StageData.num(o.y, 0));
		else
			StageData.applyProps(s, o);
		adjustView(i);
		fx.setFromData(s, o, true);
	}

	/** The parallax an object has in the game (Girlfriend 0.95 like the game, objects their own). **/
	function trueScroll(i:Int):FlxPoint
	{
		var o = objects()[i];
		if (isChar(o))
			return charSlot(o) == "gf" ? FlxPoint.get(0.95, 0.95) : FlxPoint.get(1, 1);
		var sc:Array<Float> = o.scroll;
		return sc == null ? FlxPoint.get(1, 1) : FlxPoint.get(StageData.num(sc[0], 1), StageData.num(sc[1], 1));
	}

	/**
		Parallax preview. Off: every layer moves 1:1 with the view, so it stays where it is placed.
		On: layers get their real parallax. The editor's view is smaller than the game screen, which would
		shift far layers a little; they are moved by that amount so that, centred on the same spot, the
		view shows exactly what the game shows.
	**/
	function adjustView(i:Int):Void
	{
		var s = sprites[i];
		if (s == null)
			return;
		var sf = trueScroll(i);
		if (parallaxOn)
		{
			s.scrollFactor.set(sf.x, sf.y);
			s.x += (PW / 2 - FlxG.width / 2) * (1 - sf.x);
			s.y += (PH / 2 - FlxG.height / 2) * (1 - sf.y);
		}
		else
			s.scrollFactor.set(1, 1);
		sf.put();
	}

	function toggleParallax():Void
	{
		parallaxOn = !parallaxOn;
		parallaxButton.label.text = parallaxOn ? "Parallax: ON" : "Parallax: off";
		parallaxButton.toggled = parallaxOn;
		for (i in 0...sprites.length)
			applyObject(i);
		toast.show(parallaxOn ? "Parallax on: layers move like in the game. Press 1 / 2 / 3 to look from a camera spot." : "Parallax off: layers stay where they are placed",
			null, 2.5);
	}

	function stagePath():String
	{
		if (path != null && path.endsWith("/" + stageName + ".json"))
			return Paths.saveTarget(path, "stages/" + stageName + ".json");
		return Paths.savePath("stages/" + stageName + ".json");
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
		fx.remove(old);
		world.remove(old, true);
		old.destroy();
		world.insert(idx < 0 ? world.length : idx, s);
		sprites[i] = s;
		spriteKeys[i] = buildKey(objects()[i]);
		applyObject(i);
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

	/**
		Look from a camera spot like the game does (t: 0 Boyfriend, 1 opponent, 2 Girlfriend = where
		songs start), at that spot's zoom. With parallax on, the view then matches the game.
	**/
	function centerView(t:Int = 2):Void
	{
		frameTarget = t;
		var mid = cameraPoint(t);
		camWorld.zoom = StageData.charZoom(file, t) * (PW / FlxG.width);
		camWorld.focusOn(mid);
		mid.put();
	}

	/** The world point the game camera looks at for a character (same code as the game). **/
	function cameraPoint(t:Int):FlxPoint
	{
		var slot = t == 0 ? "boyfriend" : (t == 1 ? "dad" : "gf");
		for (i in 0...objects().length)
			if (isChar(objects()[i]) && charSlot(objects()[i]) == slot && sprites[i] != null)
			{
				var c:Character = cast sprites[i];
				// the camera works with where the character really stands (not the parallax preview shift)
				var px = c.x, py = c.y;
				var p:Array<Float> = Reflect.field(file, posKey(slot));
				c.x = p[0] + c.positionArray[0];
				c.y = p[1] + c.positionArray[1];
				var pt = SongScene.cameraPoint(t, c, Reflect.field(file, MARKER_KEYS[t]));
				c.x = px;
				c.y = py;
				return pt;
			}
		return FlxPoint.get(640, 360);
	}

	/** Yellow box: what the game screen (1280x720) shows when the camera is on the chosen spot, at its zoom. **/
	function updateGameFrame():Void
	{
		if (sprites.length == 0)
			return;
		var z = StageData.charZoom(file, frameTarget);
		var w = FlxG.width / z, h = FlxG.height / z;
		var c = cameraPoint(frameTarget);
		var t = 2 / camWorld.zoom;
		box(gameFrame, c.x - w / 2, c.y - h / 2, w, h, t);
		c.put();
	}

	/** Camera markers: a cross for each character's camera spot. **/
	function updateMarkers():Void
	{
		var z = camWorld.zoom;
		for (t in 0...3)
		{
			var parts = markerParts[t];
			var vis = showMarkers && sprites.length > 0;
			for (s in parts)
				s.visible = vis;
			markerLabels[t].visible = vis;
			if (!vis)
				continue;
			var c = cameraPoint(t);
			var len = 22 / z, th = (t == frameTarget ? 4 : 2) / z, dot = 8 / z;
			place(parts[3], c.x - dot, c.y - dot, dot * 2, dot * 2);
			place(parts[0], c.x - len, c.y - th / 2, len * 2, th);
			place(parts[1], c.x - th / 2, c.y - len, th, len * 2);
			place(parts[2], c.x - dot / 2, c.y - dot / 2, dot, dot);
			var l = markerLabels[t];
			l.scale.set(1 / z, 1 / z);
			l.updateHitbox();
			var zz = StageData.charZoom(file, t);
			var own = StageData.num(Reflect.field(file, MARKER_KEYS[t] + "_zoom"), 0) > 0;
			l.text = MARKER_NAMES[t] + " camera" + (own ? "  (zoom " + Math.round(zz * 100) / 100 + ")" : "");
			l.setPosition(c.x + len + 4 / z, c.y - l.height / 2);
			c.put();
		}
	}

	/** Index of the camera marker under the mouse, or -1. **/
	function markerAt(p:FlxPoint):Int
	{
		if (!showMarkers)
			return -1;
		var r = 14 / camWorld.zoom;
		for (t in [frameTarget, 0, 1, 2])
		{
			var c = cameraPoint(t);
			var hit = Math.abs(p.x - c.x) <= r && Math.abs(p.y - c.y) <= r;
			c.put();
			if (hit)
				return t;
		}
		return -1;
	}

	function camOffset(t:Int):Array<Float>
	{
		var a:Array<Float> = Reflect.field(file, MARKER_KEYS[t]);
		if (a == null || a.length < 2)
		{
			a = [0, 0];
			Reflect.setField(file, MARKER_KEYS[t], a);
		}
		return a;
	}

	function setCamOffset(t:Int, x:Null<Float>, y:Null<Float>):Void
	{
		var before = snapshot();
		var a = camOffset(t);
		if (x != null)
			a[0] = x;
		if (y != null)
			a[1] = y;
		pushUndo(before);
		refreshPanels();
	}

	function setCamZoom(t:Int, v:Float):Void
	{
		editStage("Camera zoom", function()
		{
			if (v <= 0)
				Reflect.deleteField(file, MARKER_KEYS[t] + "_zoom");
			else
				Reflect.setField(file, MARKER_KEYS[t] + "_zoom", v);
		});
	}

	// ---- Trigger groups ----

	/** Every group name used in the stage (sorted). **/
	function allGroups():Array<String>
	{
		var out:Array<String> = [];
		for (o in objects())
			for (g in StageData.groupsOf(o))
				if (out.indexOf(g) < 0)
					out.push(g);
		out.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
		return out;
	}

	function setGroups(list:Array<String>):Void
	{
		var o = selObj();
		if (o == null)
		{
			toast.show("Select an object first");
			refreshPanels();
			return;
		}
		var clean:Array<String> = [];
		for (g in list)
			if (clean.indexOf(g) < 0)
				clean.push(g);
		var before = snapshot();
		if (clean.length == 0)
			Reflect.deleteField(o, "groups");
		else
			o.groups = clean;
		pushUndo(before);
		refreshPanels();
	}

	function groupsMenu():Void
	{
		var o = selObj();
		var items:Array<UIMenuItem> = [];
		var groups = allGroups();
		if (o != null)
		{
			var mine = StageData.groupsOf(o);
			for (g in groups)
			{
				var gg = g;
				items.push({
					label: "In group \"" + g + "\"",
					checked: function() return StageData.groupsOf(selObj()).indexOf(gg) >= 0,
					action: function()
					{
						var cur = StageData.groupsOf(selObj());
						if (cur.indexOf(gg) >= 0)
							cur.remove(gg);
						else
							cur.push(gg);
						setGroups(cur);
					}
				});
			}
			items.push({
				label: "New group…",
				action: function() UIDialog.prompt("New group", "Name for the group (the selected object joins it). Triggers use this name.", "group" + (groups.length + 1),
					function(t)
					{
						t = t.trim().replace(",", "");
						if (t == "")
							return;
						var cur = StageData.groupsOf(selObj());
						if (cur.indexOf(t) < 0)
							cur.push(t);
						setGroups(cur);
					})
			});
			items.push({label: "", separator: true});
		}
		items.push({label: "Rename a group…", enabled: function() return groups.length > 0, action: function() pickGroup(renameGroup)});
		items.push({label: "Show a group's members…", enabled: function() return groups.length > 0, action: function() pickGroup(function(g)
		{
			groupShown = g;
			var n = Lambda.count(objects(), function(x) return StageData.groupsOf(x).indexOf(g) >= 0);
			toast.show("Group \"" + g + "\": " + n + " object" + (n == 1 ? "" : "s") + " (green boxes)", null, 2.5);
		})});
		if (groupShown != null)
			items.push({label: "Stop showing \"" + groupShown + "\"", action: function() groupShown = null});
		new UIMenuPopup(Std.int(Math.min(FlxG.mouse.screenX, FlxG.width - 300)), Std.int(FlxG.mouse.screenY + 10), items).open();
	}

	function pickGroup(then:String->Void):Void
		new UIListPopup(FlxG.mouse.screenX - 150, FlxG.mouse.screenY, 260, allGroups(), groupShown == null ? "" : groupShown, then).open();

	function renameGroup(old:String):Void
	{
		UIDialog.prompt("Rename group", "New name for \"" + old + "\". Triggers in your charts that use the old name need the new one.", old, function(t)
		{
			t = t.trim().replace(",", "");
			if (t == "" || t == old)
				return;
			var before = snapshot();
			for (o in objects())
			{
				var g = StageData.groupsOf(o);
				var k = g.indexOf(old);
				if (k < 0)
					continue;
				if (g.indexOf(t) >= 0)
					g.splice(k, 1);
				else
					g[k] = t;
				o.groups = g;
			}
			if (groupShown == old)
				groupShown = t;
			pushUndo(before);
			refreshPanels();
			toast.show("Renamed \"" + old + "\" to \"" + t + "\"", UI.GOOD, 2.5);
		});
	}

	/** Green boxes around the members of the group being shown. **/
	function updateGroupBoxes():Void
	{
		var n = 0;
		if (groupShown != null)
			for (i in 0...objects().length)
				if (sprites[i] != null && StageData.groupsOf(objects()[i]).indexOf(groupShown) >= 0)
				{
					if (n >= groupBoxes.length)
					{
						var b = [];
						for (k in 0...4)
						{
							var sp = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
							sp.color = 0xFF4CE07A;
							b.push(sp);
							overlay.add(sp);
						}
						groupBoxes.push(b);
					}
					var r = visualRect(sprites[i]);
					box(groupBoxes[n], r.x, r.y, r.w, r.h, 3 / camWorld.zoom);
					for (sp in groupBoxes[n])
						sp.visible = true;
					n++;
				}
		for (k in n...groupBoxes.length)
			for (sp in groupBoxes[k])
				sp.visible = false;
	}

	// ---- Test this Stage ----

	function testStage():Void
	{
		var songs = editors.chart.ChartEditorState.listGameSongs();
		new UIListPopup(PX + 300, PY + 40, 300, songs, "bopeebo", function(song)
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
			PlayState.SONG.stage = stageName;
			StageData.testOverride = {name: stageName, file: cast Json.parse(Json.stringify(file))};
			saveSession();
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = 1;
			PlayState.stageEditorReturn = true;
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			FlxG.switchState(new PlayState());
		}).open();
	}

	function saveSession():Void
	{
		session = {
			stageName: stageName,
			path: path,
			file: Json.stringify(file),
			savedText: savedText,
			undo: undoStack.copy(),
			redo: redoStack.copy(),
			sel: sel,
			sx: camWorld.scroll.x,
			sy: camWorld.scroll.y,
			zoom: camWorld.zoom,
			parallax: parallaxOn,
			chars: Json.stringify(previewChars),
			tab: curTab,
			frame: frameTarget,
			group: groupShown
		};
	}

	function restoreSession():Void
	{
		var ss = session;
		stageName = ss.stageName;
		path = ss.path;
		file = Json.parse(ss.file);
		savedText = ss.savedText;
		undoStack = ss.undo;
		redoStack = ss.redo;
		sel = ss.sel;
		previewChars = Json.parse(ss.chars);
		frameTarget = ss.frame;
		groupShown = ss.group;
		if (ss.parallax == true)
			toggleParallax();
		rebuildWorld();
		camWorld.zoom = ss.zoom;
		camWorld.scroll.set(ss.sx, ss.sy);
		selectTab(ss.tab);
		refreshPanels();
		toast.show("Back from the test. Your changes are still here" + (isDirty() ? " (not saved yet)." : "."), null, 3);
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
		groupsField.text = o == null ? "" : StageData.groupsOf(o).join(", ");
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

		// Effects
		for (k in 0...effects.DaveEffects.TYPES.length)
		{
			var e = fxEntry(o, effects.DaveEffects.TYPES[k]);
			var d = effects.DaveEffects.DEFAULTS.get(effects.DaveEffects.TYPES[k]);
			fxCheck[k].checked = e != null;
			fxAmount[k].setValue(e == null ? d[0] : StageData.num(e.amount, d[0]));
			fxSpeed[k].setValue(e == null ? d[1] : StageData.num(e.speed, d[1]));
			fxFreq[k].setValue(e == null ? d[2] : StageData.num(e.frequency, d[2]));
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

		// Camera
		zoomStep.setValue(StageData.num(file.defaultZoom, 0.9));
		camSpeedStep.setValue(StageData.num(file.camera_speed, 1));
		for (t in 0...3)
		{
			var a:Array<Float> = Reflect.field(file, MARKER_KEYS[t]);
			camOffX[t].setValue(a == null ? 0 : StageData.num(a[0], 0));
			camOffY[t].setValue(a == null ? 0 : StageData.num(a[1], 0));
			camZoomStep[t].setValue(StageData.num(Reflect.field(file, MARKER_KEYS[t] + "_zoom"), 0));
		}

		// Stage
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
			{label: "Test this Stage…", action: testStage},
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
			{label: "Game view at the start (Girlfriend camera)", shortcut: "Home", action: function() centerView(2)},
			{label: "Opponent camera view", shortcut: "1", action: function() centerView(1)},
			{label: "Girlfriend camera view", shortcut: "2", action: function() centerView(2)},
			{label: "Boyfriend camera view", shortcut: "3", action: function() centerView(0)},
			{label: "", separator: true},
			{label: "Parallax preview", shortcut: "P", action: toggleParallax, checked: function() return parallaxOn},
			{
				label: "Show game screen box",
				action: function() for (s in gameFrame) s.visible = !s.visible,
				checked: function() return gameFrame[0].visible
			},
			{label: "Show camera markers", action: function() showMarkers = !showMarkers, checked: function() return showMarkers}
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
					+ "The yellow box shows what the game screen shows from the chosen camera spot.")
			},
			{
				label: "Camera markers and parallax",
				action: function() UIDialog.message("Camera markers",
					"The coloured crosses are where the game camera looks for each character (blue Boyfriend, purple opponent, pink Girlfriend; songs start on Girlfriend's). "
					+ "Drag a cross, or use the Camera tab, to move it. Each spot can have its own zoom (0 = the stage zoom).\n\n"
					+ "Character Camera triggers in your charts start from these spots and zooms.\n\n"
					+ "Parallax preview (P): off keeps every layer where it is placed. On moves layers like the game. "
					+ "Press 1 / 2 / 3 (opponent / Girlfriend / Boyfriend) to see exactly what the game shows from that camera.")
			},
			{
				label: "Trigger groups",
				action: function() UIDialog.message("Trigger groups",
					"A group is a name shared by several objects (characters too). A trigger aimed at the group's name affects all of them at once.\n\n"
					+ "Type groups in the Trigger groups box (separated by commas) or use the … button to join, make, rename or show groups. "
					+ "An object can be in several groups.")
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
		updateMarkers();
		updateGroupBoxes();
		fx.update(elapsed, 0);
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
			centerView(2);
		if (k.justPressed.ONE)
			centerView(1);
		if (k.justPressed.TWO)
			centerView(2);
		if (k.justPressed.THREE)
			centerView(0);
		if (k.justPressed.P)
			toggleParallax();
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
		if (inView && FlxG.mouse.justPressed && !UI.mouseOverUI && markerAt(wm) >= 0)
		{
			dragMarker = markerAt(wm);
			dragMode = 4;
			dragBefore = snapshot();
			dragStart.set(wm.x, wm.y);
			var a = camOffset(dragMarker);
			dragObjStart.set(a[0], a[1]);
			if (curTab != 3)
				selectTab(3);
		}
		else if (inView && FlxG.mouse.justPressed && !UI.mouseOverUI)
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
		if (dragMode == 4)
		{
			if (FlxG.mouse.pressed)
			{
				var a = camOffset(dragMarker);
				a[0] = Math.round(dragObjStart.x + wm.x - dragStart.x);
				a[1] = Math.round(dragObjStart.y + wm.y - dragStart.y);
			}
			else
			{
				if (dragBefore != null)
					pushUndo(dragBefore);
				dragBefore = null;
				dragMode = 0;
				dragMarker = -1;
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

/** The stage's extra spots ("extra_spots": {"name": [x, y]}) for the Add Character trigger. **/
class ExtraSpotsPopup extends UIPopup
{
	var file:Dynamic;
	var edit:(String, Void->Void)->Void;
	var made:Array<flixel.FlxSprite> = [];
	var viewX:Float;
	var viewY:Float;

	public function new(file:Dynamic, edit:(String, Void->Void)->Void, viewX:Float, viewY:Float)
	{
		super();
		this.file = file;
		this.edit = edit;
		this.viewX = viewX;
		this.viewY = viewY;
		pw = 520;
		ph = 420;
		px = (FlxG.width - pw) / 2;
		py = (FlxG.height - ph) / 2;
		add(UI.box(px, py, Std.int(pw), Std.int(ph), UI.PANEL, UI.BORDER));
		add(UI.text(px + 14, py + 10, pw - 28, "Extra spots: where Add Character can put people (its \"Stage spot\" setting). X / Y are where the character's feet line starts, like the main spots.", 12, UI.TEXT));
		add(new UIButton(px + 14, py + ph - 34, 160, 24, "Add a spot (view centre)", function()
		{
			var n = 1;
			while (Reflect.field(spots(), "spot" + n) != null)
				n++;
			var name = "spot" + n;
			edit("Add extra spot", function() Reflect.setField(spots(), name, [viewX, viewY]));
			build();
		}));
		add(new UIButton(px + pw - 100, py + ph - 34, 86, 24, "Done", close));
		build();
	}

	function spots():Dynamic
	{
		if (file.extra_spots == null)
			file.extra_spots = {};
		return file.extra_spots;
	}

	function build():Void
	{
		for (m in made)
		{
			remove(m, true);
			m.destroy();
		}
		made = [];
		var y = py + 56;
		var names = Reflect.fields(spots());
		names.sort(function(a, b) return a < b ? -1 : 1);
		if (names.length == 0)
			put(UI.text(px + 14, y, pw - 28, "No extra spots yet.", 12, UI.TEXT_QUIET));
		for (n in names)
		{
			if (y > py + ph - 70)
				break;
			var name = n;
			var xy:Array<Float> = Reflect.field(spots(), n);
			put(new UITextField(px + 14, y, 150, name, function(v)
			{
				v = v.trim();
				if (v == "" || v == name || Reflect.field(spots(), v) != null)
					return;
				edit("Rename extra spot", function()
				{
					Reflect.setField(spots(), v, Reflect.field(spots(), name));
					Reflect.deleteField(spots(), name);
				});
				build();
			}, "Its name (used in Add Character)"));
			put(new UIStepper(px + 172, y, 130, xy[0], 10, -99999, 99999, 0, function(v) edit("Move extra spot", function() xy[0] = v), "X"));
			put(new UIStepper(px + 308, y, 130, xy[1], 10, -99999, 99999, 0, function(v) edit("Move extra spot", function() xy[1] = v), "Y"));
			put(new UIButton(px + 446, y, 30, 22, "✕", function()
			{
				edit("Remove extra spot", function() Reflect.deleteField(spots(), name));
				build();
			}));
			y += 28;
		}
	}

	function put(s:flixel.FlxSprite):Void
	{
		made.push(s);
		add(s);
	}
}
