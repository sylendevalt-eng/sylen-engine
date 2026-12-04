package hud;

import haxe.Json;

using StringTools;

/**
	HUD layout (Phase 3.9): where the HUD pieces sit and how they look.

	Pieces: healthBar (the icons go with it), score, time, judge (judgement counter), mode (Botplay / Practice
	text), rating (the "Sick!" pop-up), combo (the combo numbers).
	x / y are offsets in pixels from each piece's normal place. In downscroll, y offsets are flipped, so one
	layout works for both.

	Where a layout comes from: your own (Options, saved with the settings), or a mod's / song's file
	(data/hud.json, or data/<song>/hud.json for one song). A file wins over yours unless "Always use my HUD"
	is on.
**/
typedef HudPiece =
{
	@:optional var x:Null<Float>;
	@:optional var y:Null<Float>;
	/** Size: text size, bar length (health bar: length), pop-up size. 1 = normal. **/
	@:optional var scale:Null<Float>;
	/** Health bar only: thickness (1 = normal). **/
	@:optional var thick:Null<Float>;
	@:optional var visible:Null<Bool>;
	@:optional var alpha:Null<Float>;
	/** Text pieces: colour (#RRGGBB). **/
	@:optional var color:String;
}

typedef HudLayoutData =
{
	@:optional var pieces:Dynamic;
	/** Score line parts: score, misses, accuracy, rating, fc (all on by default). **/
	@:optional var scoreParts:Dynamic;
	/** Time bar: "name+left" (default), "left", "passed", "name", "hidden". **/
	@:optional var timeMode:String;
	/** Your own health bar picture (images/ key; empty = the normal one). **/
	@:optional var healthBarImage:String;
}

class HudLayout
{
	public static var PIECES:Array<String> = ["healthBar", "score", "time", "judge", "mode", "rating", "combo"];
	public static var PIECE_NAMES:Map<String, String> = [
		"healthBar" => "Health bar + icons",
		"score" => "Score line",
		"time" => "Time bar",
		"judge" => "Judgement counter",
		"mode" => "Botplay / Practice text",
		"rating" => "Rating pop-up",
		"combo" => "Combo numbers"
	];
	public static var TEXT_PIECES:Array<String> = ["score", "time", "judge", "mode"];
	public static var TIME_MODES:Array<String> = ["name+left", "left", "passed", "name", "hidden"];
	public static var TIME_MODE_NAMES:Array<String> = ["Song name + time left", "Time left", "Time passed", "Song name", "Hidden"];

	/** Where the layout in use came from ("yours", or the file's path). **/
	public static var source:String = "yours";

	/** Problems while loading (bad file, missing picture), shown as a warning in game. **/
	public static var warnings:Array<String> = [];

	public static function empty():HudLayoutData
		return {pieces: {}, scoreParts: {}, timeMode: "name+left", healthBarImage: ""};

	/** The player's own layout (from the settings). **/
	public static function mine():HudLayoutData
	{
		var d:Dynamic = options.Settings.hudLayout;
		return d == null ? empty() : fix(Json.parse(Json.stringify(d)));
	}

	static function fix(d:Dynamic):HudLayoutData
	{
		if (d == null)
			return empty();
		if (d.pieces == null)
			d.pieces = {};
		if (d.scoreParts == null)
			d.scoreParts = {};
		if (d.timeMode == null)
			d.timeMode = "name+left";
		return d;
	}

	/** A layout file: data/<song>/hud.json, then data/hud.json (null when there is none or it is broken). **/
	public static function fromFiles(song:String):HudLayoutData
	{
		var keys = [];
		if (song != null && song != "")
			keys.push('data/' + Paths.formatSong(song) + '/hud.json');
		keys.push('data/hud.json');
		for (k in keys)
		{
			var raw = Paths.getText(k);
			if (raw == null)
				continue;
			try
			{
				var d = fix(Json.parse(chart.ChartIO.cleanJson(raw)));
				source = Paths.resolve(k);
				return d;
			}
			catch (e:Dynamic)
			{
				warnings.push("HUD file " + k + " could not be read: your own HUD is used");
			}
		}
		return null;
	}

	/** The layout a song plays with. **/
	public static function forSong(song:String):HudLayoutData
	{
		warnings = [];
		source = "yours";
		if (!options.Settings.alwaysMyHud)
		{
			var f = fromFiles(song);
			if (f != null)
				return f;
		}
		return mine();
	}

	public static function piece(l:HudLayoutData, name:String):HudPiece
	{
		var p:Dynamic = Reflect.field(l.pieces, name);
		return p == null ? {} : p;
	}

	public static function setPiece(l:HudLayoutData, name:String, p:HudPiece):Void
		Reflect.setField(l.pieces, name, p);

	public static function part(l:HudLayoutData, name:String):Bool
	{
		var v:Dynamic = Reflect.field(l.scoreParts, name);
		return v != false;
	}

	public static inline function num(v:Null<Float>, d:Float):Float
		return v == null ? d : v;

	public static function shown(p:HudPiece):Bool
		return p.visible != false;

	/** y offset for the current scroll direction (flipped in downscroll). **/
	public static function dy(p:HudPiece):Float
		return num(p.y, 0) * (options.Settings.downscroll ? -1 : 1);

	public static function save(l:HudLayoutData, path:String):Void
	{
		#if sys
		var dir = haxe.io.Path.directory(path);
		if (dir != "" && !sys.FileSystem.exists(dir))
			sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent(path, Json.stringify(l, null, "\t"));
		#end
	}

	/** The score line from its parts. **/
	public static function scoreLine(l:HudLayoutData, score:Int, misses:Int, accuracy:String, rating:String, fc:String):String
	{
		var bits = [];
		if (part(l, "score"))
			bits.push("Score: " + score);
		if (part(l, "misses"))
			bits.push("Misses: " + misses);
		var acc = "";
		if (part(l, "accuracy"))
			acc = "Accuracy: " + accuracy;
		if (part(l, "rating") && rating != "")
			acc += (acc == "" ? "" : " ") + "(" + rating + ")";
		if (part(l, "fc") && fc != "")
			acc += (acc == "" ? "" : " - ") + fc;
		if (acc != "")
			bits.push(acc);
		return bits.join(" | ");
	}

	/** The time bar text. **/
	public static function timeText(l:HudLayoutData, song:String, posMs:Float, lenMs:Float):String
	{
		var left = Math.max(0, Math.floor((lenMs - posMs) / 1000));
		var passed = Math.max(0, Math.floor(posMs / 1000));
		inline function clock(s:Float)
			return Std.int(s / 60) + ":" + StringTools.lpad(Std.string(Std.int(s % 60)), "0", 2);
		return switch (l.timeMode)
		{
			case "left": clock(left);
			case "passed": clock(passed) + " / " + clock(Math.floor(lenMs / 1000));
			case "name": song;
			case "hidden": "";
			default: song + " (" + clock(left) + ")";
		};
	}
}
