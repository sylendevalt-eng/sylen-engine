package;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.system.FlxSound;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.geom.Rectangle;

using StringTools;

/**
	Results after every song (Phase 3.5), drawn over the dimmed stage: score, accuracy, misses, max combo,
	judgements, average timing and a timing graph of every hit. If Practice Mode, Botplay or a jump was used
	it says the score wasn't saved and why. After the last song of a week a second page shows the week total.
	Enter: continue · R: play the song again.
**/
class ResultsSubState extends MusicBeatSubstate
{
	static var RATING_COLORS = [0xFF5CD4FF, 0xFF6FE06F, 0xFFFFB347, 0xFFFF6A5C];
	static var MISS_COLOR = 0xFFE03A3A;

	var data:Dynamic;
	var onContinue:Void->Void;
	var onRetry:Void->Void;
	var cam:FlxCamera;
	var music:FlxSound;

	var page:Int = 0;
	var pageParts:Array<Array<flixel.FlxBasic>> = [[], []];
	var t:Float = 0;
	var counting:Array<{txt:FlxText, from:Float, to:Float, fmt:Float->String}> = [];
	var tickTimer:Float = 0;
	var revealed:Bool = false;
	var rankTxt:FlxText;
	var graphCover:FlxSprite;
	var graphCoverX0:Float = 0;
	var leaving:Bool = false;

	public function new(data:Dynamic, onContinue:Void->Void, onRetry:Void->Void)
	{
		super();
		this.data = data;
		this.onContinue = onContinue;
		this.onRetry = onRetry;

		cam = new FlxCamera();
		cam.bgColor = 0;
		FlxG.cameras.add(cam, false);
		cameras = [cam];

		music = new FlxSound().loadEmbedded(Paths.music('breakfast'), true, true);
		music.volume = 0;
		music.play();
		FlxG.sound.list.add(music);

		var dim = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		dim.alpha = 0.65;
		add(dim);

		buildSongPage();
		if (data.week != null)
			buildWeekPage();
		showPage(0);
		FlxG.sound.play(Paths.sound('clickText'), 0.8);
	}

	// ---- helpers ----

	function text(page:Int, x:Float, y:Float, w:Float, s:String, size:Int = 24, color:FlxColor = FlxColor.WHITE, align:String = "left"):FlxText
	{
		var tx = new FlxText(x, y, w, s, size);
		tx.setFormat("assets/fonts/vcr.ttf", size, color, align == "center" ? CENTER : (align == "right" ? RIGHT : LEFT), OUTLINE, FlxColor.BLACK);
		tx.borderSize = 1.5;
		addTo(page, tx);
		return tx;
	}

	function box(page:Int, x:Float, y:Float, w:Int, h:Int, c:FlxColor, alpha:Float = 1):FlxSprite
	{
		var b = new FlxSprite(x, y).makeGraphic(w, h, c);
		b.alpha = alpha;
		addTo(page, b);
		return b;
	}

	function addTo(page:Int, o:flixel.FlxBasic):Void
	{
		add(o);
		pageParts[page].push(o);
	}

	function count(txt:FlxText, to:Float, fmt:Float->String):Void
	{
		counting.push({txt: txt, from: 0, to: to, fmt: fmt});
		txt.text = fmt(0);
	}

	static function intFmt(v:Float):String
		return Std.string(Math.round(v));

	static function pctFmt(v:Float):String
		return (Math.floor(v * 100) / 100) + "%";

	public static function ratingName(pct:Float):String
		return if (pct >= 1) "Perfect!!" else if (pct < 0.2) "You Suck!" else if (pct < 0.4) "Shit" else if (pct < 0.5) "Bad" else if (pct < 0.6) "Bruh" else
			if (pct < 0.69) "Meh" else if (pct < 0.7) "Nice" else if (pct < 0.8) "Good" else if (pct < 0.9) "Great" else "Sick!";

	static function fcName(misses:Int, goods:Int, bads:Int, shits:Int):String
		return if (misses == 0) (bads > 0 || shits > 0 ? "FC" : (goods > 0 ? "GFC" : "SFC")) else if (misses < 10) "SDCB" else "Clear";

	// ---- song page ----

