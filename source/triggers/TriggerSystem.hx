package triggers;

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.util.FlxColor;

using StringTools;

/**
	A thing a trigger can change: a sprite (stage object, character, strum arrow) or a camera
	(the HUD). Scale is kept as a multiplier of the size the thing started with.
**/
class TriggerTarget
{
	public var spr:FlxSprite;
	public var cam:FlxCamera;

	var baseScaleX:Float = 1;
	var baseScaleY:Float = 1;
	var baseZoom:Float = 1;
	public var scaleMul:Float = 1;

	// How it was when the song started (for going back in the editor preview)
	var startX:Float;
	var startY:Float;
	var startAngle:Float;
	var startAlpha:Float;
	var startColor:FlxColor;
	var startVisible:Bool;

	public function new(?spr:FlxSprite, ?cam:FlxCamera)
	{
		this.spr = spr;
		this.cam = cam;
		if (spr != null)
		{
			baseScaleX = spr.scale.x;
			baseScaleY = spr.scale.y;
		}
		if (cam != null)
			baseZoom = cam.zoom;
		startX = get("x");
		startY = get("y");
		startAngle = get("angle");
		startAlpha = get("alpha");
		startColor = color;
		startVisible = visible;
	}

	/** How it was when the song started. **/
	public function startOf(prop:String):Float
	{
		return switch (prop)
		{
			case "x": startX;
			case "y": startY;
			case "angle": startAngle;
			case "alpha": startAlpha;
			default: 1;
		}
	}

	/** Back to how it was when the song started. **/
	public function restore():Void
	{
		set("x", startX);
		set("y", startY);
		set("angle", startAngle);
		set("alpha", startAlpha);
		set("scale", 1);
		color = startColor;
		visible = startVisible;
	}

	public function get(prop:String):Float
	{
		if (spr != null)
			return switch (prop)
			{
				case "x": spr.x;
				case "y": spr.y;
				case "angle": spr.angle;
				case "alpha": spr.alpha;
				case "scale": scaleMul;
				default: 0;
			};
		return switch (prop)
		{
			case "x": cam.x;
			case "y": cam.y;
			case "angle": cam.angle;
			case "alpha": cam.alpha;
			case "scale": scaleMul;
			default: 0;
		};
	}

	public function set(prop:String, v:Float):Void
	{
		if (spr != null)
			switch (prop)
			{
				case "x":
					spr.x = v;
				case "y":
					spr.y = v;
				case "angle":
					spr.angle = v;
				case "alpha":
					spr.alpha = v;
				case "scale":
					scaleMul = v;
					spr.scale.set(baseScaleX * v, baseScaleY * v);
			}
		else
			switch (prop)
			{
				case "x":
					cam.x = v;
				case "y":
					cam.y = v;
				case "angle":
					cam.angle = v;
				case "alpha":
					cam.alpha = v;
				case "scale":
					scaleMul = v;
					cam.zoom = baseZoom * v;
			}
	}

	public var color(get, set):FlxColor;

	function get_color():FlxColor
		return spr != null ? spr.color : cam.color;

	function set_color(c:FlxColor):FlxColor
	{
		if (spr != null)
			spr.color = c;
		else
			cam.color = c;
		return c;
	}

	public var visible(get, set):Bool;

	function get_visible():Bool
		return spr != null ? spr.visible : cam.visible;

	function set_visible(v:Bool):Bool
	{
		if (spr != null)
			spr.visible = v;
		else
			cam.visible = v;
		return v;
	}
}

private typedef Change =
{
	var t:TriggerTarget;
	var prop:String;
	var start:Float;
	var dur:Float;
	var ease:Float->Float;
	/** true: adds `amount` over the time (moves and turns stack). false: goes from `from` to `to`. **/
	var additive:Bool;
	var amount:Float;
	var from:Float;
	var to:Float;
	var done:Float; // how much of an additive change is already applied (0..1 of the eased curve)
	var isColor:Bool;
}

