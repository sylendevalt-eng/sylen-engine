package editors.chart;

import chart.CameraSettings.CameraSide;
import chart.ChartData.ChartEvent;
import editors.ui.UI;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;

using StringTools;

/**
	One setting in an event's menu.

	slot = where the value lives in the event:
	- "v1" / "v2"         the whole Value 1 / Value 2
	- "v1@0", "v2@1"      one part of a comma list ("1, 0.05")
	- "v2:time"           one key of "key=value" settings ("x=10 time=1 ease=smooth")
	- "v2!stop"           a bare word that is either there or not (checkbox)

	kind = "text", "num" (always has a value), "opt" (number that can be left on default),
	"choice", "check", "color", "char", "sound", "stage", "anim", "who"
	(the last five are text boxes that get a searchable list button).

	options for "choice": "Shown name=value" or just "value".
	when: only show this field when another slot has a value, e.g. "v1=zoom|move".
**/
typedef EventField =
{
	label:String,
	slot:String,
	kind:String,
	?options:Array<String>,
	?def:Float,
	?step:Float,
	?min:Float,
	?max:Float,
	?decimals:Int,
	?tip:String,
	?when:String
}

class EventForms
{
	static var TRIGGER_EASES = ["smooth", "linear", "snappy", "instant"];
	static var WHO_TIP = "Who: group numbers or names (bf, dad, gf, stage, camera, hud, strums, playerStrums, opponentStrums, opponent arrow 1, boyfriend arrow 1, flash, bars, extras, a stage object's or an added character's name). Several = comma-separated.";

	static function time(?def:Float = 0):EventField
		return {label: "Time (s)", slot: "v2:time", kind: "num", def: def, step: 0.1, min: 0, max: 60, decimals: 2, tip: "Seconds the change takes. 0 = instant."};

	static function ease():EventField
		return {label: "Curve", slot: "v2:ease", kind: "choice", options: TRIGGER_EASES, tip: "How the change speeds up and slows down."};

	static function who(?label:String = "Who"):EventField
		return {label: label, slot: "v1", kind: "who", tip: WHO_TIP};

	static function camFields():Array<EventField>
		return [
			{label: "Move time (s)", slot: "v2:time", kind: "opt", def: 1, step: 0.1, min: 0, max: 30, decimals: 2, tip: "Seconds the camera takes to get there. Off = the original gradual follow."},
			{label: "Curve", slot: "v2:ease", kind: "choice", options: ["Original=default", "linear", "smooth", "snappy", "instant"], tip: "The movement curve. Original = the base game's follow."},
			{label: "Zoom", slot: "v2:zoom", kind: "opt", def: 0.9, step: 0.05, min: 0.1, max: 5, decimals: 2, tip: "Camera zoom while this character has the camera. Off = the stage's zoom."},
			{label: "Offset X", slot: "v2:x", kind: "num", def: 0, step: 10, min: -5000, max: 5000, decimals: 0, tip: "Pixels added to the camera position (right is +)."},
			{label: "Offset Y", slot: "v2:y", kind: "num", def: 0, step: 10, min: -5000, max: 5000, decimals: 0, tip: "Pixels added to the camera position (down is +)."}
		];

	static var CHARS = ["Dad", "BF", "GF"];

