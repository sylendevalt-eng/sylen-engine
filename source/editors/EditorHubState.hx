package editors;

import editors.AssetPicker;
import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;

using StringTools;

typedef HubEntry =
{
	name:String,
	desc:String,
	/** null = not built yet (shown greyed with `soon`). **/
	?open:Void->Void,
	?soon:String
}

/**
	All of Claude Engine's editors in one place (7 in the main menu). Editors return here when closed.
	To add an editor: add an entry to `entries()`.
**/
class EditorHubState extends MusicBeatState
{
	static var lastSel:Int = 0;

	var list:Array<HubEntry>;
	var rows:Array<{bg:FlxSprite, hl:FlxSprite, name:FlxText, desc:FlxText}> = [];
	var lastMX:Float = -1;
	var lastMY:Float = -1;
	var sel:Int = 0;
	var toast:UIToast;

	static inline var ROW_H:Int = 62;
	static inline var TOP:Int = 96;

	/** Where an editor goes when it closes. **/
	public static function back():Void
		FlxG.switchState(new EditorHubState());

	function entries():Array<HubEntry>
	{
		return [
			{
				name: "Chart Editor",
				desc: "Notes, events, triggers, camera, sections, BPM, key counts. Pick a song to open.",
				open: function() pickSong(function(s) FlxG.switchState(editors.chart.ChartEditorState.openSong(s)))
			},
			{
				name: "Character Editor",
				desc: "Animations, offsets, camera position, health icon and colour, test in a song.",
				open: function()
				{
					editors.character.CharacterEditorState.returnTo = "hub";
					FlxG.switchState(new editors.character.CharacterEditorState("bf"));
				}
			},
			{
				name: "Stage Editor",
				desc: "Place and layer stage pictures, character spots, parallax, camera markers, trigger groups.",
				open: function() FlxG.switchState(new editors.stage.StageEditorState("stage"))
			},
			{
				name: "Dialogue Editor",
				desc: "Dialogue before and after songs: lines, speakers, portraits, boxes. Pick a song to open.",
				open: function() pickSong(function(s)
				{
					editors.dialogue.DialogueEditorState.returnTo = "hub";
					FlxG.switchState(new editors.dialogue.DialogueEditorState(s));
				})
			},
			{
				name: "Notes",
				desc: "Note skins, building a skin from separate pictures, and note types (special notes: look, hit / avoid / bonus, effects).",
				open: function() FlxG.switchState(new editors.notes.NoteSkinEditorState())
			},
			{
				name: "HUD",
				desc: "Countdown styles, the song credit card (artist, charter, card styles) and a mod's HUD layout.",
				open: function() FlxG.switchState(new editors.hud.CountdownEditorState())
			},
			{
				name: "Weeks & Freeplay",
				desc: "Story weeks and Freeplay: songs, order, menu characters, icons, colours, locking.",
				open: function() FlxG.switchState(new editors.weeks.WeeksEditorState())
			},
			{
				name: "Menus",
				desc: "Main menu, title screen, credits and game over styles.",
				open: function() FlxG.switchState(new editors.menus.MenusEditorState())
			},
			{
				name: "Cutscenes",
				desc: "Cutscenes on a timeline: animations, camera, sounds, dialogue, fades, videos; before or after songs.",
				open: function() FlxG.switchState(new editors.cutscene.CutsceneEditorState())
			},
			{
				name: "Modcharts",
				desc: "Arrows and strum lines moving during songs: keyframes and ready-made effects.",
				open: function() FlxG.switchState(new editors.modchart.ModchartEditorState())
			}
		];
	}

	override function create()
	{
		UI.reset();
		FlxG.mouse.visible = true;
		FlxG.camera.bgColor = UI.BG;
		if (FlxG.sound.music == null || !FlxG.sound.music.playing)
			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0.6);
		list = entries();

		add(UI.text(40, 24, 800, "Editors", 28, UI.TEXT, true));
		add(UI.text(40, 62, 640, "Up/Down or the mouse to choose, Enter or click to open, Esc to go back to the main menu.", 12, UI.TEXT_QUIET));
		buildModBar();

