package editors.dialogue;

import dialogue.DialogueData;
import dialogue.DialoguePlayer;
import editors.AssetPicker;
import editors.ui.UI;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import haxe.Json;

using StringTools;

/**
	Dialogue editor (Stage 4): write a song's dialogue, pick who says each line and how, edit the
	speakers' portraits, and see it in a preview drawn by the same code the game uses.
	Saves Psych Engine's dialogue JSON (data/<song>/dialogue.json, or dialogueEnd.json for after the song).
**/
class DialogueEditorState extends MusicBeatState
{
	/** Where Esc goes back to: "chart" (the chart editor, still open) or "menu". **/
	public static var returnTo:String = "hub";

	static inline var PX:Int = 316;
	static inline var PY:Int = 34;
	static inline var PW:Int = 956;
	static inline var PH:Int = 538;
	static inline var LIST_ROWS:Int = 9;
	static inline var ROW_H:Int = 20;

	var songId:String;
	var end:Bool;
	var doc:DialogueFile;
	var cur:Int = 0;
	var savedText:String = "";
	var savedPortraits:Map<String, String> = new Map();

	var camPreview:FlxCamera;
	var camUI:FlxCamera;
	var previewLayer:FlxGroup;
	var preview:DialoguePlayer;
	var playing:DialoguePlayer;

	var stopRequested:Bool = false;
	var undoStack:Array<String> = [];
	var redoStack:Array<String> = [];

	var toast:UIToast;
	var tabButtons:Array<UIButton> = [];
	var tabGroups:Array<FlxSpriteGroup> = [];
	var titleText:FlxText;
	var hintText:FlxText;
	var problemText:FlxText;

	// Lines tab
	var listRows:Array<FlxText> = [];
	var listHl:FlxSprite;
	var listScroll:Int = 0;
	var listY:Float = 0;
	var speakerField:UITextField;
	var speakerLabel:FlxText;
	var exprDrop:UIDropdown;
	var stateDrop:UIDropdown;
	var textField:UITextField;
	var speedStep:UIStepper;
	var soundField:UITextField;

	// File tab
	var songLabel:FlxText;
	var whichDrop:UIDropdown;
	var boxDrop:UIDropdown;
	var musicField:UITextField;
	var fileInfo:FlxText;

	// Portrait tab
	var pTitle:FlxText;
	var pImage:UITextField;
	var pPos:UIDropdown;
	var pScale:UIStepper;
	var pX:UIStepper;
	var pY:UIStepper;
	var pSmooth:UICheckbox;
	var pExpr:UIDropdown;
	var pTalk:UIDropdown;
	var pIdle:UIDropdown;
	var pOnce:UICheckbox;
	var pTalkX:UIStepper;
	var pTalkY:UIStepper;
	var pExprSel:String = "";

	static var BOX_LABELS = ["Pixel (Week 6)", "Pixel, angry (Roses)", "Pixel, evil (Thorns)", "Normal"];
	static var BOX_VALUES = ["pixel", "pixel-angry", "pixel-evil", "normal"];

	public function new(?songId:String, end:Bool = false)
	{
		super();
		this.songId = songId == null || songId == "" ? "senpai" : Paths.formatSong(songId);
		this.end = end;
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
		// The preview shows the 1280x720 game screen at 956 px wide
		camPreview = new FlxCamera(PX, PY, PW, PH);
		camPreview.bgColor = 0xFF2A2C33;
		// Zoom set afterwards keeps the window's size and shows more of the world (the whole 1280x720 screen);
		// the scroll lines the screen's top-left corner up with the window's.
		var z = PW / FlxG.width;
		camPreview.zoom = z;
		camPreview.scroll.set(-0.5 * PW * (1 - 1 / z), -0.5 * PH * (1 - 1 / z));
		camUI = new FlxCamera(0, 0, FlxG.width, FlxG.height);
		camUI.bgColor = 0x00000000;
		FlxG.cameras.add(camPreview, false);
		FlxG.cameras.add(camUI, true);
		FlxG.cameras.setDefaultDrawTarget(FlxG.camera, false);

		previewLayer = new FlxGroup();
		previewLayer.cameras = [camPreview];
		add(previewLayer);

		buildChrome();
		buildPanels();
		toast = new UIToast();
		add(toast);
		add(new UITooltip());

		PortraitFile.overrides = new Map();
		loadSong(songId, end);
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

		// Under the preview: play controls and problems
		var by = PY + PH + 8;
		add(new UIButton(PX, by, 150, 26, "▶ Play from this line", function() playFrom(cur), "Play the dialogue here, from the selected line (Space). Any key = next line, Esc = stop."));
		add(new UIButton(PX + 156, by, 150, 26, "▶ Play from the start", function() playFrom(0), "Play the whole dialogue"));
		problemText = UI.text(PX + 320, by + 2, PW - 320, "", 11, 0xFFFF8080);
		add(problemText);
		hintText = UI.text(12, 690, FlxG.width - 24, "Up/Down: line · Space: play · Ctrl+S: save · Ctrl+Z/Y: undo/redo · Esc: back", 12, UI.TEXT);
		add(hintText);
	}

