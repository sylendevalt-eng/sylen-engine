# Newer triggers and chart editor tools (final build)

All of these go in the chart editor's events lane. Pick them in the event menu; each has its own form.
Psych Engine keeps them in the chart and ignores them.

## Screen Flash
A colour (or a picture) that fades in, holds and fades out.

| Setting | Saved as | Meaning |
|---|---|---|
| Layer | Value 1 `1`-`3` | Each layer is its own flash; a new flash on a layer replaces that layer's last one. |
| Colour / Picture | `color=FFFFFF` / `image=name` `fit=stretch\|fit` | A picture in `images/` instead of the colour. |
| Peak opacity | `alpha=1` | |
| Fade in / Hold / Fade out | `in=0 hold=0 out=0.5` | Seconds. `until` = stays on until the next flash on this layer. |
| Place | `place=top\|hud\|chars\|stage` | In front of everything / in front of the characters (behind the HUD) / behind the characters / behind the whole stage. |
| Blend | `blend=normal\|add\|multiply` | Add glows, multiply darkens. |
| Only move this layer | `move` | Doesn't flash; moves the layer to the new place (mid-song). |

- Triggers can work on the flash layers too: groups `flash`, `flash1`, `flash2`, `flash3`.
- With *Flashing lights* off in Options, flashes are much fainter.
- **Copy last** (Event tab) copies the settings of the last event of the same kind, handy for many flashes.
- **Song tab → Start covered**: the song starts behind a solid colour (layer 1) until the first flash on layer 1,
  for example a fade from black in the pre-song lane.

## Cinematic Bars
Bars slide in at the top and bottom, behind the HUD.
`in`/`out`, `size=12` (% of the screen height, each bar), `time=1 ease=`, `side=both|top|bottom`,
`color=000000` or `image=`, `tilt=` degrees, `arrows` (your arrows slide in away from the bars),
`hidehud` (health bar, icons and score fade while the bars are in). Group `bars`.

## Character Float
A character floats up and down (Dave & Bambi style). `amount=20` px, `speed=1`, `trail` (ghost copies,
`traillength=4 trailalpha=0.4`; off in low-end mode), `camfollow` (the camera follows the float; normally it keeps
aiming at where the character stands), `off` stops. Who: BF, Dad, GF or an added character, comma-separated.

## Health Drain
Each opponent note takes `note=1.5` % of the health bar, plus `second=` % every second. `kill` = it may kill you
(otherwise it stops just before). Value 1 `off` stops it. Works in the pre-song lane.

## Window
Shake the game window (`amount=10 time=0.5`), change its title (`text=My_title`, `_` = space) or put the title
back (`reset`). Windows; not in fullscreen or low-end mode. The window goes back when the song ends.

## Subtitles
Text on the screen: Value 1 is the text (`|` = new line), `time=3 size=28 color=FFFFFF pos=bottom|middle|top`.

## Add Character / Remove Character
Up to 30 more characters in a song.
- Value 1: the character file. `id=name` (used by triggers as a group, Character Camera, Remove Character and
  the note type), `side=opponent|player|gf`, `spot=` (one of the stage's **extra spots**), `x= y=` nudge.
- `sing=along`: sings with its side. `sing=marked`: only notes with the note type **Sing: name** (the chart
  editor lists one for each added character; in the Note Type Editor, *Who* can be a character).
- Their icons sit next to the side's icon, smaller the more there are, overlapping a little; past 8 a "+N"
  badge shows how many more.
- **Stage editor → Stage tab → Extra spots**: named places (name, X, Y) for added characters.
- Remove Character: by its id (blank = all of them).

## Change Key Amount
From that point the arrows change to a different number of lanes: Value 1 for both sides, or
`opponent=N player=N`; `time=0.4` = how long the switch takes (the old arrows fade while the new ones slide in).
- Under your arrows the keys that play them show for a moment (Options → *Key hints on key changes*).
- Chart editor: lanes a side doesn't have at that point are greyed out and take no notes; an orange line marks
  each change. Placing one where notes are close by warns you (players need a moment to adjust).
- Saving: notes are numbered with the largest key amount the song uses (written in the chart's `.claude.json`
  as `stride`), so other engines won't read such charts correctly.

## Character Camera: point
Value 1 `point`: the camera looks at a spot; X / Y are the spot itself. An added character's name works too.

## Pre-song events lane
Above section 1 there is a tinted strip, **Pre-song events**: it covers the countdown (5 beats). Only events
go there (saved with negative times, like Psych Engine). Its top row, **At load**, runs while the song loads,
before cutscenes, dialogue and the countdown (for example a black Screen Flash with *until*, or Cinematic Bars).
Playtesting from later in the song still runs them.

## Section names
Section tab → **Name** (e.g. Chorus, Drop 2): shown on the grid next to the section number. **Jump…** lists the
named sections.

## Pattern brush
Hold **B** and drag over the lanes: the stretch fills with the pattern picked in the **Brush** box (bottom bar,
next to the zoom): stream (no jacks), stairs up / down, roll, trill, jackhammer, zigzag, spiral.
- It uses the lanes you drag across, on the side where the drag started, in the snap you picked.
- It replaces the notes in that stretch, places taps only, uses *Place new notes as*, shows a preview while you
  drag, and is one undo step.

## Shader
A picture effect on a group (`camera`, `hud`, `bf`, `dad`, `gf`, a stage object, an added character…).
- `shader=name` loads `shaders/name.frag` (your mod first). Psych Engine shader files work as they are.
- Other `name=value` pairs set the shader's numbers (uniforms); `time=1 ease=smooth` eases them. A uniform
  called `iTime` counts the song's seconds by itself.
- `off` takes the shader off. Off in low-end mode. A shader with a mistake doesn't crash the game: it is turned
  off and the mistake goes to `logs/warnings.log`.
- Ready-made: **wave** (uAmount, uFrequency, uSpeed), **chromatic** (uAmount), **greyscale** (uAmount),
  **invert** (uAmount), **glitch** (uAmount), **vhs** (uAmount), **pixelate** (uSize), **vignette** (uAmount, uSize).
- In your own files, a line like `// default uAmount=0.5 uSpeed=2` gives the numbers a starting value.
- Shaders on the whole camera cost more on slow graphics cards than ones on a single character.
