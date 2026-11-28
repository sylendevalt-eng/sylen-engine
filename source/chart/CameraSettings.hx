package chart;

using StringTools;

/**
	How the game camera behaves when it switches to one character. Every field has a
	"default" value that means "like the original game", so a chart with no custom
	settings plays exactly as before.

	- time: seconds the move takes (-1 = default: the original gradual follow)
	- ease: "default", "linear", "smooth", "snappy" or "instant" (the movement curve)
	- zoom: camera zoom while this character has focus (-1 = default: the stage's zoom)
	- x, y: extra offset added to the camera position for this character
**/
class CameraSide
{
	public static var EASES:Array<String> = ["default", "linear", "smooth", "snappy", "instant"];

	public var time:Float = -1;
	public var ease:String = "default";
	public var zoom:Float = -1;
	public var x:Float = 0;
	public var y:Float = 0;

	public function new() {}

	public function isDefault():Bool
		return time < 0 && ease == "default" && zoom < 0 && x == 0 && y == 0;

	public function clone():CameraSide
	{
		var c = new CameraSide();
		c.time = time;
		c.ease = ease;
		c.zoom = zoom;
		c.x = x;
		c.y = y;
		return c;
	}

	public function reset():Void
	{
		time = -1;
		ease = "default";
		zoom = -1;
		x = 0;
		y = 0;
	}

	/** True if the move should be animated by Claude Engine rather than the original follow. **/
	public inline function customMove():Bool
		return ease != "default" || time >= 0;

	/** Seconds the move takes (a set curve with no time uses 1 second). **/
	public inline function moveTime():Float
		return ease == "instant" ? 0 : (time >= 0 ? time : 1);

	public function toJson():Dynamic
	{
		var o:Dynamic = {};
		if (time >= 0)
			o.time = time;
		if (ease != "default")
			o.ease = ease;
		if (zoom >= 0)
			o.zoom = zoom;
		if (x != 0)
			o.x = x;
		if (y != 0)
			o.y = y;
		return o;
	}

	public static function fromJson(d:Dynamic):CameraSide
	{
		var c = new CameraSide();
		if (d == null)
			return c;
		inline function num(name:String, def:Float):Float
		{
			var v:Dynamic = Reflect.field(d, name);
			var f = v == null ? Math.NaN : Std.parseFloat(Std.string(v));
			return Math.isNaN(f) ? def : f;
		}
		c.time = num("time", -1);
		c.zoom = num("zoom", -1);
		c.x = num("x", 0);
		c.y = num("y", 0);
		var e:Dynamic = Reflect.field(d, "ease");
		if (e != null && EASES.indexOf(Std.string(e).toLowerCase()) >= 0)
			c.ease = Std.string(e).toLowerCase();
		return c;
	}

	/**
		Change settings from an event's text, e.g. "time=0.5 ease=smooth zoom=0.9 x=20 y=-10".
		"default" (alone) resets everything; "zoom=default" resets one setting.
	**/
	public function applyText(text:String):Void
	{
		text = text == null ? "" : text.trim();
		if (text.toLowerCase() == "default" || text == "")
		{
			reset();
			return;
		}
		for (part in ~/[\s,;]+/g.split(text))
		{
			var kv = part.split("=");
			if (kv.length != 2)
				continue;
			var k = kv[0].trim().toLowerCase(), v = kv[1].trim().toLowerCase();
			var isDef = v == "default";
			var f = Std.parseFloat(v);
			switch (k)
			{
				case "time" | "speed":
					time = isDef || Math.isNaN(f) ? -1 : Math.max(0, f);
				case "ease" | "curve" | "transition":
					if (EASES.indexOf(v) >= 0)
						ease = v;
				case "zoom":
					zoom = isDef || Math.isNaN(f) ? -1 : Math.max(0.05, f);
				case "x":
					x = isDef || Math.isNaN(f) ? 0 : f;
				case "y":
					y = isDef || Math.isNaN(f) ? 0 : f;
			}
		}
	}

	/** As event text ("time=0.5 ease=smooth zoom=1.2 x=10 y=-20"); "" when everything is default. **/
	public function toText():String
	{
		var parts:Array<String> = [];
		if (time >= 0)
			parts.push("time=" + time);
		if (ease != "default")
			parts.push("ease=" + ease);
		if (zoom >= 0)
			parts.push("zoom=" + zoom);
		if (x != 0)
			parts.push("x=" + x);
		if (y != 0)
			parts.push("y=" + y);
		return parts.join(" ");
	}

	public static function fromText(text:String):CameraSide
	{
		var c = new CameraSide();
		c.applyText(text);
		return c;
	}

	/** Easing function for the curve (input and output 0..1). **/
	public static function easeFn(ease:String):Float->Float
	{
		return switch (ease)
		{
			case "linear": function(t) return t;
			case "snappy": function(t) return 1 - Math.pow(1 - t, 4); // fast start, soft landing
			default: function(t) return t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2; // smooth (in-out)
		};
	}
}

/** Camera settings of a chart: one set for Boyfriend, one for the opponent. **/
class CameraSettings
{
	public var bf:CameraSide = new CameraSide();
	public var dad:CameraSide = new CameraSide();

	public function new() {}

	public function isDefault():Bool
		return bf.isDefault() && dad.isDefault();

	public function clone():CameraSettings
	{
		var c = new CameraSettings();
		c.bf = bf.clone();
		c.dad = dad.clone();
		return c;
	}

	public function toJson():Dynamic
	{
		var o:Dynamic = {};
		if (!bf.isDefault())
			o.bf = bf.toJson();
		if (!dad.isDefault())
			o.dad = dad.toJson();
		return o;
	}

	public static function fromJson(d:Dynamic):CameraSettings
	{
		var c = new CameraSettings();
		if (d == null)
			return c;
		c.bf = CameraSide.fromJson(Reflect.field(d, "bf"));
		c.dad = CameraSide.fromJson(Reflect.field(d, "dad"));
		return c;
	}

	/** "bf"/"boyfriend"/"player" -> bf, anything else -> the opponent. **/
	public function side(who:String):CameraSide
	{
		var w = who == null ? "" : who.trim().toLowerCase();
		return (w == "bf" || w == "boyfriend" || w == "player" || w == "0") ? bf : dad;
	}
}