	public static var FORMS:Map<String, Array<EventField>> = [
		"Character Camera" => [{label: "Look at", slot: "v1", kind: "choice", options: ["Boyfriend=BF", "Opponent=Dad", "Girlfriend=GF", "A spot (x / y)=point"], tip: "Who the camera looks at (an extra character: type its name with Custom). A spot: the offsets below are the spot itself. Girlfriend triggers are only added by you (the automatic ones follow who sings)."}].concat(camFields()),
		"Camera Settings" => [{label: "Character", slot: "v1", kind: "choice", options: ["Boyfriend=BF", "Opponent=Dad"]}].concat(camFields()),
		"Position Swap" => [
			{label: "What swaps", slot: "v1", kind: "choice", options: ["Characters and notes=both", "Characters only=characters", "Notes only=notes"],
				tip: "Characters: Boyfriend and the opponent change places. Notes: the two note lanes (and the health bar) change sides; you still play Boyfriend's notes."},
			{label: "Swap", slot: "v2:to", kind: "choice", options: ["Swap, or swap back=default", "To swapped=swap", "Back to normal=back"],
				tip: "Swap, or swap back = each one switches (a second trigger puts everything back). The others always end up in that state."},
			{label: "Time (s)", slot: "v2:time", kind: "num", def: 1, step: 0.1, min: 0, max: 60, decimals: 2, tip: "Seconds the swap takes. 0 = instant."},
			ease(),
			{label: "Keep facing the same way", slot: "v2!noturn", kind: "check", when: "v1=both|characters|",
				tip: "Ticked: they don't turn around. Unticked (normal): they turn to face each other halfway through the swap."}
		],
		"Stage Effect" => [
			who("On"),
			{label: "Effect", slot: "v2:type", kind: "choice", options: ["Glitch wave=glitch", "Pulse (colour scramble)=pulse", "Distort outline=distort"],
				tip: "Dave & Bambi effects. Glitch wave = the wavy 3D background; Pulse = colours scramble; Distort outline = glitchy dark outline."},
			{label: "Strength", slot: "v2:amount", kind: "num", def: 0.1, step: 0.05, min: 0, max: 5, decimals: 3, tip: "0 = off. D&B backgrounds use 0.1 for the glitch wave."},
			{label: "Speed", slot: "v2:speed", kind: "opt", def: 2, step: 0.5, min: 0, max: 50, decimals: 2, tip: "How fast the waves move. Off = keep the current speed."},
			{label: "Frequency", slot: "v2:frequency", kind: "opt", def: 2, step: 0.5, min: 0, max: 100, decimals: 2, tip: "How many waves. D&B stages use 2, 6 or 9. Off = keep the current one."},
			{label: "Reverse direction", slot: "v2!reverse", kind: "check", tip: "The waves run the other way (needs a speed)."},
			{label: "Fade in (s)", slot: "v2:time", kind: "num", def: 0, step: 0.1, min: 0, max: 60, decimals: 2, tip: "Seconds to reach this strength. 0 = at once."},
			ease(),
			{label: "Lasts (s)", slot: "v2:for", kind: "num", def: 0, step: 0.5, min: 0, max: 600, decimals: 2, tip: "0 = stays until changed. Otherwise it fades back off after this many seconds."},
			{label: "Fade out (s)", slot: "v2:out", kind: "num", def: 1, step: 0.1, min: 0, max: 60, decimals: 2, tip: "How long fading back off takes (with Lasts)."}
		],
		"Countdown" => [
			{label: "No sound", slot: "v2!nosound", kind: "check", tip: "Ticked: only the Ready / Set / Go pictures, no voice."}
		],
		"Beat Zoom" => [
			{label: "Beat zoom", slot: "v1", kind: "choice", options: ["On=on", "Off=off", "Original (reset)=default"], tip: "Turn the zoom-on-the-beat on or off from here on. Original = back to the base game's beat zoom."},
			{label: "Game zoom", slot: "v2:game", kind: "opt", def: 0.015, step: 0.005, min: 0, max: 1, decimals: 3, tip: "How far the game camera zooms in on each beat (0 = this camera doesn't zoom).", when: "v1=on"},
			{label: "HUD zoom", slot: "v2:hud", kind: "opt", def: 0.03, step: 0.005, min: 0, max: 1, decimals: 3, tip: "How far the HUD (notes, health bar) zooms in on each beat.", when: "v1=on"},
			{label: "Every N beats", slot: "v2:every", kind: "opt", def: 4, step: 1, min: 1, max: 64, decimals: 0, tip: "Zoom every this many beats (4 = once a bar, like the original).", when: "v1=on"},
			{label: "Return speed", slot: "v2:speed", kind: "opt", def: 1, step: 0.1, min: 0.05, max: 10, decimals: 2, tip: "How fast the zoom eases back. 1 = original, 2 = twice as fast (snappier).", when: "v1=on"}
		],
		"Hey!" => [
			{label: "Who", slot: "v1", kind: "choice", options: ["Both=", "Boyfriend=BF", "Girlfriend=GF"]},
			{label: "Duration (s)", slot: "v2", kind: "opt", def: 0.6, step: 0.1, min: 0, max: 10, decimals: 2}
		],
		"Set GF Speed" => [{label: "Bop every", slot: "v1", kind: "num", def: 1, step: 1, min: 1, max: 16, decimals: 0, tip: "1 = every beat, 2 = every 2 beats…"}],
		"Add Camera Zoom" => [
			{label: "Game zoom", slot: "v1", kind: "opt", def: 0.015, step: 0.005, min: 0, max: 1, decimals: 3},
			{label: "HUD zoom", slot: "v2", kind: "opt", def: 0.03, step: 0.005, min: 0, max: 1, decimals: 3}
		],
		"Play Animation" => [
			{label: "Animation", slot: "v1@0", kind: "anim", tip: "The animation's name in the character's file."},
			{label: "Back to idle after (s)", slot: "v1@1", kind: "opt", def: 1, step: 0.1, min: 0, max: 60, decimals: 2, tip: "Off = it plays to its end (Psych's way)."},
			{label: "Characters", slot: "v2", kind: "who", tip: "Dad, BF, GF or extra characters' names, comma-separated."}
		],
		"Camera Follow Pos" => [
			{label: "X", slot: "v1", kind: "opt", def: 0, step: 10, min: -99999, max: 99999, decimals: 0, tip: "Turn both X and Y off to go back to normal following."},
			{label: "Y", slot: "v2", kind: "opt", def: 0, step: 10, min: -99999, max: 99999, decimals: 0}
		],
		"Move Group" => [
			who(),
			{label: "Back to start", slot: "v2!reset", kind: "check", tip: "Move back to where it started (ignores X / Y)."},
			{label: "Move X", slot: "v2:x", kind: "num", def: 0, step: 10, min: -99999, max: 99999, decimals: 0},
			{label: "Move Y", slot: "v2:y", kind: "num", def: 0, step: 10, min: -99999, max: 99999, decimals: 0},
			time(),
			ease()
		],
		"Rotate Group" => [who(), {label: "Turn (degrees)", slot: "v2:angle", kind: "num", def: 0, step: 15, min: -9999, max: 9999, decimals: 0}, time(), ease()],
		"Scale Group" => [
			who(),
			{label: "Size", slot: "v2:scale", kind: "num", def: 1, step: 0.05, min: 0, max: 20, decimals: 3, tip: "1 = normal size. On the camera: 1.1 = 10% closer."},
			{label: "Bump (and back)", slot: "v2!bump", kind: "check", tip: "Jump to the size at once, then ease back (Time = how long going back takes)."},
			{label: "Repeat every N beats", slot: "v2:every", kind: "opt", def: 4, step: 1, min: 0, max: 64, decimals: 2, tip: "Keep bumping every this many beats. 0 = stop repeating. On camera and hud this is the beat zoom."},
			{label: "Time (s)", slot: "v2:time", kind: "opt", def: 0.3, step: 0.05, min: 0, max: 60, decimals: 2, tip: "Seconds the change takes (bumps: going back). Off on a bump = 3/4 of a beat."},
			ease()
		],
		"Fade Group" => [
			who(),
			{label: "Opacity", slot: "v2:alpha", kind: "choice", options: ["Solid=1", "Mostly solid=0.75", "Half=0.5", "Faint=0.25", "Invisible=0", "Toggle=toggle"], tip: "1 = solid, 0 = invisible (not drawn at all), toggle = the opposite of now."},
			time(),
			ease()
		],
		"Colour Group" => [
			who(),
			{label: "Colour", slot: "v2:color", kind: "color", tip: "Hex colour, e.g. FF0000. FFFFFF = normal colours."},
			{label: "Bump (and back)", slot: "v2!bump", kind: "check", tip: "Flash to the colour, then fade back (Time = the fade back)."},
			{label: "Repeat every N beats", slot: "v2:every", kind: "opt", def: 4, step: 1, min: 0, max: 64, decimals: 2, tip: "Keep doing it every this many beats. 0 = stop."},
			time(),
			ease()
		],
		"Screen Flash" => [
			{label: "Layer", slot: "v1", kind: "choice", options: ["1=1", "2=2", "3=3"], tip: "Each layer is its own flash (group flash1-3); a new flash on a layer replaces that layer's last one."},
			{label: "Colour", slot: "v2:color", kind: "color", tip: "The flash colour (when there's no picture)."},
			{label: "Picture", slot: "v2:image", kind: "text", tip: "A picture in images/ instead of a colour (blank = colour)."},
			{label: "Picture fit", slot: "v2:fit", kind: "choice", options: ["Stretched=stretch", "Fit, centred=fit"]},
			{label: "Peak opacity", slot: "v2:alpha", kind: "num", def: 1, step: 0.1, min: 0, max: 1, decimals: 2},
			{label: "Fade in (s)", slot: "v2:in", kind: "num", def: 0, step: 0.05, min: 0, max: 30, decimals: 2},
			{label: "Hold (s)", slot: "v2:hold", kind: "num", def: 0, step: 0.05, min: 0, max: 60, decimals: 2},
			{label: "Until the next flash", slot: "v2!until", kind: "check", tip: "Stays on until another flash on this layer."},
			{label: "Fade out (s)", slot: "v2:out", kind: "num", def: 0.5, step: 0.05, min: 0, max: 30, decimals: 2},
			ease(),
			{label: "Place", slot: "v2:place", kind: "choice", options: ["In front of everything=top", "In front of characters, behind HUD=hud", "Behind the characters=chars", "Behind the whole stage=stage"]},
			{label: "Blend", slot: "v2:blend", kind: "choice", options: ["Normal=normal", "Add (glow)=add", "Multiply (darken)=multiply"]},
			{label: "Only move this layer", slot: "v2!move", kind: "check", tip: "Don't flash: just move the layer to the Place above (mid-song)."}
		],
		"Cinematic Bars" => [
			{label: "Bars", slot: "v1", kind: "choice", options: ["Slide in=in", "Slide out=out"]},
			{label: "Size (% each)", slot: "v2:size", kind: "num", def: 12, step: 1, min: 0, max: 50, decimals: 0, tip: "How much of the screen height each bar covers."},
			time(1),
			ease(),
			{label: "Which", slot: "v2:side", kind: "choice", options: ["Top and bottom=both", "Top only=top", "Bottom only=bottom"]},
			{label: "Colour", slot: "v2:color", kind: "color"},
			{label: "Picture", slot: "v2:image", kind: "text", tip: "A picture in images/ instead of a colour (blank = colour)."},
			{label: "Tilt (degrees)", slot: "v2:tilt", kind: "num", def: 0, step: 1, min: -45, max: 45, decimals: 0},
			{label: "Arrows slide in too", slot: "v2!arrows", kind: "check", tip: "The arrows move away from the bars so they aren't covered."},
			{label: "Hide the HUD", slot: "v2!hidehud", kind: "check", tip: "Health bar, icons and score fade while the bars are in."}
		],
		"Character Float" => [
			{label: "Who", slot: "v1", kind: "who", tip: "BF, Dad, GF or an extra character's name; several = comma-separated."},
			{label: "Stop floating", slot: "v2!off", kind: "check"},
			{label: "How far (px)", slot: "v2:amount", kind: "num", def: 20, step: 5, min: 0, max: 500, decimals: 0},
			{label: "Speed", slot: "v2:speed", kind: "num", def: 1, step: 0.1, min: 0.05, max: 10, decimals: 2},
			{label: "Ghost trail", slot: "v2!trail", kind: "check", tip: "Faded copies follow it (off in low-end mode)."},
			{label: "Trail length", slot: "v2:traillength", kind: "num", def: 4, step: 1, min: 1, max: 10, decimals: 0},
			{label: "Trail opacity", slot: "v2:trailalpha", kind: "num", def: 0.4, step: 0.05, min: 0, max: 1, decimals: 2},
			{label: "Camera follows the float", slot: "v2!camfollow", kind: "check", tip: "Off (normal): the camera keeps aiming at where the character stands."}
		],
		"Health Drain" => [
			{label: "Drain", slot: "v1", kind: "choice", options: ["On=on", "Off=off"]},
			{label: "Per opponent note (%)", slot: "v2:note", kind: "num", def: 1.5, step: 0.5, min: 0, max: 100, decimals: 2, tip: "How much of the whole bar each opponent note takes."},
			{label: "Per second (%)", slot: "v2:second", kind: "num", def: 0, step: 0.5, min: 0, max: 100, decimals: 2},
			{label: "Can kill you", slot: "v2!kill", kind: "check", tip: "Off: it never takes your last bit of health."}
		],
		"Window" => [
			{label: "Action", slot: "v1", kind: "choice", options: ["Shake=shake", "Change title=title", "Normal title=reset"]},
			{label: "Shake (px)", slot: "v2:amount", kind: "num", def: 10, step: 1, min: 0, max: 200, decimals: 0, when: "v1=shake|"},
			{label: "For (s)", slot: "v2:time", kind: "num", def: 0.5, step: 0.1, min: 0, max: 30, decimals: 2, when: "v1=shake|"},
			{label: "Title (_ = space)", slot: "v2:text", kind: "text", when: "v1=title"}
		],
		"Subtitles" => [
			{label: "Text (| = new line)", slot: "v1", kind: "text"},
			{label: "For (s)", slot: "v2:time", kind: "num", def: 3, step: 0.5, min: 0.1, max: 120, decimals: 2},
			{label: "Size", slot: "v2:size", kind: "num", def: 28, step: 2, min: 8, max: 96, decimals: 0},
			{label: "Colour", slot: "v2:color", kind: "color"},
			{label: "Where", slot: "v2:pos", kind: "choice", options: ["Bottom=bottom", "Middle=middle", "Top=top"]}
		],
		"Add Character" => [
			{label: "Character", slot: "v1", kind: "char"},
			{label: "Name (id)", slot: "v2:id", kind: "text", tip: "A name for it: used by triggers (as a group), Remove Character, Character Camera and its note type \"Sing: name\"."},
			{label: "Side", slot: "v2:side", kind: "choice", options: ["Opponent=opponent", "Player=player", "With Girlfriend=gf"]},
			{label: "Stage spot", slot: "v2:spot", kind: "text", tip: "One of the stage's extra spots (Stage editor). Blank = beside the side's main character."},
			{label: "Nudge X", slot: "v2:x", kind: "num", def: 0, step: 10, min: -5000, max: 5000, decimals: 0},
			{label: "Nudge Y", slot: "v2:y", kind: "num", def: 0, step: 10, min: -5000, max: 5000, decimals: 0},
			{label: "Sings", slot: "v2:sing", kind: "choice", options: ["Along with its side=along", "Only notes marked for it=marked"], tip: "Marked: notes with the note type \"Sing: name\"."}
		],
		"Remove Character" => [{label: "Name (id)", slot: "v1", kind: "text", tip: "Blank = every added character."}],
		"Shader" => [
			who(),
			{label: "Shader", slot: "v2:shader", kind: "text", tip: "A file in shaders/ without .frag: wave, chromatic, greyscale, invert, glitch, vhs, pixelate, vignette, or your own (Psych Engine shaders work). Blank = only change the numbers of the shader it has."},
			{label: "Turn it off", slot: "v2!off", kind: "check", tip: "Take the shader off these groups."},
			{label: "Amount (uAmount)", slot: "v2:uAmount", kind: "opt", def: 1, step: 0.05, min: -100, max: 100, decimals: 3, tip: "Most ready-made shaders use uAmount. Other numbers: type name=value in the text below."},
			{label: "Ease numbers over (s)", slot: "v2:time", kind: "opt", def: 1, step: 0.1, min: 0, max: 60, decimals: 2, tip: "Change the numbers smoothly over this time (off = at once)."},
			ease()
		],
		"Change Key Amount" => [
			{label: "Keys (both sides)", slot: "v1", kind: "opt", def: 4, step: 1, min: 1, max: 9, decimals: 0, tip: "Off = set each side below instead."},
			{label: "Opponent keys", slot: "v2:opponent", kind: "opt", def: 4, step: 1, min: 1, max: 9, decimals: 0, tip: "Only the opponent's side (off = as above / unchanged)."},
			{label: "Player keys", slot: "v2:player", kind: "opt", def: 4, step: 1, min: 1, max: 9, decimals: 0, tip: "Only your side (off = as above / unchanged)."},
			{label: "Change time (s)", slot: "v2:time", kind: "opt", def: 0.4, step: 0.1, min: 0, max: 5, decimals: 2, tip: "How long the old arrows take to fade and the new ones to slide in."}
		],
		"Follow Group" => [
			who("Who follows"),
			{label: "Stop following", slot: "v2!stop", kind: "check", tip: "Tick to make these groups stop following."},
			{label: "Follow who", slot: "v2:target", kind: "who", tip: WHO_TIP},
			{label: "Amount X", slot: "v2:x", kind: "num", def: 1, step: 0.1, min: -10, max: 10, decimals: 2, tip: "1 = copy all of the movement."},
			{label: "Amount Y", slot: "v2:y", kind: "num", def: 1, step: 0.1, min: -10, max: 10, decimals: 2},
			{label: "For (s)", slot: "v2:time", kind: "num", def: 0, step: 1, min: 0, max: 600, decimals: 1, tip: "0 = until stopped."}
		],
		"Camera Trigger (old)" => [
			{label: "Action", slot: "v1", kind: "choice", options: ["Zoom=zoom", "Move=move", "Shake=shake", "Flash=flash", "Reset=reset"], tip: "Reset = back to normal character following and zoom."},
			{label: "Zoom", slot: "v2:zoom", kind: "num", def: 1, step: 0.05, min: 0.1, max: 5, decimals: 2, when: "v1=zoom"},
			{label: "Camera X", slot: "v2:x", kind: "num", def: 0, step: 10, min: -99999, max: 99999, decimals: 0, when: "v1=move"},
			{label: "Camera Y", slot: "v2:y", kind: "num", def: 0, step: 10, min: -99999, max: 99999, decimals: 0, when: "v1=move"},
			{label: "Shake amount", slot: "v2:shake", kind: "num", def: 0.02, step: 0.005, min: 0, max: 1, decimals: 3, when: "v1=shake"},
			{label: "Colour", slot: "v2:color", kind: "color", when: "v1=flash"},
			{label: "Time (s)", slot: "v2:time", kind: "num", def: 0, step: 0.1, min: 0, max: 60, decimals: 2, when: "v1=zoom|move|shake|flash",
				tip: "Seconds it takes (shake/flash: how long it lasts)."},
			{label: "Curve", slot: "v2:ease", kind: "choice", options: TRIGGER_EASES, when: "v1=zoom|move"}
		],
		"Alt Idle Animation" => [
			{label: "Character", slot: "v1", kind: "choice", options: CHARS},
			{label: "Suffix", slot: "v2", kind: "text", tip: "e.g. -alt. Blank = normal idle."}
		],
		"Screen Shake" => [
			{label: "Game: seconds", slot: "v1@0", kind: "opt", def: 0.5, step: 0.1, min: 0, max: 30, decimals: 2},
			{label: "Game: strength", slot: "v1@1", kind: "opt", def: 0.02, step: 0.005, min: 0, max: 1, decimals: 3},
			{label: "HUD: seconds", slot: "v2@0", kind: "opt", def: 0.5, step: 0.1, min: 0, max: 30, decimals: 2},
			{label: "HUD: strength", slot: "v2@1", kind: "opt", def: 0.02, step: 0.005, min: 0, max: 1, decimals: 3}
		],
		"Change Character" => [
			{label: "Who", slot: "v1", kind: "choice", options: CHARS},
			{label: "New character", slot: "v2", kind: "char"}
		],
		"Change Scroll Speed" => [
			{label: "Multiplier", slot: "v1", kind: "num", def: 1, step: 0.1, min: 0.05, max: 20, decimals: 2, tip: "1 = the chart's speed."},
			{label: "Over (s)", slot: "v2", kind: "opt", def: 1, step: 0.1, min: 0, max: 60, decimals: 2, tip: "Off = instant."}
		],
		"Set Property" => [{label: "Variable", slot: "v1", kind: "text"}, {label: "Value", slot: "v2", kind: "text"}],
		"Play Sound" => [
			{label: "Sound", slot: "v1", kind: "sound"},
			{label: "Volume", slot: "v2", kind: "opt", def: 1, step: 0.1, min: 0, max: 1, decimals: 2}
		],
		"Dadbattle Spotlight" => [{label: "Spotlight", slot: "v1", kind: "choice", options: ["Off=0", "On=1", "On Dad=2", "On BF=3"]}],
		"Philly Glow" => [{label: "Glow", slot: "v1", kind: "choice", options: ["Off=0", "On=1", "Reset=2"]}],
		"Kill Henchmen" => [],
		"BG Freaks Expression" => [],
		"Trigger BG Ghouls" => []
	];

