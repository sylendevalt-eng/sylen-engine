package editors.ui;

import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.ui.FlxInputText;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.util.FlxColor;

using StringTools;

/**
	Claude Engine editor UI kit.

	Small, consistent widgets shared by every editor (chart, character, stage,
	dialogue...). Everything is drawn in screen space with the default camera.

	Rules every widget follows:
	 - Hover shows a tooltip (if it has one) after a short delay.
	 - While a popup (dropdown, menu, dialog) is open, only the popup reacts.
	 - While a text field has focus, editor keyboard shortcuts are ignored
	   (check `UI.typing`).
**/
class UI
{
	// ---- Theme ----
	public static inline var FONT:String = "assets/fonts/DejaVuSans.ttf";
	public static inline var FONT_BOLD:String = "assets/fonts/DejaVuSans-Bold.ttf";

	public static var BG:FlxColor = 0xFF17181C;
	public static var PANEL:FlxColor = 0xFF22242A;
	public static var PANEL_LIGHT:FlxColor = 0xFF2C2F37;
	public static var BORDER:FlxColor = 0xFF3A3E48;
	public static var BUTTON:FlxColor = 0xFF323640;
	public static var BUTTON_HOVER:FlxColor = 0xFF3E4350;
	public static var BUTTON_DOWN:FlxColor = 0xFF4A5060;
	public static var TEXT:FlxColor = 0xFFE9EAEE;
	public static var TEXT_QUIET:FlxColor = 0xFF9DA2AE;
	public static var TEXT_DISABLED:FlxColor = 0xFF5E6370;
	public static var ACCENT:FlxColor = 0xFF31A2FD; // FNF blue
	public static var ACCENT_2:FlxColor = 0xFFFF4FA3; // FNF pink
	public static var GOOD:FlxColor = 0xFF12FA05; // FNF green
	public static var WARN:FlxColor = 0xFFFFC94D;
	public static var DANGER:FlxColor = 0xFFF9393F; // FNF red
	public static var INPUT_BG:FlxColor = 0xFF121317;

	/** A text field currently has keyboard focus: editors must not react to shortcut keys. **/
	public static var typing(get, never):Bool;

	/** Widgets that are under the mouse this frame register here, so editors know not to treat the click as a grid click. **/
	public static var mouseOverUI:Bool = false;

	/** The open popup (dropdown list, menu, dialog), or null. Only one at a time. **/
	public static var popup:UIPopup = null;

	/** Tooltip text requested by the widget under the mouse this frame. **/
	public static var hoverTip:String = null;

	static var inputs:Array<FlxInputText> = [];

	static function get_typing():Bool
	{
		for (i in inputs)
			if (i != null && i.exists && i.hasFocus)
				return true;
		return false;
	}

	public static function registerInput(t:FlxInputText):Void
	{
		if (inputs.indexOf(t) < 0)
			inputs.push(t);
	}

	public static function unregisterInput(t:FlxInputText):Void
		inputs.remove(t);

	public static function clearFocus():Void
	{
		for (i in inputs)
			if (i != null && i.hasFocus)
				i.hasFocus = false;
	}

	/** Call once per frame, before widgets update. **/
	public static function beginFrame():Void
	{
		mouseOverUI = false;
		hoverTip = null;
		// Popups closed last frame are destroyed now, outside of any update loop.
		// (Destroying a popup from inside its own button click crashed the game.)
		if (closedPopups.length > 0)
		{
			var list = closedPopups;
			closedPopups = [];
			for (p in list)
				p.destroy();
		}
		// Forget text boxes that no longer exist (closed dialogs)
		inputs = [for (i in inputs) if (i != null && i.exists) i];
	}

	/** Popups waiting to be destroyed at the start of the next frame. **/
	public static var closedPopups:Array<UIPopup> = [];

	/** Reset global state when an editor closes. **/
	public static function reset():Void
	{
		inputs = [];
		popup = null;
		closedPopups = [];
		mouseOverUI = false;
		hoverTip = null;
	}

