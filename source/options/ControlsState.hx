package options;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.input.keyboard.FlxKey;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
	Options > Controls: the keys that hit notes, for every key count (1-9).
	Gameplay and the chart editor's live input both use these keys.

	Keyboard: Left/Right choose, Up/Down change row, Enter edits, Esc goes back (cancels).
	The mouse works too: click a key box, the arrows beside the key count, or a button.
**/
class ControlsState extends MusicBeatState
{
	/** Where Esc / Done goes: "options" or "chart" (back to the open chart editor). **/
	public static var returnTo:String = "options";

	var keys:Int = 4;
	var row:Int = 0; // 0 key count, 1 main key, 2 second key, 3 buttons
	var col:Int = 0;
	var waiting:Bool = false;
	var confirmConflicts:Bool = false;
	var snap:Array<Array<Array<FlxKey>>>;

	var countText:FlxText;
	var arrowLeft:FlxText;
	var arrowRight:FlxText;
	var strums:FlxTypedGroup<StrumNote>;
	var laneTexts:FlxTypedGroup<FlxText>;
	var boxes:Array<Array<{bg:FlxSprite, text:FlxText}>> = [];
	var boxGroup:FlxTypedGroup<FlxSprite>;
	var boxTextGroup:FlxTypedGroup<FlxText>;
	var buttons:Array<{bg:FlxSprite, text:FlxText, action:Void->Void}> = [];
	var infoText:FlxText;
	var warnText:FlxText;

	static inline var BTN_Y:Int = 560;

	public function new(?startKeys:Int = 4)
	{
		super();
		keys = NoteLayout.clampKeys(startKeys);
	}

	override function create()
	{
		NoteKeybinds.load();
		snap = NoteKeybinds.snapshot();
		FlxG.mouse.visible = true;

		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFF5B7BD5;
		bg.setGraphicSize(Std.int(bg.width * 1.1));
		bg.updateHitbox();
		bg.screenCenter();
		bg.antialiasing = true;
		add(bg);

		var title = txt(0, 24, FlxG.width, "CONTROLS", 40, CENTER);
		add(title);

		countText = txt(0, 84, FlxG.width, "", 32, CENTER);
		add(countText);
		arrowLeft = txt(FlxG.width / 2 - 170, 84, 40, "<", 32, CENTER);
		arrowRight = txt(FlxG.width / 2 + 130, 84, 40, ">", 32, CENTER);
		add(arrowLeft);
		add(arrowRight);

		strums = new FlxTypedGroup<StrumNote>();
		add(strums);
		laneTexts = new FlxTypedGroup<FlxText>();
		add(laneTexts);
		boxGroup = new FlxTypedGroup<FlxSprite>();
		add(boxGroup);
		boxTextGroup = new FlxTypedGroup<FlxText>();
		add(boxTextGroup);

		add(txt(40, 352, 200, "Main key", 20, LEFT));
		add(txt(40, 412, 200, "Second key", 20, LEFT));

		var labels = ["Reset to defaults", "Cancel", "Done"];
		var actions:Array<Void->Void> = [resetDefaults, cancel, done];
		for (i in 0...labels.length)
		{
			var w = 260;
			var x = FlxG.width / 2 - (labels.length * (w + 20) - 20) / 2 + i * (w + 20);
			var b = new FlxSprite(x, BTN_Y).makeGraphic(w, 46, 0xFFFFFFFF);
			var t = txt(x, BTN_Y + 10, w, labels[i], 24, CENTER);
			add(b);
			add(t);
			buttons.push({bg: b, text: t, action: actions[i]});
		}

		warnText = txt(40, 470, FlxG.width - 80, "", 20, CENTER);
		warnText.color = 0xFFFF6060;
		add(warnText);

		var box = new FlxSprite(0, FlxG.height - 70).makeGraphic(FlxG.width, 70, 0x99000000);
		add(box);
		infoText = txt(40, FlxG.height - 58, FlxG.width - 80, "", 20, CENTER);
		add(infoText);

		rebuild();
		super.create();
	}

	function txt(x:Float, y:Float, w:Float, s:String, size:Int, align:FlxTextAlign):FlxText
	{
		var t = new FlxText(x, y, w, s, size);
		t.setFormat("assets/fonts/vcr.ttf", size, FlxColor.WHITE, align, OUTLINE, FlxColor.BLACK);
		t.borderSize = 2;
		return t;
	}