	public static function formFor(name:String):Array<EventField>
		return FORMS.get(name);

	// ------------------------------------------------------------------
	// Reading and writing a slot
	// ------------------------------------------------------------------

	static function raw(ev:ChartEvent, which:String):String
	{
		var v = which == "v1" ? ev.value1 : ev.value2;
		return v == null ? "" : v;
	}

	static function setRaw(ev:ChartEvent, which:String, v:String):Void
	{
		if (which == "v1")
			ev.value1 = v;
		else
			ev.value2 = v;
	}

	static function tokens(s:String):Array<String>
		return [for (t in ~/[\s;]+/g.split(s.trim())) if (t != "") t];

	/** The slot's current text, or null when it isn't set. **/
	public static function read(ev:ChartEvent, slot:String):String
	{
		var which = slot.substr(0, 2);
		var r = raw(ev, which);
		if (slot.length == 2)
			return r.trim() == "" ? null : r;
		var mark = slot.charAt(2), key = slot.substr(3);
		switch (mark)
		{
			case "@":
				var parts = r.split(",");
				var i = Std.parseInt(key);
				return i < parts.length && parts[i].trim() != "" ? parts[i].trim() : null;
			case ":":
				for (t in tokens(r))
				{
					var kv = t.split("=");
					if (kv.length == 2 && kv[0].toLowerCase() == key)
						return kv[1];
				}
				return null;
			case "!":
				for (t in tokens(r))
					if (t.toLowerCase() == key)
						return "1";
				return null;
		}
		return null;
	}