		// Two columns so the list has room to grow
		var colW = Std.int((FlxG.width - 100) / 2);
		for (i in 0...list.length)
		{
			var e = list[i];
			var col = i < Math.ceil(list.length / 2) ? 0 : 1;
			var r = col == 0 ? i : i - Math.ceil(list.length / 2);
			var x = 40 + col * (colW + 20), y = TOP + r * ROW_H;
			var hl = UI.box(x - 3, y - 3, colW + 6, ROW_H - 2, UI.ACCENT, UI.ACCENT);
			add(hl);
			var bg = UI.box(x, y, colW, ROW_H - 8, UI.PANEL, UI.BORDER);
			add(bg);
			var nm = UI.text(x + 14, y + 8, colW - 28, e.name + (e.open == null ? "   (coming in " + e.soon + ")" : ""), 15, e.open == null ? UI.TEXT_DISABLED : UI.TEXT,
				true);
			add(nm);
			var d = UI.text(x + 14, y + 30, colW - 28, e.desc, 11, e.open == null ? UI.TEXT_DISABLED : UI.TEXT_QUIET);
			add(d);
			rows.push({bg: bg, hl: hl, name: nm, desc: d});
		}
		toast = new UIToast();
		add(toast);
		sel = Std.int(Math.min(lastSel, list.length - 1));
		refresh();
		super.create();
	}

	// ------------------------------------------------------------------ the mod you are working on

	var modDrop:UIDropdown;

	static inline var LOOSE_LABEL = "(mods folder, no mod)";

	function modChoices():Array<String>
	{
		var out = [LOOSE_LABEL];
		#if sys
		if (sys.FileSystem.exists("mods"))
			for (d in sys.FileSystem.readDirectory("mods"))
				if (sys.FileSystem.isDirectory("mods/" + d) && !Paths.isContentFolder(d))
					out.push(d);
		#end
		return out;
	}

	function buildModBar():Void
	{
		var x = FlxG.width - 560.0;
		add(UI.text(x, 22, 100, "Working on", 13, UI.TEXT, true));
		var cur = Paths.workingMod();
		modDrop = new UIDropdown(x + 100, 18, 200, modChoices(), cur == "" ? LOOSE_LABEL : cur, function(v)
		{
			options.Settings.workingMod = v == LOOSE_LABEL ? "" : v;
			options.Settings.flush();
			toast.show(v == LOOSE_LABEL ? "Saving into the mods folder" : "Everything you save now goes into mods/" + v + "/", UI.GOOD, 3);
			if (v != LOOSE_LABEL && Paths.modDisabled(v))
				toast.show("Note: " + v + " is turned off in mods/modsList.txt, so the game won't use it", UI.DANGER, 4);
		}, "The mod your editors save into. The game's own files are never changed: editing them saves a copy here.");
		add(modDrop);
		add(new UIButton(x + 306, 18, 100, 24, "New mod…", function()
		{
			UIDialog.prompt("New mod", "Name of the new mod folder:", "My Mod", function(v)
			{
				var made = Paths.createMod(v);
				if (made == null)
				{
					toast.show("That name can't be used", UI.DANGER, 3);
					return;
				}
				options.Settings.workingMod = made;
				options.Settings.flush();
				modDrop.setOptions(modChoices());
				modDrop.setSelected(made);
				toast.show("Made mods/" + made + "/ - you are now working on it", UI.GOOD, 3);
			});
		}, "Make a new mod folder and work on it"));
		add(new UIButton(x + 412, 18, 110, 24, "Export ZIP…", exportZip, "Pack the mod you are working on (and everything its songs need) into exports/<mod>.zip"));
	}

	function exportZip():Void
	{
		#if sys
		var m = Paths.workingMod();
		var r = ModExport.export(m == "" ? ModExport.LOOSE : m);
		if (r == null || r.zip == null)
		{
			UIDialog.message("Nothing to export", "The mod has no files yet.");
			return;
		}
		var msg = "Packed " + r.count + " files into " + r.zip + ".";
		if (r.missing.length > 0)
			msg += "\n\nMissing (not packed):\n" + [for (x in r.missing.slice(0, 8)) "• " + x].join("\n") + (r.missing.length > 8 ? "\n…" : "");
		UIDialog.message("Mod exported", msg);
		#end
	}

	function pickSong(then:String->Void):Void
		AssetPickerPopup.show("song", "", AssetLists.forKind("song"), then);

	function refresh():Void
	{
		for (i in 0...rows.length)
			rows[i].hl.visible = i == sel;
	}

	function openSel():Void
	{
		var e = list[sel];
		if (e.open == null)
		{
			toast.show(e.name + " is planned for " + e.soon + ".", null, 2.5);
			return;
		}
		lastSel = sel;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		e.open();
	}

	override function update(elapsed:Float)
	{
		UI.beginFrame();
		var hadPopup = UI.popup != null;
		super.update(elapsed);
		if (UI.popup != null || hadPopup)
			return;
		var old = sel;
		if (FlxG.keys.justPressed.UP)
			sel = (sel - 1 + list.length) % list.length;
		if (FlxG.keys.justPressed.DOWN)
			sel = (sel + 1) % list.length;
		var moved = FlxG.mouse.screenX != lastMX || FlxG.mouse.screenY != lastMY;
		lastMX = FlxG.mouse.screenX;
		lastMY = FlxG.mouse.screenY;
		for (i in 0...rows.length)
		{
			var b = rows[i].bg;
			if (UI.mouseIn(b.x, b.y, b.width, b.height))
			{
				if (moved)
					sel = i;
				if (FlxG.mouse.justPressed)
				{
					sel = i;
					refresh();
					openSel();
					return;
				}
			}
		}
		if (sel != old)
		{
			FlxG.sound.play(Paths.sound('scrollMenu'));
			refresh();
		}
		if (FlxG.keys.justPressed.ENTER)
			openSel();
		else if (FlxG.keys.justPressed.ESCAPE)
		{
			FlxG.mouse.visible = false;
			FlxG.switchState(new MainMenuState());
		}
	}
}
