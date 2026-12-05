# Camera settings and triggers

## Character Camera triggers (chart editor → Camera tab)
A **Character Camera** trigger says who the camera looks at (Boyfriend, the opponent or Girlfriend) and how it gets there.
Each trigger keeps its **own** settings, so two Boyfriend triggers can move differently.

- **Added for you**: when a chart opens, every turn change (the first section, and every section whose
  *Camera on player (must hit)* differs from the one before) gets a trigger with default settings. Changing a
  section's Must hit later adds or updates the trigger on that turn. Triggers you put anywhere else are left alone.
- **Default settings = the original game**, so older charts play exactly as before.
- Once a chart has these triggers, they decide the camera; the sections' Must hit no longer moves it.
- Edit a trigger in the **Camera tab** (◀ Previous / At playhead / Next ▶ to pick one) or the **Event tab**
  (same menu). In the events lane they show as *Camera → Boyfriend* (blue), *Camera → Opponent* (purple) or
  *Camera → Girlfriend* (pink). Girlfriend triggers are only ever added by you; the automatic ones never replace them.

| Setting | Default | Meaning |
|---|---|---|
| Character | from the turn | Boyfriend, Opponent or Girlfriend. |
| Move time (s) | off = original | How long the move takes. Off = the original gradual follow. |
| Curve | Original | Linear (steady), Smooth (slow start and end), Snappy (fast, then settles), Instant (jumps). |
| Zoom | off = the stage's zoom for that character | Zoom while this trigger is in charge. Off = the zoom set for that character in the stage editor's Camera tab (the stage zoom unless one was set). |
| Offset X / Y | 0 | Moves the camera (negative X = left, negative Y = up). |

Saved as an event: Value 1 = `BF`, `Dad` or `GF`, Value 2 = e.g. `time=0.5 ease=smooth zoom=0.9 x=20 y=-10`
(blank = all default). Psych Engine keeps the event and ignores it.

**Older SylenEngine charts** (song-wide Camera tab settings in `.claude.json`, and *Camera Settings* events):
when such a chart opens in the editor, those values are copied into each trigger's own settings (a Camera Settings
event that changed the camera of the character who had it at that moment becomes an extra trigger at that time),
then removed. This is one undoable step; save to keep it. Until converted, the game still reads the old settings.

## The beat bumps (Scale Group on camera and hud)
The zoom on the beat is now two repeating **Scale Group** triggers: one on `camera` (`bump scale=1.015 every=4`)
and one on `hud` (`bump scale=1.03 every=4`). New charts get them at the opponent's first note. `every=0` stops
them. Older charts' **Beat Zoom** events are turned into these when the chart loads (see *Older triggers*).
A chart without them plays the original beat zoom.

## Position Swap (event, Phase 3.3)
Boyfriend and the opponent change places and/or the note lanes change sides. You always play Boyfriend's notes.

| Setting | Saved as | Meaning |
|---|---|---|
| What swaps | Value 1 `both` / `characters` / `notes` | Characters, the lanes (with the health bar and icons), or both. |
| Swap | `to=swap` / `to=back` (blank = switch) | Blank: each part switches, so a second trigger puts everything back. `swap` / `back` always end in that state. |
| Time (s) | `time=1` | How long it takes (0 = instant). |
| Curve | `ease=smooth` | linear, smooth, snappy, instant. |
| Keep facing the same way | `noturn` | Normally they turn to face each other halfway through; ticked = they don't. |

- Characters swap by their middles (side to side) and where they stand (up and down), so different sizes line up.
  Each side moves to where the other one is right now, so it adds up with Move Group triggers.
- Turned characters are drawn mirrored; their left / right poses swap so a left arrow still points left on screen.
- Lanes: each of your lanes goes to the matching opponent lane's place. In middlescroll your lanes stay in the
  middle (only characters swap).
- Health bar: every swap (characters, lanes or both) switches it to the other side. Boyfriend's colour and the
  icons slide across with the swap's time and curve; the icons turn round halfway.
- The camera follows the character it is on, during and after the swap (also when a Move Group moves a character).
- Scrubbing in the preview, editor tests from the middle and F5 reloads land in the right state.

## Event menus
Selecting an event shows a menu made for its type (dropdowns, number boxes, tick boxes, colour boxes) in the
Event tab. Number boxes with a tick box: unticked = the default. *Show raw values* shows the two plain values
that are actually saved. Character, sound, animation and group fields have a **…** button that opens a
searchable list.