	/** Change one slot. null = remove it (back to default). Keeps everything else in the value untouched. **/
	public static function write(ev:ChartEvent, slot:String, v:String):Void
	{
		var which = slot.substr(0, 2);
		if (slot.length == 2)
		{
			setRaw(ev, which, v == null ? "" : v);
			return;
		}
		var r = raw(ev, which);
		var mark = slot.charAt(2), key = slot.substr(3);
		switch (mark)
		{
			case "@":
				var parts = [for (p in r.split(",")) p.trim()];
				var i = Std.parseInt(key);
				while (parts.length <= i)
					parts.push("");
				parts[i] = v == null ? "" : v;
				while (parts.length > 0 && parts[parts.length - 1] == "")
					parts.pop();
				setRaw(ev, which, parts.join(", "));
			case ":":
				var out:Array<String> = [];
				var done = false;
				for (t in tokens(r))
				{
					var kv = t.split("=");
					if (kv.length == 2 && kv[0].toLowerCase() == key)
					{
						if (v != null && !done)
							out.push(key + "=" + v);
						done = true;
					}
					else if (!(r.trim().toLowerCase() == "default" && t.toLowerCase() == "default"))
						out.push(t);
				}
				if (!done && v != null)
					out.push(key + "=" + v);
				setRaw(ev, which, out.join(" "));
			case "!":
				var out = [for (t in tokens(r)) if (t.toLowerCase() != key) t];
				if (v != null)
					out.unshift(key);
				setRaw(ev, which, out.join(" "));
		}
	}

