# Editors list and stage editor (Stage 3, Phases 3.1 and 3.2)

## Editors list
Press **7 in the main menu**. Every editor is listed with a short description; editors planned for later phases are
shown greyed with the phase they arrive in. Up/Down or the mouse, Enter or click to open, Esc = main menu. Closing an
editor comes back here. To add an editor: one entry in `EditorHubState.entries()`.

## Stage editor
Edits `stages/<name>.json` (Psych Engine 1.0 format). Objects are built by the same code the game uses
(`StageData.makeSprite` + `applyProps`), so the view matches the game. Fields the editor doesn't know are kept.
- **View:** click to select (topmost first), drag to move, the corner square resizes (keeps the shape; hold Alt for free),
  right- or middle-drag pans, wheel zooms. The yellow box = the game screen seen from the chosen camera spot, at its zoom.
  Home or 2 = Girlfriend's camera (where a song starts), 1 = opponent's, 3 = Boyfriend's.
- **Objects tab:** layers (top = furthest back; ★ = where a character is drawn), + Picture / + Animated / + Square, Copy,
  ▲ Back / ▼ Front, Delete; name, picture (… = searchable list of every picture, mods included; missing pictures show as
  red stand-ins), X/Y, size, parallax (1 = normal, less = further away, 0 = fixed to the screen).
- **Look tab:** opacity, angle, colour tint (6-digit hex), flips, smoothing, visible.
- **Anims tab** (animated objects): animations, frames from the sheet, speed, loop, frame order, offset, the one it
  starts with, ▶ Play.
- **Camera tab:** stage zoom, camera speed, and for Boyfriend / opponent / Girlfriend: Look (jump the view there),
  offset X/Y (the stage's `camera_boyfriend` / `camera_opponent` / `camera_girlfriend`) and zoom (0 = the stage zoom).
- **Stage tab:** folder, pixel stage, hide Girlfriend; which characters to preview (not saved).
- Characters: drag them in the view (or X/Y in the Objects tab) to set where they stand; saved as the stage's
  boyfriend / girlfriend / opponent positions.
- Keys: arrows nudge (Shift ×10), Del deletes, Ctrl+D duplicates, Ctrl+Z/Y undo/redo, Ctrl+S saves, Esc back.
- Saving: to the file it came from, or `mods/stages/<name>.json` for new stages (File → Save as…). The first save over an
  existing file keeps a copy in `backups/stages/`.
- Speed: changes reuse what's already loaded (only new pictures load), so undo/redo stay instant even with big sheets.

## Phase 3.2 additions
- **Parallax preview** (top bar button, View menu or P). Off (default): every layer stays where it is placed, easier to
  line things up. On: layers move at their parallax speeds like in the game. The editor's view is smaller than the game
  screen, so far layers are corrected by that difference: centred on a camera spot (1 / 2 / 3), the yellow box shows
  exactly what the game shows (checked against in-game screenshots of Philly).
- **Camera markers:** a cross per character (blue Boyfriend, purple opponent, pink Girlfriend), computed with the game's
  own code (`SongScene.cameraPoint`). Drag a cross to move that camera spot; the label shows its zoom when it has its own.
  View → Show camera markers hides them.
- **Per-character zoom** (new optional stage fields `camera_boyfriend_zoom`, `camera_opponent_zoom`,
  `camera_girlfriend_zoom`; missing or 0 = `defaultZoom`, so older stages behave as before). In songs, when the camera
  goes to a character it uses that zoom unless the Character Camera trigger sets its own. Older charts (Must hit camera)
  use it too.
- **Girlfriend camera:** Character Camera triggers can now target Girlfriend (chart editor: Character → Girlfriend).
  The automatic triggers still follow who sings and never replace a Girlfriend trigger. The song's start camera adds the
  stage's `camera_girlfriend` offset (Psych does the same).
- **Trigger groups:** Objects tab → Groups (comma-separated, e.g. `sky, front`) or the … button: join / leave groups,
  New group, Rename a group (renames it on every object), Show a group's members (green boxes). Characters can be in
  groups too (saved on their ★ layer as `"groups"`). Triggers aimed at a group's name affect every member.
- **Test this Stage** (top bar or File menu): pick a song; it plays with its own characters on this stage, unsaved
  changes included (the files are not touched). Esc or the end of the song returns to the stage editor with everything
  as it was (changes, undo history, view, tab). No score is saved and you can't get a game over.