private typedef Repeat =
{
	var targets:Array<TriggerTarget>;
	/** "scale" or "color" **/
	var prop:String;
	var value:Float;
	var period:Float;
	var next:Float;
	var dur:Float;
	var ease:Float->Float;
}

private typedef Follow =
{
	var followers:Array<TriggerTarget>;
	var leader:TriggerTarget;
	var fx:Float;
	var fy:Float;
	var until:Float;
	var lastX:Float;
	var lastY:Float;
}

/**
	Geometry Dash-style triggers. Things on screen belong to groups; trigger events in the
	chart change every member of a group at a set time, over a set time, with a curve.

	Groups ("Who" in the events, several separated by commas):
	  - numbers or names given to stage objects in the stage file: "groups": [1, 2]
	  - any stage object's name
	  - built-in: bf, dad, gf, stage (all stage objects), playerStrums, opponentStrums, strums, hud

	Timing comes from the song clock, so pausing, seeking and editor tests stay in step.
	Moves and turns add up (two moves at once both happen); scale, fade and colour go to a value.
**/
class TriggerSystem
{
	public static var EVENTS:Array<String> = [
		"Move Group", "Rotate Group", "Scale Group", "Fade Group", "Colour Group", "Show/Hide Group", "Pulse Group", "Follow Group", "Camera Trigger"
	];

	public static inline function isTrigger(name:String):Bool
		return EVENTS.indexOf(name) >= 0;

	var groups:Map<String, Array<TriggerTarget>> = new Map();
	var byObject:Map<{}, TriggerTarget> = new Map();
	var changes:Array<Change> = [];
	var follows:Array<Follow> = [];
	var repeats:Array<Repeat> = [];
	/** Things to do at a song time (a Position Swap turning characters halfway, …). **/
	var timed:Array<{time:Float, fn:Void->Void}> = [];

	/** Camera actions are done by the game (it owns the camera). **/
	public var onCamera:String->Map<String, String>->Float->(Float->Float)->Void;

	public function new() {}

	function targetFor(?spr:FlxSprite, ?cam:FlxCamera):TriggerTarget
	{
		var key:{} = spr != null ? spr : cam;
		var t = byObject.get(key);
		if (t == null)
		{
			t = new TriggerTarget(spr, cam);
			byObject.set(key, t);
		}
		return t;
	}

	public function addSprite(group:String, spr:FlxSprite):Void
	{
		if (spr == null)
			return;
		var g = group.toLowerCase();
		if (!groups.exists(g))
			groups.set(g, []);
		var t = targetFor(spr);
		if (groups.get(g).indexOf(t) < 0)
			groups.get(g).push(t);
	}

	/** Take a sprite out of every group (it is going away). **/
	public function removeSprite(spr:FlxSprite):Void
	{
		var t = byObject.get(spr);
		if (t == null)
			return;
		for (g in groups)
			g.remove(t);
		byObject.remove(spr);
		changes = changes.filter(function(c) return c.t != t);
		for (r in repeats)
			r.targets.remove(t);
	}

	public function addCamera(group:String, cam:FlxCamera):Void
	{
		var g = group.toLowerCase();
		if (!groups.exists(g))
			groups.set(g, []);
		groups.get(g).push(targetFor(null, cam));
	}

	/** Everything named in "1, 2, bf" (unknown names are skipped). **/
	public function resolve(who:String):Array<TriggerTarget>
	{
		var out:Array<TriggerTarget> = [];
		if (who == null)
			return out;
		for (part in who.split(","))
		{
			var g = groups.get(part.trim().toLowerCase());
			if (g != null)
				for (t in g)
					if (out.indexOf(t) < 0)
						out.push(t);
		}
		return out;
	}

	public function groupNames():Array<String>
		return [for (k in groups.keys()) k];

