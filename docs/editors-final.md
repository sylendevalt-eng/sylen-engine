# Mods, editors and helpers (final build)

## Saving into your mod
At the top of the **Editors** list: **Working on:** picks the mod your editors save into, **New mod…** makes one,
**Export ZIP…** packs the mod for sharing (`exports/`).
- Every editor saves into that mod. The game's own files are never changed: editing one of them saves a copy
  in the mod, which then replaces it while the mod is on.
- Your own settings (Options) are not part of any mod.

## Notes and HUD editors
- **Notes**: tabs *Skins*, *From pictures* (make a skin from images) and *Note types*.
- **Note skin template**: the game's `templates` folder has `note-skin-template.png` (and a pixel one, where each
  small square is one pixel), examples filled with the game's arrows, and *How to make a note skin.txt*. Draw in
  the boxes, then Notes → From pictures → **Use a template drawing…** fills the cells; **Build skin…** makes it.
  Columns: Resting, Pressed 1–2, Lit up 1–2, Note, Hold, Hold end. Only one Pressed / Lit up frame drawn = a small
  automatic squish / pop is added before it. Drawings on the first (6-column) template still work.
  (`tools/note_template.py` makes the templates.)
- **HUD**: tabs *Countdown*, *Song card* and *Mod HUD* (the HUD layout a mod gives its songs).
- **Options → My HUD layout & icon bop**: your own HUD layout and the icon bop (style, size, every N beats,
  speed, tilt).
- **Character editor → Icon** tab: the health icon's three faces (normal, losing, winning), pixel, colour.

## Weeks & Freeplay editor
- Weeks list (your mod's weeks: ↑ ↓ change the order in story mode and Freeplay).
- Week name, story text, difficulties, the week before it (locking), locked at the start, hidden until unlocked,
  hide in story mode / Freeplay, background, title picture.
- Songs: name, Freeplay icon, Freeplay colour, order. The artist under the song name in Freeplay comes from the
  song's *Song card* settings.
- Menu characters: pick from the list, **From a game character…** (uses the character's real spritesheet, not an
  outline), or **Import a spritesheet…**. **Edit** sets the idle and "picked" animations, size, place and flip.
  The preview shows the story menu as it will look.

## Menus editor
- **Main menu**: button order and which are shown, background picture and tint, flash colour, version text
  (`{engine}`, `{fnf}` become the version numbers).
- **Title screen**: logo (picture or animated sheet, place, size, bump), dancer (Girlfriend, your own, nobody),
  Press Enter picture and place, background, music and BPM, **Intro steps** (what shows on each beat) and
  **Random lines** (`data/introText.txt`).
- **Credits**: your mod's credits (sections, names, roles, icons, links, colours). They show before the game's.
  Format: Psych Engine's `data/credits.txt`.
- **Game over**: styles with the dying character, death sound, loop music, retry sound, BPM and zoom; each used
  for some songs or players (otherwise *pixel* on pixel stages, *default* elsewhere). Psych chart fields
  (gameOverChar, gameOverSound, gameOverLoop, gameOverEnd) still work on top.
- **Try it** opens the real screen (save first).

## Cutscene editor
A cutscene is a timeline of steps played on the song's real stage: animation, move, camera (character, object or
a spot, zoom, curve), sound, music, stop music, show / hide (with a fade), add picture, dialogue (waits until it is
done), fade screen, flash, wait for Enter, video, end.
- *Before song* (`data/<song>/cutscene.json`) and *After song* (`cutsceneEnd.json`).
- They play in story mode, and in Freeplay with Options → *Dialogue & cutscenes in Freeplay*.
- Enter skips (can be turned off); the HUD hides while it plays (can be turned off).
- The preview shows any moment on the timeline (drag on it, or Play). Sounds, dialogue and videos only play in the
  game: **Test in game** (Esc comes back).
- Videos: `.mp4` in `videos/` (Import a video… copies one into your mod). The Windows download includes the video
  player (libVLC, about 21 MB more).

## Modchart editor
One modchart per song (`data/<song>/modchart.json`), shared by all difficulties.
- **Moves**: from a beat, over some beats, with a curve: Move X / Move Y / Angle / Size / See-through of every
  arrow, one side or one arrow. They are changes from the normal places, so downscroll (up / down flip) and
  middlescroll work. Moves of every arrow, a side and one arrow add up.
- **Effects** (from beat to beat, strength, speed): wave, drunk, tipsy, spin, beat bounce, flip, swap sides,
  mirror lanes, hidden, sudden, stealth, tornado, bumpy, shake, mini, big, confusion. They fade in and out over
  half a beat. Low-end mode makes them gentler and turns off shake.
- The preview uses the song's real notes and the same maths as the game. **Test from here** plays the song from
  the playhead with the bot (Esc comes back).
- Options → **Modcharts** off: songs play with still arrows.

## Finding bugs
- `logs/latest.log`: everything the game wrote this run (the one before is `logs/previous.log`);
  `logs/warnings.log`: just the warnings and errors.
- A crash saves `crashes/crash-<date>.txt` (what happened, where in the code, what song / screen) and says so
  before the game closes.
- **F10 = Report a bug**: makes `bug-reports/report-<date>.zip` with a screenshot, the logs, your settings and
  what was playing. Send it with a few words about what you were doing.
- **Mistakes in mod files** show a small note in the bottom-left corner (which file, what's wrong, what the game
  does instead, e.g. "characters/x.json has a mistake: Boyfriend is shown instead"), once per file. Broken
  characters, stages, charts, dialogue, cutscenes, modcharts, week files and note skins no longer crash the game;
  silly values (BPM 0 or a billion, a hold note hours long, text where a number belongs) are fixed or limited.
  Freeplay / Story mode say when a chart exists but can't be read.
- A **Loading…** screen with the song's name shows while a song loads (instead of a black screen).
- For developers: `tools/test/stress.sh [secs] [seed]` opens 30 screens and presses random keys, clicks, drags and
  types strange values into fields (repeatable with the seed); `tools/test/broken.sh` plays and opens everything
  with a mod full of broken files (`tools/test/make_broken_mod.py`) and fails on a crash or a frozen black screen.

## The name
Claude Engine is now **SylenEngine**. The first time it starts it copies your old saves (settings, scores,
keybinds) over; the old folder is kept.

## Gameplay changers
**Ctrl** in Freeplay, or **Gameplay Changers** in the pause menu (a change restarts the song):
scroll speed (the chart's speed times N, or one fixed speed), song speed (0.5x - 2x; the music's pitch changes
too), health gain, health loss, instakill on miss, practice mode, botplay. **R** puts the picked one back to normal.
Botplay and practice mode don't save scores; with the others the score still saves and the results screen lists
the changers that were on.

## Reset score
**R** in Freeplay (the picked song and difficulty) or in story mode (the picked week and difficulty), then Yes.

## Moving the rating and combo numbers
Options → **My HUD layout & icon bop**: drag the *Rating pop-up* and *Combo numbers* pieces. A mod's HUD
layout (Editors → HUD → Mod HUD) can place them too.
