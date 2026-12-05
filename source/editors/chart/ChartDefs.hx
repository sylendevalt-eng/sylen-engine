package editors.chart;

/**
	Built-in event and note type names. Names match Psych Engine 1.0 exactly so
	charts move between the two engines without changes. Descriptions are
	SylenEngine's own and show in the editor's Event panel.

	Custom events and note types can be typed in by name; the editor keeps them
	even if SylenEngine does not know what they do yet.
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
			info: "Play any animation on one or more characters. \", seconds\" after the name = back to idle after that long.",
			v1: "Animation name (, seconds)",
			v2: "Characters: Dad, BF, GF or extra names, comma-separated"
		},
		{
			name: "Camera Follow Pos",
			info: "Point the camera at a fixed spot. Leave both blank to go back to normal.",
			v1: "X",
			v2: "Y"
		},
		{
			name: "Character Camera",
			info: "Points the camera at Boyfriend, the opponent, Girlfriend, an extra character or a spot (point: x / y are the spot), with this trigger's own move time, curve, zoom and offset. Added for you at every turn change.",
			v1: "BF, Dad, GF, an extra character's name, or point",
			v2: "time=0.5 ease=smooth zoom=0.9 x=20 y=-10 (blank = original camera)"
		},
		{
			name: "Position Swap",
			info: "Boyfriend and the opponent change places and/or the note lanes change sides (you still play Boyfriend's notes). A second swap puts everything back.",
			v1: "both, characters or notes",
			v2: "time=1 ease=smooth (noturn = don't turn around, to=swap / to=back)"
		},
		{
			name: "Stage Effect",
			info: "Dave & Bambi effects on a group (default: the whole stage): glitch wave (the wavy 3D background), pulse (colour scramble) or distort outline. Fades in, can last a while and fade out. Strength 0 = off.",
			v1: "Who: e.g. stage, sky or bf",
			v2: "type=glitch amount=0.1 speed=2 frequency=6 time=1 for=0 out=1"
		},
		{
			name: "Countdown",
			info: "Plays the 3-2-1-Go countdown from here (one step per beat) over the song, with the stage's pictures. The song keeps playing.",
			v1: "(not used)",
			v2: "nosound = pictures only"
		},
		{
			name: "Move Group",
			info: "Trigger: move a group by X/Y pixels over time. Moves add up; \"back to start\" returns it. Who: group numbers or names (bf, dad, gf, stage, camera, hud, strums, playerStrums, opponentStrums, opponent arrow 1, boyfriend arrow 1, flash, bars, a stage object's or extra character's name), comma-separated.",
			v1: "Who: e.g. 1, 2 or bf",
			v2: "x=100 y=0 time=1 ease=smooth"
		},
		{
			name: "Rotate Group",
			info: "Trigger: turn a group by some degrees over time (adds up).",
			v1: "Who: e.g. 1 or dad",
			v2: "angle=90 time=1 ease=smooth"
		},
		{
			name: "Scale Group",
			info: "Trigger: resize a group to a size (1 = its normal size) over time. Bump = jump to the size and ease back. Repeat every N beats keeps bumping (on camera and hud this is the beat zoom; every=0 stops it). The camera group zooms on top of its normal zoom.",
			v1: "Who: e.g. 1, stage, camera or hud",
			v2: "scale=1.5 time=1 ease=smooth (bump every=4)"
		},
		{
			name: "Fade Group",
			info: "Trigger: change how see-through a group is (1 = solid, 0 = invisible, toggle = the other one) over time. Time 0 = at once. Fully invisible things aren't drawn at all.",
			v1: "Who: e.g. 3 or hud",
			v2: "alpha=0.5 time=1 ease=linear"
		},
		{
			name: "Colour Group",
			info: "Trigger: tint a group a colour over time. FFFFFF = normal colours. Bump = flash to the colour and fade back; repeat every N beats keeps doing it (every=0 stops).",
			v1: "Who: e.g. stage",
			v2: "color=FF0000 time=1 ease=smooth (bump every=4)"
		},
		{
			name: "Follow Group",
			info: "Trigger: make a group copy another group's movement (x/y = how much, 1 = all of it) for some seconds. time=0 = until 'stop'.",
			v1: "Who follows: e.g. 2",
			v2: "target=bf x=1 y=1 time=5 (or: stop)"
		},
		{
			name: "Screen Flash",
			info: "A colour or a picture over the screen that fades in, holds and fades out. Three layers (each its own flash, group flash / flash1-3). Place it behind the stage, behind the characters, in front of them (behind the HUD) or in front of everything.",
			v1: "Layer 1-3",
			v2: "color=FFFFFF alpha=1 in=0 hold=0 out=0.5 place=top blend=normal (image= fit= until move)"
		},
		{
			name: "Cinematic Bars",
			info: "Black (or coloured / picture) bars slide in at the top and bottom, behind the HUD. The arrows can slide in with them and the HUD can hide. Works before the song (pre-song lane).",
			v1: "in or out",
			v2: "size=12 time=1 ease=smooth side=both color=000000 (tilt= arrows hidehud image=)"
		},
		{
			name: "Character Float",
			info: "A character floats up and down (Dave & Bambi style), with an optional ghost trail. The camera keeps aiming at where the character stands unless \"camera follows\" is ticked.",
			v1: "Who: BF, Dad, GF or an extra character's name",
			v2: "amount=20 speed=1 (trail traillength=4 trailalpha=0.4 camfollow off)"
		},
		{
			name: "Health Drain",
			info: "Each opponent note takes some of your health (and/or some every second). It can be allowed to kill you. Off stops it.",
			v1: "on or off",
			v2: "note=1.5 second=0 (kill)"
		},
		{
			name: "Window",
			info: "Shake the game window or change its title (Windows; not in fullscreen or low-end mode). Reset = the normal title.",
			v1: "shake, title or reset",
			v2: "amount=10 time=0.5 / text=My_title"
		},
		{
			name: "Subtitles",
			info: "Text on the screen for some seconds (lyrics, captions). | starts a new line.",
			v1: "The text",
			v2: "time=3 size=28 color=FFFFFF pos=bottom"
		},
		{
			name: "Add Character",
			info: "Bring in another character (up to 30): beside its side's main character or on one of the stage's extra spots. It sings along with its side, or only notes marked for it (note type \"Sing: name\"). Its icon shows next to the side's icon.",
			v1: "Character file",
			v2: "id=name side=opponent spot= x=0 y=0 sing=along"
		},
		{
			name: "Remove Character",
			info: "Take away a character added with Add Character (blank = all of them).",
			v1: "Its name (id)",
			v2: "(unused)"
		},
		{
			name: "Shader",
			info: "Put a shader (a picture effect: shaders/name.frag, the same files as Psych Engine) on a group: camera, hud, bf, dad, a stage object… Set its numbers (name=value), eased over time. Ready-made: wave, chromatic, greyscale, invert, glitch, vhs, pixelate, vignette. Off in low-end mode.",
			v1: "Who: e.g. camera, hud, bf",
			v2: "shader=wave uAmount=0.02 (time=1 ease=smooth / off)"
		},
		{
			name: "Change Key Amount",
			info: "From here on, the arrows change to a different number of lanes (both sides, or each its own). The old arrows fade while the new ones slide in; the grid's lanes change from this point. Give the player a moment without notes around it.",
			v1: "Keys for both sides (1-9)",
			v2: "opponent=N player=N time=0.4"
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

	/** Psych Engine's own events: kept as they are, shown in a folded "Psych events" list. **/
	public static var PSYCH:Array<String> = [
		"Hey!", "Set GF Speed", "Add Camera Zoom", "Play Animation", "Camera Follow Pos", "Alt Idle Animation", "Screen Shake", "Change Character",
		"Change Scroll Speed", "Set Property", "Play Sound", "Dadbattle Spotlight", "Philly Glow", "Kill Henchmen", "BG Freaks Expression",
		"Trigger BG Ghouls"
	];

	/** Psych stage events only make sense on their own stage. **/
	public static var STAGE_ONLY:Map<String, Array<String>> = [
		"Dadbattle Spotlight" => ["stage"], "Philly Glow" => ["philly"], "Kill Henchmen" => ["limo"], "BG Freaks Expression" => ["school"],
		"Trigger BG Ghouls" => ["schoolEvil"]
	];

	public static inline var PSYCH_ENTRY:String = "Psych events…";

	/** SylenEngine's events (the main list). **/
	public static function mainEventNames():Array<String>
		return [for (e in EVENTS) if (PSYCH.indexOf(e.name) < 0) e.name];

	/** Psych events that fit this stage. **/
	public static function psychEventNames(stage:String):Array<String>
		return [for (n in PSYCH) if (!STAGE_ONLY.exists(n) || STAGE_ONLY.get(n).indexOf(stage) >= 0) n];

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

	/** Event names that SylenEngine's gameplay currently acts on. Others are kept but do nothing in-game yet. **/
	public static var SUPPORTED_IN_GAME:Array<String> = ["Hey!", "Set GF Speed", "Add Camera Zoom", "Play Animation", "Camera Follow Pos", "Screen Shake", "Change Scroll Speed", "Play Sound", "Camera Settings", "Character Camera", "Beat Zoom", "Position Swap", "Stage Effect", "Countdown", "Move Group", "Rotate Group",
		"Scale Group", "Fade Group", "Colour Group", "Follow Group", "Screen Flash", "Cinematic Bars", "Character Float", "Health Drain", "Window", "Subtitles",
		"Add Character", "Remove Character", "Change Key Amount", "Shader"];
}