	/** "x=10 y=-5 time=1 ease=smooth" -> map **/
	public static function params(text:String):Map<String, String>
	{
		var m:Map<String, String> = new Map();
		if (text == null)
			return m;
		for (part in ~/[\s;]+/g.split(text.trim()))
		{
			var kv = part.split("=");
			if (kv.length == 2)
				m.set(kv[0].trim().toLowerCase(), kv[1].trim());
			else if (part.trim() != "")
				m.set(part.trim().toLowerCase(), "");
		}
		return m;
	}

	static function num(p:Map<String, String>, key:String, def:Float):Float
	{
		if (!p.exists(key))
			return def;
		var f = Std.parseFloat(p.get(key));
		return Math.isNaN(f) ? def : f;
	}

	public static function easeOf(p:Map<String, String>):Float->Float
		return chart.CameraSettings.CameraSide.easeFn(p.exists("ease") ? p.get("ease").toLowerCase() : "smooth");

	static function colorOf(s:String, def:FlxColor):FlxColor
	{
		if (s == null)
			return def;
		var c = FlxColor.fromString(s.startsWith("#") || s.startsWith("0x") ? s : "#" + s);
		return c == null ? def : c;
	}

	/**
		Run a trigger event at song time `time`. `instant` = jump to the end result
		(used for triggers that come before the point an editor test starts from).
	**/
	public function run(name:String, v1:String, v2:String, time:Float, instant:Bool):Void
	{
		var p = params(v2);
		var dur = instant ? 0 : Math.max(0, num(p, "time", 0)) * 1000;
		var ease = easeOf(p);
		switch (name)
		{
			case "Move Group":
				for (t in resolve(v1))
				{
					if (p.exists("reset"))
					{
						// back to where it started
						change(t, "x", time, dur, ease, false, t.startOf("x"));
						change(t, "y", time, dur, ease, false, t.startOf("y"));
						continue;
					}
					change(t, "x", time, dur, ease, true, num(p, "x", 0));
					change(t, "y", time, dur, ease, true, num(p, "y", 0));
				}
			case "Rotate Group":
				for (t in resolve(v1))
					change(t, "angle", time, dur, ease, true, num(p, "angle", 0));
			case "Scale Group":
				var targets = resolve(v1);
				var value = num(p, "scale", 1);
				if (p.exists("stop") || (p.exists("every") && num(p, "every", 0) <= 0))
					stopRepeats(targets, "scale");
				else if (p.exists("every"))
					addRepeat(targets, "scale", value, num(p, "every", 4), time, bumpDur(p, instant), ease);
				else if (p.exists("bump"))
					for (t in targets)
						bump(t, "scale", value, time, bumpDur(p, instant), ease);
				else
					for (t in targets)
						change(t, "scale", time, dur, ease, false, value);
			case "Fade Group":
				for (t in resolve(v1))
				{
					var a = p.get("alpha");
					var to = a != null && a.toLowerCase() == "toggle" ? (t.get("alpha") > 0.001 && t.visible ? 0.0 : 1.0) : Math.max(0, Math.min(1, num(p, "alpha", 1)));
					if (to > 0)
						t.visible = true;
					change(t, "alpha", time, dur, ease, false, to);
				}
			case "Colour Group":
				var c = colorOf(p.get("color") != null ? p.get("color") : p.get("colour"), FlxColor.WHITE);
				var targets = resolve(v1);
				if (p.exists("stop") || (p.exists("every") && num(p, "every", 0) <= 0))
					stopRepeats(targets, "color");
				else if (p.exists("every"))
					addRepeat(targets, "color", c, num(p, "every", 4), time, bumpDur(p, instant), ease);
				else if (p.exists("bump"))
					for (t in targets)
						colorBump(t, c, time, bumpDur(p, instant), ease);
				else
					for (t in targets)
						colorChange(t, time, dur, ease, c);
			case "Show/Hide Group":
				var mode = v2 == null ? "toggle" : v2.trim().toLowerCase();
				for (t in resolve(v1))
					t.visible = mode == "show" ? true : (mode == "hide" ? false : !t.visible);
			case "Pulse Group":
				if (instant)
					return;
				var c = colorOf(p.get("color") != null ? p.get("color") : p.get("colour"), FlxColor.WHITE);
				var fin = num(p, "in", 0.05) * 1000, hold = num(p, "hold", 0) * 1000, fout = num(p, "out", 0.3) * 1000;
				var lin = function(x:Float) return x;
				for (t in resolve(v1))
				{
					var orig = t.color;
					colorChange(t, time, fin, lin, c);
					colorChange(t, time + fin + hold, fout, lin, orig);
				}
			case "Follow Group":
				var leader = resolve(p.exists("target") ? p.get("target") : "");
				var followers = resolve(v1);
				if (leader.length == 0 || followers.length == 0)
					return;
				var secs = num(p, "time", 0);
				follows.push({
					followers: followers,
					leader: leader[0],
					fx: num(p, "x", 1),
					fy: num(p, "y", 1),
					until: secs > 0 ? time + secs * 1000 : Math.POSITIVE_INFINITY,
					lastX: leader[0].get("x"),
					lastY: leader[0].get("y")
				});
				if (p.exists("stop"))
					follows = follows.filter(function(f) return f.followers != followers);
			case "Camera Trigger":
				if (onCamera != null)
					onCamera(v1 == null ? "" : v1.trim().toLowerCase(), p, dur / 1000, ease);
		}
	}