	/** "Shown=value" -> value **/
	public static function optValue(o:String):String
	{
		var i = o.indexOf("=");
		return i < 0 ? o : o.substr(i + 1);
	}

	public static function optLabel(o:String):String
	{
		var i = o.indexOf("=");
		return i < 0 ? (o == "" ? "(none)" : o) : o.substr(0, i);
	}

	/** Does a field's "when" condition hold for this event? **/
	public static function visible(f:EventField, ev:ChartEvent):Bool
	{
		if (f.when == null)
			return true;
		var eq = f.when.indexOf("=");
		var cur = read(ev, f.when.substr(0, eq));
		cur = cur == null ? "" : cur.trim().toLowerCase();
		var form = formFor(ev.name);
		// an unset choice shows as its first option
		if (cur == "" && form != null)
			for (o in form)
				if (o.slot == f.when.substr(0, eq) && o.options != null)
					cur = optValue(o.options[0]).toLowerCase();
		return f.when.substr(eq + 1).split("|").indexOf(cur) >= 0;
	}

	public static function fmt(v:Float, decimals:Int):String
	{
		var p = Math.pow(10, decimals);
		var r = Math.round(v * p) / p;
		return Std.string(r);
	}
}

/**
	The menu for one selected event: built from the event's field list, rebuilt when the
	event type (or a field that shows/hides others) changes, otherwise just refreshed.
**/
class EventFormView extends FlxSpriteGroup
{
	var bx:Float;
	var by:Float;
	var bw:Int;
	var getEvent:Void->ChartEvent;
	var edit:String->(ChartEvent->Void)->Void;

