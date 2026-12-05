package editors.hud;

import editors.notes.NoteTypeEditorState.ColorPopup;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import haxe.Json;
import hud.SongCard;
import notes.NoteTypes;

using StringTools;

/**
	Song Info Editor (Phase 3.9): a song's credit card (song name, artist, charter, an extra line) and the card
	styles. Song info is saved in data/<song>/songinfo.json, card styles in data/songcards/<name>.json.
	"Preview" hides the panel and plays the card over the stage.
**/
class SongInfoEditorState extends MusicBeatState
{
	var song:String = "bopeebo";
	var info:SongInfo;
	var infoSaved:String = "";
	var styleName:String = "Slide in";
	var style:CardStyle;
	var styleSaved:String = "";
	var styleReadOnly:Bool = true;

	var panel:FlxSpriteGroup;
	var binds:Array<Void->Void> = [];
	var refreshing:Bool = false;
	var toast:UIToast;
	var card:SongCard;
	var titleTxt:FlxText;
	var roTxt:FlxText;
	var styleDrop:UIDropdown;
	var songStyleDrop:UIDropdown;

	static inline var PW = 440;

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		if (Main.fpsCounter != null)
			Main.fpsCounter.visible = false;
		FlxG.camera.bgColor = 0xFF000000;
		var bg = new FlxSprite().loadGraphic(Paths.image('stageback'));
		bg.setGraphicSize(FlxG.width, FlxG.height);
		bg.updateHitbox();
		add(bg);

