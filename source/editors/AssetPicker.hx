package editors;

import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.ui.FlxInputText;
import flixel.text.FlxText;

using StringTools;

typedef AssetItem =
{
	name:String,
	/** "base game", the mod's folder name, or "" **/
	from:String,
	?missing:Bool
}

/**
	Lists of things a chart or character can use: characters, stages, sounds, animations, trigger
	groups. Looks in the base game and in every enabled mod folder (same order the game uses).
**/
class AssetLists
{
	/** Files in <folder> ending with ext, from mods first then the base game. Names without the extension. **/
	public static function files(folder:String, ext:String):Array<AssetItem>
	{
		var out:Array<AssetItem> = [];
		var seen:Map<String, Bool> = new Map();
		function addName(n:String, from:String)
		{
			var k = n.toLowerCase();
			if (seen.exists(k))
				return;
			seen.set(k, true);
			out.push({name: n, from: from});
		}
		#if sys
		for (d in Paths.modDirs)
		{
			var dir = d + folder;
			if (!sys.FileSystem.exists(dir) || !sys.FileSystem.isDirectory(dir))
				continue;
			var modName = d == "mods/" ? "mods folder" : d.substring(5, d.length - 1);
			for (f in sys.FileSystem.readDirectory(dir))
				if (f.toLowerCase().endsWith(ext) && !f.toLowerCase().endsWith(".claude.json"))
					addName(f.substr(0, f.length - ext.length), modName);
		}
		var baseDir = "assets/" + folder;
		if (sys.FileSystem.exists(baseDir) && sys.FileSystem.isDirectory(baseDir))
			for (f in sys.FileSystem.readDirectory(baseDir))
				if (f.toLowerCase().endsWith(ext))
					addName(f.substr(0, f.length - ext.length), "base game");
		#end
		var prefix = "assets/" + folder + "/";
		for (a in openfl.utils.Assets.list())
			if (a.startsWith(prefix) && a.toLowerCase().endsWith(ext))
			{
				var n = a.substr(prefix.length);
				if (n.indexOf("/") < 0)
					addName(n.substr(0, n.length - ext.length), "base game");
			}
		out.sort(function(a, b) return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1);
		return out;
	}

	/** Sub-folders of <folder> (song folders in data/), mods first. **/
	public static function dirs(folder:String):Array<AssetItem>
	{
		var out:Array<AssetItem> = [];
		var seen:Map<String, Bool> = new Map();
		#if sys
		var roots = [for (d in Paths.modDirs) {dir: d + folder, from: d == "mods/" ? "mods folder" : d.substring(5, d.length - 1)}];
		roots.push({dir: "assets/" + folder, from: "base game"});
		for (r in roots)
			if (sys.FileSystem.exists(r.dir) && sys.FileSystem.isDirectory(r.dir))
				for (n in sys.FileSystem.readDirectory(r.dir))
					if (sys.FileSystem.isDirectory(r.dir + "/" + n) && !seen.exists(n.toLowerCase()))
					{
						seen.set(n.toLowerCase(), true);
						out.push({name: n, from: r.from});
					}
		#end
		out.sort(function(a, b) return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1);
		return out;
	}

	/** Every picture under images/ (sub-folders included), as keys like "weeb/weebSky". Mods first. **/
	public static function images():Array<AssetItem>
	{
		var out:Array<AssetItem> = [];
		var seen:Map<String, Bool> = new Map();
		#if sys
		var roots = [for (d in Paths.modDirs) {dir: d + "images", from: d == "mods/" ? "mods folder" : d.substring(5, d.length - 1)}];
		roots.push({dir: "assets/images", from: "base game"});
		function walk(dir:String, rel:String, from:String, depth:Int)
		{
			if (depth > 4 || !sys.FileSystem.exists(dir))
				return;
			for (n in sys.FileSystem.readDirectory(dir))
			{
				var full = dir + "/" + n;
				if (sys.FileSystem.isDirectory(full))
				{
					if (n != "icons" && n != "dialogue")
						walk(full, rel + n + "/", from, depth + 1);
				}
				else if (n.toLowerCase().endsWith(".png"))
				{
					var key = rel + n.substr(0, n.length - 4);
					if (!seen.exists(key.toLowerCase()))
					{
						seen.set(key.toLowerCase(), true);
						out.push({name: key, from: from});
					}
				}
			}
		}
		for (r in roots)
			walk(r.dir, "", r.from, 0);
		#end
		out.sort(function(a, b) return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1);
		return out;
	}

