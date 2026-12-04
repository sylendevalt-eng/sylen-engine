# HUD editors (Stage 3, Phase 3.9)

All four editors are in the editor list (key 7 in the main menu). The HUD Layout Editor is also in
Options → HUD → HUD layout.

## HUD Layout Editor
Move, resize and restyle the HUD over a stage, with pretend gameplay running: health swinging, the score
filled in, the song time passing, the icons bopping.

- **Pieces:** health bar (the icons always stay on it and move with it), score line, time bar, judgement
  counter, Botplay / Practice text, rating pop-up ("Sick!"), combo numbers. The arrows are not moved here;
  that is for the Modchart Editor (Phase 3.11).
- **Changing a piece:**
  - Click it, then drag it. The arrow keys nudge it (Shift = 10 px). The mouse wheel changes its size.
  - For the health bar, size = length and Shift+wheel = thickness.
  - The panel also has: Move X / Y, Size, thickness (health bar), See-through, Shown, and text colour
    (text pieces).
  - **Reset this piece** / **Reset everything** put things back.
- **Score line shows:** tick Score, Misses, Accuracy, Rating, FC.
- **Time bar:** song name + time left (normal), time left, time passed, song name, or hidden.
- **Bar picture:** your own health bar picture (any picture in images/). The bar fills inside it.
- **Downscroll:** one layout works for both scroll directions; up/down moves flip by themselves.
  Tick **Preview downscroll** to see it.
- **Saving:**
  - **Save (my HUD)** (Ctrl+S): your HUD, used in every song.
  - **Save as file…**: a mod's HUD for every song (`mods/data/hud.json`) or one song's
    (`mods/data/<song>/hud.json`). A song's file wins over the mod's, and a mod's wins over yours unless
    Options → HUD → **Always use my HUD** is on.
- **Test in a song:** plays a song with the layout you are editing (saved or not). Esc comes back.
- **Icon bop options…:** opens Options → HUD.
- Tab hides the panel.
- The rating pop-up and the combo numbers live in the stage, so they move with the camera in a song.
  The preview shows them where they'd be with the camera at rest.

## Icon bop (Options → HUD)
Your own setting; a mod's HUD can't change it.
- **Psych:** a smooth bounce (20% bigger).
- **Classic:** the original game's quick bump.
- **None:** no bop.
- **Custom:** uses these settings:
  - **size** (%)
  - **every** (beats)
  - **speed** (how fast it shrinks back, 1-20)
  - **tilt** (degrees, left/right on each bop)

## Countdown Editor
Countdown styles are saved in `data/countdowns/<name>.json`. **Normal** and **Pixel** are built in
(read-only; **Make a copy**).
- A picture and a sound for each step: 3, 2, 1 and Go. "3" has no picture normally, but you can add one.
- **Movement:** slide down (the original), pop, fade, or none.
- **Size**, **Move X / Y**, **Volume**.
- **Pixel art:** 6× bigger with sharp pixels, for small pictures like Week 6's.
- The preview plays the countdown at 100 BPM, again and again (or once).
- A song picks a style in the chart editor's Song tab, **Countdown style**. Empty = automatic: Pixel on pixel
  stages, otherwise Normal. The Countdown event uses the song's style too.

## Health Icon Editor
- An icon has a **normal** face, a **losing** face (health below 20%) and an optional **winning** face
  (above 80%). Each face is 150 × 150; **From PNG…** fits any picture into that box.
- A losing face is optional too: without one, the normal face is used.
- **Pixel art:** sharp pixels. Icons whose names end in `-pixel` are always sharp.
- The preview shows the icon on the health bar, with the health swinging by itself or set by hand, and
  your icon bop.
- **Save** writes `mods/images/icons/icon-<name>.png`. Icons with a winning face are 450 × 150, like
  Psych Engine's.
- **Use for character:** that character uses this icon.
- **Use icon colour:** the character's health bar colour is taken from the icon.
- Both change the character's file in `mods/characters/`. The game's own file is never changed. Old files
  are copied to `backups/` first.

## Song Info Editor (song credit card)
The card shows when a song starts: the song's name, **by** the artist, **Chart:** the charter, and an
extra line. You can turn it off in Options → HUD → Song credit card. It doesn't show in chart editor tests
or after Jump to Time.

- **This song:**
  - Artist, Charter, Extra line, and the card style.
  - Saved in `data/<song>/songinfo.json`, next to the song's charts, for all difficulties.
  - The base game's songs come with their artist filled in.
- **Card styles:**
  - Built in (read-only; **Make a copy**): **Slide in** (a box from the left), **Top banner**,
    **Centre fade**.
  - Settings: back colour and how see-through it is, text colour, artist colour, size, seconds on screen,
    Move X / Y.
  - Your styles are saved in `data/songcards/<name>.json`.
- **Preview (P)** hides the panel and plays the card.
- In low-end mode the card fades in and out instead of sliding.

## When something is missing
A HUD file that can't be read, a missing bar picture, countdown picture, countdown sound or card style:
the game uses the normal one and shows a small yellow warning at the top-left for a few seconds.
