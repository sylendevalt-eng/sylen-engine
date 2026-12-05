package editors.character;

import Character.CharacterFile;
import editors.ui.UI;
import editors.AssetPicker;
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

using StringTools;

/**
	Claude Engine character editor.

	Left: settings in three tabs (Character, Animation, Look).
	Middle: a live preview of the character on a stage, next to the other characters,
	with the game's camera view outlined. Drag the character to change the current
	animation's offset (Shift+drag moves the whole character).
	Bottom: the frames of the current animation; select, reorder, hold, remove frames.

	Characters are saved as Psych Engine character files (characters/<name>.json).
**/
class CharacterEditorState extends MusicBeatState
{
	/** Where Exit goes back to: "menu" or "chart". **/
	public static var returnTo:String = "hub";

	// Layout
	static inline var PX:Int = 316;
	static inline var PY:Int = 34;
	static inline var PW:Int = 956;
	static inline var PH:Int = 500;
	static inline var TL_Y:Int = 540;
	static inline var THUMB:Int = 70;

	var doc:CharDoc;
	var startName:String;

	// Cameras: preview (world) and interface
	var camPreview:FlxCamera;
	var camUI:FlxCamera;

	// World
	var world:FlxGroup;
	var stageLayer:FlxGroup;
	var charLayer:FlxGroup;
	var char:Character;
	var ghost:Character;
	var others:Map<String, Character> = new Map();
	var stageFile:StageFile;
	var camMarker:FlxSprite;
	var viewBox:Array<FlxSprite> = [];
	var originMarker:FlxSprite;

	// Settings of the preview
	var slot:String = "opponent"; // opponent | player | gf
	var stageName:String = "stage";
	var showStage:Bool = true;
	var showOthers:Bool = true;
	var showGhost:Bool = true;
	var showViewBox:Bool = true;
	var ghostAnim:String = "idle";
	var otherNames:Map<String, String> = ["gf" => "gf", "opponent" => "dad", "player" => "bf"];

	// Current animation
	var curAnim:Int = 0;
	var playing:Bool = true;

	// UI
	var tabButtons:Array<UIButton> = [];
	var tabGroups:Array<FlxSpriteGroup> = [];
	var curTab:Int = 0;
	var titleText:FlxText;
	var statusText:FlxText;
	var hintText:FlxText;
	var toast:UIToast;
	var tooltip:UITooltip;

	// Character tab
	var imageField:UITextField;
	var atlasInfo:FlxText;
	var scaleStep:UIStepper;
	var flipCheck:UICheckbox;
	var aaCheck:UICheckbox;
	var singStep:UIStepper;
	var posX:UIStepper;
	var posY:UIStepper;
	var camX:UIStepper;
	var camY:UIStepper;
	var slotDrop:UIDropdown;
	var stageDrop:UIDropdown;

	// Animation tab
	var animDrop:UIDropdown;
	var animNameField:UITextField;
	var prefixDrop:UIDropdown;
	var prefixField:UITextField;
	var fpsStep:UIStepper;
	var loopCheck:UICheckbox;
	var indicesField:UITextField;
	var offX:UIStepper;
	var offY:UIStepper;
	var ghostDrop:UIDropdown;
	var animWarn:FlxText;

	// Look tab
	var iconDrop:UIDropdown;
	var iconPreview:FlxSprite;
	var iconPreviewLose:FlxSprite;
	var shownIcon:String = "";
	var colorSwatch:FlxSprite;
	var colR:UIStepper;
	var colG:UIStepper;
	var colB:UIStepper;
	var barPreviewL:FlxSprite;
	var barPreviewR:FlxSprite;
	var splashDrop:UIDropdown;
	var costumeField:UITextField;
	var costumeList:FlxText;

	// Timeline
	var thumbs:Array<FlxSprite> = [];
	var thumbLabels:Array<FlxText> = [];
	var thumbFrames:Array<{idx:Int, num:Int}> = [];
	var thumbScroll:Int = 0;
	var thumbSel:FlxSprite;
	var thumbHead:FlxSprite;
	var playBtn:UIButton;
	var frameText:FlxText;

	// Dragging in the preview
	var dragMode:Int = 0; // 1 offset, 2 position, 3 pan
	var dragStart:FlxPoint = new FlxPoint();
	var dragOrig:Array<Float> = [0, 0];
	var dragScreen:FlxPoint = new FlxPoint();
	var dragRecorded:Bool = false;
	var fpsAvg:Float = 60;

	public function new(?name:String = "dad")
	{
		super();
		startName = name;
	}

	// =====================================================================
	// Setup
	// =====================================================================

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;

		// Cameras: background (default), preview window, interface on top
		FlxG.camera.bgColor = UI.BG;
		camPreview = new FlxCamera(PX, PY, PW, PH);
		camPreview.bgColor = 0xFF2A2C33;
		camUI = new FlxCamera(0, 0, FlxG.width, FlxG.height);
		camUI.bgColor = 0x00000000;
		FlxG.cameras.add(camPreview, false);
		FlxG.cameras.add(camUI, true);
		FlxG.cameras.setDefaultDrawTarget(FlxG.camera, false);

		world = new FlxGroup();
		world.cameras = [camPreview];
		add(world);
		stageLayer = new FlxGroup();
		charLayer = new FlxGroup();
		world.add(stageLayer);
		world.add(charLayer);

		camMarker = new FlxSprite().makeGraphic(16, 16, 0x00000000, true);
		var px = camMarker.pixels;
		px.fillRect(new openfl.geom.Rectangle(7, 0, 2, 16), 0xFFFF3B4F);
		px.fillRect(new openfl.geom.Rectangle(0, 7, 16, 2), 0xFFFF3B4F);
		camMarker.cameras = [camPreview];
		for (i in 0...4)
		{
			var s = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
			s.alpha = 0.6;
			s.cameras = [camPreview];
			viewBox.push(s);
		}
		originMarker = new FlxSprite().makeGraphic(10, 10, 0xFF31A2FD);
		originMarker.cameras = [camPreview];

		buildChrome();
		buildPanels();
		buildTimeline();

		toast = new UIToast();
		add(toast);
		tooltip = new UITooltip();
		add(tooltip);

