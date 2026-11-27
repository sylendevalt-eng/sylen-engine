package editors.chart;

/**
	Built-in event and note type names. Names match Psych Engine 1.0 exactly so
	charts move between the two engines without changes. Descriptions are
	Claude Engine's own and show in the editor's Event panel.

	Custom events and note types can be typed in by name; the editor keeps them
	even if Claude Engine does not know what they do yet.
**/
class ChartDefs
{
	public static var NOTE_TYPES:Array<String> = ["", "Alt Animation", "Hey!", "Hurt Note", "GF Sing", "No Animation"];

	public static var NOTE_TYPE_INFO:Map<String, String> = [
		"" => "Normal note.",
		"Alt Animation" => "The singer uses the '-alt' version of the sing animation.",
		"Hey!" => "The singer plays the 'hey' animation when this note is hit.",
		"Hurt Note" => "Don't press it: hitting it hurts. Missing it is safe.",
		"GF Sing" => "Girlfriend sings this note instead.",
		"No Animation" => "Counts as a normal note, but nobody animates."
	];

	/** Short tag drawn on notes that have a type. **/
	public static function noteTypeTag(t:String):String
	{
		return switch (t)
		{
			case "": "";
			case "Alt Animation": "ALT";
			case "Hey!": "HEY";
			case "Hurt Note": "HURT";
			case "GF Sing": "GF";
			case "No Animation": "NO ANIM";
			default: t.length > 6 ? t.substr(0, 6) : t;
		};
	}

	public static var EVENTS:Array<{name:String, info:String, v1:String, v2:String}> = [
		{
			name: "Hey!",
			info: "Characters play their 'hey' pose.",
			v1: "Who: BF, GF, or blank for both",
			v2: "Duration in seconds (blank = 0.6)"
		},
		{
			name: "Set GF Speed",
			info: "How often Girlfriend bops her head.",
			v1: "1 = every beat, 2 = every 2 beats…",
			v2: "(unused)"
		},
		{
			name: "Add Camera Zoom",
			info: "Quick zoom punch on the game and HUD cameras.",
			v1: "Game zoom amount (blank = 0.015)",
			v2: "HUD zoom amount (blank = 0.03)"
		},
		{
			name: "Play Animation",
			info: "Play any animation on a character, then return to idle.",
			v1: "Animation name",
			v2: "Character: Dad, BF or GF"
		},
		{
			name: "Camera Follow Pos",
			info: "Point the camera at a fixed spot. Leave both blank to go back to normal.",
			v1: "X",
			v2: "Y"
		},
		{
			name: "Alt Idle Animation",
			info: "Add a suffix to a character's idle animation (e.g. '-alt').",
			v1: "Character: Dad, BF or GF",
			v2: "Suffix (blank = normal idle)"
		},
		{
			name: "Screen Shake",
			info: "Shake the game and/or HUD camera. Format: duration, intensity.",
			v1: "Game: e.g. 1, 0.05",
			v2: "HUD: e.g. 0.5, 0.02"
		},
		{
			name: "Change Character",
			info: "Swap a character for another one mid-song.",
			v1: "Who: Dad, BF or GF",
			v2: "New character name"
		},
		{
			name: "Change Scroll Speed",
			info: "Multiply the note scroll speed, optionally over time.",
			v1: "Multiplier (1 = chart speed)",
			v2: "Seconds to change (blank = instant)"
		},
		{
			name: "Set Property",
			info: "Advanced: set a game variable by name.",
			v1: "Variable name",
			v2: "New value"
		},
		{
			name: "Play Sound",
			info: "Play a sound from the sounds folder.",
			v1: "Sound file name",
			v2: "Volume 0-1 (blank = 1)"
		},
		{
			name: "Dadbattle Spotlight",
			info: "Stage effect from Psych's Dad Battle stage.",
			v1: "0/1 = off/on, 2 = target Dad, 3 = target BF",
			v2: "(unused)"
		},
		{
			name: "Philly Glow",
			info: "Stage effect from Psych's Week 3 stage.",
			v1: "0 = off, 1 = on, 2 = reset",
			v2: "(unused)"
		},
		{
			name: "Kill Henchmen",
			info: "Stage effect from Psych's Week 4 limo stage.",
			v1: "(unused)",
			v2: "(unused)"
		},
		{
			name: "BG Freaks Expression",
			info: "Stage effect for the Week 6 school stage.",
			v1: "(unused)",
			v2: "(unused)"
		},
		{
			name: "Trigger BG Ghouls",
			info: "Stage effect for the Week 6 evil school stage.",
			v1: "(unused)",
			v2: "(unused)"
		}
	];

	public static function eventNames():Array<String>
		return [for (e in EVENTS) e.name];

	public static function eventInfo(name:String):{name:String, info:String, v1:String, v2:String}
	{
		for (e in EVENTS)
			if (e.name == name)
				return e;
		return {
			name: name,
			info: "Custom event (not built in). It is saved with the chart; a script or another engine decides what it does.",
			v1: "Value 1",
			v2: "Value 2"
		};
	}

	/** Event names that Claude Engine's gameplay currently acts on. Others are kept but do nothing in-game yet. **/
	public static var SUPPORTED_IN_GAME:Array<String> = ["Hey!", "Set GF Speed", "Add Camera Zoom", "Play Animation", "Camera Follow Pos", "Screen Shake", "Change Scroll Speed", "Play Sound"];
}
