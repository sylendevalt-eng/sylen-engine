# Note types (Stage 3, Phase 3.8)

A note type is a special note: it can look different and do something different when it's hit or missed.
Charts store the type's name with each note (the same way Psych Engine does), so Psych charts keep their types.

## Where they live
Each type is one file named after it: `custom_notetypes/<name>.json`.
- `assets/custom_notetypes/`: the engine's own types, used in every song.
- `mods/<your mod>/custom_notetypes/` or `mods/custom_notetypes/`: a mod's types. A mod's file wins over the
  engine's file with the same name.
- A file with a built-in type's name (for example `Hurt Note.json`) replaces the built-in type.
- Psych Engine's own note type scripts (`.lua`) in that folder are ignored. A Psych chart's "Bullet Note"
  works as soon as there is a `Bullet Note.json`.
- A chart that uses a type with no file still loads: those notes play as normal notes. The chart editor's
  checker and the F6 compatibility report list them.

## Built-in types (read-only)
Alt Animation, Hey!, Hurt Note, GF Sing and No Animation work as before. One small change: Hurt Notes now pass
the opponent instead of disappearing at the opponent's arrows. The Note Type Editor shows the built-in types;
press **Make a copy** to make your own version.

## Starter types
| Type | What it does |
| --- | --- |
| Warning Note | Warning sign. Must hit. Missing it takes 30% health, shakes the screen and flashes red. |
| Death Note | Flaming black orb. Must avoid: hitting it is game over. The opponent never hits it. |
| Heal Note | Green-cyan arrow with a white plus (Circles: a circle with a plus; Bars and other skins: recoloured). Optional: hitting it gives 10% health and 100 score. Missing it does nothing. |
| Ghost Note | A normal note that fades out a little before it reaches the arrows. |

The Death and Warning pictures come from the extra-keys note sheet (`NOTE_assets_extra`: "kill" and "live").
The pixel versions, and the Heal Note pictures, are made by `tools/make_notetype_art.py`.

## Note Type Editor (editor list, key 7 in the main menu)
- **Left:** every type. Click one to open it.
- **Basics:**
  - Name, description and the tag shown in the chart editor.
  - **Kind:** Must hit / Must avoid / Optional.
  - **Opponent hits it:** off means the note passes the opponent.
  - **Fades out** (ghost note).
- **Look:**
  - **Normal arrows**, **Recolour** (one colour, keeps the shading) or **Tint** (darker, like Hurt Notes).
  - **Own pictures**, or **Label on the arrow**.
  - Colour and hold colour.
  - Pictures can be set per note skin. **On Circles**, **On Bars** and **Other skins** take a picture or a
    `#RRGGBB` colour to recolour instead. **Pixel stages** takes 17 × 17 pictures, or leave it empty for
    recoloured pixel arrows.
  - **PNGs…** makes the picture from separate PNG files: one for all directions, or files with
    left / down / up / right in their names.
- **Splash:** Normal, None, Recoloured, Hurt splash, or your own splash picture.
- **On hit / On miss:**
  - Health (in % of the bar: + heals, − hurts; empty = the normal amount) and extra score.
  - Whether it counts (rating, accuracy and combo; or as a miss).
  - Sound and volume.
  - Animation: sing, alt, none, Hey!, miss pose, or a custom animation name. On hit you also choose who
    animates: the singer, Girlfriend, or both.
  - Camera shake and screen flash.
  - **Run event:** any chart event that works in the game, with its two values. For example a Stage Effect,
    a Countdown or a Position Swap.
  - **Game over.**
- **Preview:** notes of the type scroll to the arrows. **Hit** and **Miss** show what happens: health bar,
  splash, sound, shake, flash and a line describing the rest.
- **Test in a song:** pick a song; every third note becomes this type. Uses your unsaved settings.
  Esc comes back with your changes kept.
- **Save** (Ctrl+S) writes `mods/custom_notetypes/<name>.json`, or the file the type came from. The old file is
  copied to `backups/notetypes/` first.
- Renaming a type saves it as a new file; the old file is kept.

## Chart editor
- Both note type lists ("Place new notes as" and the selected notes' type) show your custom types.
- Notes with a type show a strip in the type's colour and its tag. A grey strip with "?" means the type has
  no file.

## MIDI importer
**Loud notes ≥** and **Quiet notes ≤** turn notes into a type by how hard they were played (velocity 1-127),
for example loud notes → Warning Note. Both are off by default.

## Results screen
When a song has special notes, the results screen lists them, for example "Heal Note: 5 hit, 2 missed" or
"Death Note: 8 avoided, 0 hit".

## File format (for reference)
```json
{
	"description": "Shown in the chart editor",
	"kind": "hit | avoid | optional",
	"look": {"mode": "normal | recolor | tint | pictures | label", "color": "#RRGGBB", "holdColor": "#RRGGBB",
		"image": "notetypes/my-note", "skins": {"circles": "...", "bars": "#RRGGBB", "*": "..."},
		"pixelImage": "notetypes/my-note-pixel", "label": "HP", "labelColor": "#FFFFFF"},
	"splash": {"mode": "normal | none | recolor | hurt | image", "color": "#RRGGBB", "image": "..."},
	"hit": {"health": 10, "score": 100, "counts": false, "sound": "missnote1", "volume": 0.5,
		"anim": "normal | alt | none | hey | miss | custom", "animName": "", "who": "singer | gf | both",
		"shake": 0.02, "flash": "#FF0000", "event": "Stage Effect", "value1": "", "value2": "", "gameOver": false},
	"miss": {"...": "the same fields"},
	"opponentHits": true,
	"fade": false,
	"tag": "HEAL"
}
```
Picture sheets name their frames `note` (or `note left`, `note down`, `note up`, `note right`, `note middle`).
They can also have `hold` and `end` frames; without them, the normal holds are recoloured.