	inline function label(g:FlxSpriteGroup, x:Float, y:Float, t:String, ?quiet:Bool = true, w:Float = 280):FlxText
	{
		var l = UI.text(x, y, w, t, 12, quiet ? UI.TEXT_QUIET : UI.TEXT);
		g.add(l);
		return l;
	}

	function buildPanels():Void
	{
		var names = ["Lines", "File", "Portrait"];
		for (i in 0...names.length)
		{
			var idx = i;
			var b = new UIButton(14 + i * 97, PY + 6, 95, 24, names[i], function() selectTab(idx));
			tabButtons.push(b);
			add(b);
			var g = new FlxSpriteGroup();
			tabGroups.push(g);
			add(g);
		}
		buildLinesTab(tabGroups[0]);
		buildFileTab(tabGroups[1]);
		buildPortraitTab(tabGroups[2]);
		selectTab(0);
	}

	function selectTab(i:Int):Void
	{
		for (k in 0...tabGroups.length)
		{
			tabGroups[k].visible = tabGroups[k].active = (k == i);
			tabButtons[k].toggled = (k == i);
		}
		refreshPanels();
	}

	// ---------------------------------------------------------------------
	// Lines tab
	// ---------------------------------------------------------------------

	function buildLinesTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		listY = y;
		g.add(UI.box(x - 2, y - 2, 286, LIST_ROWS * ROW_H + 4, UI.INPUT_BG, UI.BORDER));
		listHl = UI.rect(x, y, 282, ROW_H, UI.BUTTON_HOVER);
		g.add(listHl);
		for (i in 0...LIST_ROWS)
		{
			var t = UI.text(x + 4, y + i * ROW_H + 2, 276, "", 11);
			t.wordWrap = false;
			listRows.push(t);
			g.add(t);
		}
		y += LIST_ROWS * ROW_H + 8;
		var bw = 54;
		g.add(new UIButton(x, y, bw, 22, "Add", addLine, "New line after this one (same speaker)", 11));
		g.add(new UIButton(x + (bw + 3), y, bw, 22, "Copy", duplicateLine, "Duplicate this line", 11));
		g.add(new UIButton(x + (bw + 3) * 2, y, bw, 22, "Delete", deleteLine, "Delete this line", 11));
		g.add(new UIButton(x + (bw + 3) * 3, y, bw, 22, "▲ Up", function() moveLine(-1), "Move this line up", 11));
		g.add(new UIButton(x + (bw + 3) * 4, y, 64, 22, "▼ Down", function() moveLine(1), "Move this line down", 11));
		y += 34;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));

		speakerLabel = label(g, x, y, "Speaker", true, 106);
		speakerField = new UITextField(x + 108, y - 2, 144, "", function(v) setSpeaker(v.trim()), "Who says this line: a portrait from images/dialogue/");
		g.add(speakerField);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("portrait", speakerField.text, setSpeaker), "Pick a portrait"));
		y += 28;
		label(g, x, y, "Expression");
		exprDrop = new UIDropdown(x + 108, y - 2, 174, ["talk"], "talk", function(v) editLine("Expression", function(l) l.expression = v),
			"The portrait's expression for this line (expressions are set up in the Portrait tab)");
		g.add(exprDrop);
		y += 28;
		label(g, x, y, "Box");
		stateDrop = new UIDropdown(x + 108, y - 2, 174, ["Normal", "Angry"], "Normal", function(v) editLine("Box state", function(l) l.boxState = v.toLowerCase()),
			"Angry: the box shakes (and turns red on the normal box)");
		g.add(stateDrop);
		y += 28;
		label(g, x, y, "Text  (\\n = new line)", true, 280);
		y += 18;
		textField = new UITextField(x, y, 282, "", function(v) editLine("Text", function(l) l.text = v), "What the speaker says. Type \\n to start a new line.");
		g.add(textField);
		y += 30;
		label(g, x, y, "Speed (s/letter)");
		speedStep = new UIStepper(x + 108, y - 2, 174, 0.04, 0.01, 0.005, 0.5, 3, function(v) editLine("Speed", function(l) l.speed = v),
			"Seconds per letter. 0.04 = the original Week 6 speed; smaller = faster.");
		g.add(speedStep);
		y += 28;
		label(g, x, y, "Typing sound");
		soundField = new UITextField(x + 108, y - 2, 144, "", function(v) editLine("Typing sound", function(l) l.sound = v.trim()),
			"Sound per letter (from sounds/). Blank = the usual one.");
		g.add(soundField);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("sound", soundField.text, function(v) editLine("Typing sound", function(l) l.sound = v)),
			"Pick a sound"));
	}

	// ---------------------------------------------------------------------
	// File tab
	// ---------------------------------------------------------------------

	function buildFileTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		label(g, x, y, "Song");
		songLabel = label(g, x + 108, y, "", false, 144);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("song", songId, function(v) confirmDiscard(function() loadSong(v, end))),
			"Open another song's dialogue"));
		y += 28;
		label(g, x, y, "Plays");
		whichDrop = new UIDropdown(x + 108, y - 2, 174, ["Before the song", "After the song"], "Before the song", function(v)
		{
			var e = v == "After the song";
			if (e != end)
				confirmDiscard(function() loadSong(songId, e));
		}, "Before: dialogue.json. After: dialogueEnd.json.");
		g.add(whichDrop);
		y += 28;
		label(g, x, y, "Box style");
		boxDrop = new UIDropdown(x + 108, y - 2, 174, BOX_LABELS, BOX_LABELS[3], function(v)
		{
			var i = BOX_LABELS.indexOf(v);
			if (i >= 0)
				editDoc("Box style", function() doc.box = BOX_VALUES[i]);
		}, "The dialogue box for the whole dialogue");
		g.add(boxDrop);
		y += 28;
		label(g, x, y, "Music");
		musicField = new UITextField(x + 108, y - 2, 144, "", function(v) editDoc("Music", function() doc.music = v.trim()), "Music during the dialogue (from music/). Blank = none.");
		g.add(musicField);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("music", musicField.text, function(v) editDoc("Music", function() doc.music = v)), "Pick music"));
		y += 36;
		g.add(new UIButton(x, y, 138, 24, "Save (Ctrl+S)", save));
		g.add(new UIButton(x + 144, y, 138, 24, "Import .txt", importTxt, "Read the song's original <song>Dialogue.txt (Week 6 style) into this dialogue"));
		y += 34;
		fileInfo = label(g, x, y, "", true, 284);
	}

	// ---------------------------------------------------------------------
	// Portrait tab
	// ---------------------------------------------------------------------

	function buildPortraitTab(g:FlxSpriteGroup):Void
	{
		var x = 18, y = PY + 40;
		pTitle = label(g, x, y, "", false, 284);
		y += 24;
		g.add(new UIButton(x, y, 138, 22, "New portrait…", newPortrait, "Make a new portrait and use it for this line", 11));
		g.add(new UIButton(x + 144, y, 138, 22, "Save portrait", savePortrait, "Save images/dialogue/<name>.json", 11));
		y += 32;
		label(g, x, y, "Picture");
		pImage = new UITextField(x + 108, y - 2, 144, "", function(v) editPortrait("Picture", function(p) p.image = v.trim()),
			"Spritesheet (png + xml) in images/dialogue/, or a path from images/ like characters/BOYFRIEND");
		g.add(pImage);
		g.add(new UIButton(x + 256, y - 2, 26, 22, "…", function() pick("portraitimage", pImage.text, function(v) editPortrait("Picture", function(p) p.image = v)),
			"Pick a picture"));
		y += 28;
		label(g, x, y, "Position");
		pPos = new UIDropdown(x + 108, y - 2, 174, ["left", "center", "right"], "left", function(v) editPortrait("Position", function(p) p.dialogue_pos = v),
			"Where on screen (plus the offset below)");
		g.add(pPos);
		y += 28;
		label(g, x, y, "Size");
		pScale = new UIStepper(x + 108, y - 2, 174, 0.7, 0.05, 0.05, 20, 2, function(v) editPortrait("Size", function(p) p.scale = v), "1 = the picture's own size");
		g.add(pScale);
		y += 28;
		label(g, x, y, "Offset X / Y");
		pX = new UIStepper(x + 108, y - 2, 85, 0, 10, -2000, 2000, 0, function(v) editPortrait("Offset X", function(p) p.position[0] = v));
		pY = new UIStepper(x + 197, y - 2, 85, 0, 10, -2000, 2000, 0, function(v) editPortrait("Offset Y", function(p) p.position[1] = v));
		g.add(pX);
		g.add(pY);
		y += 28;
		pSmooth = new UICheckbox(x, y, "Smooth pixels (off for pixel art)", true, function(v) editPortrait("Smoothing", function(p) p.no_antialiasing = !v));
		g.add(pSmooth);
		y += 30;
		g.add(UI.rect(x, y - 6, 280, 1, UI.BORDER));
		label(g, x, y, "Expression");
		pExpr = new UIDropdown(x + 108, y - 2, 174, ["talk"], "talk", function(v)
		{
			pExprSel = v;
			refreshPanels();
		}, "Pick an expression to edit");
		g.add(pExpr);
		y += 26;
		g.add(new UIButton(x, y, 90, 22, "Add", addExpression, "New expression", 11));
		g.add(new UIButton(x + 96, y, 90, 22, "Rename", renameExpression, null, 11));
		g.add(new UIButton(x + 192, y, 90, 22, "Delete", deleteExpression, null, 11));
		y += 30;
		label(g, x, y, "Talking anim");
		pTalk = new UIDropdown(x + 108, y - 2, 174, [""], "", function(v) editExpr("Talking animation", function(a) a.loop_name = v),
			"Animation (from the picture's sheet) while the text is typing");
		g.add(pTalk);
		y += 28;
		label(g, x, y, "Done anim");
		pIdle = new UIDropdown(x + 108, y - 2, 174, [""], "", function(v) editExpr("Done animation", function(a) a.idle_name = v),
			"Animation when the line has finished typing");
		g.add(pIdle);
		y += 28;
		pOnce = new UICheckbox(x, y, "Play once and hold (Week 6 style)", false, function(v) editExpr("Play once", function(a) a.once = v));
		g.add(pOnce);
		y += 28;
		label(g, x, y, "Anim offset");
		pTalkX = new UIStepper(x + 108, y - 2, 85, 0, 1, -1000, 1000, 0, function(v) editExpr("Offset", function(a)
		{
			a.loop_offsets[0] = Std.int(v);
			a.idle_offsets[0] = Std.int(v);
		}));
		pTalkY = new UIStepper(x + 197, y - 2, 85, 0, 1, -1000, 1000, 0, function(v) editExpr("Offset", function(a)
		{
			a.loop_offsets[1] = Std.int(v);
			a.idle_offsets[1] = Std.int(v);
		}));
		g.add(pTalkX);
		g.add(pTalkY);
	}

	// =====================================================================
	// Loading and saving
	// =====================================================================

	function loadSong(id:String, isEnd:Bool):Void
	{
		songId = Paths.formatSong(id);
		end = isEnd;
		var f = DialogueFile.forSong(songId, end);
		if (f == null)
		{
			f = new DialogueFile();
			var l = new DialogueLine();
			l.portrait = "bf";
			l.text = "";
			f.lines.push(l);
			toast.show("No " + DialogueFile.fileName(end) + " for " + songId + " yet: starting a new one", null, 3);
		}
		doc = f;
		cur = 0;
		listScroll = 0;
		undoStack = [];
		redoStack = [];
		PortraitFile.overrides = new Map();
		savedText = doc.toJsonText();
		rebuildPreview();
		refreshPanels();
	}

	/** Where this song's dialogue is saved: next to the song's chart (data/<song>/). **/
	function targetPath():String
	{
		var name = DialogueFile.fileName(end);
		if (doc.path != null && doc.path.endsWith("/" + name))
			return doc.path;
		var chart = Paths.resolve("data/" + songId + "/" + songId + ".json");
		if (chart != null)
			return Paths.saveTarget(chart.substr(0, chart.lastIndexOf("/") + 1) + name, "data/" + songId + "/" + name);
		return Paths.savePath("data/" + songId + "/" + name);
	}

	function isDirty():Bool
	{
		if (doc.toJsonText() != savedText)
			return true;
		for (n in PortraitFile.overrides.keys())
			if (PortraitFile.overrides.get(n).toJsonText() != savedPortraits.get(n))
				return true;
		return false;
	}

	function save():Void
	{
		#if sys
		var path = targetPath();
		try
		{
			writeWithBackup(path, doc.toJsonText());
			doc.path = path;
			doc.fromTxt = false;
			savedText = doc.toJsonText();
			var pn = 0;
			for (n in PortraitFile.overrides.keys())
				if (PortraitFile.overrides.get(n).toJsonText() != savedPortraits.get(n))
				{
					writePortrait(n);
					pn++;
				}
			toast.show("Saved " + path + (pn > 0 ? " and " + pn + " portrait" + (pn > 1 ? "s" : "") : ""), UI.GOOD, 3);
		}
		catch (e:Dynamic)
		{
			UIDialog.message("Couldn't save", Std.string(e));
		}
		refreshPanels();
		#end
	}

	static var backedUp:Map<String, Bool> = new Map();

	/** Writes a file; the first time a file that already existed is overwritten, a copy goes to backups/dialogue/. **/
	static function writeWithBackup(path:String, text:String):Void
	{
		#if sys
		var dir = path.substr(0, path.lastIndexOf("/"));
		if (dir != "" && !sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		if (sys.FileSystem.exists(path) && !backedUp.exists(path))
		{
			if (!sys.FileSystem.exists("backups/dialogue"))
				sys.FileSystem.createDirectory("backups/dialogue");
			var stamp = DateTools.format(Date.now(), "%Y%m%d-%H%M%S");
			var base = path.replace("/", "_");
			sys.io.File.saveContent("backups/dialogue/" + stamp + "_" + base, sys.io.File.getContent(path));
			backedUp.set(path, true);
		}
		sys.io.File.saveContent(path, text);
		#end
	}

	function writePortrait(name:String):Void
	{
		var p = PortraitFile.overrides.get(name);
		var key = "images/dialogue/" + name + ".json";
		var existing = Paths.resolve(key);
		var path = Paths.saveTarget(existing, key);
		writeWithBackup(path, p.toJsonText());
		savedPortraits.set(name, p.toJsonText());
	}

	function savePortrait():Void
	{
		var name = curLine() == null ? "" : curLine().portrait;
		if (!PortraitFile.overrides.exists(name))
		{
			toast.show("No changes to this portrait");
			return;
		}
		try
		{
			writePortrait(name);
			toast.show("Saved portrait " + name, UI.GOOD);
		}
		catch (e:Dynamic)
			UIDialog.message("Couldn't save", Std.string(e));
	}

	function importTxt():Void
	{
		var key = "data/" + songId + "/" + songId + "Dialogue.txt";
		var raw = Paths.getText(key);
		if (raw == null)
		{
			UIDialog.message("No text file", "This song has no " + songId + "Dialogue.txt.");
			return;
		}
		var t = DialogueFile.parseTxt(raw, songId);
		editDoc("Import .txt", function()
		{
			doc.lines = t.lines;
			doc.box = t.box;
			doc.music = t.music;
		});
		cur = 0;
		toast.show("Imported " + t.lines.length + " lines from " + songId + "Dialogue.txt");
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (!isDirty())
		{
			then();
			return;
		}
		UIDialog.confirm("Unsaved changes", "This dialogue has unsaved changes. They will be lost.", "Discard changes", then);
	}

	// =====================================================================
	// Editing (every change is one undo step)
	// =====================================================================

	function snapshot():String
	{
		var ps:Dynamic = {};
		for (n in PortraitFile.overrides.keys())
			Reflect.setField(ps, n, PortraitFile.overrides.get(n).toJsonText());
		return Json.stringify({doc: doc.toJsonText(), cur: cur, portraits: ps});
	}

	function restore(snap:String):Void
	{
		var o:Dynamic = Json.parse(snap);
		var path = doc.path, fromTxt = doc.fromTxt;
		doc = DialogueFile.fromJsonText(o.doc);
		doc.path = path;
		doc.fromTxt = fromTxt;
		cur = Std.int(Math.min(o.cur, doc.lines.length - 1));
		var changed = [for (n in PortraitFile.overrides.keys()) n];
		PortraitFile.overrides = new Map();
		for (n in Reflect.fields(o.portraits))
		{
			PortraitFile.overrides.set(n, PortraitFile.fromJsonText(n, Reflect.field(o.portraits, n)));
			changed.push(n);
		}
		if (preview != null)
			for (n in changed)
				preview.dropPortrait(n);
		rebuildPreview();
		refreshPanels();
	}

	function editDoc(label:String, f:Void->Void):Void
	{
		var before = snapshot();
		f();
		if (snapshot() == before)
			return;
		undoStack.push(before);
		if (undoStack.length > 200)
			undoStack.shift();
		redoStack = [];
		rebuildPreview();
		refreshPanels();
	}

	function editLine(label:String, f:DialogueLine->Void):Void
	{
		var l = curLine();
		if (l != null)
			editDoc(label, function() f(l));
	}

	function undo():Void
	{
		if (undoStack.length == 0)
			return;
		redoStack.push(snapshot());
		restore(undoStack.pop());
		toast.show("Undo", null, 1);
	}

	function redo():Void
	{
		if (redoStack.length == 0)
			return;
		undoStack.push(snapshot());
		restore(redoStack.pop());
		toast.show("Redo", null, 1);
	}

	inline function curLine():DialogueLine
		return cur >= 0 && cur < doc.lines.length ? doc.lines[cur] : null;

	function addLine():Void
	{
		var src = curLine();
		editDoc("Add line", function()
		{
			var l = new DialogueLine();
			if (src != null)
			{
				l.portrait = src.portrait;
				l.expression = src.expression;
				l.speed = src.speed;
			}
			doc.lines.insert(cur + 1, l);
			cur++;
		});
		keepVisible();
	}

	function duplicateLine():Void
	{
		var src = curLine();
		if (src == null)
			return;
		editDoc("Duplicate line", function()
		{
			doc.lines.insert(cur + 1, src.clone());
			cur++;
		});
		keepVisible();
	}

	function deleteLine():Void
	{
		if (doc.lines.length <= 1)
		{
			toast.show("A dialogue needs at least one line");
			return;
		}
		editDoc("Delete line", function()
		{
			doc.lines.splice(cur, 1);
			if (cur >= doc.lines.length)
				cur = doc.lines.length - 1;
		});
		keepVisible();
	}

	function moveLine(dir:Int):Void
	{
		var to = cur + dir;
		if (to < 0 || to >= doc.lines.length)
			return;
		editDoc("Move line", function()
		{
			var l = doc.lines[cur];
			doc.lines[cur] = doc.lines[to];
			doc.lines[to] = l;
			cur = to;
		});
		keepVisible();
	}

	function selectLine(i:Int):Void
	{
		if (i < 0 || i >= doc.lines.length)
			return;
		cur = i;
		keepVisible();
		pExprSel = "";
		if (preview != null)
			preview.showLine(cur, true);
		refreshPanels();
	}

	function keepVisible():Void
	{
		if (cur < listScroll)
			listScroll = cur;
		if (cur >= listScroll + LIST_ROWS)
			listScroll = cur - LIST_ROWS + 1;
	}

	function setSpeaker(name:String):Void
	{
		editLine("Speaker", function(l)
		{
			l.portrait = name;
			var p = PortraitFile.load(name);
			if (p != null && p.anim(l.expression) != null && p.anim(l.expression).anim != l.expression)
				l.expression = p.animations[0].anim;
		});
	}

	// ---------------------------------------------------------------------
	// Portrait editing (kept in PortraitFile.overrides until saved)
	// ---------------------------------------------------------------------

	function editablePortrait():PortraitFile
	{
		var l = curLine();
		if (l == null)
			return null;
		if (PortraitFile.overrides.exists(l.portrait))
			return PortraitFile.overrides.get(l.portrait);
		var p = PortraitFile.load(l.portrait);
		if (p == null)
			return null;
		savedPortraits.set(l.portrait, p.toJsonText());
		var c = p.clone();
		PortraitFile.overrides.set(l.portrait, c);
		return c;
	}

	function editPortrait(label:String, f:PortraitFile->Void):Void
	{
		var before = snapshot();
		var p = editablePortrait();
		if (p == null)
		{
			toast.show("This speaker has no portrait yet: use New portrait…");
			return;
		}
		f(p);
		if (snapshot() == before)
			return;
		undoStack.push(before);
		redoStack = [];
		rebuildPreview(curLine().portrait);
		refreshPanels();
	}

	function curExpression(p:PortraitFile):PortraitAnim
	{
		if (p == null)
			return null;
		var name = pExprSel != "" ? pExprSel : curLine().expression;
		for (a in p.animations)
			if (a.anim == name)
				return a;
		return p.animations.length > 0 ? p.animations[0] : null;
	}

	function editExpr(label:String, f:PortraitAnim->Void):Void
	{
		editPortrait(label, function(p)
		{
			var a = curExpression(p);
			if (a != null)
				f(a);
		});
	}

	function addExpression():Void
	{
		UIDialog.prompt("New expression", "Name of the expression (e.g. happy, angry, sad).", "", function(t)
		{
			t = t.trim();
			if (t == "")
				return;
			editPortrait("Add expression", function(p)
			{
				var base = curExpression(p);
				p.animations.push({
					anim: t,
					loop_name: base != null ? base.loop_name : "",
					loop_offsets: [0, 0],
					idle_name: base != null ? base.idle_name : "",
					idle_offsets: [0, 0],
					once: base != null && base.once == true
				});
			});
			pExprSel = t;
			refreshPanels();
		});
	}

	function renameExpression():Void
	{
		var p = editablePortrait();
		var a = curExpression(p);
		if (a == null)
			return;
		var old = a.anim;
		UIDialog.prompt("Rename expression", "New name for \"" + old + "\". Lines using it are updated too.", old, function(t)
		{
			t = t.trim();
			if (t == "" || t == old)
				return;
			var who = curLine().portrait;
			editPortrait("Rename expression", function(pp)
			{
				for (x in pp.animations)
					if (x.anim == old)
						x.anim = t;
				for (l in doc.lines)
					if (l.portrait == who && l.expression == old)
						l.expression = t;
			});
			pExprSel = t;
			refreshPanels();
		});
	}

	function deleteExpression():Void
	{
		var p = editablePortrait();
		if (p == null || p.animations.length <= 1)
		{
			toast.show("A portrait needs at least one expression");
			return;
		}
		var a = curExpression(p);
		editPortrait("Delete expression", function(pp)
		{
			pp.animations = [for (x in pp.animations) if (x.anim != a.anim) x];
		});
		pExprSel = "";
		refreshPanels();
	}

	function newPortrait():Void
	{
		UIDialog.prompt("New portrait", "Name for the portrait (saved as images/dialogue/<name>.json). Then pick its picture.", "", function(t)
		{
			t = t.trim().toLowerCase().replace(" ", "-");
			if (t == "")
				return;
			if (PortraitFile.load(t) != null)
			{
				UIDialog.message("Already exists", "There is already a portrait called \"" + t + "\". It is now used for this line.");
				setSpeaker(t);
				return;
			}
			var before = snapshot();
			var p = new PortraitFile();
			p.name = t;
			p.image = "";
			p.animations = [{anim: "talk", loop_name: "", loop_offsets: [0, 0], idle_name: "", idle_offsets: [0, 0]}];
			PortraitFile.overrides.set(t, p);
			savedPortraits.set(t, "");
			curLine().portrait = t;
			curLine().expression = "talk";
			undoStack.push(before);
			redoStack = [];
			rebuildPreview();
			refreshPanels();
			selectTab(2);
			pick("portraitimage", "", function(v) editPortrait("Picture", function(pp) pp.image = v));
		});
	}

	/** Animation names in a portrait's sheet (frame names without their numbers). **/
	static function sheetAnims(p:PortraitFile):Array<String>
	{
		var out:Array<String> = [""];
		if (p == null || p.image == "")
			return out;
		try
		{
			var fr = Paths.getSparrowAtlas(p.sheetKey());
			if (fr == null)
				return out;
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
	// Preview
	// =====================================================================

	var previewBox:String = null;

	/** After an edit: show the change. Only a new box style rebuilds the whole preview. **/
	function rebuildPreview(?changedPortrait:String):Void
	{
		if (playing != null)
			return;
		if (preview != null && previewBox == doc.box)
		{
			if (changedPortrait != null)
				preview.dropPortrait(changedPortrait);
			preview.setFile(doc);
			preview.showLine(cur, true);
			problemText.text = preview.problems.join("\n");
			return;
		}
		previewBox = doc.box;
		if (preview != null)
		{
			previewLayer.remove(preview, true);
			preview.destroy();
		}
		preview = new DialoguePlayer(doc, true);
		preview.useEditorCamera();
		previewLayer.add(preview);
		preview.update(0);
		preview.showLine(cur, true);
		problemText.text = preview.problems.join("\n");
	}

	function playFrom(i:Int):Void
	{
		if (playing != null)
			stopPlaying();
		var f = doc.clone();
		f.lines = f.lines.slice(i);
		if (f.lines.length == 0)
			return;
		if (preview != null)
			preview.visible = false;
		playing = new DialoguePlayer(f, false);
		playing.useEditorCamera();
		playing.finishThing = function() stopRequested = true; // stopped next frame, not inside the player's own timer
		previewLayer.add(playing);
		hintText.text = "Playing: any key = next line · Esc = stop";
	}

	function stopPlaying():Void
	{
		if (playing == null)
			return;
		var p = playing;
		playing = null;
		previewLayer.remove(p, true);
		p.destroy();
		if (FlxG.sound.music != null)
			FlxG.sound.music.stop();
		hintText.text = "Up/Down: line · Space: play · Ctrl+S: save · Ctrl+Z/Y: undo/redo · Esc: back";
		if (preview != null)
			preview.visible = true;
		rebuildPreview();
	}

	// =====================================================================
	// Refresh
	// =====================================================================

	function refreshPanels():Void
	{
		if (doc == null || listRows.length == 0)
			return;
		// Lines list
		var maxScroll = Std.int(Math.max(0, doc.lines.length - LIST_ROWS));
		if (listScroll > maxScroll)
			listScroll = maxScroll;
		for (i in 0...LIST_ROWS)
		{
			var k = i + listScroll;
			if (k < doc.lines.length)
			{
				var l = doc.lines[k];
				var t = (k + 1) + ". " + l.portrait + ": " + l.text.replace("\\n", " ").replace("\n", " ");
				listRows[i].text = t.length > 40 ? t.substr(0, 39) + "…" : t;
				listRows[i].color = k == cur ? UI.ACCENT : UI.TEXT;
			}
			else
				listRows[i].text = "";
		}
		listHl.visible = cur >= listScroll && cur < listScroll + LIST_ROWS;
		listHl.y = listY + (cur - listScroll) * ROW_H;

		var l = curLine();
		var p = l == null ? null : PortraitFile.load(l.portrait);
		if (l != null)
		{
			speakerField.text = l.portrait;
			var ok = p != null;
			speakerLabel.text = ok ? "Speaker" : "Speaker (missing!)";
			speakerLabel.color = ok ? UI.TEXT_QUIET : 0xFFFF6A6A;
			var exprs = p != null ? p.expressions() : [l.expression];
			if (exprs.indexOf(l.expression) < 0)
				exprs.push(l.expression);
			exprDrop.setOptions(exprs);
			exprDrop.setSelected(l.expression);
			stateDrop.setSelected(l.boxState == "angry" ? "Angry" : "Normal");
			textField.text = l.text.replace("\n", "\\n"); // one-line box: line breaks shown as \n
			speedStep.setValue(l.speed);
			soundField.text = l.sound;
		}

		// File
		songLabel.text = songId;
		whichDrop.setSelected(end ? "After the song" : "Before the song");
		var bi = BOX_VALUES.indexOf(doc.box);
		boxDrop.setSelected(BOX_LABELS[bi < 0 ? 3 : bi]);
		musicField.text = doc.music;
		var info = "Saves to:\n" + targetPath();
		if (doc.fromTxt)
			info += "\n\nOpened from the original " + songId
				+ "Dialogue.txt. In the game that file keeps the original Week 6 box. Saving makes a dialogue.json, which the game uses instead (with the box style chosen here).";
		info += "\n\nPlays always in story mode, and in Freeplay when Options > Gameplay > Dialogue in Freeplay is on.";
		fileInfo.text = info;

		// Portrait
		if (l != null)
		{
			pTitle.text = p == null ? "Portrait \"" + l.portrait + "\": not found" : "Portrait: " + l.portrait
				+ (PortraitFile.overrides.exists(l.portrait)
					&& PortraitFile.overrides.get(l.portrait).toJsonText() != savedPortraits.get(l.portrait) ? " (unsaved)" : "");
			if (p != null)
			{
				pImage.text = p.image;
				pPos.setSelected(p.dialogue_pos);
				pScale.setValue(p.scale);
				pX.setValue(p.position[0]);
				pY.setValue(p.position[1]);
				pSmooth.checked = !p.no_antialiasing;
				var a = curExpression(p);
				pExpr.setOptions(p.expressions());
				pExpr.setSelected(a == null ? "" : a.anim);
				var anims = sheetAnims(p);
				pTalk.setOptions(anims);
				pIdle.setOptions(anims);
				if (a != null)
				{
					pTalk.setSelected(a.loop_name);
					pIdle.setSelected(a.idle_name);
					pOnce.checked = a.once == true;
					pTalkX.setValue(a.loop_offsets[0]);
					pTalkY.setValue(a.loop_offsets[1]);
				}
			}
		}
	}

	function pick(kind:String, current:String, then:String->Void):Void
		AssetPickerPopup.show(kind, current, AssetLists.forKind(kind), then, FlxG.mouse.screenX - 170, FlxG.mouse.screenY - 40);

	// =====================================================================
	// Menus, keys, mouse
	// =====================================================================

	function fileMenu():Array<UIMenuItem>
	{
		return [
			{label: "Open song…", action: function() pick("song", songId, function(v) confirmDiscard(function() loadSong(v, end)))},
			{label: "Before the song (dialogue.json)", action: function() confirmDiscard(function() loadSong(songId, false)), checked: function() return !end},
			{label: "After the song (dialogueEnd.json)", action: function() confirmDiscard(function() loadSong(songId, true)), checked: function() return end},
			{label: "", separator: true},
			{label: "Save", shortcut: "Ctrl+S", action: save},
			{label: "Import original .txt", action: importTxt},
			{label: "", separator: true},
			{label: "Back", shortcut: "Esc", action: exitEditor}
		];
	}

	function editMenu():Array<UIMenuItem>
	{
		return [
			{label: "Undo", shortcut: "Ctrl+Z", action: undo, enabled: function() return undoStack.length > 0},
			{label: "Redo", shortcut: "Ctrl+Y", action: redo, enabled: function() return redoStack.length > 0},
			{label: "", separator: true},
			{label: "Add line", action: addLine},
			{label: "Duplicate line", action: duplicateLine},
			{label: "Delete line", action: deleteLine}
		];
	}

	function helpMenu():Array<UIMenuItem>
	{
		return [
			{
				label: "How dialogue works",
				action: function() UIDialog.message("Dialogue",
					"Each song can have dialogue before it (data/<song>/dialogue.json) and after it (dialogueEnd.json), in Psych Engine's format.\n\n"
					+ "Lines: who speaks (a portrait), their expression, the box state, the text, typing speed and sound.\n"
					+ "Portraits live in images/dialogue/<name>.json; each expression has a talking and a done animation.\n\n"
					+ "Week 6 songs keep their original .txt dialogue and box until you save a dialogue.json for them.")
			}
		];
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var wasTyping = UI.typing;
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (stopRequested)
		{
			stopRequested = false;
			stopPlaying();
		}
		if (playing != null)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				stopPlaying();
			return;
		}
		if (UI.popup == null && !hadPopup && !UI.typing && !wasTyping)
			handleKeys();
		handleMouse();
		titleText.text = songId + " · " + (doc.fromTxt ? songId + "Dialogue.txt (original, not saved as JSON yet)" : DialogueFile.fileName(end)) + " · "
			+ (isDirty() ? "unsaved" : "saved");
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
			return;
		}
		if (k.justPressed.UP)
			selectLine(cur - 1);
		if (k.justPressed.DOWN)
			selectLine(cur + 1);
		if (k.justPressed.SPACE)
			playFrom(cur);
		if (k.justPressed.ESCAPE)
			exitEditor();
	}

	function handleMouse():Void
	{
		if (!tabGroups[0].visible || UI.popup != null)
			return;
		if (UI.mouseIn(18, listY, 282, LIST_ROWS * ROW_H))
		{
			UI.mouseOverUI = true;
			if (FlxG.mouse.wheel != 0)
			{
				listScroll -= FlxG.mouse.wheel > 0 ? 1 : -1;
				if (listScroll < 0)
					listScroll = 0;
				refreshPanels();
			}
			if (FlxG.mouse.justPressed)
			{
				var row = Std.int((FlxG.mouse.screenY - listY) / ROW_H);
				selectLine(listScroll + row);
			}
		}
	}

	function exitEditor():Void
	{
		confirmDiscard(function()
		{
			PortraitFile.overrides = new Map();
			if (FlxG.sound.music != null)
				FlxG.sound.music.stop();
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			if (returnTo == "chart" && editors.chart.ChartEditorState.session != null)
				FlxG.switchState(new editors.chart.ChartEditorState());
			else
				editors.EditorHubState.back();
		});
	}
}
