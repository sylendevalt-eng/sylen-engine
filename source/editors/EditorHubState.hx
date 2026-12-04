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
				name: "Note Colours",
				desc: "Your note colours for every lane and key count, colourblind presets, live preview.",
				open: function() FlxG.switchState(new editors.notes.NoteColorsState("hub"))
			},
			{
				name: "Note Skin Editor",
				desc: "Make or change a note skin: pick a sheet, assign each part per direction, scale, offsets, splash, preview.",
				open: function() FlxG.switchState(new editors.notes.NoteSkinEditorState())
			},
			{
				name: "Note Editor",
				desc: "Build a note skin from separate PNG pictures (arrow, pressed, lit up, note, hold, hold end).",
				open: function() editors.notes.NoteSkinEditorState.importPictures()
			},
			{
				name: "Note Type Editor",
				desc: "Special notes: look, hit / avoid / bonus, health, sounds, animations, shake, flash, events, game over; preview and test.",
				open: function() FlxG.switchState(new editors.notes.NoteTypeEditorState())
			},
			{
				name: "HUD Layout Editor",
				desc: "Move, resize and restyle the health bar, score line, time bar, judgement counter and rating pop-ups.",
				open: function() FlxG.switchState(new editors.hud.HudEditorState())
			},
			{
				name: "Countdown Editor",
				desc: "Countdown styles: a picture and a sound for 3, 2, 1 and Go, how they move, size and position.",
				open: function() FlxG.switchState(new editors.hud.CountdownEditorState())
			},
			{
				name: "Health Icon Editor",
				desc: "Health icons from PNGs: normal, losing and winning faces, preview on the bar, link to a character, bar colour from the icon.",
				open: function() FlxG.switchState(new editors.hud.HealthIconEditorState())
			},
			{
				name: "Song Info Editor",
				desc: "The song credit card: artist, charter, an extra line, and card styles (slide in, banner, fade; colours, size, time).",
				open: function() FlxG.switchState(new editors.hud.SongInfoEditorState())
			},
			{name: "Week & Freeplay Editors", desc: "Story weeks and Freeplay: songs, order, characters, icons, colours.", soon: "Phase 3.10"},
			{name: "Menu Editors", desc: "Main menu, title screen, credits and game over screen.", soon: "Phase 3.10"},
			{name: "Cutscene & Modchart Editors", desc: "Timelines: cutscenes, and arrows / strum lines moving during songs.", soon: "Phase 3.11"}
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
		add(UI.text(40, 62, FlxG.width - 80, "Up/Down or the mouse to choose, Enter or click to open, Esc to go back to the main menu.", 12, UI.TEXT_QUIET));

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
