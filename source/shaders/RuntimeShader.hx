package shaders;

import flixel.FlxG;
import flixel.system.FlxAssets.FlxShader;
import lime.graphics.opengl.GLProgram;

using StringTools;

/**
	A shader loaded from a file while the game runs: shaders/<name>.frag (the same files as Psych Engine:
	"#pragma header" at the top, then uniforms and main(), using bitmap, openfl_TextureCoordv, flixel_texture2D…).
	Our graphics library is older than Psych's and has no runtime shaders, so this builds one on the game's own
	default shader: its header (varyings, uniforms, flixel_texture2D) + the file's code.
	A shader with a mistake doesn't crash the game: it draws normally and the mistake goes to logs/warnings.log.
	Uniform floats: set(name, value). A uniform called iTime is counted up in seconds by the Shader trigger.
**/
class RuntimeShader extends FlxShader
{
	public var shaderName:String;
	var plainFragment:String;
	var pending:Map<String, Array<Float>> = new Map();
	public var values:Map<String, Float> = new Map();

	public function new(name:String, code:String)
	{
		super();
		shaderName = name;
		var def = glFragmentSource;
		#if sys
		if (Sys.getEnv("CLAUDE_SHADERDUMP") == "1")
			sys.io.File.saveContent("/tmp/shader-default.txt", def + "\n-----VERTEX-----\n" + glVertexSource);
		#end
		plainFragment = def;
		var cut = def.indexOf("void main");
		var header = cut > 0 ? def.substr(0, cut) : "";
		var body = code.replace("#pragma header", "").replace("#pragma body", "");
		// Psych's header also has these; ours may not
		if (header.indexOf("openfl_TextureSize") < 0 && body.indexOf("openfl_TextureSize") >= 0)
			header += "\nuniform vec2 openfl_TextureSize;\n";
		glFragmentSource = header + "\n" + body;
		// Read the new code's uniforms. The library would also try to add each one as a field of this class (only
		// possible for shaders built into the game), so that is switched off and the built-in fields
		// (bitmap, alpha, hasTransform…) are pointed at the new parameters by hand.
		@:privateAccess
		{
			__isGenerated = false;
			__data = new openfl.display.ShaderData(null);
			__initGL();
			__isGenerated = true;
			var fields = Type.getInstanceFields(Type.getClass(this));
			var lists:Array<Array<Dynamic>> = [cast __inputBitmapData, cast __paramBool, cast __paramFloat, cast __paramInt];
			for (list in lists)
				for (prm in list)
					if (fields.indexOf(prm.name) >= 0)
						Reflect.setProperty(this, prm.name, prm);
		}
		// "// default name=value" lines give uniforms a starting value
		for (line in code.split("\n"))
		{
			var l = line.trim();
			if (!l.startsWith("// default "))
				continue;
			for (part in l.substr(11).split(" "))
			{
				var kv = part.split("=");
				if (kv.length == 2)
				{
					var nums = [for (n in kv[1].split(",")) Std.parseFloat(n)].filter(function(f) return !Math.isNaN(f));
					if (nums.length > 0)
						set(kv[0], nums);
				}
			}
		}
	}

	/** Load shaders/<name>.frag (mods first). null when there's no such file. **/
	public static function load(name:String):RuntimeShader
	{
		var code = Paths.getText("shaders/" + name + ".frag");
		if (code == null)
		{
			trace('Shader "$name": shaders/$name.frag not found');
			return null;
		}
		try
		{
			return new RuntimeShader(name, code);
		}
		catch (e:Dynamic)
		{
			trace('Shader "$name" could not be made: $e');
			return null;
		}
	}

	/** Names of the shader files you can use (mods and the game). **/
	public static function list():Array<String>
		return [for (f in editors.AssetPicker.AssetLists.files("shaders", ".frag")) f.name];

	/** Set a float (or vec2 / vec3 / vec4 with more numbers) uniform. Unknown names are ignored. **/
	public function set(name:String, v:Array<Float>):Void
	{
		if (v.length == 1)
			values.set(name, v[0]);
		var p:Dynamic = Reflect.field(data, name);
		if (p == null)
		{
			pending.set(name, v);
			return;
		}
		p.value = v;
	}

	public function setFloat(name:String, v:Float):Void
		set(name, [v]);

	public function has(name:String):Bool
		return Reflect.field(data, name) != null;

	override function __createGLProgram(vertexSource:String, fragmentSource:String):GLProgram
	{
		try
		{
			return super.__createGLProgram(vertexSource, fragmentSource);
		}
		catch (e:Dynamic)
		{
			ModNotices.problem('Shader "$shaderName" has a mistake and was turned off');
			// draw normally instead
			var prefix = fragmentSource.substr(0, fragmentSource.indexOf(glFragmentSource));
			return super.__createGLProgram(vertexSource, prefix + plainFragment);
		}
	}
}