	public static function text(x:Float, y:Float, width:Float, str:String, size:Int = 12, ?color:FlxColor, bold:Bool = false):FlxText
	{
		var t = new FlxText(x, y, width, str, size);
		t.setFormat(bold ? FONT_BOLD : FONT, size, color == null ? TEXT : color);
		t.antialiasing = true;
		return t;
	}

	public static function rect(x:Float, y:Float, w:Int, h:Int, color:FlxColor):FlxSprite
	{
		var s = new FlxSprite(x, y);
		s.makeGraphic(w < 1 ? 1 : w, h < 1 ? 1 : h, color, true);
		return s;
	}

	/** Box with a 1 px border. **/
	public static function box(x:Float, y:Float, w:Int, h:Int, fill:FlxColor, border:FlxColor):FlxSprite
	{
		var s = new FlxSprite(x, y);
		s.makeGraphic(w, h, border, true);
		s.pixels.fillRect(new openfl.geom.Rectangle(1, 1, w - 2, h - 2), fill);
		s.dirty = true;
		return s;
	}

	public static inline function mouseIn(x:Float, y:Float, w:Float, h:Float):Bool
	{
		var mx = FlxG.mouse.screenX, my = FlxG.mouse.screenY;
		return mx >= x && mx < x + w && my >= y && my < y + h;
	}

	/** Mark a control (and the controls inside it) as part of a popup. **/
	public static function claim(s:Dynamic, owner:Dynamic):Void
	{
		if (Std.is(s, UIButton))
			cast(s, UIButton).setPopupOwner(owner);
		else if (Std.is(s, UIStepper))
			cast(s, UIStepper).setPopupOwner(owner);
		else if (Std.is(s, UICheckbox))
			cast(s, UICheckbox).popupOwner = owner;
		else if (Std.is(s, UITextField))
			cast(s, UITextField).popupOwner = owner;
		else if (Std.is(s, UIDropdown))
			cast(s, UIDropdown).popupOwner = owner;
	}

	/** True if this widget may react to the mouse (no popup open, or the widget belongs to the open popup). **/
	public static inline function canInteract(owner:Dynamic):Bool
		return popup == null || popup == owner;
}

/** Base for things that float above everything (dropdown lists, menus, dialogs). **/
class UIPopup extends FlxSpriteGroup
{
	public var closeOnOutsideClick:Bool = true;
	public var onClose:Void->Void;
	/**
		A big popup (like the MIDI importer) stays open under the lists and dialogs opened from it;
		they hand control back to it when they close.
	**/
	public var keepUnderChildren:Bool = false;
	var parentPopup:UIPopup = null;

	var px:Float;
	var py:Float;
	var pw:Float;
	var ph:Float;

	public function new()
	{
		super();
	}

	/**
		Anything placed in a popup belongs to it, so it keeps working while the popup is open
		(the editor ignores controls outside the open popup). Before this was automatic, controls
		had to be marked by hand, and the number boxes in Editor settings were forgotten.
	**/
	override public function add(s:FlxSprite):FlxSprite
	{
		UI.claim(s, this);
		return super.add(s);
	}

	public function open():Void
	{
		if (UI.popup != null && UI.popup != this)
		{
			if (UI.popup.keepUnderChildren)
				parentPopup = UI.popup;
			else
				UI.popup.close();
		}
		UI.popup = this;
		visible = active = true;
		FlxG.state.add(this);
	}

	public var closed(default, null):Bool = false;

	/**
		Close the popup. It disappears at once but is only destroyed at the start of the
		next frame, because close() is usually called from one of its own buttons while
		the popup is still being updated.
	**/
	public function close():Void
	{
		if (closed)
			return;
		closed = true;
		if (UI.popup == this)
			UI.popup = parentPopup != null && !parentPopup.closed ? parentPopup : null;
		visible = false;
		active = false;
		for (m in members)
			if (m != null && Std.isOfType(m, UITextField))
			{
				var tf:UITextField = cast m;
				tf.input.hasFocus = false;
			}
		if (FlxG.state != null)
			FlxG.state.remove(this, true);
		if (onClose != null)
			onClose();
		UI.closedPopups.push(this);
	}

