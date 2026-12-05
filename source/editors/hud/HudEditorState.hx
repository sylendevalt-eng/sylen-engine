package editors.hud;

import editors.AssetPicker.AssetLists;
import editors.AssetPicker.AssetPickerPopup;
import editors.notes.NoteTypeEditorState.ColorPopup;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.ui.FlxBar;
import flixel.util.FlxColor;
import haxe.Json;
import hud.HudLayout;
import hud.IconBop;
import notes.NoteTypes;

using StringTools;

/**
	HUD Layout Editor (Phase 3.9): move, resize, hide and restyle the HUD pieces over a stage, with pretend
	gameplay running (health moving, score counting, icons bopping).
	Click a piece to pick it, drag to move it, mouse wheel to resize it (health bar: Shift+wheel = thickness).
	Tab hides the panel. Save = your own HUD; "Save as file" = a mod's HUD (every song) or one song's.
**/
class HudEditorState extends MusicBeatState
{
	static var draft:String = null;

	var from:String;
	var layout:HudLayoutData;
	var savedText:String;
	var sel:String = "healthBar";
	var downPreview:Bool = false;

	var view:FlxTypedGroup<FlxSprite>;
	var selBox:FlxSprite;
	var panel:FlxSpriteGroup;
	var binds:Array<Void->Void> = [];
	var refreshing:Bool = false;
	var toast:UIToast;
	var info:FlxText;

	// pretend gameplay
	var t:Float = 0;
	var health:Float = 1;
	var bop:IconBop = new IconBop();
	var lastBopBeat:Int = -1;
	var bar:FlxBar;
	var icon1:HealthIcon;
	var icon2:HealthIcon;
	var barBG:FlxSprite;
	var scoreTxt:FlxText;
	var timeTxt:FlxText;
	var timeBar:FlxBar;
	var songPercent:Float = 0;
	var bounds:Map<String, {x:Float, y:Float, w:Float, h:Float}> = new Map();

	// dragging
	var dragging:Bool = false;
	var dragX:Float = 0;
	var dragY:Float = 0;

	static inline var PW = 300;

	static var lastFrom:String = null;

	/** "mine" (Options -> HUD: your own HUD and icon bop) or "mod" (the HUD editor's tab: a mod's or song's HUD file). **/
	var mode:String = "mine";
	/** Mod mode: which file is being edited (null = every song). **/
	static var modSong:String = null;

	public function new(?from:String)
	{
		super();
		if (from != null)
			lastFrom = from;
		this.from = from != null ? from : (draft != null ? lastFrom : null);
		if (from == null && draft == null)
			lastFrom = null;
		mode = this.from == "mod" ? "mod" : "mine";
	}

	/** Mod mode: the file in the mod you are working on. **/
	function modFile():String
		return Paths.savePath(modSong == null ? "data/hud.json" : "data/" + Paths.formatSong(modSong) + "/hud.json");

	function loadModLayout():HudLayoutData
	{
		#if sys
		var p = modFile();
		if (sys.FileSystem.exists(p))
		{
			try
				return Json.parse(chart.ChartIO.cleanJson(sys.io.File.getContent(p)))
			catch (e:Dynamic) {}
		}
		#end
		return HudLayout.empty();
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = 0xFF000000;
		downPreview = options.Settings.downscroll;
		PlayState.isPixelStage = false;
		notes.NoteArt.NoteSkins.songSkin = null;

		// a stage behind
		var back = new FlxSprite(-600, -200).loadGraphic(Paths.image('stageback'));
		var front = new FlxSprite(-650, 600).loadGraphic(Paths.image('stagefront'));
		front.setGraphicSize(Std.int(front.width * 1.1));
		front.updateHitbox();
		for (o in [back, front])
		{
			o.scale.scale(0.55);
			o.updateHitbox();
			o.x = o.x * 0.55 + 330;
			o.y = o.y * 0.55 + 150;
			o.alpha = 0.9;
			add(o);
		}

		view = new FlxTypedGroup<FlxSprite>();
		add(view);
		selBox = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		selBox.alpha = 0.18;
		add(selBox);

		var start = mode == "mod" ? loadModLayout() : HudLayout.mine();
		layout = start;
		if (draft != null)
		{
			layout = Json.parse(draft);
			draft = null;
		}
		if (layout.pieces == null)
			layout.pieces = {};
		if (layout.scoreParts == null)
			layout.scoreParts = {};
		savedText = editors.notes.NoteTypeEditorState.canon(clean(start));

		panel = new FlxSpriteGroup();
		add(panel);
		buildPanel();

		info = UI.text(12, FlxG.height - 64, PW - 24,
			"Click a piece in the preview, drag to move it, mouse wheel = size (health bar: Shift+wheel = thickness), arrow keys nudge. Tab hides this panel.",
			11, UI.TEXT_QUIET);
		panel.add(info);
		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		rebuild();
		refresh();
		super.create();
	}

