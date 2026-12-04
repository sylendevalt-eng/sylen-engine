package editors.notes;

import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import notes.NoteArt;

using StringTools;

/**
	Note colour editor (Phase 3.6), from Options → Notes → Note colours or the editor list.
	Pick a key count and a lane; set its colour with hue / saturation / brightness sliders or a hex code.
	Colours are linked by direction (left in every key count is the same colour) unless "Only for N keys"
	is ticked for that lane. The preview shows the arrows resting, pressed, lit up, notes with holds and
	splashes, in the current note skin.
**/
class NoteColorsState extends MusicBeatState
{
	var returnTo:String;
	var keys:Int = 4;
	var lane:Int = 0;

	var laneGroup:FlxTypedGroup<flixel.FlxBasic>;
	var laneButtons:Array<UIButton> = [];
	var laneSwatches:Array<FlxSprite> = [];
	var swatch:FlxSprite;
	var sliders:Array<ColorSlider> = [];
	var hexField:UITextField;
	var onlyCheck:UICheckbox;
	var infoTxt:FlxText;
	var keysStep:UIStepper;
	var presetDrop:UIDropdown;
	var toast:UIToast;

	// preview
	var preview:FlxTypedGroup<FlxSprite>;
	var strums:Array<StrumNote> = [];
	var notesPrev:Array<FlxSprite> = [];
	var splashes:FlxTypedGroup<NoteSplash>;
	var previewDirty:Bool = true;
	var dirtyTimer:Float = 0;
	var t:Float = 0;
	var dragging:Bool = false;

	static inline var PX = 470;

	public function new(returnTo:String = "options")
	{
		super();
		this.returnTo = returnTo;
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = UI.BG;
		// Show your own skin (not the last song's)
		NoteSkins.songSkin = null;
		NoteSkins.songSplash = null;
		PlayState.isPixelStage = false;

		add(UI.rect(0, 0, FlxG.width, 30, UI.PANEL));
		add(UI.text(12, 6, 400, "Note colours", 14, UI.TEXT, true));
		add(new UIButton(FlxG.width - 96, 4, 88, 22, "Back (Esc)", back));
		add(new UIButton(FlxG.width - 200, 4, 100, 22, "Reset all", function() UIDialog.confirm("Reset all colours", "Every lane of every key count goes back to the original colours.", "Reset", function()
		{
			NoteColors.resetAll();
			Settings_preset("Default");
			changed();
		})));

		add(UI.rect(0, 30, PX - 10, FlxG.height - 30, UI.PANEL_LIGHT));
		var x = 20, y = 46;
		add(UI.text(x, y + 3, 120, "Key count", 12, UI.TEXT_QUIET));
		keysStep = new UIStepper(x + 120, y, 150, 4, 1, 1, 9, 0, function(v)
		{
			keys = Std.int(v);
			lane = Std.int(Math.min(lane, keys - 1));
			buildLanes();
			changed(false);
		}, "Which key count's lanes to edit (1 to 9)");
		add(keysStep);
		y += 34;
		add(UI.text(x, y + 3, 120, "Preset", 12, UI.TEXT_QUIET));
		presetDrop = new UIDropdown(x + 120, y, 210, [for (p in NoteColors.PRESETS) p.name], options.Settings.colorPreset, function(v)
		{
			NoteColors.applyPreset(v);
			changed();
		}, "Colours for colour blindness, high contrast or monochrome. Replaces your colours.");
		add(presetDrop);
		y += 40;
		add(UI.text(x, y, 400, "Lanes (click one)", 12, UI.TEXT_QUIET));
		laneGroup = new FlxTypedGroup<flixel.FlxBasic>();
		add(laneGroup);
		laneY = y + 22;
		y += 90;

		add(UI.text(x, y, 200, "Colour", 12, UI.TEXT_QUIET));
		swatch = new FlxSprite(x + 330, y - 4).makeGraphic(80, 80, FlxColor.WHITE);
		add(UI.box(x + 328, y - 6, 84, 84, UI.BG, UI.BORDER));
		add(swatch);
		y += 22;
		var names = ["Hue", "Saturation", "Brightness"];
		for (i in 0...3)
		{
			var k = i;
			add(UI.text(x, y + 2, 90, names[i], 12));
			var sl = new ColorSlider(x + 92, y, 220, i, function(v, done) sliderMoved(k, v, done));
			sliders.push(sl);
			add(sl);
			y += 30;
		}
		add(UI.text(x, y + 3, 90, "Hex", 12));
		hexField = new UITextField(x + 92, y, 120, "", function(v)
		{
			var c = FlxColor.fromString(v.startsWith("#") ? v : "#" + v);
			if (c == null)
			{
				toast.show("Not a colour code (example: C24B99)", UI.DANGER);
				refreshControls();
				return;
			}
			setColor(c);
		}, "Colour code like C24B99");
		add(hexField);
		y += 40;
		onlyCheck = new UICheckbox(x, y, "Only for " + keys + " keys", false, function(v)
		{
			if (!v)
			{
				// link it back to its direction
				var c = NoteColors.color(keys, lane);
				NoteColors.resetLane(keys, lane);
				NoteColors.setLetter(NoteLayout.letter(keys, lane), c);
			}
			else
				NoteColors.setLane(keys, lane, NoteColors.color(keys, lane));
			changed();
		}, "Ticked: this lane's colour is only for this key count. Unticked: it follows its direction in every key count.");
		add(onlyCheck);
		y += 30;
		add(new UIButton(x, y, 150, 24, "Reset this lane", function()
		{
			NoteColors.resetLane(keys, lane);
			changed();
		}, "Back to the original colour (and linked to its direction again)"));
		y += 40;
		infoTxt = UI.text(x, y, PX - 40, "", 11, UI.TEXT_QUIET);
		add(infoTxt);

		// Preview
		add(UI.text(PX + 10, 40, 400, "Preview  ·  skin: " + NoteSkins.current().name, 12, UI.TEXT_QUIET));
		preview = new FlxTypedGroup<FlxSprite>();
		add(preview);
		splashes = new FlxTypedGroup<NoteSplash>();
		add(splashes);

		toast = new UIToast();
		add(toast);
		add(new UITooltip());

		buildLanes();
		refreshControls();
		super.create();
	}