	override function update(elapsed:Float)
	{
		if (closed)
			return;
		super.update(elapsed);
		if (closed || !exists)
			return;
		if (UI.mouseIn(px, py, pw, ph))
			UI.mouseOverUI = true;
		else if (closeOnOutsideClick && (FlxG.mouse.justPressed || FlxG.mouse.justPressedRight))
		{
			UI.mouseOverUI = true; // swallow this click
			close();
		}
	}
}

class UIButton extends FlxSpriteGroup
{
	public var onClick:Void->Void;
	public var tooltip:String;
	public var enabled(default, set):Bool = true;
	public var label:FlxText;
	public var toggled(default, set):Bool = false;

	var bg:FlxSprite;
	var w:Int;
	var h:Int;
	var state:Int = -1;
	var popupOwner:Dynamic = null;

	public function new(x:Float, y:Float, w:Int, h:Int, text:String, ?onClick:Void->Void, ?tooltip:String, size:Int = 12)
	{
		super(x, y);
		this.w = w;
		this.h = h;
		this.onClick = onClick;
		this.tooltip = tooltip;
		bg = UI.box(0, 0, w, h, UI.BUTTON, UI.BORDER);
		add(bg);
		label = UI.text(0, 0, w, text, size);
		label.alignment = CENTER;
		label.y = Std.int((h - label.height) / 2);
		add(label);
		paint(0);
	}

	/** Mark this button as part of a popup so it still works while that popup is open. **/
	public function setPopupOwner(p:Dynamic):UIButton
	{
		popupOwner = p;
		return this;
	}

	function set_enabled(v:Bool):Bool
	{
		enabled = v;
		label.color = v ? UI.TEXT : UI.TEXT_DISABLED;
		return v;
	}

	function set_toggled(v:Bool):Bool
	{
		toggled = v;
		state = -1;
		return v;
	}

	public function setText(t:String):Void
	{
		label.text = t;
		label.y = y + Std.int((h - label.height) / 2);
	}

	function paint(s:Int):Void
	{
		if (s == state)
			return;
		state = s;
		var fill = switch (s)
		{
			case 1: UI.BUTTON_HOVER;
			case 2: UI.BUTTON_DOWN;
			default: toggled ? 0xFF234C78 : UI.BUTTON;
		};
		bg.pixels.fillRect(new openfl.geom.Rectangle(1, 1, w - 2, h - 2), fill);
		bg.pixels.fillRect(new openfl.geom.Rectangle(0, 0, w, 1), toggled ? UI.ACCENT : UI.BORDER);
		bg.dirty = true;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (!visible)
			return;
		var over = UI.mouseIn(x, y, w, h) && UI.canInteract(popupOwner);
		if (over)
		{
			UI.mouseOverUI = true;
			if (tooltip != null)
				UI.hoverTip = tooltip;
		}
		if (!enabled)
		{
			paint(0);
			return;
		}
		paint(over ? (FlxG.mouse.pressed ? 2 : 1) : 0);
		if (over && FlxG.mouse.justReleased && onClick != null)
			onClick();
	}
}

class UICheckbox extends FlxSpriteGroup
{
	public var checked(default, set):Bool;
	public var onChange:Bool->Void;
	/** The popup this control is in (null = the main screen). **/
	public var popupOwner:Dynamic = null;
	public var tooltip:String;

	var boxSpr:FlxSprite;
	var tick:FlxSprite;
	public var label:FlxText;
	var w:Float;

	public function new(x:Float, y:Float, text:String, checked:Bool, ?onChange:Bool->Void, ?tooltip:String)
	{
		super(x, y);
		this.onChange = onChange;
		this.tooltip = tooltip;
		boxSpr = UI.box(0, 0, 16, 16, UI.INPUT_BG, UI.BORDER);
		add(boxSpr);
		tick = UI.rect(4, 4, 8, 8, UI.ACCENT);
		add(tick);
		label = UI.text(22, -1, 0, text, 12);
		add(label);
		w = 24 + label.width;
		this.checked = checked;
	}