	function buildSongPage():Void
	{
		var px = 90.0, py = 50.0;
		box(0, px, py, 1100, 620, 0xFF101018, 0.92);
		box(0, px, py, 1100, 4, 0xFF31A2FD);
		text(0, px + 30, py + 18, 700, "RESULTS", 40, 0xFF31A2FD);
		text(0, px + 30, py + 66, 700, data.song + "  ·  " + Std.string(data.difficulty).toUpperCase(), 26);

		var pct:Float = data.accuracy;
		rankTxt = text(0, px + 700, py + 22, 370, ratingName(pct) + "\n" + fcName(data.misses, data.goods, data.bads, data.shits), 34, 0xFFFFE070, "right");
		rankTxt.alpha = 0;

		// Left column: numbers
		var lx = px + 30, ly = py + 120;
		var rows:Array<Array<Dynamic>> = [
			["Score", data.score, intFmt],
			["Accuracy", pct * 100, pctFmt],
			["Misses", data.misses, intFmt],
			["Max combo", data.maxCombo, intFmt]
		];
		for (r in rows)
		{
			text(0, lx, ly, 200, r[0], 24, 0xFFBBBBBB);
			count(text(0, lx + 190, ly, 240, "", 28), r[1], r[2]);
			ly += 42;
		}

		// Average timing
		var hits:Array<Array<Float>> = data.hits;
		var sum = 0.0, abs = 0.0, n = 0;
		for (h in hits)
			if (!Math.isNaN(h[1]))
			{
				sum += h[1];
				abs += Math.abs(h[1]);
				n++;
			}
		var avg = n > 0 ? sum / n : 0;
		text(0, lx, ly, 200, "Avg. timing", 24, 0xFFBBBBBB);
		text(0, lx + 190, ly, 260, n == 0 ? "-" : (Math.abs(avg) < 0.5 ? "on time" : (Math.round(Math.abs(avg) * 10) / 10) + " ms " + (avg > 0 ? "early" : "late")), 24);
		ly += 34;
		text(0, lx + 190, ly, 260, n == 0 ? "" : "(off by " + Math.round(abs / n * 10) / 10 + " ms on average)", 16, 0xFF999999);
		ly += 40;

		// Judgements with bars
		var judged:Int = data.sicks + data.goods + data.bads + data.shits + data.misses;
		var jrows:Array<Array<Dynamic>> = [
			["Sick", data.sicks, RATING_COLORS[0]], ["Good", data.goods, RATING_COLORS[1]], ["Bad", data.bads, RATING_COLORS[2]],
			["Shit", data.shits, RATING_COLORS[3]], ["Miss", data.misses, MISS_COLOR]
		];
		for (r in jrows)
		{
			text(0, lx, ly, 90, r[0], 22, r[2]);
			box(0, lx + 90, ly + 6, 260, 12, 0xFF2A2A36);
			var w = judged > 0 ? Std.int(Math.max(1, 260 * r[1] / judged)) : 1;
			if (r[1] > 0)
				box(0, lx + 90, ly + 6, w, 12, r[2]);
			count(text(0, lx + 360, ly, 80, "", 22), r[1], intFmt);
			ly += 30;
		}

		// Right: timing graph
		buildGraph(px + 520, py + 130, 550, 300);

		// Special notes (only when the song has note types)
		var types:Array<Dynamic> = data.types != null ? data.types : [];
		if (types.length > 0)
		{
			var tx = px + 520, ty = py + 450;
			text(0, tx, ty, 550, "Special notes", 20, 0xFFBBBBBB);
			ty += 28;
			for (i in 0...Std.int(Math.min(types.length, 3)))
			{
				var t = types[i];
				var line = t.kind == "avoid" ? t.missed + " avoided, " + t.hit + " hit" : t.hit + " hit, " + t.missed + " missed";
				text(0, tx, ty, 550, t.name + ": " + line, 18, 0xFFFFFFFF);
				ty += 22;
			}
		}

		var footY = py + 560;
		var unsaved:Array<String> = data.unsaved;
		var changers:String = data.changers;
		if (unsaved.length > 0)
			text(0, px + 30, footY - 36, 1040, "Score not saved: " + unsaved.join(", ") + " was used.", 22, 0xFFFF7A6A);
		else if (changers != null && changers != "")
			text(0, px + 30, footY - 36, 1040, "Gameplay changers: " + changers, 20, 0xFFFFD36A);
		text(0, px + 30, footY, 1040, (data.week != null ? "Enter: week total" : "Enter: continue") + "   ·   R: play again", 22, 0xFFBBBBBB);
	}