	var laneY:Float = 0;

	static function Settings_preset(name:String):Void
		options.Settings.colorPreset = name;

	function buildLanes():Void
	{
		for (b in laneGroup.members)
			if (b != null)
				b.destroy();
		laneGroup.clear();
		laneButtons = [];
		laneSwatches = [];
		var w = Std.int(Math.min(46, (PX - 50) / keys - 4));
		for (l in 0...keys)
		{
			var ll = l;
			var bx = 20 + l * (w + 4);
			var b = new UIButton(bx, laneY, w, 22, NoteLayout.laneName(keys, l).substr(0, w >= 46 ? 5 : 3), function()
			{
				lane = ll;
				refreshControls();
			}, NoteLayout.laneName(keys, l));
			laneGroup.add(b);
			laneButtons.push(b);
			var sw = new FlxSprite(bx, laneY + 26).makeGraphic(w, 26, FlxColor.WHITE);
			laneGroup.add(sw);
			laneSwatches.push(sw);
		}
		onlyCheck.label.text = "Only for " + keys + " keys";
	}

	function refreshControls():Void
	{
		var c = NoteColors.color(keys, lane);
		swatch.color = c;
		for (l in 0...laneSwatches.length)
		{
			laneSwatches[l].color = NoteColors.color(keys, l);
			laneButtons[l].toggled = l == lane;
		}
		if (!dragging)
		{
			sliders[0].setValue(c.hue / 360);
			sliders[1].setValue(c.saturation);
			sliders[2].setValue(c.brightness);
		}
		for (s in sliders)
			s.setHue(sliders[0].value * 360, sliders[1].value, sliders[2].value);
		hexField.text = c.toHexString(false, false);
		onlyCheck.checked = NoteColors.isSeparate(keys, lane);
		var l = NoteLayout.letter(keys, lane);
		var sameDir = [];
		for (k in 1...10)
			for (i in 0...k)
				if (NoteLayout.letter(k, i) == l && !NoteColors.isSeparate(k, i))
				{
					sameDir.push(k);
					break;
				}
		infoTxt.text = NoteLayout.laneName(keys, lane) + " lane"
			+ (onlyCheck.checked ? " — only for " + keys + " keys." : " — linked: the same colour in " + sameDir.length + " key counts.")
			+ "\nOriginal colour: " + NoteColors.original(l).toHexString(false, false)
			+ (NoteSkins.recolors(NoteSkins.current()) ? "" : "\nYour skin keeps its own colours (Options → Notes → Recolour all skins); only lanes beyond the first four use these.");
	}

