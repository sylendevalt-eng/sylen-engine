package editors;

import editors.ui.UI;
import flixel.FlxG;
import flixel.FlxState;

/**
	Tabs that join several editor screens into one editor (the final phase):
	  Notes: Skins / From pictures / Note types
	  HUD:   Countdown / Song card / Mod HUD layout
	Each screen adds the tab row to its top bar; `leave` is the screen's "not saved" check.
**/
class EditorTabs
{
	public static var NOTES = ["Skins", "From pictures", "Note types"];
	public static var HUD = ["Countdown", "Song card", "Mod HUD"];

	/** Add a tab row; returns the x where the screen's title can start. **/
	public static function add(state:Dynamic, names:Array<String>, current:Int, open:Int->Void, leave:(Void->Void)->Void, x:Float = 8, y:Float = 4,
			w:Int = 104):Float
	{
		for (i in 0...names.length)
		{
			var ii = i;
			var b = new UIButton(x + i * (w + 2), y, w, 22, names[i], function()
			{
				if (ii != current)
					leave(function() open(ii));
			});
			b.toggled = i == current;
			state.add(b);
		}
		return x + names.length * (w + 2) + 10;
	}

	public static function openNotes(i:Int):Void
	{
		switch (i)
		{
			case 0:
				FlxG.switchState(new editors.notes.NoteSkinEditorState());
			case 1:
				editors.notes.NoteSkinEditorState.importPictures();
			default:
				FlxG.switchState(new editors.notes.NoteTypeEditorState());
		}
	}

	public static function openHud(i:Int):Void
	{
		switch (i)
		{
			case 0:
				FlxG.switchState(new editors.hud.CountdownEditorState());
			case 1:
				FlxG.switchState(new editors.hud.SongInfoEditorState());
			default:
				FlxG.switchState(new editors.hud.HudEditorState("mod"));
		}
	}
}
