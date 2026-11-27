package;

import lime.utils.Assets;

using StringTools;

class CoolUtil
{
	public static inline var ENGINE_NAME:String = "Claude Engine";
	public static inline var ENGINE_VERSION:String = "0.1";

	public static function coolTextFile(path:String):Array<String>
	{
		// path can be a key ("data/x.txt") or a full "assets/..." path; mods can replace it
		var raw = Paths.getText(path);
		if (raw == null)
		{
			trace('Missing text file: ' + path);
			return [];
		}
		var daList:Array<String> = raw.trim().split('\n');

		for (i in 0...daList.length)
		{
			daList[i] = daList[i].trim();
		}

		return daList;
	}

	public static function numberArray(max:Int, ?min = 0):Array<Int>
	{
		var dumbArray:Array<Int> = [];
		for (i in min...max)
		{
			dumbArray.push(i);
		}
		return dumbArray;
	}
}