	function set_checked(v:Bool):Bool
	{
		checked = v;
		tick.visible = v;
		return v;
	}

	override function draw()
	{
		// A group being shown makes all its children visible; the tick must follow `checked`
		tick.visible = checked;
		super.draw();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (!visible)
			return;
		var over = UI.mouseIn(x, y - 2, w, 20) && UI.canInteract(popupOwner);
		if (over)
		{
			UI.mouseOverUI = true;
			if (tooltip != null)
				UI.hoverTip = tooltip;
			if (FlxG.mouse.justReleased)
			{
				checked = !checked;
				if (onChange != null)
					onChange(checked);
			}
		}
	}
}

/** Single-line text box. Calls `onCommit` when Enter is pressed or focus is lost. **/
class UITextField extends FlxSpriteGroup
{
	public var input:FlxInputText;
	public var onCommit:String->Void;
	/** The popup this control is in (null = the main screen). **/
	public var popupOwner:Dynamic = null;
	public var tooltip:String;
	public var text(get, set):String;

	var w:Int;

	public function new(x:Float, y:Float, w:Int, value:String, ?onCommit:String->Void, ?tooltip:String, numeric:Bool = false)
	{
		super(x, y);
		this.w = w;
		this.onCommit = onCommit;
		this.tooltip = tooltip;
		add(UI.box(0, 0, w, 22, UI.INPUT_BG, UI.BORDER));
		input = new FlxInputText(4, 3, w - 8, value, 12, UI.TEXT, UI.INPUT_BG, true);
		input.font = UI.FONT;
		input.background = false;
		// the library's own border picture is shared between same-size fields and can be thrown away while
		// another field still draws it (crash); our box above is the border, so switch it off
		input.fieldBorderThickness = 0;
		input.caretColor = UI.TEXT;
		if (numeric)
			input.customFilterPattern = ~/[^0-9.\-]*/g;
		input.callback = function(t:String, action:String)
		{
			if (action == FlxInputText.ENTER_ACTION)
			{
				input.hasFocus = false;
				commit();
			}
		};
		input.focusLost = commit;
		add(input);
		UI.registerInput(input);
	}

	function commit():Void
	{
		if (onCommit != null)
			onCommit(input.text);
	}

	function get_text():String
		return input.text;

	function set_text(v:String):String
	{
		if (!input.hasFocus)
			input.text = v;
		return v;
	}

	override function update(elapsed:Float)
	{
		if (!UI.canInteract(popupOwner) && FlxG.mouse.justPressed)
		{
			// A popup is open: don't let a click through it focus this field.
			var had = input.hasFocus;
			super.update(elapsed);
			input.hasFocus = had;
			return;
		}
		super.update(elapsed);
		if (visible && UI.mouseIn(x, y, w, 22))
		{
			UI.mouseOverUI = true;
			if (tooltip != null)
				UI.hoverTip = tooltip;
		}
	}

	override function destroy()
	{
		UI.unregisterInput(input);
		super.destroy();
	}
}

/** Number box with − and + buttons. Mouse wheel over it also changes the value. **/
class UIStepper extends FlxSpriteGroup
{
	public var value(default, null):Float;
	public var step:Float;
	public var min:Float;
	public var max:Float;
	public var decimals:Int;
	public var onChange:Float->Void;

	var field:UITextField;
	var minus:UIButton;
	var plus:UIButton;
	var w:Int;
	var popupOwner:Dynamic = null;

	/** Part of a popup: its buttons, box and mouse wheel keep working while it is open. **/
	public function setPopupOwner(p:Dynamic):UIStepper
	{
		popupOwner = p;
		minus.setPopupOwner(p);
		plus.setPopupOwner(p);
		field.popupOwner = p;
		return this;
	}

