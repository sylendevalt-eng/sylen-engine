package editors.chart;

import editors.ui.UI;
import flixel.FlxG;
import flixel.text.FlxText;

/**
	Tap tempo: play the song and tap T (or the Tap button) on every beat.
	The BPM is the best straight-line fit through the taps, so a few uneven
	taps don't throw it off. Taps are measured in song time, so it also works
	with the playback speed changed. A pause of more than 2 seconds starts over.
**/
class TapTempoPopup extends UIPopup
{
	var taps:Array<Float> = [];
	var bpmText:FlxText;
	var infoText:FlxText;
	var useBtn:UIButton;
	var playBtn:UIButton;

	/** Song time in ms (chart time, so speed changes don't matter). **/
	var getTime:Void->Float;
	var isPlaying:Void->Bool;
	var togglePlay:Void->Void;
	var onUse:Float->Void;
	var lastReal:Float = -1;

	public function new(getTime:Void->Float, isPlaying:Void->Bool, togglePlay:Void->Void, onUse:Float->Void)
	{
		super();
		this.getTime = getTime;
		this.isPlaying = isPlaying;
		this.togglePlay = togglePlay;
		this.onUse = onUse;
		closeOnOutsideClick = false;

		var w = 360, h = 196;
		var x = Std.int((FlxG.width - w) / 2), y = 120;
		px = x;
		py = y;
		pw = w;
		ph = h;
		add(UI.box(x, y, w, h, UI.PANEL, UI.ACCENT));
		add(UI.text(x + 16, y + 12, w - 32, "Tap tempo", 14, UI.TEXT, true));
		add(UI.text(x + 16, y + 34, w - 32, "Play the song, then press T (or click Tap) on every beat.", 12, UI.TEXT_QUIET));
		bpmText = UI.text(x + 16, y + 62, w - 32, "— BPM", 28, UI.TEXT, true);
		add(bpmText);
		infoText = UI.text(x + 16, y + 102, w - 32, "", 12, UI.TEXT_QUIET);
		add(infoText);

		var by = y + h - 38;
		playBtn = new UIButton(x + 16, by, 64, 26, "Play", function() togglePlay(), "Play / pause the song (Space)");
		var tapBtn = new UIButton(x + 86, by, 64, 26, "Tap", tap, "Tap on the beat (T)");
		var resetBtn = new UIButton(x + 156, by, 60, 26, "Reset", clearTaps, "Forget the taps");
		useBtn = new UIButton(x + 222, by, 64, 26, "Use", function()
		{
			var b = bpm();
			if (b > 0)
			{
				close();
				onUse(b);
			}
		}, "Set the song's starting BPM to this");
		var closeBtn = new UIButton(x + 292, by, 52, 26, "Close", close, "Close (Esc)");
		for (b in [playBtn, tapBtn, resetBtn, useBtn, closeBtn])
		{
			b.setPopupOwner(this);
			add(b);
		}
		refresh();
	}

	function now():Float
		return isPlaying() ? getTime() : haxe.Timer.stamp() * 1000;

	function tap():Void
	{
		var t = now();
		var real = haxe.Timer.stamp();
		// Start over after a long pause, or if the song was moved backwards
		if (taps.length > 0 && (real - lastReal > 2 || t < taps[taps.length - 1]))
			taps = [];
		lastReal = real;
		taps.push(t);
		if (taps.length > 64)
			taps.shift();
		refresh();
	}

	function clearTaps():Void
	{
		taps = [];
		refresh();
	}

	/** BPM from a least-squares line through (tap number, tap time); 0 if not enough taps. **/
	public function bpm():Float
	{
		var n = taps.length;
		if (n < 4)
			return 0;
		var mx = (n - 1) / 2, my = 0.0;
		for (t in taps)
			my += t;
		my /= n;
		var num = 0.0, den = 0.0;
		for (i in 0...n)
		{
			num += (i - mx) * (taps[i] - my);
			den += (i - mx) * (i - mx);
		}
		var beatMs = num / den;
		if (beatMs <= 0)
			return 0;
		var b = 60000 / beatMs;
		// Most songs use a whole-number BPM: snap when it's that close
		if (Math.abs(b - Math.round(b)) < 0.25)
			return Math.round(b);
		return Math.round(b * 10) / 10;
	}

	function refresh():Void
	{
		var b = bpm();
		bpmText.text = b > 0 ? b + " BPM" : "— BPM";
		infoText.text = taps.length == 0 ? "Tip: tap at least 8 beats for a steady result." : (taps.length < 4 ? "Taps: " + taps.length + " (need 4)" : "Taps: "
			+ taps.length + (taps.length < 8 ? " (a few more makes it steadier)" : ""));
		if (playBtn != null)
			playBtn.label.text = isPlaying() ? "Pause" : "Play";
	}

	override function update(elapsed:Float)
	{
		UI.mouseOverUI = true;
		super.update(elapsed);
		if (closed)
			return;
		if (FlxG.keys.justPressed.T)
			tap();
		if (FlxG.keys.justPressed.SPACE)
			togglePlay();
		if (FlxG.keys.justPressed.ESCAPE)
		{
			close();
			return;
		}
		if (playBtn != null)
			playBtn.label.text = isPlaying() ? "Pause" : "Play";
	}
}
