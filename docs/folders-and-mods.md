# Claude Engine – Files, folders and mods

## Where things live
The game's own files are in `assets/`. Mods go in `mods/` next to the game. Both use the same layout (the same idea as Psych Engine):

| Folder | What goes in it |
|---|---|
| `characters/` | One `.json` file per character (Psych Engine format) |
| `stages/` | One `.json` file per stage (Psych Engine 1.0 format) |
| `data/<song>/` | Charts: `<song>.json` (normal), `<song>-easy.json`, `<song>-hard.json`, `events.json` |
| `songs/<song>/` | `Inst.ogg`, and `Voices.ogg` **or** `Voices-bf.ogg` + `Voices-dad.ogg` (separate tracks). `Voices-Player.ogg` / `Voices-Opponent.ogg` also work. |
| `images/` | Menus, UI, notes |
| `images/characters/` | Character spritesheets |
| `images/icons/` | Health icons: `icon-<name>.png`, 300×150 (normal face left, losing face right) or 150×150 |
| `images/<stage folder>/` | Stage pictures (`philly/`, `limo/`, `christmas/`, `weeb/`) |
| `music/`, `sounds/` | Menu music and sound effects |
| `weeks/` | Week files (Psych format) – Freeplay lists their songs; `weekList.txt` sets the order |

`<song>` is the song name in lower case with spaces as dashes: "Satin Panties" → `satin-panties`.

## How files are found (the `Paths` class)
For any file the game looks, in order, in:
1. every mod folder: `mods/<ModName>/…`
2. the mods folder itself: `mods/…`
3. the game: `assets/…`

So a mod replaces a base file just by having the same path. Mod folders are used in alphabetical order; `mods/modsList.txt` can set the order and turn mods off (`ModName|0`).

## Characters
`characters/<name>.json`, same fields as Psych Engine:
`image`, `animations` (`anim`, `name`, `fps`, `loop`, `indices`, `offsets`), `scale`, `sing_duration`, `healthicon`, `position`, `camera_position`, `flip_x`, `no_antialiasing`, `healthbar_colors`.

- Where a character stands = the stage's slot position + the character's `position`.
- A missing character is replaced by `bf` (and recorded for the compatibility report).
- The base characters' `healthbar_colors` were picked automatically from each health icon's main colour.

## Stages
`stages/<name>.json`, same fields as Psych Engine 1.0:
`defaultZoom`, `isPixelStage`, `boyfriend` / `girlfriend` / `opponent` slot positions, `camera_boyfriend` / `camera_opponent` offsets, `hide_girlfriend`, and `objects`.

- `objects` are drawn in order. Types: `sprite`, `animatedSprite`, `square`, plus the layer markers `gfGroup`, `dadGroup`, `boyfriendGroup` (where each character is drawn).
- **Every object has a `name`.** The base stages' moving parts are found by name: `halloweenBG` (lightning), `win0`–`win4` and `train` (Philly), `dancer0`–`dancer4`, `fastCar`, `limo` (limo), `upperBoppers`, `bottomBoppers`, `santa` (mall), `bgGirls` (school). A custom stage that uses these names gets the same animations.
- Claude Engine extra (Psych ignores it): `"visible": false` hides an object at the start.
- The stage comes from the chart's `stage` field; if empty, the base-game song decides (like Psych).

## Code map (for future features)
- `source/Paths.hx`: finding and loading any file
- `source/Character.hx`: loading character files
- `source/stages/StageData.hx`: loading stage files and creating their objects; `StageSprite.hx`: a stage object
- `PlayState.stageObjects`: every named object of the current stage, for triggers and groups later
- `source/options/Settings.hx`, `OptionsState.hx`: settings and the Options menu

## Trigger groups
A stage object can belong to trigger groups: `"groups": [1, 2]` (numbers or names). See `camera-and-triggers.md`.
