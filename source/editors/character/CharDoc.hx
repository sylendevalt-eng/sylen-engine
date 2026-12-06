package editors.character;

import haxe.Json;

using StringTools;

/**
	The character being edited: the raw character file (Psych Engine fields plus any extra
	fields a mod added, which are kept), where it came from, and an undo history.
**/
class CharDoc
{
	/** Field order used when saving (Psych Engine's order), followed by any other fields. **/
	static var ORDER = [
		"animations", "image", "scale", "sing_duration", "healthicon", "position", "camera_position", "flip_x", "no_antialiasing",
		"healthbar_colors", "note_splash", "costume_of"
	];

	public var name:String;
	/** File it was loaded from / will be saved to (null = new, not saved yet). **/
	public var path:String;
	public var data:Dynamic;

	var undoStack:Array<{label:String, state:String}> = [];
	var redoStack:Array<{label:String, state:String}> = [];
	var savedState:String;

	public function new(name:String, data:Dynamic, path:String)
	{
		this.name = name;
		this.data = data;
		this.path = path;
		normalize();
		savedState = snapshot();
	}

	/** Fill in missing fields so the editor never meets a null. **/
	function normalize():Void
	{
		if (data.animations == null)
			data.animations = [];
		for (a in anims())
		{
			if (a.fps == null)
				a.fps = 24;
			if (a.loop == null)
				a.loop = false;
			if (a.indices == null)
				a.indices = [];
			if (a.offsets == null || a.offsets.length < 2)
				a.offsets = [0, 0];
		}
		if (data.image == null)
			data.image = "";
		if (data.scale == null)
			data.scale = 1;
		if (data.sing_duration == null)
			data.sing_duration = 4;
		if (data.healthicon == null)
			data.healthicon = "face";
		if (data.position == null)
			data.position = [0, 0];
		if (data.camera_position == null)
			data.camera_position = [0, 0];
		if (data.flip_x == null)
			data.flip_x = false;
		if (data.no_antialiasing == null)
			data.no_antialiasing = false;
		if (data.healthbar_colors == null)
			data.healthbar_colors = [161, 161, 161];
	}

	public static function blank(name:String, image:String):CharDoc
	{
		return new CharDoc(name, {
			animations: [{anim: "idle", name: "idle", fps: 24, loop: false, indices: [], offsets: [0, 0]}],
			image: image,
			scale: 1,
			sing_duration: 4,
			healthicon: "face",
			position: [0, 0],
			camera_position: [0, 0],
			flip_x: false,
			no_antialiasing: false,
			healthbar_colors: [161, 161, 161]
		}, null);
	}

	/** Load characters/<name>.json (mods first). Throws a readable message on failure. **/
	public static function load(name:String):CharDoc
	{
		var path = Paths.resolve('characters/' + name + '.json');
		if (path == null)
			throw 'There is no character file called "$name.json".';
		var raw = Paths.getText(path);
		var data:Dynamic;
		try
		{
			data = Json.parse(raw);
		}
		catch (e:Dynamic)
		{
			throw '"$name.json" is not a valid character file:\n$e';
		}
		if (data == null || !Reflect.isObject(data) || data.animations == null || !Std.is(data.animations, Array))
			throw '"$name.json" has no "animations" list, so it is not a character file.';
		data = Character.fix(data); // wrong types and empty entries are fixed or dropped
		return new CharDoc(name, data, path);
	}

	public inline function anims():Array<Dynamic>
		return data.animations;

	public function anim(i:Int):Dynamic
		return (i >= 0 && i < anims().length) ? anims()[i] : null;

	public function animIndex(animName:String):Int
	{
		for (i in 0...anims().length)
			if (anims()[i].anim == animName)
				return i;
		return -1;
	}

	// ---------------------------------------------------------------- undo

	public function snapshot():String
		return Json.stringify(data);

	/** Record the current state before a change (call first, then change data). **/
	public function record(label:String):Void
	{
		undoStack.push({label: label, state: snapshot()});
		if (undoStack.length > 150)
			undoStack.shift();
		redoStack = [];
	}

	public function undo():String
	{
		var u = undoStack.pop();
		if (u == null)
			return null;
		redoStack.push({label: u.label, state: snapshot()});
		data = Json.parse(u.state);
		return u.label;
	}

	public function redo():String
	{
		var r = redoStack.pop();
		if (r == null)
			return null;
		undoStack.push({label: r.label, state: snapshot()});
		data = Json.parse(r.state);
		return r.label;
	}

	public function canUndo():Bool
		return undoStack.length > 0;

	public function canRedo():Bool
		return redoStack.length > 0;

	public function isDirty():Bool
		return snapshot() != savedState;

	public function markSaved():Void
		savedState = snapshot();

	// ---------------------------------------------------------------- saving

	/** The character file as text, Psych field order, one animation per line block. **/
	public function toJson():String
	{
		var b = new StringBuf();
		b.add("{\n");
		var fields = [for (f in ORDER) if (Reflect.hasField(data, f)) f];
		for (f in Reflect.fields(data))
			if (fields.indexOf(f) < 0)
				fields.push(f);
		for (i in 0...fields.length)
		{
			var f = fields[i];
			var v:Dynamic = Reflect.field(data, f);
			b.add('\t"' + f + '": ');
			if (f == "animations")
			{
				b.add("[\n");
				var list:Array<Dynamic> = v;
				for (k in 0...list.length)
				{
					b.add("\t\t" + animJson(list[k]));
					b.add(k < list.length - 1 ? ",\n" : "\n");
				}
				b.add("\t]");
			}
			else
				b.add(Json.stringify(v));
			b.add(i < fields.length - 1 ? ",\n" : "\n");
		}
		b.add("}\n");
		return b.toString();
	}

	static function animJson(a:Dynamic):String
	{
		var parts = [
			'"anim": ' + Json.stringify(a.anim),
			'"name": ' + Json.stringify(a.name),
			'"fps": ' + Json.stringify(a.fps),
			'"loop": ' + Json.stringify(a.loop == true),
			'"indices": ' + Json.stringify(a.indices != null ? a.indices : []),
			'"offsets": ' + Json.stringify(a.offsets != null ? a.offsets : [0, 0])
		];
		for (f in Reflect.fields(a))
			if (["anim", "name", "fps", "loop", "indices", "offsets"].indexOf(f) < 0)
				parts.push('"' + f + '": ' + Json.stringify(Reflect.field(a, f)));
		return "{ " + parts.join(", ") + " }";
	}
}