	/** Lay out the arrows and key boxes for the current key count. **/
	function rebuild():Void
	{
		for (s in strums.members)
			if (s != null)
				s.destroy();
		strums.clear();
		for (t in laneTexts.members)
			if (t != null)
				t.destroy();
		laneTexts.clear();
		for (b in boxGroup.members)
			if (b != null)
				b.destroy();
		boxGroup.clear();
		for (t in boxTextGroup.members)
			if (t != null)
				t.destroy();
		boxTextGroup.clear();
		boxes = [];

		var slotW = Math.min(120, (FlxG.width - 260) / keys);
		var left = 220 + ((FlxG.width - 260) - slotW * keys) / 2;
		var arrowScale = Math.min(0.7, slotW / 160);
		for (i in 0...keys)
		{
			var cx = left + slotW * i + slotW / 2;
			var s = new StrumNote(0, 0, i, keys, false);
			s.scale.set(arrowScale, arrowScale);
			s.updateHitbox();
			s.setPosition(cx - s.width / 2, 170);
			s.playAnim('static');
			strums.add(s);
			var name = txt(cx - slotW / 2, 290, slotW, NoteLayout.laneName(keys, i), 14, CENTER);
			laneTexts.add(name);
			var lane:Array<{bg:FlxSprite, text:FlxText}> = [];
			for (slot in 0...NoteKeybinds.SLOTS)
			{
				var y = 340 + slot * 60;
				var b = new FlxSprite(cx - slotW / 2 + 4, y).makeGraphic(Std.int(slotW - 8), 46, 0xFFFFFFFF);
				var t = txt(cx - slotW / 2 + 4, y + 13, slotW - 8, "", slotW < 80 ? 14 : 18, CENTER);
				boxGroup.add(b);
				boxTextGroup.add(t);
				lane.push({bg: b, text: t});
			}
			boxes.push(lane);
		}
		if (col >= keys)
			col = keys - 1;
		refresh();
	}

	function refresh():Void
	{
		countText.text = keys + (keys == 1 ? " KEY" : " KEYS");
		var conflicts = NoteKeybinds.conflicts(keys);
		var bad:Array<Bool> = [for (i in 0...keys) false];
		for (c in conflicts)
		{
			bad[c[0]] = true;
			bad[c[1]] = true;
		}
		for (i in 0...keys)
			for (slot in 0...NoteKeybinds.SLOTS)
			{
				var b = boxes[i][slot];
				var key = NoteKeybinds.get(keys, i, slot);
				var selected = (row == slot + 1 && col == i);
				b.text.text = (waiting && selected) ? "..." : NoteKeybinds.prettyKey(key);
				var fill:FlxColor = bad[i] && key != FlxKey.NONE ? 0xFF8A2030 : 0xFF202432;
				if (selected)
					fill = waiting ? 0xFFE0A020 : 0xFF3A6FD8;
				b.bg.color = fill;
				b.bg.alpha = 0.9;
			}
		var countSel = row == 0;
		countText.color = countSel ? FlxColor.YELLOW : FlxColor.WHITE;
		arrowLeft.color = arrowRight.color = countText.color;
		for (i in 0...buttons.length)
		{
			buttons[i].bg.color = (row == 3 && col == i) ? 0xFF3A6FD8 : 0xFF202432;
			buttons[i].bg.alpha = 0.9;
		}

		var warn = "";
		for (c in conflicts)
		{
			var shared = [for (k in NoteKeybinds.binds[keys][c[0]]) if (k != FlxKey.NONE && NoteKeybinds.binds[keys][c[1]].indexOf(k) >= 0) k];
			warn += (warn == "" ? "" : "   ") + NoteKeybinds.prettyKey(shared[0]) + " is used by " + NoteLayout.laneName(keys, c[0]) + " and "
				+ NoteLayout.laneName(keys, c[1]);
		}
		for (i in 0...keys)
			if (NoteKeybinds.get(keys, i, 0) == FlxKey.NONE && NoteKeybinds.get(keys, i, 1) == FlxKey.NONE)
				warn += (warn == "" ? "" : "   ") + NoteLayout.laneName(keys, i) + " has no key";
		if (confirmConflicts && warn != "")
			warn += "\nPress Done again to save anyway.";
		warnText.text = warn;

		infoText.text = if (waiting) "Press the new key. Esc = keep the old one. Backspace = no key." else switch (row)
		{
			case 0: "Left/Right: choose the key count (1-9). Each key count has its own keys.";
			case 1 | 2: "Enter: change this key. Delete: clear it. Used in songs and in the chart editor (live input).";
			default: "Enter to choose. Esc cancels all changes.";
		};
	}