	// ------------------------------------------------------------------ panel

	function bind(f:Void->Void):Void
		binds.push(f);

	function cur():HudPiece
	{
		var p = HudLayout.piece(layout, sel);
		HudLayout.setPiece(layout, sel, p);
		return p;
	}

	function changed():Void
	{
		rebuild();
		refresh();
	}

	function buildPanel():Void
	{
		panel.add(UI.rect(0, 0, PW, FlxG.height, 0xEE1B1E24));
		var x = 12.0, y = 10.0;
		if (mode == "mod")
			editors.EditorTabs.add(panel, editors.EditorTabs.HUD, 2, editors.EditorTabs.openHud, leave, 6, 8, 94);
		else
			panel.add(UI.text(x, y, PW - 20, "My HUD layout", 15, UI.TEXT, true));
		y += 28;
		var names = [for (p in HudLayout.PIECES) HudLayout.PIECE_NAMES.get(p)];
		var drop:UIDropdown = null;
		drop = new UIDropdown(x, y, PW - 24, names, names[0], function(v)
		{
			if (refreshing)
				return;
			sel = HudLayout.PIECES[names.indexOf(v)];
			refresh();
		}, "The piece you are changing (or click it in the preview)");
		panel.add(drop);
		bind(function() drop.setSelected(HudLayout.PIECE_NAMES.get(sel)));
		y += 32;

		function label(text:String)
			panel.add(UI.text(x, y + 3, 100, text, 12, UI.TEXT));

		label("Move X / Y");
		var sx = new UIStepper(x + 100, y, 90, 0, 5, -1280, 1280, 0, function(v)
		{
			if (!refreshing)
			{
				cur().x = v == 0 ? null : v;
				changed();
			}
		}, "Pixels right of the normal place (Shift = 10x)");
		var sy = new UIStepper(x + 196, y, 90, 0, 5, -720, 720, 0, function(v)
		{
			if (!refreshing)
			{
				cur().y = v == 0 ? null : v;
				changed();
			}
		}, "Pixels below the normal place (flipped in downscroll)");
		panel.add(sx);
		panel.add(sy);
		bind(function()
		{
			sx.setValue(HudLayout.num(cur().x, 0));
			sy.setValue(HudLayout.num(cur().y, 0));
		});
		y += 30;
		label("Size");
		var ss = new UIStepper(x + 100, y, 82, 1, 0.05, 0.2, 4, 2, function(v)
		{
			if (!refreshing)
			{
				cur().scale = v == 1 ? null : v;
				changed();
			}
		}, "1 = normal. Health bar: its length. Texts: text size. Time bar: bar length and text size");
		panel.add(ss);
		var thickTxt = UI.text(x + 186, y + 4, 40, "thick", 11, UI.TEXT_QUIET);
		panel.add(thickTxt);
		var st = new UIStepper(x + 216, y, 74, 1, 0.1, 0.3, 4, 1, function(v)
		{
			if (!refreshing)
			{
				cur().thick = v == 1 ? null : v;
				changed();
			}
		}, "Health bar thickness (1 = normal)");
		panel.add(st);
		bind(function()
		{
			ss.setValue(HudLayout.num(cur().scale, 1));
			st.setValue(HudLayout.num(cur().thick, 1));
			st.visible = thickTxt.visible = sel == "healthBar";
		});
		y += 30;
		label("See-through");
		var sa = new UIStepper(x + 100, y, 90, 1, 0.1, 0, 1, 1, function(v)
		{
			if (!refreshing)
			{
				cur().alpha = v == 1 ? null : v;
				changed();
			}
		}, "1 = solid, 0 = invisible");
		panel.add(sa);
		var vis:UICheckbox = null;
		vis = new UICheckbox(x + 200, y + 2, "Shown", true, function(v)
		{
			if (!refreshing)
			{
				cur().visible = v ? null : false;
				changed();
			}
		}, "Show or hide this piece");
		panel.add(vis);
		bind(function()
		{
			sa.setValue(HudLayout.num(cur().alpha, 1));
			vis.checked = HudLayout.shown(cur());
		});
		y += 30;
		label("Text colour");
		var sw = UI.box(x + 100, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
		panel.add(sw);
		var pick = new UIButton(x + 128, y, 60, 22, "Pick…", function()
		{
			var c = NoteTypes.colorOf(cur().color, 0xFFFFFFFF);
			new ColorPopup(c, function(nc)
			{
				cur().color = "#" + nc.toHexString(false, false);
				changed();
			}).open();
		}, "Colour of this text");
		panel.add(pick);
		var clr = new UIButton(x + 194, y, 60, 22, "Normal", function()
		{
			Reflect.deleteField(cur(), "color");
			changed();
		}, "Back to the normal colour");
		panel.add(clr);
		bind(function()
		{
			var isText = HudLayout.TEXT_PIECES.indexOf(sel) >= 0;
			sw.visible = pick.visible = clr.visible = isText;
			sw.color = NoteTypes.colorOf(cur().color, 0xFFFFFFFF);
		});
		y += 30;
		panel.add(new UIButton(x, y, 140, 22, "Reset this piece", function()
		{
			HudLayout.setPiece(layout, sel, {});
			changed();
		}));
		panel.add(new UIButton(x + 146, y, 140, 22, "Reset everything", function()
		{
			UIDialog.confirm("Reset the HUD", "Put every piece back to normal?", "Reset", function()
			{
				layout = HudLayout.empty();
				changed();
			});
		}));
		y += 38;

		panel.add(UI.text(x, y, PW - 20, "Score line shows", 12, UI.TEXT, true));
		y += 22;
		var parts = ["score", "misses", "accuracy", "rating", "fc"];
		var partNames = ["Score", "Misses", "Accuracy", "Rating", "FC"];
		for (i in 0...parts.length)
		{
			var pn = parts[i];
			var c:UICheckbox = null;
			c = new UICheckbox(x + (i % 3) * 96, y + Std.int(i / 3) * 24, partNames[i], true, function(v)
			{
				if (!refreshing)
				{
					if (v)
						Reflect.deleteField(layout.scoreParts, pn);
					else
						Reflect.setField(layout.scoreParts, pn, false);
					changed();
				}
			});
			panel.add(c);
			bind(function() c.checked = HudLayout.part(layout, pn));
		}
		y += 54;
		label("Time bar");
		var td:UIDropdown = null;
		td = new UIDropdown(x + 100, y, 186, HudLayout.TIME_MODE_NAMES, HudLayout.TIME_MODE_NAMES[0], function(v)
		{
			if (!refreshing)
			{
				layout.timeMode = HudLayout.TIME_MODES[HudLayout.TIME_MODE_NAMES.indexOf(v)];
				changed();
			}
		}, "What the time bar shows");
		panel.add(td);
		bind(function()
		{
			var i = HudLayout.TIME_MODES.indexOf(layout.timeMode);
			td.setSelected(HudLayout.TIME_MODE_NAMES[i < 0 ? 0 : i]);
		});
		y += 30;
		label("Bar picture");
		var bf:UITextField = null;
		bf = new UITextField(x + 100, y, 150, "", function(v)
		{
			if (!refreshing)
			{
				layout.healthBarImage = v.trim();
				changed();
			}
		}, "Your own health bar picture (images/ key, empty = the normal one)");
		panel.add(bf);
		panel.add(new UIButton(x + 256, y, 30, 22, "…", function()
		{
			AssetPickerPopup.show("image", layout.healthBarImage, AssetLists.forKind("image"), function(v)
			{
				layout.healthBarImage = v;
				changed();
			});
		}));
		bind(function() bf.text = layout.healthBarImage == null ? "" : layout.healthBarImage);
		y += 36;
		var dc:UICheckbox = null;
		dc = new UICheckbox(x, y, "Preview downscroll", downPreview, function(v)
		{
			downPreview = v;
			changed();
		}, "See the layout as it looks with downscroll (it flips by itself)");
		panel.add(dc);
		y += 28;
		if (mode == "mine")
		{
			// icon bop (your own setting)
			panel.add(UI.text(x, y + 3, 100, "Icon bop", 12, UI.TEXT));
			var styles = ["psych", "classic", "none", "custom"];
			var styleNames = ["Psych (smooth)", "Classic", "None", "Custom"];
			var bd:UIDropdown = null;
			bd = new UIDropdown(x + 100, y, 186, styleNames, styleNames[0], function(v)
			{
				if (refreshing)
					return;
				options.Settings.iconBop = styles[styleNames.indexOf(v)];
				refresh();
			}, "How the health icons bounce on the beat (saved straight away)");
			panel.add(bd);
			bind(function() bd.setSelected(styleNames[Std.int(Math.max(0, styles.indexOf(IconBop.style())))]));
			y += 28;
			function bopStep(label:String, bx:Float, by:Float, min:Int, max:Int, stepV:Int, get:Void->Int, set:Int->Void, tip:String)
			{
				panel.add(UI.text(bx, by + 3, 50, label, 11, UI.TEXT_QUIET));
				var st = new UIStepper(bx + 46, by, 92, get(), stepV, min, max, 0, function(v)
				{
					if (!refreshing)
					{
						set(Std.int(v));
						options.Settings.iconBop = "custom";
						refresh();
					}
				}, tip);
				panel.add(st);
				bind(function() st.setValue(get()));
			}
			bopStep("size %", x, y, 0, 100, 5, function() return options.Settings.bopSize, function(v) options.Settings.bopSize = v, "How much bigger on the beat");
			bopStep("every", x + 146, y, 1, 8, 1, function() return options.Settings.bopEvery, function(v) options.Settings.bopEvery = v, "Every how many beats");
			y += 26;
			bopStep("speed", x, y, 1, 20, 1, function() return options.Settings.bopSpeed, function(v) options.Settings.bopSpeed = v, "How fast it shrinks back");
			bopStep("tilt °", x + 146, y, 0, 45, 5, function() return options.Settings.bopTilt, function(v) options.Settings.bopTilt = v, "Tilt left / right on each bop");
			y += 34;
			panel.add(new UIButton(x, y, 140, 26, "Save (my HUD)", saveMine, "Ctrl+S: your HUD, used in every song"));
		}
		else
		{
			var files = ["Every song"].concat(editors.chart.ChartEditorState.listGameSongs());
			panel.add(UI.text(x, y + 3, 100, "HUD file for", 12, UI.TEXT));
			var fd:UIDropdown = null;
			fd = new UIDropdown(x + 100, y, 186, files, modSong == null ? "Every song" : modSong, function(v)
			{
				if (refreshing)
					return;
				leave(function()
				{
					modSong = v == "Every song" ? null : v;
					layout = loadModLayout();
					savedText = editors.notes.NoteTypeEditorState.canon(clean(layout));
					changed();
				});
				refresh();
			}, "Every song of the mod (data/hud.json) or one song (data/<song>/hud.json)");
			panel.add(fd);
			bind(function() fd.setSelected(modSong == null ? "Every song" : modSong));
			y += 34;
			panel.add(new UIButton(x, y, 140, 26, "Save", saveFile, "Ctrl+S: saves the HUD file in the mod you are working on"));
		}
		y += 32;
		panel.add(new UIButton(x, y, 140, 26, "Test in a song", testInSong));
		panel.add(new UIButton(x + 146, y, 140, 26, "Back (Esc)", back));
	}

	function refresh():Void
	{
		refreshing = true;
		for (b in binds)
			b();
		refreshing = false;
	}

	function isDirty():Bool
		return editors.notes.NoteTypeEditorState.canon(clean(layout)) != savedText;

	// ------------------------------------------------------------------ preview

	inline function dy(p:HudPiece):Float
		return HudLayout.num(p.y, 0) * (downPreview ? -1 : 1);

	function rebuild():Void
	{
		for (m in view.members)
			if (m != null)
				m.destroy();
		view.clear();
		bounds = new Map();
		var L = HudLayout;
		var down = downPreview;

		// faint arrows for reference
		for (side in 0...2)
			for (l in 0...4)
			{
				var s = new StrumNote(42 + 50 + side * FlxG.width / 2 + l * 112, down ? FlxG.height - 150 : 50, l, 4, false);
				s.playAnim('static');
				s.alpha = 0.35;
				view.add(s);
			}

		// health bar + icons
		var hp = L.piece(layout, "healthBar");
		var key = layout.healthBarImage != null && layout.healthBarImage != "" && Paths.exists('images/' + layout.healthBarImage + '.png') ? layout.healthBarImage : 'healthBar';
		barBG = new FlxSprite(0, down ? FlxG.height * 0.11 : FlxG.height * 0.9).loadGraphic(Paths.image(key));
		var len = L.num(hp.scale, 1), th = L.num(hp.thick, 1);
		if (len != 1 || th != 1)
		{
			barBG.setGraphicSize(Std.int(barBG.width * len), Std.int(barBG.height * th));
			barBG.updateHitbox();
		}
		barBG.screenCenter(X);
		barBG.x += L.num(hp.x, 0);
		barBG.y += dy(hp);
		var inset = Math.max(2, Math.round(4 * th));
		bar = new FlxBar(barBG.x + inset, barBG.y + inset, RIGHT_TO_LEFT, Std.int(barBG.width - inset * 2), Std.int(Math.max(2, barBG.height - inset * 2)), this,
			'health', 0, 2);
		bar.createFilledBar(0xFFAF66CE, 0xFF31B0D1);
		icon1 = new HealthIcon('bf', true);
		icon2 = new HealthIcon('dad', false);
		for (o in [barBG, bar, icon1, icon2])
		{
			o.visible = L.shown(hp);
			o.alpha = L.num(hp.alpha, 1) * (L.shown(hp) ? 1 : 0);
			view.add(o);
		}
		placeIcons();
		bounds.set("healthBar", {x: barBG.x - 60, y: barBG.y - 60, w: barBG.width + 120, h: barBG.height + 120});

		// texts
		var baseY = down ? FlxG.height * 0.11 : FlxG.height * 0.9;
		scoreTxt = text("score", 0, baseY + 36, FlxG.width, 20, CENTER, 0xFFFFFFFF, 1.25);
		scoreTxt.text = L.scoreLine(layout, 123450, 3, "97.25%", "Sick!", "SDCB");
		textBounds("score", scoreTxt);
		var judge = text("judge", 16, 0, 240, 20, LEFT, 0xFFFFFFFF, 1.25);
		judge.text = "Sick: 120\nGood: 14\nBad: 2\nShit: 0\nMisses: 3";
		judge.y = (FlxG.height - judge.height) / 2 + dy(L.piece(layout, "judge"));
		textBounds("judge", judge);
		var mode = text("mode", 0, baseY - 52, FlxG.width, 22, CENTER, 0xFFFFE070, 1.5);
		mode.text = "BOTPLAY  ·  PRACTICE MODE";
		textBounds("mode", mode);

		// time bar
		var tp = L.piece(layout, "time");
		var ts = L.num(tp.scale, 1);
		var tbY = (down ? FlxG.height - 34 : 14) + dy(tp);
		var tbg = new FlxSprite(0, tbY).makeGraphic(Std.int(408 * ts), 22, FlxColor.BLACK);
		tbg.screenCenter(X);
		tbg.x += L.num(tp.x, 0);
		timeBar = new FlxBar(tbg.x + 4 * ts, tbY + 4, LEFT_TO_RIGHT, Std.int(400 * ts), 14, this, 'songPercent', 0, 1);
		timeBar.createFilledBar(0xFF303030, FlxColor.WHITE);
		timeTxt = new FlxText(L.num(tp.x, 0), tbY - 3, FlxG.width, "", Std.int(24 * ts));
		timeTxt.setFormat("assets/fonts/vcr.ttf", Std.int(Math.max(6, 24 * ts)), NoteTypes.colorOf(tp.color, 0xFFFFFFFF), CENTER, OUTLINE, FlxColor.BLACK);
		timeTxt.borderSize = 2;
		var timeOn = L.shown(tp) && layout.timeMode != "hidden";
		for (o in [tbg, (timeBar : FlxSprite), (timeTxt : FlxSprite)])
		{
			o.visible = timeOn;
			o.alpha = L.num(tp.alpha, 1);
			view.add(o);
		}
		bounds.set("time", {x: tbg.x, y: tbY - 4, w: tbg.width, h: 30});

		// rating + combo (where they start; in a song they fall and fade)
		var rp = L.piece(layout, "rating"), cp = L.piece(layout, "combo");
		var coolX = FlxG.width * 0.55;
		var rating = new FlxSprite().loadGraphic(Paths.image('sick'));
		rating.setGraphicSize(Std.int(rating.width * 0.7 * L.num(rp.scale, 1)));
		rating.updateHitbox();
		rating.screenCenter();
		rating.x = coolX - 40 + L.num(rp.x, 0);
		rating.y -= 60 - dy(rp);
		rating.antialiasing = true;
		rating.visible = L.shown(rp);
		rating.alpha = L.num(rp.alpha, 1);
		view.add(rating);
		bounds.set("rating", {x: rating.x, y: rating.y, w: rating.width, h: rating.height});
		var cs = L.num(cp.scale, 1);
		var minX = 99999.0, minY = 99999.0, maxX = -99999.0, maxY = -99999.0;
		for (i in 0...3)
		{
			var n = new FlxSprite().loadGraphic(Paths.image('num' + [1, 2, 3][i]));
			n.setGraphicSize(Std.int(n.width * 0.5 * cs));
			n.updateHitbox();
			n.screenCenter();
			n.x = coolX + 43 * i * cs - 90 + L.num(cp.x, 0);
			n.y += 80 + dy(cp);
			n.antialiasing = true;
			n.visible = L.shown(cp);
			n.alpha = L.num(cp.alpha, 1);
			view.add(n);
			minX = Math.min(minX, n.x);
			minY = Math.min(minY, n.y);
			maxX = Math.max(maxX, n.x + n.width);
			maxY = Math.max(maxY, n.y + n.height);
		}
		bounds.set("combo", {x: minX, y: minY, w: maxX - minX, h: maxY - minY});
		updateSel();
	}

	function text(name:String, x:Float, y:Float, w:Int, size:Int, align:flixel.text.FlxText.FlxTextAlign, col:FlxColor, border:Float):FlxText
	{
		var p = HudLayout.piece(layout, name);
		var t = new FlxText(x + HudLayout.num(p.x, 0), y + dy(p), w, "", size);
		t.setFormat("assets/fonts/vcr.ttf", Std.int(Math.max(6, size * HudLayout.num(p.scale, 1))), NoteTypes.colorOf(p.color, col), align, OUTLINE,
			FlxColor.BLACK);
		t.borderSize = border;
		t.visible = HudLayout.shown(p);
		t.alpha = HudLayout.num(p.alpha, 1);
		view.add(t);
		return t;
	}

	function textBounds(name:String, t:FlxText):Void
	{
		var w = Math.min(t.width, t.textField.textWidth + 12);
		var x = t.alignment == CENTER ? t.x + (t.width - w) / 2 : t.x;
		bounds.set(name, {x: x, y: t.y, w: w, h: t.height});
	}

	function placeIcons():Void
	{
		bop.apply(icon1);
		bop.apply(icon2);
		icon1.y = bar.y - icon1.height / 2;
		icon2.y = bar.y - icon2.height / 2;
		if (options.Settings.stationaryIcons)
		{
			var rest = 150, snug = 20, off = 26;
			icon2.x = bar.x - (rest - off) + rest / 2 + snug - icon2.width / 2;
			icon1.x = bar.x + bar.width - off + rest / 2 - snug - icon1.width / 2;
		}
		else
		{
			var pct = (2 - health) / 2;
			icon1.x = bar.x + bar.width * pct - 26;
			icon2.x = bar.x + bar.width * pct - (icon2.width - 26);
		}
		icon1.setMood(health);
		icon2.setMood(2 - health);
	}

	function updateSel():Void
	{
		var b = bounds.get(sel);
		if (b == null)
		{
			selBox.visible = false;
			return;
		}
		selBox.visible = true;
		selBox.setGraphicSize(Std.int(Math.max(4, b.w)), Std.int(Math.max(4, b.h)));
		selBox.updateHitbox();
		selBox.x = b.x;
		selBox.y = b.y;
	}

	// ------------------------------------------------------------------ update

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);

