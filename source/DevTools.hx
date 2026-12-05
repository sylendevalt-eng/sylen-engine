package;

import flixel.FlxG;
import flixel.FlxState;
import openfl.Lib;
import openfl.events.KeyboardEvent;
import openfl.text.TextField;
import openfl.text.TextFormat;

/**
	Developer keys that work everywhere (Stage 1.5 Phase 7):
	  F3  performance view: frame rate, memory, objects on screen, and during songs your
	      hit timing (average early/late, spread, last hits)
	  F5  hot reload: in a song, reload the chart, characters and stage from disk and carry on
	      from the same point; in menus, reload the menu (picks up new week files, mods)
	  F6  compatibility report: what the game's and mods' songs use that SylenEngine
	      doesn't support yet, or files that are missing
	  F10 report a bug: bug-reports/report-<date>.zip (screenshot, logs, settings, what was playing)
**/
class DevTools
{
	static var overlay:TextField;
	static var visible:Bool = false;
	static var timer:Float = 0;
	static var frames:Int = 0;
	static var fps:Float = 0;

	/** Hit timing of the current song (ms, negative = early). Filled by PlayState. **/
	public static var hits:Array<Float> = [];

	public static function init():Void
	{
		overlay = new TextField();
		overlay.defaultTextFormat = new TextFormat("_sans", 12, 0xFFFFFF);
		overlay.selectable = false;
		overlay.mouseEnabled = false;
		overlay.width = 420;
		overlay.height = 300;
		overlay.x = 10;
		overlay.y = 22;
		overlay.background = true;
		overlay.backgroundColor = 0x000000;
		overlay.alpha = 0.75;
		overlay.visible = false;
		Lib.current.stage.addChild(overlay);
		Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKey);
		Lib.current.stage.addEventListener(openfl.events.Event.ENTER_FRAME, function(_) tick());
	}

	static function onKey(e:KeyboardEvent):Void
	{
		switch (e.keyCode)
		{
			case 114: // F3
				visible = !visible;
				overlay.visible = visible;
				timer = 1;
			case 116: // F5
				hotReload();
			case 117: // F6
				if (!Std.is(FlxG.state, CompatibilityState) && !Std.is(FlxG.state, PlayState))
					FlxG.switchState(new CompatibilityState());
			case 121: // F10: report a bug
				var path = BugReport.makeReport();
				reportNote(path);
		}
	}

	static var note:TextField;
	static var noteTime:Float = 0;

	/** A short note at the top of the screen after F10. **/
	static function reportNote(path:String):Void
	{
		if (note == null)
		{
			note = new TextField();
			note.defaultTextFormat = new TextFormat("_sans", 14, 0xFFFFFF);
			note.selectable = false;
			note.mouseEnabled = false;
			note.background = true;
			note.backgroundColor = 0x202830;
			note.width = 760;
			note.height = 26;
			note.x = 10;
			note.y = Lib.current.stage.stageHeight - 40;
			Lib.current.stage.addChild(note);
		}
		note.text = path != null ? "  Bug report saved: " + path + "  (send it with what you were doing)" : "  Could not save a bug report (see logs/latest.log)";
		note.visible = true;
		noteTime = 4;
	}

	static var last:Float = 0;

	static function tick():Void
	{
		var now = haxe.Timer.stamp();
		var dt = last > 0 ? now - last : 0;
		last = now;
		if (note != null && noteTime > 0)
		{
			noteTime -= dt;
			if (noteTime <= 0)
				note.visible = false;
		}
		frames++;
		timer += dt;
		if (!visible || timer < 0.5)
			return;
		fps = frames / timer;
		frames = 0;
		timer = 0;
		var lines:Array<String> = [];
		lines.push("PERFORMANCE (F3 to hide)");
		lines.push("Frame rate: " + Math.round(fps) + " fps");
		#if cpp
		lines.push("Memory: " + Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 1048576) + " MB");
		#else
		lines.push("Memory: " + Math.round(openfl.system.System.totalMemory / 1048576) + " MB");
		#end
		if (FlxG.state != null)
		{
			var counts = countObjects(FlxG.state);
			lines.push("Objects: " + counts[0] + " (" + counts[1] + " visible)");
			lines.push("Screen: " + Type.getClassName(Type.getClass(FlxG.state)));
		}
		var cached = 0;
		for (k in @:privateAccess FlxG.bitmap._cache.keys())
			cached++;
		lines.push("Cached images: " + cached);
		if (Std.is(FlxG.state, PlayState) && hits.length > 0)
		{
			lines.push("");
			lines.push("TIMING (this song, " + hits.length + " hits)");
			var avg = 0.0;
			for (h in hits)
				avg += h;
			avg /= hits.length;
			var sd = 0.0;
			for (h in hits)
				sd += (h - avg) * (h - avg);
			sd = Math.sqrt(sd / hits.length);
			var early = [for (h in hits) if (h < 0) h].length;
			lines.push("Average: " + (avg >= 0 ? "+" : "") + Math.round(avg) + " ms (" + (Math.abs(avg) < 5 ? "on time" : (avg < 0 ? "early" : "late")) + ")");
			lines.push("Spread: " + Math.round(sd) + " ms   Early: " + Math.round(early * 100 / hits.length) + "%   Late: "
				+ Math.round((hits.length - early) * 100 / hits.length) + "%");
			// Last 20 hits as a little bar chart: | is on time, < early, > late
			var row = "";
			var start = Std.int(Math.max(0, hits.length - 20));
			for (i in start...hits.length)
			{
				var h = hits[i];
				row += Math.abs(h) < 15 ? "|" : (h < 0 ? "<" : ">");
			}
			lines.push("Last hits: " + row);
			if (Math.abs(avg) >= 10)
				lines.push("Tip: Options > Gameplay > Note offset " + (avg > 0 ? "+" : "-") + Math.round(Math.abs(avg)) + " ms may help.");
		}
		overlay.text = lines.join("\n");
		#if sys
		if (Sys.getEnv("CLAUDE_TRACE_MEM") == "1")
			Sys.println("[mem] " + lines[2]);
		#end
		overlay.height = overlay.textHeight + 8;
		overlay.width = Math.max(260, overlay.textWidth + 12);
	}

	static function countObjects(g:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic>):Array<Int>
	{
		var total = 0, vis = 0;
		for (m in g.members)
		{
			if (m == null || !m.exists)
				continue;
			total++;
			if (m.visible)
				vis++;
			if (Std.is(m, flixel.group.FlxGroup.FlxTypedGroup))
			{
				var sub:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic> = cast m;
				var c = countObjects(sub);
				total += c[0];
				vis += c[1];
			}
		}
		return [total, vis];
	}

	/** F5. Songs: reload every file and continue from the same point. Menus: rebuild the menu. **/
	public static function hotReload():Void
	{
		var st = FlxG.state;
		if (st == null || Std.is(st, editors.chart.ChartEditorState) || Std.is(st, editors.character.CharacterEditorState))
			return; // the editors have their own Open/Reload
		Paths.refreshMods();
		if (Std.is(st, PlayState))
		{
			var ps:PlayState = cast st;
			ps.hotReload();
			return;
		}
		FlxG.resetState();
	}
}