	/** Opens a searchable list for "char", "sound", "stage", "anim", "who" fields: (kind, current, pick). **/
	public var openPicker:String->String->(String->Void)->Void;

	var builtKey:String = null;
	var pendingKey:String = null;
	var updaters:Array<ChartEvent->Void> = [];

	public var formHeight(default, null):Float = 0;
	/** Called after the menu is rebuilt (its height may have changed). **/
	public var onRebuilt:Void->Void;

	public function new(x:Float, y:Float, w:Int, getEvent:Void->ChartEvent, edit:String->(ChartEvent->Void)->Void)
	{
		super();
		bx = x;
		by = y;
		bw = w;
		this.getEvent = getEvent;
		this.edit = edit;
	}

	function keyFor(ev:ChartEvent):String
	{
		if (ev == null)
			return "none";
		var form = EventForms.formFor(ev.name);
		if (form == null)
			return "custom";
		return ev.name + "|" + [for (f in form) EventForms.visible(f, ev) ? "1" : "0"].join("");
	}

	/** Call after anything changed. Rebuilds next frame if needed (never while a widget is mid-click). **/
	public function refresh():Void
	{
		var ev = getEvent();
		var k = keyFor(ev);
		if (k != builtKey)
		{
			pendingKey = k;
			if (builtKey == null)
				rebuild();
			return;
		}
		if (ev != null)
			for (u in updaters)
				u(ev);
	}