	/** A bump's way back takes `time` seconds (default: a quarter of a beat). **/
	static function bumpDur(p:Map<String, String>, instant:Bool):Float
		return instant ? 0 : (p.exists("time") ? Math.max(0, num(p, "time", 0)) * 1000 : Conductor.crochet * 0.75);

	/** Jump to a size, then ease back to the size it had. **/
	function bump(t:TriggerTarget, prop:String, value:Float, start:Float, dur:Float, ease:Float->Float):Void
	{
		var back = t.get(prop);
		// a bump in the middle of another bump goes back to where that one was heading
		for (c in changes)
			if (c.t == t && c.prop == prop && !c.additive)
				back = c.to;
		change(t, prop, start, 0, ease, false, value);
		change(t, prop, start, dur, ease, false, back);
	}

	function colorBump(t:TriggerTarget, c:FlxColor, start:Float, dur:Float, ease:Float->Float):Void
	{
		var back:FlxColor = t.color;
		for (ch in changes)
			if (ch.t == t && ch.isColor)
				back = Std.int(ch.to);
		t.color = c;
		colorChange(t, start, dur, ease, back);
	}

	function addRepeat(targets:Array<TriggerTarget>, prop:String, value:Float, everyBeats:Float, start:Float, dur:Float, ease:Float->Float):Void
	{
		stopRepeats(targets, prop);
		repeats.push({
			targets: targets,
			prop: prop,
			value: value,
			period: Math.max(0.25, everyBeats) * Conductor.crochet,
			next: start,
			dur: dur,
			ease: ease
		});
	}

	function stopRepeats(targets:Array<TriggerTarget>, prop:String):Void
	{
		for (r in repeats)
			if (r.prop == prop)
				r.targets = r.targets.filter(function(t) return targets.indexOf(t) < 0);
		repeats = repeats.filter(function(r) return r.targets.length > 0);
	}

	function change(t:TriggerTarget, prop:String, start:Float, dur:Float, ease:Float->Float, additive:Bool, value:Float):Void
	{
		if (!additive)
			changes = changes.filter(function(c) return !(c.t == t && c.prop == prop && !c.additive)); // newest wins
		var ch:Change = {
			t: t,
			prop: prop,
			start: start,
			dur: dur,
			ease: ease,
			additive: additive,
			amount: value,
			from: t.get(prop),
			to: value,
			done: 0,
			isColor: false
		};
		if (dur <= 0)
		{
			apply(ch, 1);
			return;
		}
		changes.push(ch);
	}

