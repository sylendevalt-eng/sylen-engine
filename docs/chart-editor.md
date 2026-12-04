# Claude Engine – Chart Editor

## Opening it
- **During a song:** press **7**. The editor opens on that song and difficulty, at the point you were at.
- **Back to the game:** File → Exit editor (Ctrl+Esc).

## Screen
| Area | What it does |
|---|---|
| Menu bar | File, Edit, View, Audio, Test, Help |
| Left panel | Tabs: **Song** (name, BPM + Tap tempo, speed, audio offset + Find, keys, characters, audio), **Section** (length, camera, tempo change, section tools), **Note** (time, hold, type, selection tools), **Event** (event type, values, all-difficulties) |
| Middle | The song timeline. Opponent lanes on the left, player lanes on the right, events lane at the far right. Waveforms sit beside the lanes. The red line is the playhead. |
| Right strip | Overview of the whole song. Click or drag to jump. |
| Bottom | Play/pause, time, speed, snap, zoom, hitsound and metronome toggles, hints, status |

## Mouse
- **Left-click** an empty spot: place a note. Keep the button down and drag to make a hold.
- **Right-click**: delete a note or event.
- **Click a note**: select it; drag to move (sideways changes lane). **Shift+click** adds to the selection.
- **Ctrl+drag**: box select. **Alt**: place or move without snapping.
- **Wheel**: scroll. **Ctrl+wheel**: zoom. Drag the ruler on the left edge to scrub.
- **Events lane**: click to add the event chosen in the Event tab; click an event to edit it (click again to pick the next one at the same time).

## Keys
Press **F1** in the editor for the full list. Help → Keybinds… changes any of them.
Most used: Space play/pause · F12 test from here · Enter full test · Ctrl+Z / Ctrl+Y undo/redo · Ctrl+S save · [ ] speed · L loop · Ctrl+R live recording (uses your game keys).

## Testing
- **F12** plays the chart in game from the playhead; **Enter** plays from the start. You can't die in a test. **Esc** returns to the editor.
- After a test, each player note gets a small coloured square (View → Timing heatmap): green on time, blue early, red late, grey missed.

## Files
- Charts are saved in **Psych Engine 1.0** format (`format: "psych_v1"`), one file per difficulty: `song.json` (normal), `song-easy.json`, `song-hard.json`, and so on.
- Old base-game and Psych 0.6/0.7 charts open normally and are converted when saved.
- Events marked **Use in every difficulty** are saved in the song's `events.json`; all others are saved in that difficulty's chart. Events loaded from `events.json` stay there.
- Unknown fields in a chart are kept when saving.
- Audio is found automatically: `songs/<song>/Inst.ogg`, `Voices.ogg`, `Voices-Player.ogg`, `Voices-Opponent.ogg` (Psych layout), or `assets/music/<Song>_Inst.ogg` / `_Voices.ogg` (base game). Otherwise use Song → Choose audio….

## Safety
- The first time you overwrite a chart, the original is copied to `backups/<song>/` (`..._original.json`).
- Unsaved work is backed up there every 3 minutes (Help → Editor settings… changes this). The newest 10 are kept.
- File → Restore a backup… loads one (undo works on it).
- File → Chart check (F9) lists problems with "Go" and "Fix" buttons.

## In-game support
- Note types that work in game: Hurt Note, Alt Animation, Hey!, GF Sing, No Animation. Other types are saved and play as normal notes.
- Events that work in game: Hey!, Set GF Speed, Add Camera Zoom, Play Animation, Camera Follow Pos, Screen Shake, Change Scroll Speed, Play Sound. Other events are saved for Psych and skipped in Claude Engine.

## Timing tools
Tap tempo, Find (line up the first beat) and the audio offset are explained in `timing-and-audio.md`.

MIDI import, Copy last section and the countdown options: see [midi-import.md](midi-import.md).

Note types (special notes) and the Note Type Editor: see [note-types.md](note-types.md).

HUD layout, countdown styles, health icons and the song credit card: see [hud.md](hud.md).