	public static var GROUP_NAMES:Array<String> = [
		"bf", "dad", "gf", "stage", "camera", "hud", "strums", "playerStrums", "opponentStrums", "flash", "flash1", "flash2", "flash3", "bars", "extras"
	];

	/** Animations listed in a character's file. **/
	public static function animations(character:String):Array<AssetItem>
	{
		var out:Array<AssetItem> = [];
		var raw = Paths.getText("characters/" + character + ".json");
		if (raw == null)
			return out;
		try
		{
			var d:Dynamic = haxe.Json.parse(raw);
			var anims:Array<Dynamic> = d.animations;
			if (anims != null)
				for (a in anims)
					if (a.anim != null)
						out.push({name: Std.string(a.anim), from: character});
		}
		catch (e:Dynamic) {}
		return out;
	}

	/**
		The list for a kind of field: "char", "stage", "sound", "music", "who", or "anim" (needs `chars`:
		the characters whose animations to list).
	**/
	public static function forKind(kind:String, ?chars:Array<String>):Array<AssetItem>
	{
		return switch (kind)
		{
			case "char": files("characters", ".json");
			case "stage": files("stages", ".json");
			case "sound": files("sounds", ".ogg");
			case "music": files("music", ".ogg");
			case "song": dirs("data");
			case "image": images();
			case "portrait": files("images/dialogue", ".json");
			case "portraitimage":
				var l = files("images/dialogue", ".png");
				for (it in files("images/characters", ".png"))
					l.push({name: "characters/" + it.name, from: it.from});
				l;
			case "icon": [for (it in files("images/icons", ".png")) {name: it.name.startsWith("icon-") ? it.name.substr(5) : it.name, from: it.from}];
			case "who":
				var l:Array<AssetItem> = [for (n in GROUP_NAMES) {name: n, from: "built in"}];
				for (i in 1...10)
					l.push({name: Std.string(i), from: "group number"});
				for (i in 1...10)
					l.push({name: "opponent arrow " + i, from: "one arrow"});
				for (i in 1...10)
					l.push({name: "boyfriend arrow " + i, from: "one arrow"});
				l;
			case "anim":
				var l:Array<AssetItem> = [];
				var seen = new Map<String, Bool>();
				if (chars != null)
					for (c in chars)
						for (a in animations(c))
							if (!seen.exists(a.name))
							{
								seen.set(a.name, true);
								l.push(a);
							}
				l;
			default: [];
		};
	}

	/** Does this name exist for that kind? (Kinds that can't be checked always count as found.) **/
	public static function exists(kind:String, name:String):Bool
	{
		if (name == null || name.trim() == "")
			return true;
		return switch (kind)
		{
			case "char": Paths.exists("characters/" + name + ".json");
			case "stage": Paths.exists("stages/" + name + ".json");
			case "sound": Paths.exists("sounds/" + name + ".ogg");
			case "music": Paths.exists("music/" + name + ".ogg");
			case "portrait": Paths.exists("images/dialogue/" + name + ".json");
			case "image": Paths.exists("images/" + name + ".png");
			case "portraitimage": Paths.exists("images/dialogue/" + name + ".png") || Paths.exists("images/" + name + ".png");
			case "icon": Paths.exists("images/icons/icon-" + name + ".png") || Paths.exists("images/icons/" + name + ".png");
			default: true;
		};
	}

