# Claude Engine – Character Editor

## Opening it
- From the chart editor: **Tools → Character editor…** (opens the song's opponent). **File → Exit** goes back to the chart, unsaved chart changes included.
- (A key in the main menu and during songs comes with the developer menu, Stage 8.)

## Screen
| Area | What it does |
|---|---|
| Left: **Character** tab | Spritesheet, scale, flip, smoothing, pose hold time, position, camera offset; which spot to preview in, the stage, and the other characters shown |
| Left: **Animation** tab | Pick / add / copy / rename / delete animations; which frames they use, speed (FPS), loop, frame order, offset; ghost pose; quick preview buttons (idle, sing, miss, hey, dance) |
| Left: **Look** tab | Health icon (normal + losing face), health bar colour (or **From icon**), note splashes, costumes |
| Middle | Live preview on a real stage with the other characters. Red cross = where the game camera looks at this character; white box = what the game shows |
| Bottom | The frames of the current animation |

## Mouse and keys
- **Drag the character** → lines up the current pose (changes the animation's offset). Use the faded **ghost** pose to match it.
- **Shift + drag** → moves the whole character (position).
- Right-drag pans, mouse wheel zooms, **R** resets the view.
- Arrow keys nudge the offset by 1 (Shift: 10). **Space** play/pause, **, .** previous/next frame, **W / S** previous/next animation, **G** ghost on/off.
- **Ctrl+Z / Ctrl+Y** undo/redo, **Ctrl+S** save, **Ctrl+O** open, **F1** help.

## Frames (bottom strip)
Click a frame to see it. **Move earlier / later** reorders, **Hold longer** shows a frame one step longer, **Remove** drops it, **Reset order** uses all frames again. (This edits the animation's frame list, the "indices" in the file.)

## Making a character from separate pictures
**File → Import poses from PNG pictures…**, then pick all the pictures at once.
- Pictures are grouped by name: `idle_1.png`, `idle_2.png` → idle; `left.png` → singLEFT; `down`, `up`, `right`, `left_miss`, `hey`, `danceLeft`… are recognised too. Any other name becomes an animation with that name.
- **Lining up:** *Feet* (default for pictures of different sizes) puts every pose's feet in the same place; *Centre* uses the middle of the figure; *Keep picture positions* (default when all pictures are the same size) keeps them where they were drawn.
- Drag a picture (or use the arrow keys) to fix one by hand; the faded blue pose is the first picture.
- **Create spritesheet** writes `mods/images/characters/<name>.png` + `.xml` and adds the animations.

## Saving and testing
- Characters are saved as Psych Engine character files. Game characters are saved where they are (`assets/characters/`); new ones go to `mods/characters/<name>.json`. The first time a file is overwritten, the original is copied to `backups/characters/`.
- **Test → Play a song with this character…** saves, then plays the chosen song with the character in the spot you're previewing. **Esc** comes back.

## Costumes
A costume is its own character file (e.g. `bf-christmas`) marked `"costume_of": "bf"`. **Look → Make a costume of this character…** copies the current character; then pick its new spritesheet. Charts choose a costume by its name, exactly like any character (Psych Engine reads these files too).

## Supported files
- Spritesheet picture: `.png`
- Animation data next to it: Sparrow / Adobe Animate **.xml**, sprite-sheet-packer **.txt**, TexturePacker or Aseprite **.json** (hash or array)
- Several sheets for one character: `"image": "characters/a,characters/b"`

**Not supported yet:** Adobe Animate "texture atlas" export (`Animation.json` + `spritemap`), GIF or video import, per-frame offsets inside one animation (offsets are per animation, as in Psych; per-frame placement is baked into the spritesheet by the pose importer).

## Claude Engine extras in character files (Psych ignores them)
- `"note_splash"`: `"none"` turns this character's note splashes off; a picture name in `images/` uses a different splash sheet.
- `"costume_of"`: the main character this costume belongs to (editor grouping).
