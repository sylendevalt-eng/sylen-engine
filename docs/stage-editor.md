# Editors list and stage editor (Stage 3, Phase 3.1)

## Editors list
Press **7 in the main menu**. Every editor is listed with a short description; editors planned for later phases are
shown greyed with the phase they arrive in. Up/Down or the mouse, Enter or click to open, Esc = main menu. Closing an
editor comes back here. To add an editor: one entry in `EditorHubState.entries()`.

## Stage editor
Edits `stages/<name>.json` (Psych Engine 1.0 format). Objects are built by the same code the game uses
(`StageData.makeSprite` + `applyProps`), so the view matches the game. Fields the editor doesn't know are kept.
- **View:** click to select (topmost first), drag to move, the corner square resizes (keeps the shape; hold Alt for free),
  right- or middle-drag pans, wheel zooms, Home = game view. The yellow box = the game screen at the stage's zoom,
  around Girlfriend's camera spot (where a song starts).
- **Objects tab:** layers (top = furthest back; ★ = where a character is drawn), + Picture / + Animated / + Square, Copy,
  ▲ Back / ▼ Front, Delete; name, picture (… = searchable list of every picture, mods included; missing pictures show as
  red stand-ins), X/Y, size, parallax (1 = normal, less = further away, 0 = fixed to the screen).
- **Look tab:** opacity, angle, colour tint (6-digit hex), flips, smoothing, visible.
- **Anims tab** (animated objects): animations, frames from the sheet, speed, loop, frame order, offset, the one it
  starts with, ▶ Play.
- **Stage tab:** camera zoom, camera speed, folder, pixel stage, hide Girlfriend; which characters to preview (not saved).
- Characters: drag them in the view (or X/Y in the Objects tab) to set where they stand; saved as the stage's
  boyfriend / girlfriend / opponent positions.
- Keys: arrows nudge (Shift ×10), Del deletes, Ctrl+D duplicates, Ctrl+Z/Y undo/redo, Ctrl+S saves, Esc back.
- Saving: to the file it came from, or `mods/stages/<name>.json` for new stages (File → Save as…). The first save over an
  existing file keeps a copy in `backups/stages/`.
- Speed: changes reuse what's already loaded (only new pictures load), so undo/redo stay instant even with big sheets.

Coming in Phase 3.2: parallax preview (camera movement), camera markers per character, trigger groups, Test this Stage.