		// pretend gameplay: 100 BPM, health swinging, score counting, the song going by
		t += elapsed;
		health = 1 + Math.sin(t * 0.7) * 0.8;
		var beat = Std.int(t / 0.6);
		if (beat != lastBopBeat)
		{
			lastBopBeat = beat;
			bop.beat(beat);
		}
		bop.update(elapsed);
		songPercent = (t / 90) % 1;
		if (layout != null && timeTxt != null)
			timeTxt.text = HudLayout.timeText(layout, "Bopeebo", songPercent * 90000, 90000);
		if (icon1 != null)
			placeIcons();
		selBox.alpha = 0.12 + Math.abs(Math.sin(t * 3)) * 0.12;

		if (UI.popup != null || hadPopup || UI.typing)
			return;
		var mx = FlxG.mouse.screenX, my = FlxG.mouse.screenY;
		var overPanel = panel.visible && mx < PW;
		if (FlxG.mouse.justPressed && !overPanel)
		{
			// pick the smallest piece under the mouse
			var best:String = null, area = 1e12;
			for (k in bounds.keys())
			{
				var b = bounds.get(k);
				if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h && b.w * b.h < area)
				{
					best = k;
					area = b.w * b.h;
				}
			}
			if (best != null)
			{
				sel = best;
				dragging = true;
				dragX = mx;
				dragY = my;
				refresh();
				updateSel();
			}
		}
		if (dragging)
		{
			if (FlxG.mouse.pressed)
			{
				var ddx = mx - dragX, ddy = my - dragY;
				if (ddx != 0 || ddy != 0)
				{
					var p = cur();
					p.x = Math.round(HudLayout.num(p.x, 0) + ddx);
					p.y = Math.round(HudLayout.num(p.y, 0) + ddy * (downPreview ? -1 : 1));
					dragX = mx;
					dragY = my;
					changed();
				}
			}
			else
				dragging = false;
		}
		if (FlxG.mouse.wheel != 0 && !overPanel)
		{
			var p = cur();
			var step = FlxG.mouse.wheel > 0 ? 0.05 : -0.05;
			if (sel == "healthBar" && FlxG.keys.pressed.SHIFT)
				p.thick = Math.max(0.3, Math.round((HudLayout.num(p.thick, 1) + step * 2) * 100) / 100);
			else
				p.scale = Math.max(0.2, Math.round((HudLayout.num(p.scale, 1) + step) * 100) / 100);
			changed();
		}
		var nx = (FlxG.keys.justPressed.LEFT ? -1 : 0) + (FlxG.keys.justPressed.RIGHT ? 1 : 0);
		var ny = (FlxG.keys.justPressed.UP ? -1 : 0) + (FlxG.keys.justPressed.DOWN ? 1 : 0);
		if (nx != 0 || ny != 0)
		{
			var k = FlxG.keys.pressed.SHIFT ? 10 : 1;
			var p = cur();
			p.x = HudLayout.num(p.x, 0) + nx * k;
			p.y = HudLayout.num(p.y, 0) + ny * k * (downPreview ? -1 : 1);
			changed();
		}
		if (FlxG.keys.justPressed.TAB)
			panel.visible = panel.active = !panel.visible;
		if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
		{
			if (mode == "mine")
				saveMine();
			else
				saveFile();
		}
		else if (FlxG.keys.justPressed.ESCAPE)
			back();
	}

	// ------------------------------------------------------------------ saving / leaving

	function clean(?from:HudLayoutData):HudLayoutData
	{
		var c:HudLayoutData = Json.parse(Json.stringify(from != null ? from : layout));
		for (k in Reflect.fields(c.pieces))
			if (Reflect.fields(Reflect.field(c.pieces, k)).length == 0)
				Reflect.deleteField(c.pieces, k);
		return c;
	}

	function saveMine():Void
	{
		options.Settings.hudLayout = clean();
		options.Settings.flush();
		savedText = editors.notes.NoteTypeEditorState.canon(clean(layout));
		toast.show("Saved as your HUD (used in every song)", UI.GOOD);
	}

	function saveFile():Void
	{
		var path = modFile();
		#if sys
		if (sys.FileSystem.exists(path))
		{
			if (!sys.FileSystem.exists("backups/hud"))
				sys.FileSystem.createDirectory("backups/hud");
			sys.io.File.copy(path, "backups/hud/" + (modSong == null ? "all-songs" : Paths.formatSong(modSong)) + "-"
				+ DateTools.format(Date.now(), "%Y%m%d-%H%M%S") + ".json");
		}
		#end
		HudLayout.save(clean(), path);
		savedText = editors.notes.NoteTypeEditorState.canon(clean(layout));
		toast.show("Saved " + path + (options.Settings.alwaysMyHud ? " (you have \"Always use my HUD\" on)" : ""), UI.GOOD, 4);
	}

	function testInSong():Void
	{
		var songs = editors.chart.ChartEditorState.listGameSongs();
		new UIListPopup(PW + 20, 60, 300, songs, "bopeebo", function(song)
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
			// test with this layout: saved as your HUD for the test, put back afterwards
			draft = Json.stringify(layout);
			PlayState.hudTestLayout = clean();
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = 1;
			PlayState.hudEditorReturn = true;
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			FlxG.switchState(new PlayState());
		}).open();
	}

	function leave(then:Void->Void):Void
	{
		if (!isDirty())
			then();
		else
			UIDialog.confirm("Not saved", "Your HUD changes are not saved.", "Leave", then);
	}

	function back():Void
	{
		leave(function()
		{
			options.Settings.flush();
			if (from == "options" || mode == "mine")
				FlxG.switchState(new options.OptionsState(-1, "HUD"));
			else
				FlxG.switchState(new editors.EditorHubState());
		});
	}
}
