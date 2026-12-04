# Note looks: colours, colourblind presets, skins (Stage 3, Phase 3.6)

## Note colours
- One colour per lane. The arrow is shifted to that colour and keeps its own shading and outline. Notes, holds,
  pressed / lit-up arrows and splashes all follow it; the grey resting arrows stay grey.
- The opponent uses the same colours as you.
- Every key count (1-9) has its own colours, **linked by direction**: changing Left changes Left in every key count,
  unless a lane is set "Only for N keys" in the colour editor.
- Pixel arrows (Week 6, the Pixel skin, pixel versions of skins) are recoloured the same way.
- The chart editor shows notes in your colours (and in the chart's own skin, if it sets one).
- Pictures are built once when a song or editor opens and then reused: no cost while playing.

Saved in the settings file (`noteColors`: `letters` = A-I direction colours, `lanes` = "keys:lane" overrides).

### Colourblind presets
Options → Notes → Colour preset, or the colour editor: Default, Protanopia, Deuteranopia (Okabe-Ito colours),
Tritanopia, High contrast, Monochrome (greys told apart by brightness). A preset only changes note colours and
replaces your own colours (the editor shows "Custom" once you change one).

### Colour editor
Options → Notes → Note colours, or the editor list (7 in the main menu) → Note Colours.
Key count, lane buttons (with their colours), hue / saturation / brightness sliders, hex code, "Only for N keys",
reset lane / reset all, presets, live preview (notes flying in, resting / pressed / lit-up rows, splashes).

## Note skins
Options → Notes:
- **Note skin**: Default, Pixel, Circles (from the OS Engine build in the bin folder, with its pixel version),
  Bars (made by `tools/make_bars_skin.py`), and every `images/noteskins/<name>.json` in the game or mods.
- **Always use my skin**: off = a song that sets its own skin (Psych `"arrowSkin"`, and `"splashSkin"`) uses it.
- **Recolour all skins**: off = your colours change the Default and Pixel skins, and skins marked
  **Follows your note colours** (Note Skin Editor; on for Circles and Bars, which are drawn in the normal colours).
  Other skins keep their own colours (lanes beyond the first four are always recoloured so they can be told apart).

Both sides use the same skin. Hurt notes keep their dark red look. A character's own splash (character file)
beats the skin's splash.

### Skin files
`images/noteskins/<name>.json`:
```json
{
  "image": "noteskins/circles",          // Sparrow sheet with the 4 directions
  "scale": 1,                            // size compared to the default arrows
  "anims": {"left": {"static": "arrowLEFT", "press": "left press", "confirm": "left confirm",
                     "note": "purple0", "hold": "purple hold piece", "end": "pruple end hold"},
            "space": {...}},             // optional; the usual names are used when left out
  "offsets": {"press": [0, 0], "confirm": [0, 0], "static": [0, 0], "note": [0, 0]},
  "splash": "noteSplashes",              // optional
  "pixelImage": "noteskins/circles-pixel",    // optional, 4 x 5 cells of 17 px
  "pixelEnds": "noteskins/circles-pixel-ends" // optional, 4 x 2 cells of 7 x 6 px
}
```
A plain Psych note sheet (any `images/<name>.png` + `.xml` with the usual names) works as a skin too, so Psych
charts with `"arrowSkin": "NOTE_assets_xyz"` just work. Lanes for other key counts are made from the 4 directions
(the middle note uses `space`, or the Up arrow recoloured).

## Note Skin Editor (editor list → Note Skin Editor)
New / Open / Save / Save As (mods/images/noteskins, backups in backups/noteskins) / Use as my skin.
Sheet (pick from the game, or a .png + .xml from your computer, copied into mods), size, per direction which
animation is each part (found automatically; "…" lists the sheet's animations; frame counts shown, red when not
found), offsets, splash, pixel versions. Live preview with 4 and 7 keys.

## Note Editor (editor list → Note Editor)
Build a skin from separate PNG pictures: a grid of directions × parts, click a cell to choose its picture(s)
(several = an animation), or "Pick many…" to sort a whole folder by file names (left / down / up / right /
middle and resting / press / confirm / note / hold / end). Only the Note pictures are needed; the rest are made
for you. "Build skin…" writes the sheet, its .xml and the skin file into mods/images/noteskins and opens the
Note Skin Editor.