	public function new(x:Float, y:Float, w:Int, value:Float, step:Float, min:Float, max:Float, decimals:Int, ?onChange:Float->Void, ?tooltip:String)
	{
		super(x, y);
		this.w = w;
		this.step = step;
		this.min = min;
		this.max = max;
		this.decimals = decimals;
		this.onChange = onChange;
		minus = new UIButton(0, 0, 22, 22, "−", function() nudge(-1), tooltip);
		add(minus);
		field = new UITextField(24, 0, w - 48, "", function(t) setFromUser(Std.parseFloat(t)), tooltip, true);
		add(field);
		plus = new UIButton(w - 22, 0, 22, 22, "+", function() nudge(1), tooltip);
		add(plus);
		setValue(value);
	}

	function nudge(dir:Int):Void
	{
		var mult = FlxG.keys.pressed.SHIFT ? 10 : 1;
		setFromUser(value + dir * step * mult);
	}

	function setFromUser(v:Float):Void
	{
		if (Math.isNaN(v))
		{
			setValue(value);
			return;
		}
		var old = value;
		setValue(v);
		if (value != old && onChange != null)
			onChange(value);
	}

	public function setValue(v:Float):Void
	{
		if (v < min)
			v = min;
		if (v > max)
			v = max;
		var p = Math.pow(10, decimals);
		v = Math.round(v * p) / p;
		value = v;
		field.text = format(v);
	}

	function format(v:Float):String
	{
		if (decimals <= 0)
			return Std.string(Std.int(v));
		var s = Std.string(v);
		return s;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (visible && UI.canInteract(popupOwner) && UI.mouseIn(x, y, w, 22) && FlxG.mouse.wheel != 0)
			nudge(FlxG.mouse.wheel > 0 ? 1 : -1);
	}
}

/** A button that opens a list of choices. **/
class UIDropdown extends FlxSpriteGroup
{
	public var options:Array<String>;
	public var selected(default, null):String;
	/** The popup this control is in (null = the main screen). **/
	public var popupOwner(default, set):Dynamic = null;
	public var onChange:String->Void;
	public var tooltip:String;

	var button:UIButton;

	function set_popupOwner(p:Dynamic):Dynamic
	{
		popupOwner = p;
		if (button != null)
			button.setPopupOwner(p);
		return p;
	}
	var w:Int;

	public function new(x:Float, y:Float, w:Int, options:Array<String>, selected:String, ?onChange:String->Void, ?tooltip:String)
	{
		super(x, y);
		this.w = w;
		this.options = options;
		this.onChange = onChange;
		this.tooltip = tooltip;
		button = new UIButton(0, 0, w, 22, "", openList, tooltip);
		button.label.alignment = LEFT;
		add(button);
		setSelected(selected);
	}

	public function setSelected(v:String):Void
	{
		selected = v;
		var shown = (v == null || v == "") ? "(none)" : v;
		button.setText("  " + shown + "  ▾");
	}

	public function setOptions(o:Array<String>):Void
		options = o;

	function openList():Void
	{
		var list = new UIListPopup(x, y + 22, Std.int(Math.max(w, 160)), options, selected, function(choice)
		{
			setSelected(choice);
			if (onChange != null)
				onChange(choice);
		});
		list.open();
	}
}

/** Scrollable list of strings shown as a popup. **/
class UIListPopup extends UIPopup
{
	var items:Array<String>;
	var onPick:String->Void;
	var rows:Array<FlxText> = [];
	var hl:FlxSprite;
	var scroll:Int = 0;
	var visibleRows:Int;
	var rowH:Int = 20;
	var current:String;
	var armed:Bool = false;
	var openX:Null<Int> = null;
	var openY:Null<Int> = null;