## Searchable lists
Player / Opponent / Girlfriend / Stage (Song tab), event fields, and the character editor's Open (Ctrl+O) and
Health icon use a list you can type into: typing filters (names starting with the text first), Up/Down + Enter or
a click picks, Esc cancels. Each entry shows where it comes from (base game or the mod's folder). A name that
doesn't exist is marked **MISSING** in red in the list, and the Song tab label turns red: "Stage (missing!)".
Typing a name that isn't listed and pressing Enter still uses it.

## Live preview (chart editor → View → Live preview)
A small window with the real game scene: stage, characters (they sing the chart's notes), Character Camera
triggers, beat zoom, camera triggers and group triggers. It uses the same code as the game.
- Follows the playhead: play, pause, scrub (jumping while paused shows the exact moment, even half-way through
  a camera move), speed changes.
- Header buttons: Play/Pause, Restart (from the start), Top/Bottom (which corner), Hide.
- It only reads the chart; nothing it shows is saved. Off by default (it loads a stage, which costs memory).

## Triggers (Geometry Dash style)
Trigger events go in the chart editor's events lane like any other event (Psych keeps them in the chart and
ignores them). Value 1 = **who**, Value 2 = the settings. `time=` is in seconds (0 or none = instant),
`ease=` linear / smooth (default) / snappy.

| Event | Value 2 example | What it does |
|---|---|---|
| Move Group | `x=100 y=0 time=1` | Moves by that many pixels. Moves add up. |
| Rotate Group | `angle=90 time=1` | Turns by that many degrees. Adds up. |
| Scale Group | `scale=1.5 time=1` | Resizes to that size (1 = normal). |
| Fade Group | `alpha=0.5 time=1` | See-through (0) to solid (1). |
| Colour Group | `color=FF0000 time=1` | Tint. `FFFFFF` = normal colours. |
| Follow Group | `target=bf x=1 y=1 time=5` | Copies another group's movement (`stop` ends it). |

Extra settings:
- **Move Group** `reset`: back to where it started.
- **Scale Group / Colour Group** `bump`: jump to the size / colour at once and ease back (`time=` is the way back;
  none = 3/4 of a beat). `every=4`: repeat every 4 beats until a trigger with `every=0` (or `stop`).
- **Fade Group** `alpha=toggle`: the opposite of now. Time 0 = at once. Fully invisible things aren't drawn.
- **camera** group: Move / Rotate / Scale / Fade / Colour Group add on top of the normal camera following
  (Scale 1.1 = 10% closer).

### Older triggers
These were replaced by more general ones. Charts that use them are converted when they load (in the editor
and in the game); save in the editor to keep the change:

| Old | Becomes |
|---|---|
| Beat Zoom | Scale Group bumps on `camera` and `hud` (`every=0` for off) |
| Camera Trigger zoom / move / shake / flash / reset | Scale Group `camera` / Character Camera *point* / Screen Shake / Screen Flash / Scale Group `camera` scale=1 |
| Pulse Group | Colour Group `bump` |
| Show/Hide Group | Fade Group `alpha=1`, `0` or `toggle`, time 0 |

### Psych events
Psych Engine's own events (Hey!, Add Camera Zoom, Camera Follow Pos, Play Animation…) are kept as they are,
in the folded **Psych events…** entry of the event menus. Stage events (Philly Glow, Kill Henchmen…) only show
on their own stage. **Play Animation** can now take several characters (`Dad, BF`) and a time after the name
(`hey, 1.5` = back to idle after 1.5 s).

**Who** (several separated by commas, e.g. `1, 2, bf`):
- built-in: `bf`, `dad`, `gf`, `stage` (all stage objects), `camera`, `hud`, `strums`, `playerStrums`, `opponentStrums`,
  one arrow (`opponent arrow 1`, `boyfriend arrow 3`), `flash` / `flash1`-`flash3`, `bars`, `extras`, an added character's name
- any stage object's `name` from the stage file
- group numbers or names given in the stage file (`"groups": [1, 2]` on a stage object or a character's ★ layer);
  set them in the stage editor's Objects tab → Groups

Timing follows the song clock. An editor test that starts mid-song first applies every earlier trigger
(and camera event) instantly, so the scene looks as it would at that point.


## Newer triggers (final build)
See [new-triggers.md](new-triggers.md): Screen Flash, Cinematic Bars, Character Float, Health Drain, Window,
Subtitles, Add / Remove Character, Change Key Amount, and the pre-song events lane.