	override function update(elapsed:Float)
	{
		if (pendingKey != null && pendingKey != builtKey)
			rebuild();
		super.update(elapsed);
	}

	function rebuild():Void
	{
		build();
		if (onRebuilt != null)
			onRebuilt();
	}

	function build():Void
	{
		var old = members.copy();
		clear();
		for (m in old)
			if (m != null)
				m.destroy();
		updaters = [];
		var ev = getEvent();
		builtKey = keyFor(ev);
		pendingKey = null;
		var y = by;
		if (ev == null)
		{
			formHeight = 0;
			return;
		}
		var form = EventForms.formFor(ev.name);
		if (form == null)
		{
			add(UI.text(bx, y, bw, "Custom event: use the raw values below.", 12, UI.TEXT_QUIET));
			formHeight = 20;
			return;
		}
		if (form.length == 0)
		{
			add(UI.text(bx, y, bw, "This event has no settings.", 12, UI.TEXT_QUIET));
			formHeight = 20;
			return;
		}
		var lw = 108, wx = bx + lw, ww = bw - lw;
		for (f in form)
		{
			if (!EventForms.visible(f, ev))
				continue;
			add(UI.text(bx, y + 3, lw - 4, f.label, 12, UI.TEXT_QUIET));
			addWidget(f, wx, y, ww);
			y += 27;
		}
		formHeight = y - by;
		for (u in updaters)
			u(ev);
	}