		openCharacter(startName, true);
		super.create();
		#if sys
		// Developer test hook: CLAUDE_POSES=<folder> opens the pose importer on that folder's PNGs
		var poseDir = Sys.getEnv("CLAUDE_POSES");
		if (poseDir != null && poseDir != "" && sys.FileSystem.exists(poseDir))
			openPoseImport([for (f in sys.FileSystem.readDirectory(poseDir)) if (f.endsWith(".png")) poseDir + "/" + f]);
		#end
	}

	function buildChrome():Void
	{
		add(UI.rect(0, 0, FlxG.width, 26, UI.PANEL));
		add(UI.rect(0, 26, FlxG.width, 1, UI.BORDER));
		var menus:Array<{name:String, items:Void->Array<UIMenuItem>}> = [
			{name: "File", items: fileMenu},
			{name: "Edit", items: editMenu},
			{name: "View", items: viewMenu},
			{name: "Test", items: testMenu},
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
		titleText = UI.text(400, 5, FlxG.width - 410, "", 12, UI.TEXT_QUIET);
		titleText.alignment = RIGHT;
		add(titleText);
		add(UI.box(8, PY, 302, 650, UI.PANEL, UI.BORDER));
		add(UI.box(PX - 1, PY - 1, PW + 2, PH + 2, 0x00000000, UI.BORDER));
		hintText = UI.text(12, 690, FlxG.width - 24, "", 12, UI.TEXT);
		add(hintText);
		statusText = UI.text(12, 704, FlxG.width - 24, "", 11, UI.TEXT_QUIET);
		add(statusText);
	}

	// ---------------------------------------------------------------------
	// Panels
	// ---------------------------------------------------------------------

	function buildPanels():Void
	{
		var names = ["Character", "Animation", "Look", "Icon"];
		for (i in 0...names.length)
		{
			var idx = i;
			var b = new UIButton(14 + i * 73, PY + 6, 71, 24, names[i], function() selectTab(idx));
			tabButtons.push(b);
			add(b);
			var g = new FlxSpriteGroup();
			tabGroups.push(g);
			add(g);
		}
		buildCharTab(tabGroups[0]);
		buildAnimTab(tabGroups[1]);
		buildLookTab(tabGroups[2]);
		buildIconTab(tabGroups[3]);
		selectTab(1);
	}

	function selectTab(i:Int):Void
	{
		curTab = i;
		for (k in 0...tabGroups.length)
		{
			tabGroups[k].visible = tabGroups[k].active = (k == i);
			tabButtons[k].toggled = (k == i);
		}
	}

	inline function label(g:FlxSpriteGroup, x:Float, y:Float, t:String, ?quiet:Bool = true, w:Float = 280):FlxText
	{
		var l = UI.text(x, y, w, t, 12, quiet ? UI.TEXT_QUIET : UI.TEXT);
		g.add(l);
		return l;
	}

	function buildCharTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Spritesheet");
		y += 18;
		imageField = new UITextField(x, y, 196, "", function(v) change("Spritesheet", function() doc.data.image = v.trim(), true),
			"Picture + animation data in images/ (without .png), e.g. characters/BOYFRIEND");
		g.add(imageField);
		g.add(new UIButton(x + 202, y - 1, 80, 24, "Choose…", chooseSheet, "Pick a .png spritesheet; its .xml, .json or .txt next to it is used too"));
		y += 26;
		atlasInfo = label(g, x, y, "", true, 280);
		y += 34;
		label(g, x, y, "Scale");
		scaleStep = new UIStepper(x + 120, y - 2, 162, 1, 0.05, 0.05, 20, 2, function(v) change("Scale", function() doc.data.scale = v, true),
			"Size of the character (pixel characters use 6)");
		g.add(scaleStep);
		y += 28;
		flipCheck = new UICheckbox(x, y, "Face the other way (flip)", false, function(v) change("Flip", function() doc.data.flip_x = v, true),
			"Mirror the character. Player characters are mirrored again automatically.");
		g.add(flipCheck);
		y += 24;
		aaCheck = new UICheckbox(x, y, "Smooth pixels (antialiasing)", true, function(v) change("Antialiasing", function() doc.data.no_antialiasing = !v, true),
			"Turn off for pixel-art characters");
		g.add(aaCheck);
		y += 28;
		label(g, x, y, "Pose hold time");
		singStep = new UIStepper(x + 120, y - 2, 162, 4, 0.1, 0.1, 20, 1, function(v) change("Sing duration", function() doc.data.sing_duration = v),
			"How long a sing pose stays before going back to idle (in steps). Dad uses 6.1, most use 4.");
		g.add(singStep);
		y += 34;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Position (added to the stage spot)", false);
		y += 20;
		label(g, x, y, "X");
		posX = new UIStepper(x + 20, y - 2, 120, 0, 1, -5000, 5000, 0, function(v) change("Position", function() doc.data.position[0] = v, true));
		g.add(posX);
		label(g, x + 146, y, "Y");
		posY = new UIStepper(x + 162, y - 2, 120, 0, 1, -5000, 5000, 0, function(v) change("Position", function() doc.data.position[1] = v, true));
		g.add(posY);
		y += 30;
		label(g, x, y, "Camera offset (where the camera looks)", false);
		y += 20;
		label(g, x, y, "X");
		camX = new UIStepper(x + 20, y - 2, 120, 0, 5, -5000, 5000, 0, function(v) change("Camera offset", function() doc.data.camera_position[0] = v));
		g.add(camX);
		label(g, x + 146, y, "Y");
		camY = new UIStepper(x + 162, y - 2, 120, 0, 5, -5000, 5000, 0, function(v) change("Camera offset", function() doc.data.camera_position[1] = v));
		g.add(camY);
		y += 36;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Preview as");
		slotDrop = new UIDropdown(x + 100, y - 2, 182, ["Opponent", "Player", "Girlfriend"], "Opponent", function(v)
		{
			slot = v == "Player" ? "player" : (v == "Girlfriend" ? "gf" : "opponent");
			rebuildWorld();
		}, "Which spot the character stands in. Player characters are mirrored like in the game.");
		g.add(slotDrop);
		y += 28;
		label(g, x, y, "Stage");
		stageDrop = new UIDropdown(x + 100, y - 2, 182, listFiles("stages"), stageName, function(v)
		{
			stageName = v;
			rebuildWorld();
		}, "Stage shown behind the characters (its spots are used for positions)");
		g.add(stageDrop);
		y += 30;
		label(g, x, y, "Other characters", false);
		y += 22;
		var chars = listFiles("characters");
		for (s in [{k: "gf", l: "Girlfriend"}, {k: "opponent", l: "Opponent"}, {k: "player", l: "Player"}])
		{
			var key = s.k;
			label(g, x, y, s.l);
			g.add(new UIDropdown(x + 100, y - 2, 182, chars, otherNames.get(key), function(v)
			{
				otherNames.set(key, v);
				rebuildWorld();
			}, "Shown next to the character you are editing"));
			y += 26;
		}
	}

	function buildAnimTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Animation");
		animDrop = new UIDropdown(x + 80, y - 2, 202, [], "", function(v)
		{
			var i = doc.animIndex(v);
			if (i >= 0)
				selectAnim(i);
		}, "Animation to edit and preview (W / S)");
		g.add(animDrop);
		y += 28;
		g.add(new UIButton(x, y, 66, 22, "New", addAnimPrompt, "Add an animation"));
		g.add(new UIButton(x + 72, y, 66, 22, "Copy", duplicateAnim, "Duplicate this animation"));
		g.add(new UIButton(x + 144, y, 66, 22, "Rename", renameAnimPrompt, "Change the animation's in-game name"));
		g.add(new UIButton(x + 216, y, 66, 22, "Delete", deleteAnim, "Remove this animation"));
		y += 32;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Name in game");
		animNameField = new UITextField(x + 110, y - 2, 172, "", function(v) renameAnim(v.trim()),
			"idle, singLEFT, singDOWN, singUP, singRIGHT, singLEFTmiss…, hey, danceLeft/danceRight, or anything for triggers");
		g.add(animNameField);
		y += 28;
		label(g, x, y, "Frames from");
		prefixDrop = new UIDropdown(x + 110, y - 2, 172, [], "", function(v) setPrefix(v), "Animation names found in the spritesheet");
		g.add(prefixDrop);
		y += 26;
		prefixField = new UITextField(x + 110, y - 2, 172, "", function(v) setPrefix(v), "Or type the start of the frame names");
		g.add(prefixField);
		y += 28;
		label(g, x, y, "Speed (FPS)");
		fpsStep = new UIStepper(x + 110, y - 2, 172, 24, 1, 1, 120, 0, function(v) changeAnim("FPS", function(a) a.fps = Std.int(v)),
			"Frames per second (24 is normal)");
		g.add(fpsStep);
		y += 28;
		loopCheck = new UICheckbox(x, y, "Loop", false, function(v) changeAnim("Loop", function(a) a.loop = v), "Repeat the animation (idle usually doesn't)");
		g.add(loopCheck);
		y += 26;
		label(g, x, y, "Frame order");
		indicesField = new UITextField(x + 110, y - 2, 172, "", function(v) setIndicesText(v),
			"Empty = all frames in order. Or a list like 0,1,2,2,3 (use the timeline below to edit it visually).");
		g.add(indicesField);
		y += 32;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Offset (drag the character, or arrow keys)", false);
		y += 20;
		label(g, x, y, "X");
		offX = new UIStepper(x + 20, y - 2, 120, 0, 1, -5000, 5000, 0, function(v) setOffset(v, null));
		g.add(offX);
		label(g, x + 146, y, "Y");
		offY = new UIStepper(x + 162, y - 2, 120, 0, 1, -5000, 5000, 0, function(v) setOffset(null, v));
		g.add(offY);
		y += 32;
		label(g, x, y, "Ghost to line up with");
		ghostDrop = new UIDropdown(x + 150, y - 2, 132, [], ghostAnim, function(v)
		{
			ghostAnim = v;
			rebuildWorld();
		}, "A faded copy of this animation is shown behind, to line up poses (G turns it on/off)");
		g.add(ghostDrop);
		y += 32;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Quick preview", false);
		y += 22;
		var quick = [
			["Idle", "idle"], ["Left", "singLEFT"], ["Down", "singDOWN"], ["Up", "singUP"], ["Right", "singRIGHT"], ["Miss L", "singLEFTmiss"],
			["Miss D", "singDOWNmiss"], ["Miss U", "singUPmiss"], ["Miss R", "singRIGHTmiss"], ["Hey", "hey"], ["Dance L", "danceLeft"], ["Dance R", "danceRight"]
		];
		for (i in 0...quick.length)
		{
			var q = quick[i];
			g.add(new UIButton(x + (i % 4) * 71, y + Std.int(i / 4) * 26, 68, 22, q[0], function()
			{
				var k = doc.animIndex(q[1]);
				if (k >= 0)
					selectAnim(k);
				else
					toast.show('This character has no "${q[1]}" animation', UI.WARN, 1.6);
			}, 'Show "${q[1]}"'));
		}
		y += 84;
		animWarn = label(g, x, y, "", true, 284);
		animWarn.color = UI.WARN;
	}

	function buildLookTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Health bar colour", false);
		y += 22;
		colorSwatch = new FlxSprite(x, y).makeGraphic(40, 40, 0xFFFFFFFF);
		g.add(colorSwatch);
		colR = new UIStepper(x + 50, y - 2, 110, 0, 1, 0, 255, 0, function(v) setColor(0, v), "Red");
		colG = new UIStepper(x + 50, y + 22, 110, 0, 1, 0, 255, 0, function(v) setColor(1, v), "Green");
		colB = new UIStepper(x + 50, y + 46, 110, 0, 1, 0, 255, 0, function(v) setColor(2, v), "Blue");
		g.add(colR);
		g.add(colG);
		g.add(colB);
		g.add(new UIButton(x + 170, y - 2, 112, 24, "From icon", autoColor, "Pick the icon's main colour automatically (Icon tab)"));
		y += 76;
		label(g, x, y, "Bar preview (opponent | player)");
		y += 18;
		barPreviewL = new FlxSprite(x, y).makeGraphic(140, 14, 0xFFFFFFFF);
		barPreviewR = new FlxSprite(x + 140, y).makeGraphic(140, 14, 0xFFFFFFFF);
		g.add(barPreviewL);
		g.add(barPreviewR);
		y += 30;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Note splashes");
		splashDrop = new UIDropdown(x + 110, y - 2, 172, listSplashes(), "Default", function(v)
		{
			change("Note splashes", function()
			{
				if (v == "Default")
					Reflect.deleteField(doc.data, "note_splash");
				else
					doc.data.note_splash = v == "None" ? "none" : v;
			});
		}, "Splash shown when this character hits a note (Claude Engine only)");
		g.add(splashDrop);
		y += 34;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Costume of");
		costumeField = new UITextField(x + 110, y - 2, 172, "", function(v)
		{
			change("Costume of", function()
			{
				if (v.trim() == "")
					Reflect.deleteField(doc.data, "costume_of");
				else
					doc.data.costume_of = v.trim();
			});
		}, "Leave empty for a main character. For a costume, the name of the main character (e.g. bf).");
		g.add(costumeField);
		y += 28;
		g.add(new UIButton(x, y, 282, 24, "Make a costume of this character…", newCostumePrompt,
			"Saves a copy named <this>-<costume>; change its spritesheet for the new look"));
		y += 30;
		costumeList = label(g, x, y, "", true, 284);
	}

	// ---------------------------------------------------------------------
	// Timeline
	// ---------------------------------------------------------------------

	function buildTimeline():Void
	{
		add(UI.box(PX - 1, TL_Y, PW + 2, 146, UI.PANEL, UI.BORDER));
		thumbSel = new FlxSprite().makeGraphic(THUMB + 6, THUMB + 6, UI.ACCENT);
		add(thumbSel);
		thumbHead = new FlxSprite().makeGraphic(THUMB + 6, 4, 0xFFFF3B4F);
		add(thumbHead);
		var bx = PX + 6, by = TL_Y + 112;
		playBtn = new UIButton(bx, by, 40, 26, "❚❚", togglePlay, "Play / pause (Space)");
		add(playBtn);
		add(new UIButton(bx + 44, by, 30, 26, "◀", function() stepFrame(-1), "Previous frame (,)"));
		add(new UIButton(bx + 78, by, 30, 26, "▶", function() stepFrame(1), "Next frame (.)"));
		frameText = UI.text(bx + 116, by + 5, 150, "", 12);
		add(frameText);
		add(new UIButton(bx + 270, by, 110, 26, "Move earlier", function() moveFrame(-1), "Swap the selected frame with the one before"));
		add(new UIButton(bx + 384, by, 110, 26, "Move later", function() moveFrame(1), "Swap the selected frame with the one after"));
		add(new UIButton(bx + 498, by, 110, 26, "Hold longer", holdFrame, "Show the selected frame one step longer (duplicates it)"));
		add(new UIButton(bx + 612, by, 110, 26, "Remove", removeFrame, "Remove the selected frame from this animation"));
		add(new UIButton(bx + 726, by, 110, 26, "Reset order", resetOrder, "Use all frames in their original order again"));
		add(new UIButton(bx + 840, by, 30, 26, "‹", function() scrollThumbs(-1), "Scroll the frames"));
		add(new UIButton(bx + 874, by, 30, 26, "›", function() scrollThumbs(1), "Scroll the frames"));
	}

	// =====================================================================
	// Opening, building the preview
	// =====================================================================

	function openCharacter(name:String, ?first:Bool = false):Void
	{
		try
		{
			doc = CharDoc.load(name);
		}
		catch (e:Dynamic)
		{
			if (first)
			{
				doc = CharDoc.load("dad");
				UIDialog.message("Could not open", Std.string(e) + "\n\nOpened Dad instead.");
			}
			else
			{
				UIDialog.message("Could not open", Std.string(e));
				return;
			}
		}
		curAnim = Std.int(Math.max(0, doc.animIndex("idle")));
		ghostAnim = doc.animIndex("idle") >= 0 ? "idle" : (doc.anims().length > 0 ? doc.anims()[0].anim : "");
		if (slot == "gf" && !name.startsWith("gf"))
			slot = "opponent";
		if (name.startsWith("bf"))
			slot = "player";
		else if (name.startsWith("gf"))
			slot = "gf";
		slotDrop.setSelected(slot == "player" ? "Player" : (slot == "gf" ? "Girlfriend" : "Opponent"));
		stageName = StageData.vanillaSongStage(guessSong(name));
		stageDrop.setSelected(stageName);
		rebuildWorld(true);
	}

	/** A base-game song for a character, so its usual stage is shown. **/
	static function guessSong(name:String):String
	{
		return switch (name)
		{
			case "spooky" | "monster": "spookeez";
			case "pico": "pico";
			case "mom" | "mom-car" | "bf-car" | "gf-car": "milf";
			case "parents-christmas" | "bf-christmas" | "gf-christmas": "cocoa";
			case "monster-christmas": "winter-horrorland";
			case "senpai" | "senpai-angry" | "bf-pixel" | "gf-pixel": "senpai";
			case "spirit": "thorns";
			default: "bopeebo";
		}
	}

	/** Rebuild stage + characters from the current settings (keeps the view). **/
	function rebuildWorld(?resetView:Bool = false):Void
	{
		var keepAnim = char != null && char.animation.curAnim != null ? char.animation.curAnim.name : null;
		stageLayer.forEach(function(b) b.destroy());
		stageLayer.clear();
		// The markers are reused: take them out before the characters are destroyed
		charLayer.remove(originMarker, true);
		charLayer.remove(camMarker, true);
		for (v in viewBox)
			charLayer.remove(v, true);
		charLayer.forEach(function(b) b.destroy());
		charLayer.clear();
		others = new Map();

		stageFile = StageData.getFile(stageName);
		var slotPos = function(s:String):Array<Float> return s == "player" ? stageFile.boyfriend : (s == "gf" ? stageFile.girlfriend : stageFile.opponent);

		// Character being edited (built from the unsaved data)
		var problem:String = null;
		try
		{
			char = new Character(0, 0, doc.name, slot == "player", cast doc.data);
		}
		catch (e:Dynamic)
		{
			problem = Std.string(e);
			char = null;
		}
		var fellBack = char != null && char.curCharacter != doc.name && doc.name != Character.DEFAULT_CHARACTER;
		if (fellBack)
		{
			// Character replaced itself with Boyfriend because its spritesheet couldn't be loaded
			char.destroy();
			char = null;
		}
		if (char == null || char.frames == null)
		{
			animWarn.text = "The spritesheet \"" + doc.data.image + "\" could not be loaded. Use Character > Choose… to pick one."
				+ (problem != null ? "\n" + problem : "");
			char = new Character(0, 0, "bf", slot == "player");
			char.alpha = 0.25;
		}
		placeChar(char, slotPos(slot));
		if (slot == "gf")
			char.scrollFactor.set(0.95, 0.95);

		// Ghost for lining up poses
		ghost = null;
		if (char.alpha == 1)
			animWarn.text = "";
		if (showGhost && ghostAnim != "" && char.alpha == 1)
		{
			ghost = new Character(0, 0, doc.name, slot == "player", cast doc.data);
			placeChar(ghost, slotPos(slot));
			ghost.debugMode = true;
			ghost.playAnim(ghostAnim, true);
			ghost.animation.pause();
			ghost.alpha = 0.35;
			ghost.color = 0xFF66AAFF;
			ghost.scrollFactor.copyFrom(char.scrollFactor);
		}

		// Other characters + stage
		var placeOthers = function()
		{
			if (!showOthers)
				return;
			for (s in ["gf", "opponent", "player"])
			{
				if (s == slot)
					continue;
				var c = new Character(0, 0, otherNames.get(s), s == "player");
				placeChar(c, slotPos(s));
				if (s == "gf")
					c.scrollFactor.set(0.95, 0.95);
				others.set(s, c);
			}
		};
		placeOthers();

		var placed:Map<String, Bool> = new Map();
		var addCharFor = function(which:String)
		{
			if (placed.exists(which))
				return;
			placed.set(which, true);
			var s = which == "gf" ? "gf" : (which == "dad" ? "opponent" : "player");
			if (s == slot)
			{
				if (ghost != null)
					charLayer.add(ghost);
				charLayer.add(char);
			}
			else if (others.exists(s))
				charLayer.add(others.get(s));
		};
		if (showStage)
			StageData.buildObjects(stageFile.objects, function(o)
			{
				// Stage pieces in front of the characters go above them
				if (Lambda.count(placed) == 3)
					charLayer.add(o);
				else
					stageLayer.add(o);
			}, addCharFor);
		for (w in ["gf", "dad", "boyfriend"])
			addCharFor(w);

		charLayer.add(originMarker);
		for (v in viewBox)
			charLayer.add(v);
		charLayer.add(camMarker);

		for (c in others)
			c.dance();
		if (keepAnim != null && char.animation.getByName(keepAnim) != null && !resetView)
			char.playAnim(keepAnim, true);
		else
			playCurrent();
		if (resetView)
			focusView();
		refreshAll();
	}

	function placeChar(c:Character, pos:Array<Float>):Void
	{
		c.x = pos[0] + c.positionArray[0];
		c.y = pos[1] + c.positionArray[1];
	}

	/** Where the game's camera points when it looks at this character (same maths as PlayState). **/
	function gameCameraPoint():FlxPoint
	{
		var mid = char.getMidpoint();
		var cp = char.cameraPosition;
		var p:FlxPoint;
		switch (slot)
		{
			case "player":
				var o = stageFile.camera_boyfriend != null ? stageFile.camera_boyfriend : [0.0, 0.0];
				p = FlxPoint.get(mid.x - 100 - cp[0] + o[0], mid.y - 100 + cp[1] + o[1]);
			case "gf":
				p = FlxPoint.get(char.getGraphicMidpoint().x + cp[0], char.getGraphicMidpoint().y + cp[1]);
			default:
				var o = stageFile.camera_opponent != null ? stageFile.camera_opponent : [0.0, 0.0];
				p = FlxPoint.get(mid.x + 150 + cp[0] + o[0], mid.y - 100 + cp[1] + o[1]);
		}
		mid.put();
		return p;
	}

	function focusView():Void
	{
		var p = gameCameraPoint();
		camPreview.zoom = stageFile.defaultZoom * PW / FlxG.width;
		camPreview.scroll.set(p.x - PW / 2, p.y - PH / 2);
		p.put();
	}

	// =====================================================================
	// Main loop
	// =====================================================================

	override function update(elapsed:Float)
	{
		updateIconPreview(elapsed);
		UI.beginFrame();
		var wasTyping = UI.typing;
		super.update(elapsed);
		if (UI.popup == null && !UI.typing && !wasTyping)
			handleKeys();
		handleMouse();
		updateMarkers();
		updateTimeline();
		refreshTexts();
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
			if (k.justPressed.ESCAPE)
				exitEditor();
			if (k.justPressed.O)
				openPrompt();
			return;
		}
		if (k.justPressed.SPACE)
			togglePlay();
		if (k.justPressed.COMMA)
			stepFrame(-1);
		if (k.justPressed.PERIOD)
			stepFrame(1);
		if (k.justPressed.W)
			selectAnim((curAnim - 1 + doc.anims().length) % Std.int(Math.max(1, doc.anims().length)));
		if (k.justPressed.S)
			selectAnim((curAnim + 1) % Std.int(Math.max(1, doc.anims().length)));
		if (k.justPressed.G)
		{
			showGhost = !showGhost;
			rebuildWorld();
		}
		if (k.justPressed.R)
			focusView();
		if (k.justPressed.F1)
			showHelp();
		var step = k.pressed.SHIFT ? 10 : 1;
		var dx = (k.justPressed.LEFT ? -1 : 0) + (k.justPressed.RIGHT ? 1 : 0);
		var dy = (k.justPressed.UP ? -1 : 0) + (k.justPressed.DOWN ? 1 : 0);
		if (dx != 0 || dy != 0)
		{
			// Arrow keys move the character on screen: the offset goes the opposite way
			var a = doc.anim(curAnim);
			if (a != null)
				setOffset(a.offsets[0] - dx * step, a.offsets[1] - dy * step);
		}
	}

	function handleMouse():Void
	{
		var inPreview = UI.popup == null && !UI.mouseOverUI && FlxG.mouse.screenX >= PX && FlxG.mouse.screenX < PX + PW && FlxG.mouse.screenY >= PY
			&& FlxG.mouse.screenY < PY + PH;
		if (inPreview && FlxG.mouse.wheel != 0)
		{
			// Zoom around the mouse
			var before = FlxG.mouse.getWorldPosition(camPreview);
			camPreview.zoom = Math.max(0.1, Math.min(4, camPreview.zoom * (FlxG.mouse.wheel > 0 ? 1.15 : 1 / 1.15)));
			var after = FlxG.mouse.getWorldPosition(camPreview);
			camPreview.scroll.add(before.x - after.x, before.y - after.y);
			before.put();
			after.put();
		}
		if (dragMode == 0)
		{
			if (!inPreview)
				return;
			if (FlxG.mouse.justPressedRight || FlxG.mouse.justPressedMiddle)
			{
				dragMode = 3;
				dragScreen.set(FlxG.mouse.screenX, FlxG.mouse.screenY);
				dragStart.set(camPreview.scroll.x, camPreview.scroll.y);
			}
			else if (FlxG.mouse.justPressed)
			{
				var a = doc.anim(curAnim);
				dragMode = FlxG.keys.pressed.SHIFT || a == null ? 2 : 1;
				dragScreen.set(FlxG.mouse.screenX, FlxG.mouse.screenY);
				dragOrig = dragMode == 1 ? [a.offsets[0], a.offsets[1]] : [doc.data.position[0], doc.data.position[1]];
				dragRecorded = false;
			}
			return;
		}
		var dx = (FlxG.mouse.screenX - dragScreen.x) / camPreview.zoom;
		var dy = (FlxG.mouse.screenY - dragScreen.y) / camPreview.zoom;
		switch (dragMode)
		{
			case 3:
				camPreview.scroll.set(dragStart.x - dx, dragStart.y - dy);
				if (FlxG.mouse.justReleasedRight || FlxG.mouse.justReleasedMiddle)
					dragMode = 0;
				return;
			case 1:
				if (!dragRecorded && (Math.abs(dx) > 0.5 || Math.abs(dy) > 0.5))
				{
					doc.record("Offset (drag)");
					dragRecorded = true;
				}
				if (dragRecorded)
					applyOffset(Math.round(dragOrig[0] - dx), Math.round(dragOrig[1] - dy));
			case 2:
				if (!dragRecorded && (Math.abs(dx) > 0.5 || Math.abs(dy) > 0.5))
				{
					doc.record("Position (drag)");
					dragRecorded = true;
				}
				if (dragRecorded)
				{
					doc.data.position[0] = Math.round(dragOrig[0] + dx);
					doc.data.position[1] = Math.round(dragOrig[1] + dy);
					char.positionArray = doc.data.position;
					var pos = slot == "player" ? stageFile.boyfriend : (slot == "gf" ? stageFile.girlfriend : stageFile.opponent);
					placeChar(char, pos);
					if (ghost != null)
					{
						ghost.positionArray = doc.data.position;
						placeChar(ghost, pos);
					}
				}
		}
		if (FlxG.mouse.justReleased)
		{
			dragMode = 0;
			refreshPanels();
		}
	}

	function updateMarkers():Void
	{
		var p = gameCameraPoint();
		camMarker.setPosition(p.x - 8, p.y - 8);
		camMarker.visible = showViewBox;
		// The game's view (1280×720 at the stage zoom) around the camera point
		var w = FlxG.width / stageFile.defaultZoom, h = FlxG.height / stageFile.defaultZoom;
		var t = 2 / camPreview.zoom;
		var boxes = [[p.x - w / 2, p.y - h / 2, w, t], [p.x - w / 2, p.y + h / 2, w, t], [p.x - w / 2, p.y - h / 2, t, h], [p.x + w / 2, p.y - h / 2, t, h]];
		for (i in 0...4)
		{
			var v = viewBox[i];
			v.visible = showViewBox;
			v.setPosition(boxes[i][0], boxes[i][1]);
			v.scale.set(boxes[i][2], boxes[i][3]);
			v.updateHitbox();
		}
		p.put();
		originMarker.setPosition(char.x - 5, char.y - 5);
	}

	// =====================================================================
	// Editing
	// =====================================================================

	/** Record, change, then rebuild the preview (structural) or just refresh. **/
	function change(label:String, f:Void->Void, rebuild:Bool = true):Void
	{
		doc.record(label);
		f();
		if (rebuild)
			rebuildWorld();
		else
			refreshAll();
	}

	function changeAnim(label:String, f:Dynamic->Void):Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		doc.record(label);
		f(a);
		rebuildWorld();
		playCurrent();
	}

	function setOffset(?x:Null<Float>, ?y:Null<Float>):Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		doc.record("Offset");
		applyOffset(x != null ? x : a.offsets[0], y != null ? y : a.offsets[1]);
		refreshPanels();
	}

	/** Change the current animation's offset and show it immediately (no rebuild). **/
	function applyOffset(x:Float, y:Float):Void
	{
		var a = doc.anim(curAnim);
		a.offsets = [x, y];
		char.addOffset(a.anim, x, y);
		if (char.animation.curAnim != null && char.animation.curAnim.name == a.anim)
			char.offset.set(x, y);
		if (ghost != null)
			ghost.addOffset(a.anim, x, y);
		offX.setValue(x);
		offY.setValue(y);
	}

	function selectAnim(i:Int):Void
	{
		if (i < 0 || i >= doc.anims().length)
			return;
		curAnim = i;
		thumbScroll = 0;
		playCurrent();
		refreshAll();
	}

	function playCurrent():Void
	{
		var a = doc.anim(curAnim);
		if (a == null || char == null)
			return;
		char.debugMode = true;
		char.playAnim(a.anim, true);
		if (!playing && char.animation.curAnim != null)
			char.animation.curAnim.paused = true;
	}

	function togglePlay():Void
	{
		playing = !playing;
		var cur = char.animation.curAnim;
		if (cur == null)
			return;
		if (playing)
		{
			if (cur.finished)
				playCurrent();
			else
				cur.paused = false;
		}
		else
			cur.paused = true;
	}

	function stepFrame(d:Int):Void
	{
		var cur = char.animation.curAnim;
		if (cur == null)
			return;
		playing = false;
		cur.paused = true;
		cur.curFrame = (cur.curFrame + d + cur.numFrames) % cur.numFrames;
	}

	function addAnimPrompt():Void
	{
		UIDialog.prompt("New animation", "Name used in the game (e.g. singLEFT, hey, or your own name for triggers):", "", function(v)
		{
			v = v.trim();
			if (v == "")
				return;
			if (doc.animIndex(v) >= 0)
			{
				UIDialog.message("Already exists", 'There is already an animation called "$v".');
				return;
			}
			var prefixes = atlasPrefixes();
			doc.record("New animation");
			doc.anims().push({anim: v, name: prefixes.length > 0 ? prefixes[0] : v, fps: 24, loop: false, indices: [], offsets: [0, 0]});
			curAnim = doc.anims().length - 1;
			rebuildWorld();
			playCurrent();
			toast.show('Added "$v". Pick its frames in "Frames from".', UI.GOOD);
		});
	}

	function duplicateAnim():Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		var n = a.anim + "-copy";
		var k = 2;
		while (doc.animIndex(n) >= 0)
			n = a.anim + "-copy" + (k++);
		doc.record("Copy animation");
		var c:Dynamic = Json.parse(Json.stringify(a));
		c.anim = n;
		doc.anims().insert(curAnim + 1, c);
		curAnim++;
		rebuildWorld();
		playCurrent();
	}

	function renameAnimPrompt():Void
	{
		var a = doc.anim(curAnim);
		if (a != null)
			UIDialog.prompt("Rename animation", "New name used in the game:", a.anim, function(v) renameAnim(v.trim()));
	}

	function renameAnim(v:String):Void
	{
		var a = doc.anim(curAnim);
		if (a == null || v == "" || v == a.anim)
			return;
		if (doc.animIndex(v) >= 0)
		{
			UIDialog.message("Already exists", 'There is already an animation called "$v".');
			refreshPanels();
			return;
		}
		doc.record("Rename animation");
		if (ghostAnim == a.anim)
			ghostAnim = v;
		a.anim = v;
		rebuildWorld();
		playCurrent();
	}

	function deleteAnim():Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		UIDialog.confirm("Delete animation", 'Remove "${a.anim}" from this character?\n(Undo with Ctrl+Z.)', "Delete", function()
		{
			doc.record("Delete animation");
			doc.anims().splice(curAnim, 1);
			curAnim = Std.int(Math.max(0, Math.min(curAnim, doc.anims().length - 1)));
			rebuildWorld();
			playCurrent();
		});
	}

	function setPrefix(v:String):Void
	{
		var a = doc.anim(curAnim);
		if (a == null || v == null || v == "" || v == a.name)
			return;
		doc.record("Frames from");
		a.name = v;
		a.indices = [];
		rebuildWorld();
		playCurrent();
	}

	function setIndicesText(v:String):Void
	{
		var list:Array<Int> = [];
		for (p in v.split(","))
		{
			var n = Std.parseInt(p.trim());
			if (n != null)
				list.push(n);
		}
		changeAnim("Frame order", function(a) a.indices = list);
	}

	// ----- Frame timeline editing (works on the "indices" list) -----

	/** Make the animation use an explicit frame list (so frames can be reordered). **/
	function ensureIndices(a:Dynamic):Array<Int>
	{
		var ind:Array<Int> = a.indices;
		if (ind == null || ind.length == 0)
			ind = [for (f in framesOf(a.name, null)) f.num];
		return ind.copy();
	}

	function selectedFrame():Int
	{
		var cur = char.animation.curAnim;
		return cur == null ? 0 : cur.curFrame;
	}

	function moveFrame(d:Int):Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		var ind = ensureIndices(a);
		var i = selectedFrame(), j = i + d;
		if (j < 0 || j >= ind.length)
			return;
		var t = ind[i];
		ind[i] = ind[j];
		ind[j] = t;
		applyIndices(a, ind, "Move frame", j);
	}

	function holdFrame():Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		var ind = ensureIndices(a);
		var i = selectedFrame();
		ind.insert(i + 1, ind[i]);
		applyIndices(a, ind, "Hold frame", i);
	}

	function removeFrame():Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		var ind = ensureIndices(a);
		if (ind.length <= 1)
		{
			toast.show("An animation needs at least one frame", UI.WARN);
			return;
		}
		var i = selectedFrame();
		ind.splice(i, 1);
		applyIndices(a, ind, "Remove frame", Std.int(Math.min(i, ind.length - 1)));
	}

	function resetOrder():Void
	{
		var a = doc.anim(curAnim);
		if (a == null)
			return;
		applyIndices(a, [], "Reset frame order", 0);
	}

	function applyIndices(a:Dynamic, ind:Array<Int>, label:String, selectAfter:Int):Void
	{
		doc.record(label);
		a.indices = ind;
		rebuildWorld();
		playCurrent();
		playing = false;
		var cur = char.animation.curAnim;
		if (cur != null)
		{
			cur.paused = true;
			cur.curFrame = Std.int(Math.max(0, Math.min(selectAfter, cur.numFrames - 1)));
		}
	}

	/**
		Frames an animation uses, in play order: (atlas frame index, number in the frame name).
		Mirrors how flixel picks frames for addByPrefix / addByIndices.
	**/
	function framesOf(prefix:String, indices:Array<Int>):Array<{idx:Int, num:Int}>
	{
		var out:Array<{idx:Int, num:Int, name:String}> = [];
		if (char == null || char.frames == null || prefix == null)
			return [];
		var all = char.frames.frames;
		for (i in 0...all.length)
		{
			var n = all[i].name;
			if (n == null || !n.startsWith(prefix))
				continue;
			var rest = n.substr(prefix.length);
			var dot = rest.lastIndexOf(".");
			if (dot >= 0)
				rest = rest.substr(0, dot);
			var num = Std.parseInt(rest);
			out.push({idx: i, num: num == null ? 0 : num, name: n});
		}
		out.sort(function(a, b) return a.num - b.num);
		if (indices == null || indices.length == 0)
			return [for (o in out) {idx: o.idx, num: o.num}];
		var res:Array<{idx:Int, num:Int}> = [];
		for (want in indices)
			for (o in out)
				if (o.num == want)
				{
					res.push({idx: o.idx, num: o.num});
					break;
				}
		return res;
	}

	/** Animation names found in the current spritesheet (frame names without their numbers). **/
	function atlasPrefixes():Array<String>
	{
		var out:Array<String> = [];
		if (char == null || char.frames == null || char.alpha < 1)
			return out;
		var re = ~/^(.*?)(\d+)(\.png)?$/;
		for (f in char.frames.frames)
		{
			if (f.name == null)
				continue;
			var p = re.match(f.name) ? re.matched(1) : f.name;
			if (out.indexOf(p) < 0)
				out.push(p);
		}
		return out;
	}

	// ----- Colours, icons -----

	// ---------------------------------------------------------------------
	// Icon tab (health icon faces; was the Health Icon Editor)
	// ---------------------------------------------------------------------

	var iconFaces:hud.IconFaces = new hud.IconFaces();
	var faceSprites:Array<FlxSprite> = [];
	var faceNotes:Array<FlxText> = [];
	var iconPixelCheck:UICheckbox;
	var iconDirty:Bool = false;
	var loadedIcon:String = null;
	var iconBarL:FlxSprite;
	var iconBarR:FlxSprite;
	var iconBopSpr:FlxSprite;
	var iconOther:HealthIcon;
	var iconBop:hud.IconBop = new hud.IconBop();
	var iconClock:Float = 0;
	var iconBeat:Int = -1;

	function buildIconTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Health icon");
		iconDrop = new UIDropdown(x + 100, y - 2, 152, listIcons(), "face", function(v)
		{
			change("Health icon", function() doc.data.healthicon = v);
			loadIconFaces();
		}, "Icon from images/icons (icon-<name>.png)");
		g.add(iconDrop);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() AssetPickerPopup.show("icon", doc.data.healthicon, AssetLists.forKind("icon"), function(v)
		{
			change("Health icon", function() doc.data.healthicon = v);
			loadIconFaces();
		}, FlxG.mouse.screenX - 170, FlxG.mouse.screenY - 40), "Search the health icons (base game and mods)"));
		y += 30;
		var names = ["Normal", "Losing", "Winning"];
		var tips = ["The usual face", "Health below 20% (empty = the normal face)", "Health above 80% (optional)"];
		for (i in 0...3)
		{
			var ii = i;
			var fx = x + i * 95;
			label(g, fx, y, names[i], false, 90);
			g.add(UI.box(fx, y + 18, 90, 90, 0xFF101114, UI.BORDER));
			var spr = new FlxSprite(fx + 1, y + 19);
			faceSprites.push(spr);
			g.add(spr);
			var note = label(g, fx + 4, y + 54, "", true, 82);
			faceNotes.push(note);
			g.add(new UIButton(fx, y + 112, 58, 22, "PNG…", function() importFace(ii), tips[i] + ". Any picture: it is fitted into 150 x 150"));
			if (i > 0)
				g.add(new UIButton(fx + 60, y + 112, 30, 22, "✕", function()
				{
					iconFaces.faces[ii] = null;
					iconDirty = true;
					showFaces();
				}, "Remove this face"));
		}
		y += 142;
		iconPixelCheck = new UICheckbox(x, y, "Pixel art (sharp pixels)", false, function(v)
		{
			iconFaces.pixel = v;
			iconDirty = true;
			showFaces();
		});
		g.add(iconPixelCheck);
		y += 28;
		g.add(new UIButton(x, y, 282, 24, "Save icon (as this character's icon)", saveIconFaces,
			"Saves icon-<character>.png in the mod you are working on and makes it this character's icon"));
		y += 30;
		g.add(new UIButton(x, y, 282, 24, "Use icon colour for the health bar", autoColor, "The bar colour is taken from the icon"));
		y += 40;
		label(g, x, y, "Preview (opponent | this character)");
		y += 30;
		iconBarL = new FlxSprite(x + 46, y + 40).makeGraphic(95, 14, 0xFFFFFFFF);
		iconBarR = new FlxSprite(x + 141, y + 40).makeGraphic(95, 14, 0xFFFFFFFF);
		g.add(iconBarL);
		g.add(iconBarR);
		iconOther = new HealthIcon('dad', false);
		iconOther.scale.set(0.6, 0.6);
		g.add(iconOther);
		iconBopSpr = new FlxSprite();
		g.add(iconBopSpr);
	}

	function loadIconFaces():Void
	{
		iconFaces.load(doc.data.healthicon != null ? doc.data.healthicon : "face");
		iconDirty = false;
		showFaces();
	}

	function showFaces():Void
	{
		if (iconPixelCheck == null)
			return;
		iconPixelCheck.checked = iconFaces.pixel;
		for (i in 0...3)
		{
			var f = iconFaces.faces[i];
			// (a hidden sprite in a tab is shown again with the tab, so empty faces get an empty picture)
			if (f == null)
				faceSprites[i].makeGraphic(1, 1, 0x00000000);
			else
			{
				faceSprites[i].loadGraphic(f);
				faceSprites[i].setGraphicSize(88);
				faceSprites[i].updateHitbox();
				faceSprites[i].antialiasing = !iconFaces.pixel;
			}
			faceNotes[i].text = f == null ? (i == 1 ? "(normal face)" : (i == 2 ? "(none)" : "(empty)")) : "";
		}
		if (iconFaces.faces[0] != null)
		{
			var count = iconFaces.faces[2] != null ? 3 : 2;
			iconBopSpr.loadGraphic(iconFaces.sheet(), true, hud.IconFaces.FACE, hud.IconFaces.FACE);
			iconBopSpr.animation.add("i", count == 3 ? [0, 1, 2] : [0, 1], 0, false, true);
			iconBopSpr.animation.play("i");
			iconBopSpr.antialiasing = !iconFaces.pixel;
		}
		else
			iconBopSpr.makeGraphic(1, 1, 0x00000000);
	}

	function importFace(i:Int):Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			var bmp = openfl.display.BitmapData.fromFile(path);
			if (bmp == null)
			{
				toast.show("Could not read that picture", UI.WARN);
				return;
			}
			iconFaces.setFace(i, bmp);
			iconDirty = true;
			showFaces();
			toast.show("Face added: press \"Save icon\" to keep it", UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a PNG for this face");
		#end
	}

	function saveIconFaces():Void
	{
		var p = iconFaces.save(doc.name);
		if (p == null)
		{
			toast.show("Add a normal face first", UI.WARN);
			return;
		}
		iconDirty = false;
		shownIcon = null;
		change("Health icon", function() doc.data.healthicon = doc.name);
		iconDrop.setOptions(listIcons());
		iconDrop.setSelected(doc.name);
		toast.show("Icon saved (" + p + ") and set as " + doc.name + "'s icon", UI.GOOD, 3);
	}

	/** Bar preview with the icon bopping (called every frame). **/
	function updateIconPreview(elapsed:Float):Void
	{
		if (iconBarL == null || curTab != 3)
			return;
		iconClock += elapsed;
		var b = Std.int(iconClock / 0.6);
		if (b != iconBeat)
		{
			iconBeat = b;
			iconBop.beat(b);
		}
		iconBop.update(elapsed);
		var c:Array<Int> = doc.data.healthbar_colors;
		iconBarR.color = FlxColor.fromRGB(c[0], c[1], c[2]);
		iconBarL.color = 0xFFAF66CE;
		var health = 1 + Math.sin(iconClock * 0.8) * 0.95;
		for (spr in [(iconOther : FlxSprite), iconBopSpr])
		{
			spr.scale.set(0.5 * iconBop.mult, 0.5 * iconBop.mult);
			spr.updateHitbox();
			spr.angle = iconBop.angle;
			spr.y = iconBarL.y + 7 - spr.height / 2;
		}
		iconOther.x = iconBarL.x - iconOther.width / 2;
		iconBopSpr.x = iconBarR.x + iconBarR.width - iconBopSpr.width / 2;
		iconOther.setMood(2 - health);
		if (iconBopSpr.animation.curAnim != null)
			iconBopSpr.animation.curAnim.curFrame = if (health < 0.4) 1 else if (health > 1.6 && iconFaces.faces[2] != null) 2 else 0;
	}

	function setColor(channel:Int, v:Float):Void
	{
		doc.record("Health bar colour");
		var c:Array<Int> = doc.data.healthbar_colors;
		c[channel] = Std.int(v);
		refreshLook();
	}

	function autoColor():Void
	{
		var key = 'images/icons/icon-' + doc.data.healthicon + '.png';
		if (!Paths.exists(key))
			key = 'images/icons/' + doc.data.healthicon + '.png';
		var g = Paths.image(key.substr(7, key.length - 11));
		var bmp:openfl.display.BitmapData = null;
		if (Std.isOfType(g, String))
			bmp = openfl.utils.Assets.getBitmapData(g);
		else if (Std.isOfType(g, flixel.graphics.FlxGraphic))
			bmp = (cast g : flixel.graphics.FlxGraphic).bitmap;
		if (bmp == null)
		{
			toast.show("No icon picture found", UI.WARN);
			return;
		}
		var half = bmp.width >= bmp.height * 2 ? Std.int(bmp.width / 2) : -1;
		var c = CoolUtil.dominantColor(bmp, half);
		doc.record("Health bar colour (from icon)");
		doc.data.healthbar_colors = [(c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF];
		refreshAll();
		toast.show("Colour picked from the icon", UI.GOOD);
	}

	function refreshLook():Void
	{
		var c:Array<Int> = doc.data.healthbar_colors;
		var col:FlxColor = FlxColor.fromRGB(c[0], c[1], c[2]);
		colorSwatch.color = col;
		var other = others.get(slot == "player" ? "opponent" : "player");
		var otherCol:FlxColor = other != null ? other.healthColor : 0xFF31B0D1;
		barPreviewL.color = slot == "player" ? otherCol : col;
		barPreviewR.color = slot == "player" ? col : otherCol;
		if (shownIcon != doc.data.healthicon && iconPreview != null)
		{
			shownIcon = doc.data.healthicon;
			var key = Paths.exists('images/icons/icon-' + shownIcon + '.png') ? 'icons/icon-' + shownIcon : (Paths.exists('images/icons/' + shownIcon
				+ '.png') ? 'icons/' + shownIcon : 'icons/icon-face');
			var g = Paths.image(key);
			// Normal face = left half, losing face = right half (or the same picture if there is only one)
			for (k in 0...2)
			{
				var spr = k == 0 ? iconPreview : iconPreviewLose;
				spr.loadGraphic(g);
				var size = Std.int(spr.height);
				var twoFaces = spr.width >= size * 2;
				spr.loadGraphic(g, true, twoFaces ? Std.int(spr.width / 2) : Std.int(spr.width), size);
				spr.animation.frameIndex = k == 1 && twoFaces ? 1 : 0;
				spr.setGraphicSize(90);
				spr.updateHitbox();
				spr.antialiasing = !shownIcon.endsWith('-pixel');
			}
		}
	}

	// =====================================================================
	// Undo, refresh
	// =====================================================================

	function undo():Void
	{
		var l = doc.undo();
		if (l != null)
			toast.show("Undo: " + l, null, 1.3);
		curAnim = Std.int(Math.min(curAnim, doc.anims().length - 1));
		rebuildWorld();
	}

	function redo():Void
	{
		var l = doc.redo();
		if (l != null)
			toast.show("Redo: " + l, null, 1.3);
		curAnim = Std.int(Math.min(curAnim, doc.anims().length - 1));
		rebuildWorld();
	}

	function refreshAll():Void
	{
		refreshPanels();
		rebuildThumbs();
	}

	function refreshPanels():Void
	{
		var d = doc.data;
		imageField.text = d.image;
		var fmt = Paths.atlasFormat(d.image);
		atlasInfo.text = fmt == "" ? "No animation data found next to the picture." : "Animation data: " + fmt.toUpperCase() + " ("
			+ (char.frames != null ? char.frames.frames.length : 0) + " frames, " + atlasPrefixes().length + " animations in the sheet)";
		scaleStep.setValue(d.scale);
		flipCheck.checked = d.flip_x == true;
		aaCheck.checked = d.no_antialiasing != true;
		singStep.setValue(d.sing_duration);
		posX.setValue(d.position[0]);
		posY.setValue(d.position[1]);
		camX.setValue(d.camera_position[0]);
		camY.setValue(d.camera_position[1]);

		var names = [for (a in doc.anims()) Std.string(a.anim)];
		animDrop.setOptions(names);
		ghostDrop.setOptions(names);
		ghostDrop.setSelected(ghostAnim);
		var a = doc.anim(curAnim);
		if (a != null)
		{
			animDrop.setSelected(a.anim);
			animNameField.text = a.anim;
			prefixDrop.setOptions(atlasPrefixes());
			prefixDrop.setSelected(a.name);
			prefixField.text = a.name;
			fpsStep.setValue(a.fps);
			loopCheck.checked = a.loop == true;
			var ind:Array<Int> = a.indices;
			indicesField.text = ind != null && ind.length > 0 ? ind.join(",") : "";
			offX.setValue(a.offsets[0]);
			offY.setValue(a.offsets[1]);
			if (char.alpha == 1)
				animWarn.text = char.animation.getByName(a.anim) == null ? 'No frames in the sheet start with "${a.name}". Pick one in "Frames from".' : "";
		}
		else
		{
			animDrop.setSelected("");
			animWarn.text = "This character has no animations. Press New.";
		}

		iconDrop.setOptions(listIcons());
		iconDrop.setSelected(d.healthicon);
		if (loadedIcon != d.healthicon && !iconDirty)
		{
			loadedIcon = d.healthicon;
			loadIconFaces();
		}
		var c:Array<Int> = d.healthbar_colors;
		colR.setValue(c[0]);
		colG.setValue(c[1]);
		colB.setValue(c[2]);
		splashDrop.setSelected(d.note_splash == null || d.note_splash == "" ? "Default" : (d.note_splash == "none" ? "None" : d.note_splash));
		costumeField.text = d.costume_of != null ? d.costume_of : "";
		var base = d.costume_of != null && d.costume_of != "" ? d.costume_of : doc.name;
		var family = [for (n in listFiles("characters")) if (n != doc.name && costumeBaseOf(n) == base) n];
		var isCostume = base != doc.name;
		costumeList.text = (isCostume ? "This is a costume of " + base + ".\n" : "") + (family.length == 0 ? (isCostume ? "No other costumes." : "No costumes yet.") : (isCostume ? "Other costumes: " : "Costumes of " + base + ": ") + family.join(", "));
		refreshLook();
	}

	static function costumeBaseOf(name:String):String
	{
		var raw = Paths.getText('characters/' + name + '.json');
		if (raw == null || raw.indexOf("costume_of") < 0)
			return null;
		try
		{
			var d:Dynamic = Json.parse(raw);
			return d.costume_of;
		}
		catch (e:Dynamic)
			return null;
	}

	function refreshTexts():Void
	{
		titleText.text = doc.name + (doc.path != null ? "  ·  " + doc.path : "  ·  new") + (doc.isDirty() ? "  ·  ● unsaved" : "  ·  saved") + "   ";
		titleText.color = doc.isDirty() ? UI.WARN : UI.TEXT_QUIET;
		var cur = char.animation.curAnim;
		frameText.text = cur == null ? "" : "Frame " + (cur.curFrame + 1) + " / " + cur.numFrames;
		playBtn.setText(playing ? "❚❚" : "▶");
		if (playing && cur != null && cur.finished)
			char.playAnim(cur.name, true); // keep looping the preview
		var a = doc.anim(curAnim);
		fpsAvg = fpsAvg * 0.95 + (FlxG.elapsed > 0 ? 1 / FlxG.elapsed : 60) * 0.05;
		statusText.text = Math.round(fpsAvg) + " FPS  ·  " + (a != null ? 'Animation "${a.anim}"  ·  offset ${a.offsets[0]}, ${a.offsets[1]}  ·  ' : "") + "Position "
			+ doc.data.position[0] + ", " + doc.data.position[1] + "  ·  Zoom " + Math.round(camPreview.zoom * 100) + "%";
		hintText.text = dragMode == 1 ? "Moving the pose · release to finish · Ctrl+Z undoes" : (dragMode == 2 ? "Moving the whole character" : "Drag: line up this pose (offset) · Shift+drag: move the character · right-drag: pan · wheel: zoom · arrows: nudge · Space: play · , .: frames · W/S: animation · G: ghost · R: reset view · F1: help");
	}

	// ----- Timeline -----

	function rebuildThumbs():Void
	{
		for (t in thumbs)
		{
			remove(t, true);
			t.destroy();
		}
		for (t in thumbLabels)
		{
			remove(t, true);
			t.destroy();
		}
		thumbs = [];
		thumbLabels = [];
		var a = doc.anim(curAnim);
		thumbFrames = a == null ? [] : framesOf(a.name, a.indices);
		var maxVisible = Std.int((PW - 12) / (THUMB + 10));
		thumbScroll = Std.int(Math.max(0, Math.min(thumbScroll, thumbFrames.length - maxVisible)));
		for (k in 0...Std.int(Math.min(maxVisible, thumbFrames.length - thumbScroll)))
		{
			var f = thumbFrames[thumbScroll + k];
			var tx = PX + 8 + k * (THUMB + 10), ty = TL_Y + 14;
			var bg = new FlxSprite(tx, ty).makeGraphic(THUMB, THUMB, 0xFF1C1E23);
			add(bg);
			thumbs.push(bg);
			var s = new FlxSprite(tx, ty);
			s.frames = char.frames;
			s.animation.frameIndex = f.idx;
			var fw = s.frame.sourceSize.x, fh = s.frame.sourceSize.y;
			var sc = Math.min(THUMB / fw, THUMB / fh);
			s.scale.set(sc, sc);
			s.updateHitbox();
			s.x = tx + (THUMB - s.width) / 2;
			s.y = ty + (THUMB - s.height) / 2;
			s.antialiasing = true;
			add(s);
			thumbs.push(s);
			var l = UI.text(tx, ty + THUMB + 2, THUMB, (thumbScroll + k + 1) + " · #" + f.num, 10, UI.TEXT_QUIET);
			l.alignment = CENTER;
			add(l);
			thumbLabels.push(l);
		}
	}

	function scrollThumbs(d:Int):Void
	{
		thumbScroll += d * 5;
		rebuildThumbs();
	}

	function updateTimeline():Void
	{
		var cur = char.animation.curAnim;
		var a = doc.anim(curAnim);
		var visible = cur != null && a != null && cur.name == a.anim;
		var k = visible ? cur.curFrame - thumbScroll : -1;
		var maxVisible = Std.int((PW - 12) / (THUMB + 10));
		thumbSel.visible = visible && k >= 0 && k < maxVisible && k < thumbFrames.length - thumbScroll;
		thumbHead.visible = thumbSel.visible;
		if (thumbSel.visible)
		{
			thumbSel.setPosition(PX + 5 + k * (THUMB + 10), TL_Y + 11);
			thumbHead.setPosition(thumbSel.x, TL_Y + 4);
		}
		// Click a thumbnail to show that frame
		if (FlxG.mouse.justPressed && UI.popup == null && FlxG.mouse.screenY >= TL_Y + 14 && FlxG.mouse.screenY < TL_Y + 14 + THUMB
			&& FlxG.mouse.screenX >= PX + 8)
		{
			var i = Std.int((FlxG.mouse.screenX - PX - 8) / (THUMB + 10)) + thumbScroll;
			if (cur != null && i >= 0 && i < cur.numFrames && i < thumbFrames.length)
			{
				playing = false;
				cur.paused = true;
				cur.curFrame = i;
			}
		}
	}

	// =====================================================================
	// Files
	// =====================================================================

	static function listFiles(folder:String):Array<String>
	{
		var out:Array<String> = [];
		#if sys
		var roots = [for (m in Paths.modDirs) m + folder];
		roots.push("assets/" + folder);
		for (r in roots)
			if (sys.FileSystem.exists(r) && sys.FileSystem.isDirectory(r))
				for (f in sys.FileSystem.readDirectory(r))
					if (f.endsWith(".json"))
					{
						var n = f.substr(0, f.length - 5);
						if (out.indexOf(n) < 0)
							out.push(n);
					}
		#end
		out.sort(function(a, b) return a.toLowerCase() < b.toLowerCase() ? -1 : 1);
		return out;
	}

	static function listIcons():Array<String>
	{
		var out:Array<String> = [];
		#if sys
		var roots = [for (m in Paths.modDirs) m + "images/icons"];
		roots.push("assets/images/icons");
		for (r in roots)
			if (sys.FileSystem.exists(r))
				for (f in sys.FileSystem.readDirectory(r))
					if (f.endsWith(".png"))
					{
						var n = f.substr(0, f.length - 4);
						if (n.startsWith("icon-"))
							n = n.substr(5);
						if (out.indexOf(n) < 0)
							out.push(n);
					}
		#end
		out.sort(function(a, b) return a < b ? -1 : 1);
		return out;
	}

	static function listSplashes():Array<String>
	{
		var out = ["Default", "None"];
		#if sys
		var roots = [for (m in Paths.modDirs) m + "images"];
		roots.push("assets/images");
		for (r in roots)
			if (sys.FileSystem.exists(r))
				for (f in sys.FileSystem.readDirectory(r))
					if (f.toLowerCase().indexOf("splash") >= 0 && f.endsWith(".png") && f != "noteSplashes.png" && f != "HURTnoteSplashes.png")
						out.push(f.substr(0, f.length - 4));
		#end
		return out;
	}

	function save():Void
	{
		if (doc.path == null || !doc.path.endsWith(".json"))
		{
			saveAsPrompt();
			return;
		}
		// the game's own files are never changed: saved into the mod you are working on
		var target = Paths.saveTarget(doc.path, "characters/" + doc.name + ".json");
		if (target != doc.path)
			doc.path = target;
		writeTo(doc.path);
	}

	function writeTo(path:String):Void
	{
		#if sys
		try
		{
			var dir = path.substr(0, path.lastIndexOf("/"));
			if (!sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			if (sys.FileSystem.exists(path) && !backedUp.exists(path))
			{
				var bdir = "backups/characters";
				if (!sys.FileSystem.exists(bdir))
					sys.FileSystem.createDirectory(bdir);
				var stamp = DateTools.format(Date.now(), "%Y%m%d-%H%M%S");
				sys.io.File.saveContent(bdir + "/" + doc.name + "_" + stamp + "_original.json", sys.io.File.getContent(path));
				backedUp.set(path, true);
			}
			sys.io.File.saveContent(path, doc.toJson());
			doc.path = path;
			doc.markSaved();
			toast.show("Saved " + path, UI.GOOD);
		}
		catch (e:Dynamic)
		{
			UIDialog.message("Could not save", 'Saving $path failed:\n$e');
		}
		#end
	}

	static var backedUp:Map<String, Bool> = new Map();

	function saveAsPrompt():Void
	{
		UIDialog.prompt("Save character as", "Character name (the file will be mods/characters/<name>.json):", doc.name, function(v)
		{
			v = v.trim().toLowerCase().replace(" ", "-");
			if (v == "")
				return;
			var path = Paths.savePath("characters/" + v + ".json");
			var doIt = function()
			{
				doc.name = v;
				writeTo(path);
			};
			#if sys
			if (sys.FileSystem.exists(path) && path != doc.path)
			{
				UIDialog.confirm("Replace?", '$path already exists. Replace it?', "Replace", doIt);
				return;
			}
			#end
			doIt();
		});
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!doc.isDirty())
		{
			then();
			return;
		}
		UIDialog.confirm("Unsaved changes", '"${doc.name}" has unsaved changes. They will be lost.', "Discard changes", then);
	}

	function openPrompt():Void
	{
		AssetPickerPopup.show("char", doc.name, AssetLists.forKind("char"), function(v) confirmDiscard(function() openCharacter(v)), PX + 300, PY + 40);
	}

	function newCharacterPrompt():Void
	{
		confirmDiscard(function()
		{
			UIDialog.prompt("New character", "Name of the new character:", "", function(v)
			{
				v = v.trim().toLowerCase().replace(" ", "-");
				if (v == "")
					return;
				doc = CharDoc.blank(v, "");
				curAnim = 0;
				ghostAnim = "idle";
				rebuildWorld(true);
				toast.show("Now pick a spritesheet (Character > Choose…) or import PNG poses (File menu)", UI.GOOD, 4);
				selectTab(0);
			});
		});
	}

	function newCostumePrompt():Void
	{
		UIDialog.prompt("New costume", "Costume name (the new character will be " + doc.name + "-<costume>):", "christmas", function(v)
		{
			v = v.trim().toLowerCase().replace(" ", "-");
			if (v == "")
				return;
			var base = doc.data.costume_of != null && doc.data.costume_of != "" ? doc.data.costume_of : doc.name;
			var copy:Dynamic = Json.parse(doc.snapshot());
			copy.costume_of = base;
			var name = base + "-" + v;
			doc = new CharDoc(name, copy, null);
			writeTo(Paths.savePath("characters/" + name + ".json"));
			rebuildWorld();
			toast.show('Costume "$name" created. Pick its spritesheet in the Character tab.', UI.GOOD, 4);
		});
	}

	/** Pick a spritesheet picture; copy it (and its data file) into mods/images/characters if it is outside the game. **/
	function chooseSheet():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var key = imageKeyFor(path);
			if (key == null)
			{
				UIDialog.message("Could not use this picture", "Only .png spritesheets with an .xml, .json or .txt file next to them can be used.");
				return;
			}
			change("Spritesheet", function() doc.data.image = key, true);
			toast.show("Spritesheet: " + key, UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a spritesheet (.png)");
		#end
	}

	/** images/ key for a picture on disk, copying it into the mods folder when needed. **/
	static function imageKeyFor(path:String):String
	{
		#if sys
		if (!path.toLowerCase().endsWith(".png"))
			return null;
		var base = path.substr(0, path.length - 4);
		var dataExt:String = null;
		for (e in ["xml", "json", "txt"])
			if (sys.FileSystem.exists(base + "." + e))
			{
				dataExt = e;
				break;
			}
		if (dataExt == null)
			return null;
		var cwd = Sys.getCwd().replace("\\", "/");
		var rel = path.startsWith(cwd) ? path.substr(cwd.length) : path;
		for (root in ["assets/images/"].concat([for (d in Paths.modDirs) d + "images/"]))
		{
			var i = rel.indexOf(root);
			if (i >= 0)
				return rel.substring(i + root.length, rel.length - 4);
		}
		var file = base.substr(base.lastIndexOf("/") + 1);
		var dest = Paths.savePath("images/characters/");
		if (!sys.FileSystem.exists(dest))
			sys.FileSystem.createDirectory(dest);
		sys.io.File.copy(path, dest + file + ".png");
		sys.io.File.copy(base + "." + dataExt, dest + file + "." + dataExt);
		return "characters/" + file;
		#else
		return null;
		#end
	}

	function importIcon():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelect.add(function(path:String)
		{
			path = path.replace("\\", "/");
			var dest = Paths.savePath("images/icons/");
			if (!sys.FileSystem.exists(dest))
				sys.FileSystem.createDirectory(dest);
			sys.io.File.copy(path, dest + "icon-" + doc.name + ".png");
			change("Health icon", function() doc.data.healthicon = doc.name);
			toast.show("Icon saved as " + dest + "icon-" + doc.name + ".png", UI.GOOD);
		});
		fd.browse(lime.ui.FileDialogType.OPEN, "png", null, "Choose a health icon (.png)");
		#end
	}

	function importPoses():Void
	{
		#if desktop
		var fd = new lime.ui.FileDialog();
		fd.onSelectMultiple.add(function(paths:Array<String>) openPoseImport([for (p in paths) p.replace("\\", "/")]));
		fd.browse(lime.ui.FileDialogType.OPEN_MULTIPLE, "png", null, "Choose pose pictures (.png)");
		#end
	}

	function openPoseImport(paths:Array<String>):Void
	{
		{
			new PoseImportPopup(paths, doc.name, function(result)
			{
				// result: the new sheet key and the animations made from the pictures
				change("Import poses", function()
				{
					doc.data.image = result.image;
					var list:Array<Dynamic> = doc.anims();
					for (a in result.anims)
					{
						var i = doc.animIndex(a.anim);
						if (i >= 0)
							list[i] = a;
						else
							list.push(a);
					}
					if (doc.data.healthicon == "face" && Paths.exists('images/icons/icon-' + doc.name + '.png'))
						doc.data.healthicon = doc.name;
				});
				curAnim = Std.int(Math.max(0, doc.animIndex("idle")));
				ghostAnim = doc.animIndex("idle") >= 0 ? "idle" : ghostAnim;
				rebuildWorld(true);
				toast.show("Imported " + result.anims.length + " animations into " + result.image, UI.GOOD, 3);
			}).open();
		}
	}

	function exitEditor():Void
	{
		confirmDiscard(function()
		{
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			if (returnTo == "chart" && editors.chart.ChartEditorState.session != null)
				FlxG.switchState(new editors.chart.ChartEditorState());
			else
				editors.EditorHubState.back();
		});
	}

	// ----- Test in a song -----

	function testInSong():Void
	{
		var songs = editors.chart.ChartEditorState.listGameSongs();
		new UIListPopup(PX + 300, PY + 40, 300, songs, "bopeebo", function(song)
		{
			var go = function()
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
				switch (slot)
				{
					case "player":
						PlayState.SONG.player1 = doc.name;
					case "gf":
						PlayState.SONG.gfVersion = doc.name;
					default:
						PlayState.SONG.player2 = doc.name;
				}
				PlayState.isStoryMode = false;
				PlayState.storyDifficulty = 1;
				PlayState.charEditorReturn = doc.name;
				FlxG.mouse.visible = false;
				FlxG.switchState(new PlayState());
			};
			if (doc.isDirty() || doc.path == null)
				UIDialog.confirm("Save first", "The game loads characters from their file, so the character is saved before testing.", "Save and test",
					function()
					{
						save();
						if (!doc.isDirty())
							go();
					});
			else
				go();
		}).open();
	}

	// ----- Menus -----

	function fileMenu():Array<UIMenuItem>
	{
		return [
			{label: "New character…", action: newCharacterPrompt},
			{label: "Open character…", shortcut: "Ctrl+O", action: openPrompt},
			{label: "Save", shortcut: "Ctrl+S", action: save},
			{label: "Save as…", action: saveAsPrompt},
			{label: "", separator: true},
			{label: "Import poses from PNG pictures…", action: importPoses},
			{label: "Reload from file", action: function() confirmDiscard(function() openCharacter(doc.name))},
			{label: "", separator: true},
			{label: "Exit editor", shortcut: "Ctrl+Esc", action: exitEditor}
		];
	}

	function editMenu():Array<UIMenuItem>
	{
		return [
			{label: "Undo", shortcut: "Ctrl+Z", action: undo, enabled: doc.canUndo},
			{label: "Redo", shortcut: "Ctrl+Y", action: redo, enabled: doc.canRedo}
		];
	}

	function viewMenu():Array<UIMenuItem>
	{
		return [
			{
				label: "Ghost pose",
				shortcut: "G",
				action: function()
				{
					showGhost = !showGhost;
					rebuildWorld();
				},
				checked: function() return showGhost
			},
			{
				label: "Stage",
				action: function()
				{
					showStage = !showStage;
					rebuildWorld();
				},
				checked: function() return showStage
			},
			{
				label: "Other characters",
				action: function()
				{
					showOthers = !showOthers;
					rebuildWorld();
				},
				checked: function() return showOthers
			},
			{
				label: "Game camera view",
				action: function() showViewBox = !showViewBox,
				checked: function() return showViewBox
			},
			{label: "Reset view", shortcut: "R", action: focusView}
		];
	}

	function testMenu():Array<UIMenuItem>
	{
		return [{label: "Play a song with this character…", action: testInSong}];
	}

	function helpMenu():Array<UIMenuItem>
	{
		return [{label: "How to use the character editor", shortcut: "F1", action: showHelp}];
	}

	function showHelp():Void
	{
		UIDialog.message("Character editor", "• Pick an animation in the Animation tab, or with W / S.\n"
			+ "• Drag the character to line its pose up with the faded ghost (that changes the animation's offset). Arrow keys nudge by 1 (Shift: 10).\n"
			+ "• Shift+drag moves the whole character (its position). The red cross is where the game camera looks; the white box is what the game shows.\n"
			+ "• The strip at the bottom shows the frames: click one to see it, then Move / Hold / Remove to change the animation.\n"
			+ "• Look tab: health icon, health bar colour (or pick it from the icon), note splashes and costumes.\n"
			+ "• File > Import poses: make a character from separate PNG pictures.\n"
			+ "• Test > Play a song to try the character in the game. Esc in the song comes back here.\n"
			+ "• Right-drag pans, mouse wheel zooms, R resets the view. Ctrl+S saves, Ctrl+Z undoes.");
	}

	override function destroy()
	{
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = options.Settings.showFPS;
		super.destroy();
	}
}
