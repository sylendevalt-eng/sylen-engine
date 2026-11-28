# Timing and audio

## One song clock
The game keeps one clock per song. It follows the music (re-checked every frame, using real time between
frames), and the notes, events, camera and vocals all read it. Vocal tracks are kept within 15 ms of the music.

**Chart time = music time + the chart's audio offset − your note offset.**

## Split vocals
- `songs/<song>/Voices.ogg` (one file for both singers) works as in the original game: a missed note silences it.
- `Voices-Player.ogg` + `Voices-Opponent.ogg` (also `Voices-bf.ogg` + `Voices-dad.ogg`): a missed note
  silences only the player's track; the opponent keeps singing.

## Audio offset (per chart, Song tab)
Same as Psych Engine's "Audio Offset": it moves the audio against the beat lines. Use a negative number when the
song has extra silence at the start. The waveforms in the editor move with it, so you can line them up by eye.
- **Find**: finds where the music starts and sets the offset so that sound sits on a beat line.
  Check with the metronome (M) and fine-tune with − / + (Shift+click = 10 ms).

## Tap tempo (Song tab → Tap)
Play the song and press **T** (or click Tap) on every beat. After 4 taps it shows the BPM; 8+ taps is steadier.
A pause over 2 seconds starts over. **Use** sets the starting BPM (undo works). BPMs within 0.25 of a whole
number are rounded to it.

## Note offset (Options → Gameplay)
For speakers or headphones that play sound late (Bluetooth especially). Positive = notes arrive later.
Left/Right change it by 1 ms (Shift: 10). **Enter** opens the calibration screen: tap Space on every click you
hear; after 8 taps the measured offset is used and the arrows move to match. Enter saves, Esc cancels.
