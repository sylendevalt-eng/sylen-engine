# MIDI importer, Copy last section, countdown (Stage 3, Phase 3.7)

## MIDI importer
Chart editor → **File → Import MIDI…** → pick a `.mid` file (from FL Studio: File → Export → MIDI file).
A full-screen importer opens. Nothing changes in the chart until you press **Import**, and the whole import is
**one undo step** (Ctrl+Z takes it all back).

### Tracks
Every MIDI track gets a role. The importer guesses from track names ("bf", "player", "dad", "opponent",
"vocals", "drums", "tempo"…), and you can change any of them:
- **Top / bottom split**: notes above the split point go to the opponent, notes below go to the player.
- **Opponent** / **Player**: the whole track goes to one side.
- **Both**: the track goes to both sides.
- **Ignore**: left out.

**Split point**: the note that divides opponent (top) from player (bottom). **Find the gap** looks for the
biggest empty space between your two melodies and puts the split there.
Tip: put the opponent's notes high in the piano roll and Boyfriend's low, with a gap between them.

### Arrows
- **Melody shape** (default): notes going up move the arrows right, notes going down move them left.
  **Avoid jacks** (on by default) stops the same arrow being hit twice in a row. Untick it to allow jacks.
- **Random**: random arrows, never the same one twice in a row. **Reshuffle** gives a new random layout.
- **Fixed keys**: each pitch always gives the same arrow (C = left, D = down… looping).
- **Pitch loop**: the pitch picks the arrow, going round the lanes.

**Chords** (several notes at once): **Top note only** (default), **At most 2**, or **Spread across lanes**.
**Keys**: how many arrows (1-9). It starts at the chart's key count.
**Shortest hold**: MIDI notes shorter than this (in beats, default 0.5) become taps, longer ones become holds.
**Snap to grid**: off by default. When on, notes are pulled towards the grid; **strength** 100 = fully on the
grid, 50 = halfway.
**Offset (ms)**: moves every note earlier or later, to line up with the instrumental.

### Into the chart
- **Fresh chart (start over)**: removes all notes and events, and uses the MIDI's tempo (including tempo changes
  and time signatures).
- **Replace** / **Add to**: keeps the chart's BPM and places the notes by time. Replace clears the chosen sections
  first; Add keeps what's there.
- **Sides**: both, opponent only or player only.
- **Sections**: from / to, so you can import just one part.
- **Camera triggers**: adds Character Camera triggers that follow whoever is singing.
- **Also make Normal / Easy**: also writes thinner charts for the other difficulties (Normal keeps about 70% of
  the notes, Easy about 45%, with no holds shorter than a beat). They are saved as their own difficulty files.
- **Preset** / **Save preset…**: saves all the importer's settings under a name for next time.

### Preview, stats and warnings
- Left: the MIDI as a piano roll (the line is the split point). Right: the arrows the import will make.
  Mouse wheel scrolls, Ctrl+wheel zooms.
- **Play** plays the instrumental with a beep on every note (a different beep for each side). **To start** rewinds.
- Below: notes per side, notes per second, BPM and length.
- Warnings (two notes on one arrow at once, a hold running into the next note, very fast streams) have a
  **Go to** button that scrolls the preview to the spot.

### The beat bumps (Beat Zoom trigger)
Every chart now gets a **Beat Zoom** trigger at the start with the original values (a small zoom every 4 beats).
Older charts get it when you open them in the chart editor (one undoable step, and you have to save to keep it).
Songs that were never opened in the editor play exactly as before.

## Copy last section
Section tab → **Copy last** (it replaces "Copy previous").
- The number next to it is how many sections back to copy from (1 = the section just before).
- The dropdown under it chooses **Both sides** (default), **Opponent only** or **Player only**. Only that side's
  notes are replaced.
- **Include events**: also copies that section's events (and replaces this section's events).
  Off by default, so events stay as they are.
- It's one undo step.

## Countdown
- Song tab → **Countdown at start** (on by default, saved in the chart as `"countdown"`). Off = the song
  starts after a short silent wait, with no 3-2-1-Go.
- **Countdown** event: plays 3-2-1-Go in the middle of a song, following the BPM, while the song keeps playing.
  Pixel stages use the pixel pictures and sounds. Tick **No sound** for pictures only.