	function colorChange(t:TriggerTarget, start:Float, dur:Float, ease:Float->Float, c:FlxColor):Void
	{
		var ch:Change = {
			t: t,
			prop: "color",
			start: start,
			dur: dur,
			ease: ease,
			additive: false,
			amount: 0,
			from: t.color,
			to: c,
			done: 0,
			isColor: true
		};
		if (dur <= 0 && start <= 0)
		{
			t.color = c;
			return;
		}
		changes.push(ch);
	}

	function apply(c:Change, p:Float):Void
	{
		var e = p >= 1 ? 1.0 : c.ease(p);
		if (c.isColor)
		{
			c.t.color = FlxColor.interpolate(Std.int(c.from), Std.int(c.to), e);
			return;
		}
		if (c.additive)
		{
			c.t.set(c.prop, c.t.get(c.prop) + c.amount * (e - c.done));
			c.done = e;
		}
		else
			c.t.set(c.prop, c.from + (c.to - c.from) * e);
		// fully see-through things aren't drawn at all
		if (c.prop == "alpha" && p >= 1)
			c.t.visible = c.to > 0.001;
	}

	/** Move a target by dx / dy over `dur` ms from `start` (adds up with other moves, like Move Group). **/
	public function moveBy(t:TriggerTarget, dx:Float, dy:Float, start:Float, dur:Float, ease:Float->Float):Void
	{
		if (dx != 0)
			change(t, "x", start, dur, ease, true, dx);
		if (dy != 0)
			change(t, "y", start, dur, ease, true, dy);
	}

	/** Run `fn` when the song reaches `time` (at once if it already has). **/
	public function at(time:Float, now:Float, fn:Void->Void):Void
	{
		if (time <= now)
			fn();
		else
			timed.push({time: time, fn: fn});
	}

	/** The target for a sprite (made if it isn't in any group yet). **/
	public inline function targetOf(spr:FlxSprite):TriggerTarget
		return targetFor(spr);

	/** Undo every trigger: all targets back to their start, nothing running. **/
	public function resetAll():Void
	{
		changes = [];
		follows = [];
		timed = [];
		repeats = [];
		for (t in byObject)
			t.restore();
	}

	/** Call every frame with the song time (ms). **/
	public function update(now:Float):Void
	{
		var k = 0;
		while (k < timed.length)
		{
			if (now >= timed[k].time)
			{
				var fn = timed[k].fn;
				timed.splice(k, 1);
				fn();
			}
			else
				k++;
		}
		var i = 0;
		while (i < changes.length)
		{
			var c = changes[i];
			if (now < c.start)
			{
				i++;
				continue;
			}
			if (c.isColor && c.done == 0)
			{
				c.from = c.t.color; // colour starts from whatever it is when the change begins
				c.done = 0.0001;
			}
			var p = c.dur <= 0 ? 1 : Math.min(1, (now - c.start) / c.dur);
			apply(c, p);
			if (p >= 1)
				changes.splice(i, 1);
			else
				i++;
		}
		for (r in repeats)
			while (now >= r.next)
			{
				for (t in r.targets)
				{
					if (r.prop == "color")
						colorBump(t, Std.int(r.value), r.next, r.dur, r.ease);
					else
						bump(t, r.prop, r.value, r.next, r.dur, r.ease);
				}
				r.next += r.period;
			}
		var j = 0;
		while (j < follows.length)
		{
			var f = follows[j];
			var lx = f.leader.get("x"), ly = f.leader.get("y");
			var dx = (lx - f.lastX) * f.fx, dy = (ly - f.lastY) * f.fy;
			f.lastX = lx;
			f.lastY = ly;
			for (t in f.followers)
			{
				if (dx != 0)
					t.set("x", t.get("x") + dx);
				if (dy != 0)
					t.set("y", t.get("y") + dy);
			}
			if (now >= f.until)
				follows.splice(j, 1);
			else
				j++;
		}
	}
}