	function sliderMoved(which:Int, v:Float, done:Bool):Void
	{
		dragging = !done;
		var h = sliders[0].value * 360, s = sliders[1].value, b = sliders[2].value;
		setColor(FlxColor.fromHSB(h, s, b), done);
	}

	function setColor(c:FlxColor, rebuild:Bool = true):Void
	{
		if (NoteColors.isSeparate(keys, lane))
			NoteColors.setLane(keys, lane, c);
		else
			NoteColors.setLetter(NoteLayout.letter(keys, lane), c);
		options.Settings.colorPreset = "Custom";
		changed(rebuild);
	}

	function changed(rebuild:Bool = true):Void
	{
		options.Settings.flush();
		refreshControls();
		if (presetDrop != null)
			presetDrop.setSelected(options.Settings.colorPreset);
		if (rebuild)
			previewDirty = true;
		else
			dirtyTimer = 0.25; // while dragging: rebuild a moment after it stops
	}

	function buildPreview():Void
	{
		NoteArt.clearCache();
		for (s in preview.members)
			if (s != null)
				s.destroy();
		preview.clear();
		strums = [];
		notesPrev = [];
		var sp = Math.min(112, (FlxG.width - PX - 40) / keys);
		var scale = Math.min(0.7, sp / 160);
		var x0 = PX + 20 + ((FlxG.width - PX - 40) - sp * keys) / 2;
		for (l in 0...keys)
		{
			var s = new StrumNote(x0 + l * sp, 90, l, keys, false);
			s.setGraphicSize(Std.int(s.frameWidth * scale));
			s.updateHitbox();
			s.playAnim('static');
			preview.add(s);
			strums.push(s);
			// a note with a hold under each lane
			var n = new FlxSprite();
			NoteLayout.addNoteAnims(n, keys, l);
			n.animation.play('scroll');
			n.setGraphicSize(Std.int(n.frameWidth * scale));
			n.updateHitbox();
			preview.add(n);
			notesPrev.push(n);
		}
		// three rows below: resting, pressed, lit up (frozen) + labels
		var labels = ["Resting", "Pressed", "Lit up"];
		for (r in 0...3)
		{
			for (l in 0...keys)
			{
				var s = new StrumNote(x0 + l * sp, 420 + r * 95, l, keys, false);
				s.setGraphicSize(Std.int(s.frameWidth * scale * 0.8));
				s.updateHitbox();
				s.playAnim(["static", "pressed", "confirm"][r], true);
				s.animation.pause();
				preview.add(s);
			}
			var tx = new FlxText(PX + 10, 420 + r * 95 + 30, 120, labels[r], 12);
			tx.font = UI.FONT;
			preview.add(tx);
		}
		previewDirty = false;
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		super.update(elapsed);
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		if (dirtyTimer > 0)
		{
			dirtyTimer -= elapsed;
			if (dirtyTimer <= 0 && !dragging)
				previewDirty = true;
		}
		if (previewDirty)
			buildPreview();

		// notes scroll up into the strums one lane after another; a hit lights the strum and splashes
		t += elapsed;
		var period = 0.45;
		for (l in 0...notesPrev.length)
		{
			var phase = (t - l * period) % (period * keys);
			if (phase < 0)
				phase += period * keys;
			var p = phase / (period * keys);
			var n = notesPrev[l], s = strums[l];
			n.x = s.x + (s.width - n.width) / 2;
			n.y = s.y + (1 - p) * 300;
			n.visible = p < 1;
			if (phase < elapsed * 1.5 && s != null)
			{
				s.playAnim('confirm', true);
				s.resetTimer = 0.15;
				var sp = splashes.recycle(NoteSplash);
				sp.setup(s, NoteLayout.splashColor(keys, l), false, null, s.width / 110, NoteArt.shownColor(keys, l));
				sp.cameras = cameras;
				splashes.add(sp);
			}
		}

		if (UI.popup == null && !UI.typing && FlxG.keys.justPressed.ESCAPE)
			back();
	}

