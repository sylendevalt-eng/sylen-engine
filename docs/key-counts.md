# Key counts (1–9 keys) and Controls

## Playing
- A song can have 1 to 9 lanes per side. Both sides always have the same number.
- 4 keys looks and plays exactly like normal FNF.
- Other key counts use the Shaggy-style note sheet (`images/NOTE_assets_extra`), nine colours A–I.
  On pixel stages (Week 6) the pixel arrows are recoloured automatically.
- The opponent's arrow lights up (the same "confirm" glow as yours) when they hit a note. No splash.

## Where the key count is stored
- Charts stay in Psych Engine format. The key count goes in a small extra file next to the chart:
  `bopeebo-hard.json` → `bopeebo-hard.claude.json` containing `{ "keys": 6 }`.
  4-key charts don't need one.
- Shaggy mod charts (`"mania": 0/1/2/3` = 4/6/7/9 keys) work as they are.
- When you save a 6, 7 or 9 key chart, the editor also writes `"mania"` so the Shaggy mod can read it.

## Controls (Options → Controls)
- Every key count has its own keys; each lane has a main key and an optional second key.
- Defaults: 6K `S D F J K L` · 7K `S D F Space J K L` · 9K `A S D F Space H J K L` · 4K `A S W D` + arrows.
- Keys used twice are shown in red with a warning; Done asks once more before saving them.
- Reset to defaults resets only the key count you're looking at. Cancel / Esc throws away changes.
- Saved between sessions. The chart editor uses the same keys (Tools → Game keys opens this screen).

## Chart editor
- Song tab → **Keys** changes the lane count. If notes would be lost, it asks first (Undo brings them back).
- Live recording: Test → "Record live input" (Ctrl+R). Press play, then hit your game keys to place notes
  (hold for long notes). Editor shortcuts pause while it records; Esc stops. Ctrl+Shift+R switches side.

## Custom note art (mods)
- `images/NOTE_assets_<n>k.png/.xml` (e.g. `NOTE_assets_6k`) replaces the art for one key count.
  Same animation names as `NOTE_assets_extra`: `A`…`I`, `A press`, `A confirm`, `A hold`, `A tail`,
  and grey `arrowLEFT/DOWN/UP/RIGHT/SPACE`.
- Pixel diamond (middle lane): `images/weeb/pixelUI/arrows-pixels-space.png` (17×85: one column, 5 rows:
  static, note, pressed, confirm 1, confirm 2) and `arrowEnds-space.png` (7×12: hold, tail).
  Claude Engine ships with diamonds drawn by SylenPaws; a mod can replace them with its own.