	public function new(x:Float, y:Float, w:Int, items:Array<String>, current:String, onPick:String->Void)
	{
		super();
		this.items = items;
		this.onPick = onPick;
		this.current = current;
		visibleRows = Std.int(Math.min(items.length, 14));
		if (visibleRows < 1)
			visibleRows = 1;
		var h = visibleRows * rowH + 4;
		if (y + h > FlxG.height - 4)
			y = FlxG.height - 4 - h;
		if (x + w > FlxG.width - 4)
			x = FlxG.width - 4 - w;
		px = x;
		py = y;
		pw = w;
		ph = h;
		add(UI.box(x, y, w, h, UI.PANEL_LIGHT, UI.ACCENT));
		hl = UI.rect(x + 2, y + 2, w - 4, rowH, UI.BUTTON_HOVER);
		add(hl);
		for (i in 0...visibleRows)
		{
			var t = UI.text(x + 8, y + 2 + i * rowH + 2, w - 16, "", 12);
			rows.push(t);
			add(t);
		}
		var idx = items.indexOf(current);
		if (idx >= visibleRows)
			scroll = Std.int(Math.min(idx - Std.int(visibleRows / 2), items.length - visibleRows));
		refresh();
	}

	function refresh():Void
	{
		for (i in 0...rows.length)
		{
			var k = i + scroll;
			var s = k < items.length ? items[k] : "";
			rows[i].text = (s == "" ? "(none)" : s);
			rows[i].color = (s == current) ? UI.ACCENT : UI.TEXT;
		}
	}

	override function update(elapsed:Float)
	{
		if (closed)
			return;
		var over = UI.mouseIn(px, py, pw, ph);
		// The release of the click that opened the list must not pick an item (the list can open under the
		// mouse near the bottom of the screen): pick only after a new press or once the mouse has moved.
		if (openX == null)
		{
			openX = FlxG.mouse.screenX;
			openY = FlxG.mouse.screenY;
		}
		if (FlxG.mouse.justPressed || Math.abs(FlxG.mouse.screenX - openX) + Math.abs(FlxG.mouse.screenY - openY) > 6)
			armed = true;
		if (over)
		{
			var row = Std.int((FlxG.mouse.screenY - py - 2) / rowH);
			if (row < 0)
				row = 0;
			if (row >= visibleRows)
				row = visibleRows - 1;
			hl.visible = true;
			hl.y = py + 2 + row * rowH;
			if (FlxG.mouse.wheel != 0 && items.length > visibleRows)
			{
				scroll -= FlxG.mouse.wheel > 0 ? 1 : -1;
				if (scroll < 0)
					scroll = 0;
				if (scroll > items.length - visibleRows)
					scroll = items.length - visibleRows;
				refresh();
			}
			if (FlxG.mouse.justReleased && armed)
			{
				var k = row + scroll;
				if (k < items.length)
				{
					var choice = items[k];
					close();
					onPick(choice);
					return;
				}
			}
		}
		else
			hl.visible = false;
		if (FlxG.keys.justPressed.ESCAPE)
		{
			close();
			return;
		}
		super.update(elapsed);
	}
}

typedef UIMenuItem =
{
	var label:String;
	@:optional var shortcut:String;
	@:optional var action:Void->Void;
	@:optional var enabled:Void->Bool;
	@:optional var checked:Void->Bool;
	@:optional var separator:Bool;
}

/** Dropdown menu (File, Edit, View...). **/
class UIMenuPopup extends UIPopup
{
	var items:Array<UIMenuItem>;
	var rowH:Int = 22;
	var hl:FlxSprite;

	public function new(x:Float, y:Float, items:Array<UIMenuItem>)
	{
		super();
		this.items = items;
		var w = 290;
		var h = 4;
		for (it in items)
			h += it.separator == true ? 9 : rowH;
		px = x;
		py = y;
		pw = w;
		ph = h;
		add(UI.box(x, y, w, h, UI.PANEL_LIGHT, UI.BORDER));
		hl = UI.rect(x + 2, y + 2, w - 4, rowH, UI.BUTTON_HOVER);
		hl.visible = false;
		add(hl);
		var cy = y + 2;
		for (it in items)
		{
			if (it.separator == true)
			{
				add(UI.rect(x + 8, cy + 4, w - 16, 1, UI.BORDER));
				cy += 9;
				continue;
			}
			var en = it.enabled == null || it.enabled();
			var chk = it.checked != null && it.checked();
			var t = UI.text(x + 10, cy + 3, w - 20, (chk ? "✓ " : "   ") + it.label, 12, en ? UI.TEXT : UI.TEXT_DISABLED);
			add(t);
			if (it.shortcut != null)
			{
				var s = UI.text(x + 10, cy + 3, w - 20, it.shortcut, 11, UI.TEXT_QUIET);
				s.alignment = RIGHT;
				add(s);
			}
			cy += rowH;
		}
	}