	function buildGraph(gx:Float, gy:Float, gw:Int, gh:Int):Void
	{
		text(0, gx, gy - 34, gw, "Timing (early above, late below)", 20, 0xFFBBBBBB);
		var g = new FlxSprite(gx, gy).makeGraphic(gw, gh, 0xFF181822, true);
		var bmp = g.pixels;
		var sz:Float = data.safeZone;
		if (sz <= 0)
			sz = 166;
		var mid = gh / 2;
		// window bands: sick / good / bad
		for (k in 0...3)
		{
			var f = [0.2, 0.75, 0.9][k];
			var hgt = mid * f;
			bmp.fillRect(new Rectangle(0, Std.int(mid - hgt), gw, 1), 0xFF33334A);
			bmp.fillRect(new Rectangle(0, Std.int(mid + hgt), gw, 1), 0xFF33334A);
		}
		bmp.fillRect(new Rectangle(0, Std.int(mid), gw, 1), 0xFF6A6A88);
		var len:Float = data.length;
		var hits:Array<Array<Float>> = data.hits;
		if (len <= 0)
			for (h in hits)
				len = Math.max(len, h[0] + 1000);
		for (h in hits)
		{
			var x = Std.int(Math.max(0, Math.min(gw - 3, h[0] / Math.max(1, len) * gw)));
			if (Math.isNaN(h[1]))
			{
				bmp.fillRect(new Rectangle(x, 0, 2, gh), 0x88E03A3A);
				continue;
			}
			var y = Std.int(Math.max(0, Math.min(gh - 3, mid - h[1] / sz * mid - 1)));
			var r = Std.int(h[2]);
			bmp.fillRect(new Rectangle(x, y, 3, 3), r >= 0 && r < 4 ? RATING_COLORS[r] : 0xFFFFFFFF);
		}
		g.dirty = true;
		addTo(0, g);
		text(0, gx, gy + gh + 4, gw, "start", 16, 0xFF888888);
		text(0, gx, gy + gh + 4, gw, "end", 16, 0xFF888888, "right");
		// a cover that slides away to reveal the dots
		graphCover = box(0, gx, gy, gw, gh, 0xFF181822);
		graphCover.origin.set(0, 0);
		graphCoverX0 = gx;
	}

	// ---- week page ----

	function buildWeekPage():Void
	{
		var w:Dynamic = data.week;
		var songsN:Int = w.songs, misses:Int = w.misses, goods:Int = w.goods, bads:Int = w.bads, shits:Int = w.shits;
		var px = 240.0, py = 110.0;
		box(1, px, py, 800, 500, 0xFF101018, 0.92);
		box(1, px, py, 800, 4, 0xFFFFE070);
		text(1, px + 30, py + 18, 740, "WEEK TOTAL", 40, 0xFFFFE070);
		text(1, px + 30, py + 66, 740, songsN + " song" + (songsN == 1 ? "" : "s"), 24, 0xFFBBBBBB);
		var np:Float = w.notesPlayed, hv:Float = w.notesHitValue;
		var pct = np > 0 ? hv / np : 0.0;
		var rows:Array<Array<String>> = [
			["Score", Std.string(w.score)],
			["Accuracy", (Math.floor(pct * 10000) / 100) + "%  (" + ratingName(pct) + ")"],
			["Misses", Std.string(misses)],
			["Judgements", Std.string(w.sicks) + " / " + goods + " / " + bads + " / " + shits],
			["Rank", fcName(misses, goods, bads, shits)]
		];
		var ly = py + 120;
		for (r in rows)
		{
			text(1, px + 30, ly, 330, r[0], 24, 0xFFBBBBBB);
			text(1, px + 360, ly, 420, r[1], 26);
			ly += 46;
		}
		if (w.unsaved == true)
			text(1, px + 30, py + 400, 740, "Week score not saved (Practice Mode, Botplay or a jump was used).", 20, 0xFFFF7A6A);
		text(1, px + 30, py + 450, 740, "Enter: continue", 22, 0xFFBBBBBB);
	}

	function showPage(p:Int):Void
	{
		page = p;
		for (k in 0...2)
			for (o in pageParts[k])
				o.visible = k == p;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		t += elapsed;
		if (music.volume < 0.4)
			music.volume += 0.2 * elapsed;

		// count the numbers up over 0.9 s, ticking
		var p = Math.min(1, t / 0.9);
		var e = 1 - Math.pow(1 - p, 3);
		for (c in counting)
			c.txt.text = c.fmt(c.from + (c.to - c.from) * e);
		if (p < 1)
		{
			tickTimer -= elapsed;
			if (tickTimer <= 0)
			{
				tickTimer = 0.07;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.25);
			}
		}
		else if (!revealed)
		{
			revealed = true;
			rankTxt.alpha = 1;
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.7);
		}
		if (graphCover != null)
		{
			var gp = Math.min(1, t / 1.2);
			graphCover.x = graphCoverX0 + gp * graphCover.frameWidth;
			graphCover.scale.x = Math.max(0.0001, 1 - gp);
			graphCover.visible = page == 0 && gp < 1;
		}

		if (leaving || t < 0.3)
			return;
		if (controls.ACCEPT)
		{
			if (!revealed)
			{
				t = 0.9; // skip the counting
				return;
			}
			FlxG.sound.play(Paths.sound('confirmMenu'));
			if (page == 0 && data.week != null)
			{
				showPage(1);
				return;
			}
			leave(onContinue);
		}
		else if (FlxG.keys.justPressed.R && page == 0)
		{
			FlxG.sound.play(Paths.sound('confirmMenu'));
			leave(onRetry);
		}
	}

	function leave(then:Void->Void):Void
	{
		leaving = true;
		music.stop();
		then(); // the camera goes away with the state
	}

	override function destroy()
	{
		if (music != null)
			music.destroy();
		super.destroy();
	}
}