	function back():Void
	{
		options.Settings.flush();
		NoteArt.clearCache();
		FlxG.mouse.visible = returnTo != "options";
		if (returnTo == "hub")
			FlxG.switchState(new editors.EditorHubState());
		else
		{
			FlxG.mouse.visible = false;
			if (Main.fpsCounter != null)
				Main.fpsCounter.visible = options.Settings.showFPS;
			FlxG.switchState(new options.OptionsState());
		}
	}
}

/** A horizontal colour slider (hue, saturation or brightness) showing the colours along it. **/
class ColorSlider extends flixel.group.FlxSpriteGroup
{
	public var value:Float = 0;
	/** The popup this slider is in (null = the editor itself). **/
	public var popupOwner:Dynamic = null;

	var bar:FlxSprite;
	var knob:FlxSprite;
	var kind:Int;
	var w:Int;
	var onChange:Float->Bool->Void;
	var held:Bool = false;
	var shownHue:Float = -1;
	var shownS:Float = -1;
	var shownB:Float = -1;

	public function new(x:Float, y:Float, w:Int, kind:Int, onChange:Float->Bool->Void)
	{
		super(x, y);
		this.w = w;
		this.kind = kind;
		this.onChange = onChange;
		add(UI.box(-2, -2, w + 4, 24, UI.BG, UI.BORDER));
		bar = new FlxSprite(0, 0).makeGraphic(w, 20, FlxColor.WHITE, true);
		add(bar);
		knob = new FlxSprite(0, -4).makeGraphic(6, 28, FlxColor.WHITE);
		add(knob);
	}

	/** Redraw the colours along the bar for the current colour. **/
	public function setHue(h:Float, s:Float, b:Float):Void
	{
		if (h == shownHue && s == shownS && b == shownB)
			return;
		shownHue = h;
		shownS = s;
		shownB = b;
		var bmp = bar.pixels;
		for (i in 0...w)
		{
			var f = i / (w - 1);
			var c = switch (kind)
			{
				case 0: FlxColor.fromHSB(f * 360, 1, 1);
				case 1: FlxColor.fromHSB(h, f, Math.max(0.3, b));
				default: FlxColor.fromHSB(h, s, f);
			};
			bmp.fillRect(new openfl.geom.Rectangle(i, 0, 1, 20), c);
		}
		bar.dirty = true;
	}

	public function setValue(v:Float):Void
	{
		value = Math.max(0, Math.min(1, v));
		knob.x = x + value * (w - 1) - 3;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		var over = UI.canInteract(popupOwner) && FlxG.mouse.screenX >= x - 4 && FlxG.mouse.screenX <= x + w + 4 && FlxG.mouse.screenY >= y - 4
			&& FlxG.mouse.screenY <= y + 24;
		if (over)
			UI.mouseOverUI = true;
		if (over && FlxG.mouse.justPressed)
			held = true;
		if (held)
		{
			setValue((FlxG.mouse.screenX - x) / (w - 1));
			var done = FlxG.mouse.justReleased || !FlxG.mouse.pressed;
			onChange(value, done);
			if (done)
				held = false;
		}
	}
}