	function itemAt(my:Float):UIMenuItem
	{
		var cy = py + 2;
		for (it in items)
		{
			var hh = it.separator == true ? 9 : rowH;
			if (my >= cy && my < cy + hh)
				return it.separator == true ? null : it;
			cy += hh;
		}
		return null;
	}

	function itemY(item:UIMenuItem):Float
	{
		var cy = py + 2;
		for (it in items)
		{
			if (it == item)
				return cy;
			cy += it.separator == true ? 9 : rowH;
		}
		return cy;
	}

	override function update(elapsed:Float)
	{
		if (closed)
			return;
		if (UI.mouseIn(px, py, pw, ph))
		{
			var it = itemAt(FlxG.mouse.screenY);
			hl.visible = it != null;
			if (it != null)
			{
				hl.y = itemY(it);
				if (FlxG.mouse.justReleased && (it.enabled == null || it.enabled()))
				{
					close();
					if (it.action != null)
						it.action();
					return;
				}
			}
		}
		else
			hl.visible = false;
		if (FlxG.keys.justPressed.ESCAPE)
		{
			close();
			return;
		}
		super.update(elapsed);
	}
}

/** Modal dialog with a message, optional text input and buttons. **/
class UIDialog extends UIPopup
{
	public var field:UITextField;

	public function new(title:String, message:String, buttons:Array<{label:String, action:Void->Void}>, ?inputValue:String, ?onInput:String->Void,
			width:Int = 460)
	{
		super();
		closeOnOutsideClick = false;
		var shade = UI.rect(0, 0, FlxG.width, FlxG.height, 0x99000000);
		add(shade);
		var msg = UI.text(0, 0, width - 32, message, 12, UI.TEXT_QUIET);
		var h = Std.int(48 + msg.height + (inputValue != null ? 36 : 0) + 44);
		var x = Std.int((FlxG.width - width) / 2);
		var y = Std.int((FlxG.height - h) / 2);
		px = 0;
		py = 0;
		pw = FlxG.width;
		ph = FlxG.height;
		add(UI.box(x, y, width, h, UI.PANEL, UI.ACCENT));
		add(UI.text(x + 16, y + 12, width - 32, title, 14, UI.TEXT, true));
		msg.x = x + 16;
		msg.y = y + 38;
		add(msg);
		var cy = y + 38 + msg.height + 8;
		if (inputValue != null)
		{
			field = new UITextField(x + 16, cy, width - 32, inputValue, null);
			add(field);
			field.input.hasFocus = true;
			cy += 36;
		}
		var bx = x + width - 16;
		var i = buttons.length - 1;
		while (i >= 0)
		{
			var b = buttons[i];
			var bw = Std.int(Math.max(90, b.label.length * 8 + 24));
			bx -= bw;
			var act = b.action;
			var btn = new UIButton(bx, y + h - 38, bw, 26, b.label, function()
			{
				var text = field != null ? field.text : null;
				close();
				if (onInput != null && text != null && act == null)
					onInput(text);
				if (act != null)
					act();
			});
			btn.setPopupOwner(this);
			add(btn);
			bx -= 8;
			i--;
		}
		if (field != null)
		{
			field.input.callback = function(t, action)
			{
				if (action == FlxInputText.ENTER_ACTION)
				{
					var text = field.text;
					close();
					if (onInput != null)
						onInput(text);
				}
			};
		}
	}

