package;

import chart.ChartData;
import chart.ChartIO;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;

using StringTools;

/**
	F6: the compatibility report. Goes through every chart of the game and of every mod and
	lists what Claude Engine doesn't support yet (events, note types) and what's missing
	(characters, their pictures, stages, audio), plus anything that went wrong while playing.
	The report is also saved as compatibility-report.txt next to the game.
	Up/Down or the mouse wheel scroll, Esc goes back.
**/
class CompatibilityState extends MusicBeatState
{
	static var NOTE_TYPES_IN_GAME:Array<String> = ["", "Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];

	var text:FlxText;
	var scroll:Float = 0;
	var maxScroll:Float = 0;

	override function create()
	{
		FlxG.mouse.visible = true;
		var bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF15161B);
		add(bg);

		var report = buildReport();
		#if sys
		try
		{
			sys.io.File.saveContent("compatibility-report.txt", report.join("\n"));
		}
		catch (e:Dynamic) {}
		#end

		text = new FlxText(40, 70, FlxG.width - 80, report.join("\n"), 14);
		text.setFormat("assets/fonts/vcr.ttf", 14, FlxColor.WHITE, LEFT);
		add(text);
		maxScroll = Math.max(0, text.height - (FlxG.height - 110));

		var bar = new FlxSprite().makeGraphic(FlxG.width, 56, 0xFF23252D);
		add(bar);
		var title = new FlxText(40, 14, FlxG.width - 80, "COMPATIBILITY REPORT", 28);
		title.setFormat("assets/fonts/vcr.ttf", 28, FlxColor.WHITE, LEFT);
		add(title);
		var hint = new FlxText(40, 22, FlxG.width - 80, "UP/DOWN or wheel: scroll    ESC: back    (saved as compatibility-report.txt)", 14);
		hint.setFormat("assets/fonts/vcr.ttf", 14, 0xFFAAAAAA, RIGHT);
		add(hint);
		super.create();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		var d = 0.0;
		if (FlxG.keys.pressed.DOWN)
			d += 600 * elapsed;
		if (FlxG.keys.pressed.UP)
			d -= 600 * elapsed;
		d -= FlxG.mouse.wheel * 60;
		scroll = Math.max(0, Math.min(maxScroll, scroll + d));
		text.y = 70 - scroll;
		if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
		{
			FlxG.mouse.visible = false;
			FlxG.switchState(new MainMenuState());
		}
	}

	/** Every chart folder: assets/data/<song>/ and the same in mods/ and each mod folder. **/
	static function chartFiles():Array<{path:String, mod:String}>
	{
		var out:Array<{path:String, mod:String}> = [];
		#if sys
		var roots = [{dir: "assets/data/", mod: ""}];
		for (d in Paths.modDirs)
			roots.push({dir: d + "data/", mod: d == "mods/" ? "mods" : d.substr(5, d.length - 6)});
		for (r in roots)
		{
			if (!sys.FileSystem.exists(r.dir) || !sys.FileSystem.isDirectory(r.dir))
				continue;
			for (song in sys.FileSystem.readDirectory(r.dir))
			{
				var sd = r.dir + song;
				if (!sys.FileSystem.isDirectory(sd))
					continue;
				for (f in sys.FileSystem.readDirectory(sd))
				{
					var l = f.toLowerCase();
					if (l.endsWith(".json") && l != "events.json" && !l.endsWith(".claude.json"))
						out.push({path: sd + "/" + f, mod: r.mod});
				}
			}
		}
		#end
		return out;
	}

	public static function buildReport():Array<String>
	{
		Paths.refreshMods();
		var lines:Array<String> = [];
		var problemsTotal = 0, okCount = 0;
		var files = chartFiles();
		var known = editors.chart.ChartDefs.SUPPORTED_IN_GAME;
		var charCache:Map<String, String> = new Map(); // character -> problem ("" = fine)

		function checkCharacter(name:String):String
		{
			if (name == null || name == "")
				return "";
			if (charCache.exists(name))
				return charCache.get(name);
			var res = "";
			var raw = Paths.getText('characters/' + name + '.json');
			if (raw == null)
				res = 'character "$name" not found (bf is used instead)';
			else
			{
				try
				{
					var d:Dynamic = haxe.Json.parse(raw);
					var img:String = d.image;
					if (img != null && !Paths.exists('images/' + img + '.png'))
						res = 'character "$name": picture images/$img.png missing';
				}
				catch (e:Dynamic)
					res = 'character "$name": the file is not valid JSON';
			}
			charCache.set(name, res);
			return res;
		}

		for (f in files)
		{
			var problems:Array<String> = [];
			var raw = sys.io.File.getContent(f.path);
			var c:Chart = null;
			try
			{
				c = ChartIO.parse(raw, f.path);
			}
			catch (e:Dynamic)
			{
				problems.push("can't be read: " + Std.string(e));
			}
			if (c != null)
			{
				for (w in ChartIO.lastWarnings)
					problems.push(w);
				var badEvents:Map<String, Int> = new Map();
				for (e in c.events)
					if (known.indexOf(e.name) < 0)
						badEvents.set(e.name, (badEvents.exists(e.name) ? badEvents.get(e.name) : 0) + 1);
				for (k in badEvents.keys())
					problems.push('event "$k" (${badEvents.get(k)}x) is kept but does nothing in Claude Engine yet');
				var badTypes:Map<String, Int> = new Map();
				for (n in c.notes)
					if (NOTE_TYPES_IN_GAME.indexOf(n.type) < 0)
						badTypes.set(n.type, (badTypes.exists(n.type) ? badTypes.get(n.type) : 0) + 1);
				for (k in badTypes.keys())
					problems.push('note type "$k" (${badTypes.get(k)} notes) plays as a normal note');
				for (who in [c.meta.player1, c.meta.player2, c.meta.gfVersion])
				{
					var p = checkCharacter(who);
					if (p != "")
						problems.push(p);
				}
				if (c.meta.stage != null && c.meta.stage != "" && !Paths.exists('stages/' + c.meta.stage + '.json'))
					problems.push('stage "${c.meta.stage}" not found (the default stage is used)');
				var song = Paths.formatSong(c.meta.song);
				if (!Paths.exists('songs/' + song + '/Inst.ogg') && !Paths.exists('music/' + c.meta.song + '_Inst.ogg'))
					problems.push('no instrumental: songs/$song/Inst.ogg');
			}
			var name = f.path.split("/").pop();
			var where = f.mod == "" ? "game" : (f.mod == "mods" ? "mods" : "mod " + f.mod);
			if (problems.length == 0)
				okCount++;
			else
			{
				problemsTotal += problems.length;
				lines.push('$name  ($where)');
				for (p in problems)
					lines.push("   - " + p);
				lines.push("");
			}
		}

		// Things noticed while playing this session
		var session:Array<String> = [];
		for (m in Character.missing)
			session.push('character "$m" was missing');
		for (m in Character.missingImages)
			session.push('a character picture was missing: $m');
		for (m in stages.StageData.missing)
			session.push('stage "$m" was missing');

		var head = [
			'${files.length} charts checked: $okCount fine, ${files.length - okCount} with notes ($problemsTotal in total).',
			"Notes don't stop a song from playing; they say what will look or behave differently.", ""
		];
		if (session.length > 0)
		{
			head.push("While playing this session:");
			for (s in session)
				head.push("   - " + s);
			head.push("");
		}
		if (lines.length == 0)
			lines.push("Everything Claude Engine checks is fine.");
		return head.concat(lines);
	}
}
