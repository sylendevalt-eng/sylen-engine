# HUD, Freeplay, settings and developer keys

## HUD
`Score | Misses | Accuracy: 95.12% (Great) - GFC` under the health bar, and a time bar with the song name and
time left at the top (bottom in downscroll). Accuracy: Sick = 100%, Good = 67%, Bad = 34%, Shit and misses = 0.
Ranks: SFC (only Sicks), GFC (Sicks + Goods), FC (no misses), SDCB (under 10 misses), Clear.

## Freeplay
Songs come from week files: `weeks/<name>.json` (Psych Engine format) in the game and in every mod
(`mods/weeks/`, `mods/<Mod>/weeks/`). `weeks/weekList.txt` sets the order. Each song: `["Name", "icon", [r, g, b]]`;
the colour tints the background. `"difficulties": "Easy, Normal, Hard, Erect"` gives a week its own difficulties
(chart file: `song-erect.json`; Normal = `song.json`). The box at the top right shows the best score, difficulty,
key count and the mod the song comes from.

## Options
- **Gameplay**: note offset (+ calibration), downscroll, middlescroll (opponent arrows hidden), ghost tapping,
  scroll speed (CHART = each chart's own), hit window (Strict 133 / Normal 166 / Lenient 200 ms).
- **Graphics**: FPS counter, player splashes, flashing lights, camera zoom on beat, camera follows notes,
  **low-end mode** (no stage animations, no splashes, no smoothing, no camera zoom bumps).
- **Controls**: keys for every key count. **Audio**: volume.

## Developer keys
- **F3** performance view: frame rate, memory, objects, cached pictures; in songs also your hit timing
  (average early/late, spread, last hits, a note offset tip).
- **F5** hot reload: in a song, re-reads the chart, characters, stage and pictures and carries on from about a
  second earlier (score restarts). In menus, reloads the menu (new week files and mods appear).
- **F6** compatibility report (from the menus): checks every chart of the game and the mods for unsupported
  events or note types and missing characters, pictures, stages or audio. Also saved as `compatibility-report.txt`.

## Exporting a mod
Chart editor → **File → Export mod as ZIP…** → pick the mod. Writes `exports/<Mod>.zip` with the whole mod folder
plus anything its songs use from the shared `mods/` folder (files that come with the game are left out). Anything
a song needs that can't be found is listed. "mods (loose files)" packs the loose content of `mods/` as a new mod.