	public static function kindName(kind:String):String
	{
		return switch (kind)
		{
			case "char": "character";
			case "stage": "stage";
			case "sound": "sound";
			case "music": "music";
			case "anim": "animation";
			case "who": "group";
			case "icon": "health icon";
			case "song": "song";
			case "image": "picture";
			case "portrait": "portrait";
			case "portraitimage": "portrait picture";
			default: kind;
		};
	}
}

/**
	A searchable list: type to filter, click or Enter to pick, Up/Down to move, Esc to close.
	The current value is shown at the top; if it doesn't exist it's marked "missing" in red.
	Typing a name that isn't in the list and pressing Enter uses that name anyway.
**/
class AssetPickerPopup extends editors.ui.UI.UIPopup
{
	var all:Array<AssetItem>;
	var shown:Array<AssetItem> = [];
	var onPick:String->Void;
	var search:editors.ui.UI.UITextField;
	var rows:Array<FlxText> = [];
	var tags:Array<FlxText> = [];
	var hl:FlxSprite;
	var sel:Int = 0;
	var scroll:Int = 0;
	var visibleRows:Int = 14;
	var rowH:Int = 20;
	var listY:Float;
	var countText:FlxText;
	var lastQuery:String = null;
	var kind:String;
	var lastMY:Float = -1;
	var enterPressed:Bool = false;

	public static function show(kind:String, current:String, items:Array<AssetItem>, onPick:String->Void, ?x:Float, ?y:Float):AssetPickerPopup
	{
		var p = new AssetPickerPopup(kind, current, items, onPick, x == null ? FlxG.width / 2 - 170 : x, y == null ? 80 : y);
		p.open();
		return p;
	}

	public function new(kind:String, current:String, items:Array<AssetItem>, onPick:String->Void, x:Float, y:Float)
	{
		super();
		this.kind = kind;
		this.onPick = onPick;
		all = items.copy();
		current = current == null ? "" : current.trim();
		if (current != "")
		{
			var found = false;
			for (it in all)
				if (it.name.toLowerCase() == current.toLowerCase())
					found = true;
			if (!found)
				all.unshift({name: current, from: AssetLists.exists(kind, current) ? "current" : "", missing: !AssetLists.exists(kind, current)});
		}
		var w = 340;
		var h = 64 + visibleRows * rowH + 26;
		if (y + h > FlxG.height - 4)
			y = FlxG.height - 4 - h;
		if (x + w > FlxG.width - 4)
			x = FlxG.width - 4 - w;
		if (x < 4)
			x = 4;
		px = x;
		py = y;
		pw = w;
		ph = h;
		add(UI.box(x, y, w, h, UI.PANEL_LIGHT, UI.ACCENT));
		add(UI.text(x + 10, y + 8, w - 20, "Pick a " + AssetLists.kindName(kind), 12, UI.TEXT, true));
		search = new editors.ui.UI.UITextField(x + 10, y + 30, w - 20, "", null, "Type to search");
		add(search);
		search.input.hasFocus = true;
		search.input.callback = function(t:String, action:String)
		{
			if (action == FlxInputText.ENTER_ACTION)
				enterPressed = true; // handled in update(), like a click (closing from inside the key event broke the next click)
		};
		listY = y + 60;
		hl = UI.rect(x + 2, listY, w - 4, rowH, UI.BUTTON_HOVER);
		add(hl);
		for (i in 0...visibleRows)
		{
			var t = UI.text(x + 10, listY + i * rowH + 2, w - 130, "", 12);
			rows.push(t);
			add(t);
			var g = UI.text(x + w - 122, listY + i * rowH + 3, 112, "", 10, UI.TEXT_QUIET);
			g.alignment = flixel.text.FlxText.FlxTextAlign.RIGHT;
			tags.push(g);
			add(g);
		}
		countText = UI.text(x + 10, y + h - 22, w - 20, "", 10, UI.TEXT_QUIET);
		add(countText);
		filter("");
		// start on the current value
		for (i in 0...shown.length)
			if (shown[i].name.toLowerCase() == current.toLowerCase())
				sel = i;
		keepVisible();
		refresh();
	}