	function changeKeys(d:Int):Void
	{
		keys = NoteLayout.clampKeys(keys + d);
		confirmConflicts = false;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		rebuild();
	}

	function moveRow(d:Int):Void
	{
		row = (row + d + 4) % 4;
		if (row == 3 && col >= buttons.length)
			col = buttons.length - 1;
		if ((row == 1 || row == 2) && col >= keys)
			col = keys - 1;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		refresh();
	}

	function moveCol(d:Int):Void
	{
		if (row == 0)
		{
			changeKeys(d);
			return;
		}
		var count = row == 3 ? buttons.length : keys;
		col = (col + d + count) % count;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		refresh();
	}

	function setKey(key:FlxKey):Void
	{
		NoteKeybinds.set(keys, col, row - 1, key);
		confirmConflicts = false;
		waiting = false;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		refresh();
	}

	function resetDefaults():Void
	{
		NoteKeybinds.resetToDefaults(keys);
		confirmConflicts = false;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		refresh();
	}

	function cancel():Void
	{
		NoteKeybinds.restore(snap);
		FlxG.sound.play(Paths.sound('cancelMenu'));
		leave();
	}

	function done():Void
	{
		var hasProblem = warnText.text != "";
		if (hasProblem && !confirmConflicts)
		{
			confirmConflicts = true;
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
			refresh();
			return;
		}
		NoteKeybinds.flush();
		FlxG.sound.play(Paths.sound('confirmMenu'));
		leave();
	}

	function leave():Void
	{
		if (returnTo == "chart" && editors.chart.ChartEditorState.session != null)
		{
			returnTo = "options";
			FlxG.switchState(new editors.chart.ChartEditorState());
		}
		else
		{
			FlxG.mouse.visible = false;
			FlxG.switchState(new OptionsState());
		}
	}

	function activate():Void
	{
		switch (row)
		{
			case 1 | 2:
				waiting = true;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
				refresh();
			case 3:
				buttons[col].action();
			default:
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (waiting)
		{
			var key:FlxKey = FlxG.keys.firstJustPressed();
			if (key == FlxKey.NONE)
				return;
			if (key == FlxKey.ESCAPE)
			{
				waiting = false;
				refresh();
			}
			else if (key == FlxKey.BACKSPACE || key == FlxKey.DELETE)
				setKey(FlxKey.NONE);
			else if (NoteKeybinds.isReserved(key))
			{
				infoText.text = NoteKeybinds.prettyKey(key) + " can't be used for notes (it opens the pause menu). Pick another key.";
			}
			else
				setKey(key);
			return;
		}

		if (FlxG.mouse.justPressed)
			handleClick();

		if (FlxG.keys.justPressed.UP)
			moveRow(-1);
		else if (FlxG.keys.justPressed.DOWN)
			moveRow(1);
		else if (FlxG.keys.justPressed.LEFT)
			moveCol(-1);
		else if (FlxG.keys.justPressed.RIGHT)
			moveCol(1);
		else if (FlxG.keys.justPressed.ENTER)
			activate();
		else if ((FlxG.keys.justPressed.DELETE || FlxG.keys.justPressed.BACKSPACE) && (row == 1 || row == 2))
			setKey(FlxKey.NONE);
		else if (FlxG.keys.justPressed.ESCAPE)
			cancel();
	}

	function handleClick():Void
	{
		var m = FlxG.mouse.getScreenPosition();
		if (arrowLeft.overlapsPoint(m))
		{
			row = 0;
			changeKeys(-1);
			return;
		}
		if (arrowRight.overlapsPoint(m))
		{
			row = 0;
			changeKeys(1);
			return;
		}
		for (i in 0...boxes.length)
			for (slot in 0...boxes[i].length)
				if (boxes[i][slot].bg.overlapsPoint(m))
				{
					row = slot + 1;
					col = i;
					activate();
					return;
				}
		for (i in 0...buttons.length)
			if (buttons[i].bg.overlapsPoint(m))
			{
				row = 3;
				col = i;
				activate();
				return;
			}
	}
}