		panel = new FlxSpriteGroup();
		add(panel);
		buildPanel();
		toast = new UIToast();
		add(toast);
		add(new UITooltip());
		openSong(song);
		super.create();
	}

	function bind(f:Void->Void):Void
		binds.push(f);

	function buildPanel():Void
	{
		panel.add(UI.rect(0, 0, PW, FlxG.height, 0xEE1B1E24));
		var x = 14.0, y = 10.0, fx = 140.0;
		var tx = editors.EditorTabs.add(panel, editors.EditorTabs.HUD, 1, editors.EditorTabs.openHud, function(go) confirmDiscard(function() confirmDiscardStyle(go)), 8,
			8, 104);
		titleTxt = UI.text(tx, y + 2, PW - tx - 8, "", 12, 0xFFFFC060);
		panel.add(titleTxt);
		y += 34;
		panel.add(UI.text(x, y, PW - 20, "This song", 13, UI.TEXT, true));
		y += 26;
		function label(t:String)
			panel.add(UI.text(x, y + 3, 120, t, 12, UI.TEXT));
		label("Song");
		var songs = editors.chart.ChartEditorState.listGameSongs();
		var sd:UIDropdown = null;
		sd = new UIDropdown(fx, y, 280, songs, song, function(v)
		{
			if (refreshing)
				return;
			confirmDiscard(function() openSong(v));
			refresh();
		}, "The song whose card you are changing");
		panel.add(sd);
		bind(function() sd.setSelected(song));
		y += 30;
		function infoField(name:String, field:String, tip:String)
		{
			label(name);
			var f:UITextField = null;
			f = new UITextField(fx, y, 280, "", function(v)
			{
				if (refreshing)
					return;
				Reflect.setField(info, field, v.trim() == "" ? null : v.trim());
				refresh();
			}, tip);
			panel.add(f);
			bind(function()
			{
				var v:Dynamic = Reflect.field(info, field);
				f.text = v == null ? "" : v;
			});
			y += 30;
		}
		infoField("Artist", "artist", "Who made the song (shown as \"by …\")");
		infoField("Charter", "charter", "Who made the chart (shown as \"Chart: …\")");
		infoField("Extra line", "extra", "Anything else, like \"Cover by …\" (empty = none)");
		label("Card style");
		songStyleDrop = new UIDropdown(fx, y, 280, SongCard.styles(), "Slide in", function(v)
		{
			if (refreshing)
				return;
			info.cardStyle = v == "Slide in" ? null : v;
			confirmDiscardStyle(function() openStyle(v));
			refresh();
		}, "The card's look for this song");
		panel.add(songStyleDrop);
		bind(function() songStyleDrop.setSelected(info.cardStyle == null ? "Slide in" : info.cardStyle));
		y += 32;
		panel.add(new UIButton(x, y, 200, 26, "Save song info", saveInfo, "data/<song>/songinfo.json"));
		panel.add(new UIButton(x + 210, y, 200, 26, "Preview (P)", preview, "Hide this panel and play the card"));
		y += 46;

		panel.add(UI.rect(x, y - 8, Std.int(PW - 28), 1, UI.BORDER));
		panel.add(UI.text(x, y, PW - 20, "Card style", 13, UI.TEXT, true));
		y += 24;
		roTxt = UI.text(x, y, PW - 20, "Built in: read-only. Press \"Make a copy\" to make your own style.", 11, 0xFFFFC060);
		panel.add(roTxt);
		y += 20;
		label("Style");
		styleDrop = new UIDropdown(fx, y, 180, SongCard.styles(), "Slide in", function(v)
		{
			if (!refreshing)
				confirmDiscardStyle(function() openStyle(v));
		}, "The style you are changing");
		panel.add(styleDrop);
		bind(function() styleDrop.setSelected(styleName));
		panel.add(new UIButton(fx + 186, y, 94, 22, "Make a copy", copyStyle));
		y += 30;
		label("Kind");
		var kd:UIDropdown = null;
		kd = new UIDropdown(fx, y, 280, SongCard.KIND_NAMES, SongCard.KIND_NAMES[0], function(v)
		{
			if (!refreshing)
				editStyle(function() style.kind = SongCard.KINDS[SongCard.KIND_NAMES.indexOf(v)]);
		});
		panel.add(kd);
		bind(function()
		{
			var i = SongCard.KINDS.indexOf(style.kind);
			kd.setSelected(SongCard.KIND_NAMES[i < 0 ? 0 : i]);
		});
		y += 30;
		function colourRow(name:String, field:String, fallback:Int)
		{
			label(name);
			var sw = UI.box(fx, y, 22, 22, 0xFFFFFFFF, UI.BORDER);
			panel.add(sw);
			panel.add(new UIButton(fx + 28, y, 60, 22, "Pick…", function()
			{
				var cur:Dynamic = Reflect.field(style, field);
				new ColorPopup(NoteTypes.colorOf(cur, fallback), function(c)
				{
					var keepAlpha = field == "bgColor" ? NoteTypes.colorOf(cur, fallback).alpha : 255;
					c.alpha = keepAlpha;
					editStyle(function() Reflect.setField(style, field, "#" + c.toHexString(field == "bgColor", false)));
				}).open();
			}));
			bind(function() sw.color = NoteTypes.colorOf(Reflect.field(style, field), fallback).to24Bit());
			if (field == "bgColor")
			{
				panel.add(UI.text(fx + 98, y + 3, 80, "see-through", 11, UI.TEXT_QUIET));
				var a = new UIStepper(fx + 172, y, 100, 0.8, 0.1, 0, 1, 1, function(v)
				{
					if (refreshing)
						return;
					editStyle(function()
					{
						var c = NoteTypes.colorOf(style.bgColor, fallback);
						c.alphaFloat = v;
						style.bgColor = "#" + c.toHexString(true, false);
					});
				}, "How solid the card's back is (0 = none)");
				panel.add(a);
				bind(function() a.setValue(Math.round(NoteTypes.colorOf(style.bgColor, fallback).alphaFloat * 10) / 10));
			}
			y += 30;
		}
		colourRow("Back colour", "bgColor", 0xCC000000);
		colourRow("Text colour", "textColor", 0xFFFFFFFF);
		colourRow("Artist colour", "accentColor", 0xFFFFD24A);
		label("Size");
		var sz = new UIStepper(fx, y, 100, 1, 0.1, 0.3, 3, 1, function(v)
		{
			if (!refreshing)
				editStyle(function() style.scale = v == 1 ? null : v);
		});
		panel.add(sz);
		panel.add(UI.text(fx + 110, y + 3, 80, "seconds", 11, UI.TEXT_QUIET));
		var tm = new UIStepper(fx + 172, y, 100, 2.5, 0.5, 0.5, 15, 1, function(v)
		{
			if (!refreshing)
				editStyle(function() style.time = v == 2.5 ? null : v);
		}, "How long the card stays");
		panel.add(tm);
		bind(function()
		{
			sz.setValue(style.scale != null ? style.scale : 1);
			tm.setValue(style.time != null ? style.time : 2.5);
		});
		y += 30;
		label("Move X / Y");
		var sx = new UIStepper(fx, y, 100, 0, 10, -1280, 1280, 0, function(v)
		{
			if (!refreshing)
				editStyle(function() style.x = v == 0 ? null : v);
		});
		var sy = new UIStepper(fx + 110, y, 100, 0, 10, -720, 720, 0, function(v)
		{
			if (!refreshing)
				editStyle(function() style.y = v == 0 ? null : v);
		});
		panel.add(sx);
		panel.add(sy);
		bind(function()
		{
			sx.setValue(style.x != null ? style.x : 0);
			sy.setValue(style.y != null ? style.y : 0);
		});
		y += 34;
		panel.add(new UIButton(x, y, 200, 26, "Save card style", saveStyle, "data/songcards/<name>.json"));
		panel.add(new UIButton(x + 210, y, 200, 26, "Back (Esc)", back));
	}

	function refresh():Void
	{
		refreshing = true;
		titleTxt.text = (Json.stringify(info) != infoSaved || (!styleReadOnly && Json.stringify(style) != styleSaved) ? "(not saved)" : "");
		roTxt.visible = styleReadOnly;
		for (b in binds)
			b();
		refreshing = false;
	}

	function openSong(s:String):Void
	{
		song = s;
		var chartArtist:String = null, chartCharter:String = null;
		info = SongCard.info(s, chartArtist, chartCharter);
		infoSaved = Json.stringify(info);
		openStyle(info.cardStyle != null && info.cardStyle != "" ? info.cardStyle : "Slide in");
	}

	function openStyle(n:String):Void
	{
		var c = SongCard.style(n);
		if (c == null)
		{
			toast.show('Card style "$n" not found: showing Slide in', UI.DANGER, 3);
			n = "Slide in";
			c = SongCard.builtIn(n);
		}
		styleName = n;
		styleReadOnly = c.builtIn == true;
		style = Json.parse(Json.stringify(c));
		Reflect.deleteField(style, "builtIn");
		Reflect.deleteField(style, "file");
		styleSaved = Json.stringify(style);
		styleDrop.setOptions(SongCard.styles());
		songStyleDrop.setOptions(SongCard.styles());
		refresh();
	}

	function editStyle(f:Void->Void):Void
	{
		if (styleReadOnly)
		{
			toast.show("Built-in styles can't be changed: press \"Make a copy\"", UI.DANGER, 3);
			refresh();
			return;
		}
		f();
		refresh();
	}

	function copyStyle():Void
	{
		var all = SongCard.styles();
		var n = styleName + " copy", i = 2;
		while (all.indexOf(n) >= 0)
			n = styleName + " copy " + (i++);
		var nn = n;
		UIDialog.prompt("Copy the card style", "Name of the new style:", nn, function(v)
		{
			v = v.trim();
			if (v == "" || SongCard.styles().indexOf(v) >= 0)
			{
				toast.show("Pick a new name", UI.DANGER, 3);
				return;
			}
			styleName = v;
			styleReadOnly = false;
			styleSaved = "";
			saveStyle();
			info.cardStyle = v;
			refresh();
		});
	}

	function saveStyle():Void
	{
		if (styleReadOnly)
		{
			toast.show("Built-in styles can't be saved: press \"Make a copy\"", UI.DANGER, 3);
			return;
		}
		var src = Paths.resolve('data/songcards/' + styleName + '.json');
		var p = Paths.saveTarget(src, "data/songcards/" + styleName + ".json");
		SongCard.saveStyle(style, p);
		styleSaved = Json.stringify(style);
		styleDrop.setOptions(SongCard.styles());
		songStyleDrop.setOptions(SongCard.styles());
		refresh();
		toast.show("Saved " + p, UI.GOOD);
	}

	function saveInfo():Void
	{
		var p = SongCard.saveInfo(song, info);
		infoSaved = Json.stringify(info);
		refresh();
		toast.show("Saved " + p, UI.GOOD);
	}

	function preview():Void
	{
		if (card != null)
		{
			card.destroy();
			remove(card, true);
		}
		panel.visible = panel.active = false;
		var name = song.replace("-", " ");
		name = name.charAt(0).toUpperCase() + name.substr(1);
		card = new SongCard(name, info, style, options.Settings.lowEnd);
		add(card);
	}

	function confirmDiscard(then:Void->Void):Void
	{
		if (Json.stringify(info) == infoSaved)
			then();
		else
			UIDialog.confirm("Not saved", "The song info of \"" + song + "\" is not saved.", "Discard", then);
	}

	function confirmDiscardStyle(then:Void->Void):Void
	{
		if (styleReadOnly || Json.stringify(style) == styleSaved)
			then();
		else
			UIDialog.confirm("Not saved", "The card style \"" + styleName + "\" is not saved.", "Discard", then);
	}

	function back():Void
		confirmDiscard(function() confirmDiscardStyle(function() FlxG.switchState(new editors.EditorHubState())));

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (card != null && card.finished)
		{
			card.destroy();
			remove(card, true);
			card = null;
			panel.visible = panel.active = true;
		}
		if (UI.popup == null && !hadPopup && !UI.typing)
		{
			if (FlxG.keys.justPressed.ESCAPE)
			{
				if (card != null)
					card.finished = true;
				else
					back();
			}
			else if (FlxG.keys.justPressed.P && card == null)
				preview();
		}
	}
}