	function filter(q:String):Void
	{
		lastQuery = q;
		var l = q.trim().toLowerCase();
		var starts:Array<AssetItem> = [], contains:Array<AssetItem> = [];
		for (it in all)
		{
			var n = it.name.toLowerCase();
			if (l == "" || n.startsWith(l))
				starts.push(it);
			else if (n.indexOf(l) >= 0 || it.from.toLowerCase().indexOf(l) >= 0)
				contains.push(it);
		}
		shown = starts.concat(contains);
		sel = 0;
		scroll = 0;
	}

	function keepVisible():Void
	{
		if (sel < scroll)
			scroll = sel;
		if (sel >= scroll + visibleRows)
			scroll = sel - visibleRows + 1;
		var maxScroll = Std.int(Math.max(0, shown.length - visibleRows));
		if (scroll > maxScroll)
			scroll = maxScroll;
		if (scroll < 0)
			scroll = 0;
	}

	function refresh():Void
	{
		for (i in 0...rows.length)
		{
			var k = i + scroll;
			if (k < shown.length)
			{
				var it = shown[k];
				rows[i].text = it.name;
				rows[i].color = it.missing == true ? 0xFFFF6A6A : UI.TEXT;
				tags[i].text = it.missing == true ? "MISSING" : it.from;
				tags[i].color = it.missing == true ? 0xFFFF6A6A : UI.TEXT_QUIET;
			}
			else
			{
				rows[i].text = (i == 0 && k == 0) ? "(nothing matches — Enter uses what you typed)" : "";
				rows[i].color = UI.TEXT_QUIET;
				tags[i].text = "";
			}
		}
		hl.visible = sel - scroll >= 0 && sel - scroll < visibleRows && sel < shown.length;
		hl.y = listY + (sel - scroll) * rowH;
		countText.text = shown.length + " of " + all.length + "   •   Enter = pick   Esc = cancel";
	}

	function pickSelected():Void
	{
		var v = sel < shown.length ? shown[sel].name : search.text.trim();
		if (v == "" && shown.length == 0)
			return;
		close();
		onPick(v);
	}

	override function update(elapsed:Float)
	{
		if (closed)
			return;
		super.update(elapsed);
		if (closed)
			return;
		if (search.text != lastQuery)
		{
			filter(search.text);
			refresh();
		}
		if (enterPressed)
		{
			enterPressed = false;
			search.input.hasFocus = false;
			pickSelected();
			return;
		}
		if (FlxG.keys.justPressed.DOWN && sel < shown.length - 1)
		{
			sel++;
			keepVisible();
			refresh();
		}
		if (FlxG.keys.justPressed.UP && sel > 0)
		{
			sel--;
			keepVisible();
			refresh();
		}
		if (FlxG.keys.justPressed.ESCAPE)
		{
			close();
			return;
		}
		if (UI.mouseIn(px, listY, pw, visibleRows * rowH))
		{
			var row = Std.int((FlxG.mouse.screenY - listY) / rowH);
			if (FlxG.mouse.wheel != 0)
			{
				scroll -= FlxG.mouse.wheel > 0 ? 1 : -1;
				var maxScroll = Std.int(Math.max(0, shown.length - visibleRows));
				scroll = Std.int(Math.max(0, Math.min(maxScroll, scroll)));
				refresh();
			}
			if (row + scroll < shown.length && (FlxG.mouse.screenY != lastMY || FlxG.mouse.justPressed))
			{
				sel = row + scroll;
				refresh();
			}
			lastMY = FlxG.mouse.screenY;
			if (FlxG.mouse.justReleased && row + scroll < shown.length)
			{
				sel = row + scroll;
				pickSelected();
			}
		}
	}
}