	override function update(elapsed:Float)
	{
		UI.mouseOverUI = true;
		super.update(elapsed);
		if (!closed && FlxG.keys.justPressed.ESCAPE)
			close();
	}

	public static function message(title:String, text:String):UIDialog
	{
		var d = new UIDialog(title, text, [{label: "OK", action: function() {}}]);
		d.open();
		return d;
	}

	public static function confirm(title:String, text:String, yesLabel:String, onYes:Void->Void, ?noLabel:String = "Cancel"):UIDialog
	{
		var d = new UIDialog(title, text, [{label: noLabel, action: function() {}}, {label: yesLabel, action: onYes}]);
		d.open();
		return d;
	}

	public static function prompt(title:String, text:String, value:String, onOK:String->Void):UIDialog
	{
		var d = new UIDialog(title, text, [{label: "Cancel", action: function() {}}, {label: "OK", action: null}], value, onOK);
		d.open();
		return d;
	}
}

/** Short message that fades out ("Saved", "Autosaved"...). **/
class UIToast extends FlxSpriteGroup
{
	var life:Float = 0;
	var bg:FlxSprite;
	var label:FlxText;

	public function new()
	{
		super();
		bg = UI.rect(0, 0, 10, 30, 0xEE22242A);
		add(bg);
		label = UI.text(0, 0, 0, "", 13);
		add(label);
		visible = false;
	}

	public function show(msg:String, ?color:FlxColor, seconds:Float = 2.2):Void
	{
		label.text = msg;
		label.color = color == null ? UI.TEXT : color;
		var w = Std.int(label.width + 28);
		bg.makeGraphic(w, 30, 0xEE22242A, true);
		bg.pixels.fillRect(new openfl.geom.Rectangle(0, 0, 4, 30), color == null ? UI.ACCENT : color);
		bg.dirty = true;
		x = Std.int((FlxG.width - w) / 2);
		y = 42;
		bg.x = x;
		bg.y = y;
		label.x = x + 16;
		label.y = y + 6;
		life = seconds;
		visible = true;
		alpha = 1;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (life > 0)
		{
			life -= elapsed;
			alpha = life < 0.4 ? Math.max(0, life / 0.4) : 1;
			if (life <= 0)
				visible = false;
		}
	}
}

/** Tooltip that follows the mouse; shows `UI.hoverTip` after a short delay. **/
class UITooltip extends FlxSpriteGroup
{
	var bg:FlxSprite;
	var label:FlxText;
	var timer:Float = 0;
	var lastTip:String = null;

	public function new()
	{
		super();
		bg = UI.rect(0, 0, 10, 10, 0xF0101114);
		add(bg);
		label = UI.text(0, 0, 0, "", 11);
		add(label);
		visible = false;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		var tip = UI.hoverTip;
		if (tip != lastTip)
		{
			lastTip = tip;
			timer = 0;
			visible = false;
		}
		if (tip == null)
			return;
		timer += elapsed;
		if (timer > 0.45 && !visible)
		{
			label.fieldWidth = 0;
			label.text = tip;
			if (label.width > 340)
			{
				label.fieldWidth = 340;
				label.wordWrap = true;
			}
			var w = Std.int(label.width + 14), h = Std.int(label.height + 8);
			bg.makeGraphic(w, h, 0xF0101114, true);
			bg.pixels.fillRect(new openfl.geom.Rectangle(0, 0, w, 1), UI.ACCENT);
			bg.dirty = true;
			var tx = FlxG.mouse.screenX + 14, ty = FlxG.mouse.screenY + 18;
			if (tx + w > FlxG.width - 4)
				tx = FlxG.width - 4 - w;
			if (ty + h > FlxG.height - 4)
				ty = FlxG.mouse.screenY - h - 6;
			x = tx;
			y = ty;
			bg.x = tx;
			bg.y = ty;
			label.x = tx + 7;
			label.y = ty + 4;
			visible = true;
		}
	}
}