	function set(f:EventField, v:String):Void
		edit(getEvent().name + ": " + f.label.toLowerCase(), function(ev) EventForms.write(ev, f.slot, v));

	function addWidget(f:EventField, x:Float, y:Float, w:Int):Void
	{
		switch (f.kind)
		{
			case "choice":
				var labels = [for (o in f.options) EventForms.optLabel(o)];
				var dd:UIDropdown = null;
				dd = new UIDropdown(x, y - 1, w, labels, labels[0], function(l)
				{
					var i = labels.indexOf(l);
					if (i >= 0)
						set(f, i == 0 && f.slot.indexOf(":") >= 0 && f.options[0].indexOf("=default") >= 0 ? null : EventForms.optValue(f.options[i]));
				}, f.tip);
				add(dd);
				updaters.push(function(ev)
				{
					var cur = EventForms.read(ev, f.slot);
					cur = cur == null ? "" : cur.trim().toLowerCase();
					var pick = labels[0];
					for (i in 0...f.options.length)
						if (EventForms.optValue(f.options[i]).toLowerCase() == cur)
							pick = labels[i];
					// value not in the list (typed by hand): show it as-is
					if (cur != "" && pick == labels[0] && EventForms.optValue(f.options[0]).toLowerCase() != cur)
						pick = cur;
					dd.setSelected(pick);
				});
			case "check":
				var cb = new UICheckbox(x, y + 2, "", false, function(v) set(f, v ? "1" : null), f.tip);
				add(cb);
				updaters.push(function(ev) cb.checked = EventForms.read(ev, f.slot) != null);
			case "num":
				var dec = f.decimals == null ? 2 : f.decimals;
				var st = new UIStepper(x, y - 1, w, f.def, f.step == null ? 1 : f.step, f.min == null ? -99999 : f.min, f.max == null ? 99999 : f.max, dec,
					function(v) set(f, EventForms.fmt(v, dec)), f.tip);
				add(st);
				updaters.push(function(ev)
				{
					var r = EventForms.read(ev, f.slot);
					var n = r == null ? Math.NaN : Std.parseFloat(r);
					st.setValue(Math.isNaN(n) ? f.def : n);
				});
			case "opt":
				// a tick box: off = default (the original behaviour), on = use the number
				var dec = f.decimals == null ? 2 : f.decimals;
				var st:UIStepper = null;
				var cb = new UICheckbox(x, y + 2, "", false, function(v) set(f, v ? EventForms.fmt(st.value, dec) : null),
					"Tick to use your own value. Unticked = default (" + EventForms.fmt(f.def, dec) + ").");
				add(cb);
				st = new UIStepper(x + 26, y - 1, w - 26, f.def, f.step == null ? 1 : f.step, f.min == null ? -99999 : f.min, f.max == null ? 99999 : f.max,
					dec, function(v) set(f, EventForms.fmt(v, dec)), f.tip);
				add(st);
				updaters.push(function(ev)
				{
					var r = EventForms.read(ev, f.slot);
					var n = r == null ? Math.NaN : Std.parseFloat(r);
					var on = !Math.isNaN(n) && !(r.toLowerCase() == "default");
					cb.checked = on;
					st.setValue(on ? n : f.def);
					st.alpha = on ? 1 : 0.45;
				});
			case "color":
				var sw = UI.rect(x, y, 22, 22, 0xFFFFFFFF);
				add(sw);
				var tf = new UITextField(x + 26, y - 1, w - 26, "", function(v)
				{
					v = v.trim().replace("#", "").toUpperCase();
					set(f, v == "" ? null : v);
				}, f.tip == null ? "Hex colour like FF0000 (red). Blank = white." : f.tip);
				add(tf);
				updaters.push(function(ev)
				{
					var r = EventForms.read(ev, f.slot);
					tf.text = r == null ? "" : r;
					var c = flixel.util.FlxColor.fromString("#" + (r == null ? "FFFFFF" : r));
					sw.color = c == null ? 0xFFFFFFFF : c;
				});
			default: // text, char, sound, stage, anim, who
				var picker = f.kind != "text";
				var tw = picker ? w - 30 : w;
				var tf = new UITextField(x, y - 1, tw, "", function(v) set(f, v.trim() == "" ? null : v.trim()), f.tip);
				add(tf);
				if (picker)
					add(new UIButton(x + tw + 4, y - 1, 26, 22, "…", function()
					{
						if (openPicker != null)
							openPicker(f.kind, tf.text, function(v) set(f, v == "" ? null : v));
					}, "Pick from a searchable list"));
				updaters.push(function(ev)
				{
					var r = EventForms.read(ev, f.slot);
					tf.text = r == null ? "" : r;
				});
		}
	}
}
