# Dialogue (Stage 4)

## Files
- **Before a song:** `data/<song>/dialogue.json`. **After a song:** `data/<song>/dialogueEnd.json`.
  Psych Engine's format: `{"dialogue": [ {portrait, expression, text, boxState, speed, sound}, … ]}`, plus two keys
  Psych ignores: `"box"` (pixel, pixel-angry, pixel-evil or normal) and `"music"` (a file in `music/`, played during
  the dialogue).
- **Original format:** `data/<song>/<song>Dialogue.txt`, one line each, `:dad:text` or `:bf:text`. Still read. For
  Senpai, Roses and Thorns it plays in the original Week 6 box exactly as before, until a `dialogue.json` is saved
  for that song (then the JSON is used, in the box style chosen).
- **Portraits:** `images/dialogue/<name>.json`, Psych's dialogue-character format: `image` (a spritesheet in
  `images/dialogue/`, or a path from `images/` like `characters/BOYFRIEND`), `dialogue_pos` (left/center/right),
  `position` (offset), `scale`, `no_antialiasing`, and `animations`: one per expression, with `loop_name` (while
  talking), `idle_name` (when the line is done), offsets, and Claude Engine's `once` (play once and hold, Week 6 style).
  Built in: `bf`, `gf`, `dad` (from their character sheets) and `bf-pixel`, `senpai-pixel` (Week 6).
- Mods: the same paths inside a mod folder; mods come first.

## When it plays
Always in story mode. In Freeplay only with **Options → Gameplay → Dialogue in Freeplay** (off by default).
Never in chart editor tests. A dialogue after the song plays when the song ends, before the score screen / next song.

## In the game
- Any key: first press finishes typing the line, the next goes to the next line. Spamming keys is safe.
- Box state `angry`: the box shakes (and turns red on the normal box).
- `speed`: seconds per letter (0.04 = the original). `sound`: typing sound from `sounds/` (blank = pixelText).
- A speaker whose portrait file is missing still shows the text, with no portrait.

## Dialogue editor
Open it from the chart editor: **Tools → Dialogue editor…** (it opens the current song; Esc goes back to the chart).
- **Lines tab:** the list (click, Up/Down; Add, Copy, Delete, ▲ Up, ▼ Down), then the selected line: Speaker (… =
  searchable list of portraits; red "missing!" if the portrait doesn't exist), Expression, Box (normal/angry), Text
  (`\n` = new line), Speed, Typing sound.
- **File tab:** song (…), before or after the song, box style, music, Save (Ctrl+S), Import .txt (reads the song's
  original `<song>Dialogue.txt`). Shows where it saves (next to the song's chart).
- **Portrait tab:** edits the selected line's speaker: picture, position, size, offset, smoothing, and expressions
  (Add / Rename / Delete; talking and done animations picked from the picture's sheet; play once; offset).
  New portrait… makes one and asks for its picture. Save portrait (or Save, which also saves edited portraits).
- **Preview:** the real dialogue box, drawn by the same code as the game. ▶ Play from this line / from the start
  (Space) plays it there; any key = next line, Esc = stop.
- Ctrl+Z / Ctrl+Y: undo / redo (lines, settings and portrait edits). The first save over an existing file keeps a
  copy in `backups/dialogue/`.

## Tests
`tools/test/make_key_charts.py` makes `dlgtest` (normal box, all features, a missing portrait, music; after-song
pixel dialogue) and `dlgshort` (8 s song with only after-song dialogue). `DLG=<song>[:end] tools/test/run.sh …`
opens the editor. Smoke test section 12 covers Week 6, the new player before/after a song and the editor.
