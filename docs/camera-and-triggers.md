# Camera settings and triggers

## Camera settings (chart editor → Camera tab)
How the camera moves when it switches to Boyfriend or to the opponent. Each character has its own set;
anything left at its default behaves exactly like the original game.

| Setting | Default | Meaning |
|---|---|---|
| Move time (s) | 0 = default | How long the move to this character takes. Default = the original gradual follow. |
| Curve | Default | Linear (steady), Smooth (slow start and end), Snappy (fast, then settles), Instant (jumps). |
| Zoom | 0 = default | Zoom while this character has focus. Default = the stage's zoom. |
| Offset X / Y | 0 | Moves the camera for this character (negative X = left, negative Y = up). |

- **Reset … to default** puts one character back to the original behaviour.
- A curve with no move time takes 1 second.
- Every switch uses the settings of the character it switches to, so nothing carries over between them.
- To change settings part-way through the song: a **Camera Settings** event. Value 1 = `BF` or `Dad`,
  Value 2 = e.g. `time=0.5 ease=smooth zoom=0.9 x=20 y=-10` (only what you write changes; `default` resets all,
  `zoom=default` resets one). It applies from that point on, to that character only.
- Saved in the chart's `.claude.json` file. Psych Engine opens the chart normally (it ignores these settings).
- **Options → Graphics → Camera follows notes**: the camera leans about 25 px toward the note being sung.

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
| Show/Hide Group | `show` / `hide` / `toggle` | Instantly. |
| Pulse Group | `color=FFFFFF in=0.05 hold=0 out=0.3` | Flash a colour and back. |
| Follow Group | `target=bf x=1 y=1 time=5` | Copies another group's movement (`stop` ends it). |
| Camera Trigger | Value 1 `zoom` / `move` / `shake` / `flash` / `reset` | `zoom=1.2`, `x=500 y=300`, `shake=0.02`, `color=FFFFFF`, plus `time=`. `reset` = back to normal. |

**Who** (several separated by commas, e.g. `1, 2, bf`):
- built-in: `bf`, `dad`, `gf`, `stage` (all stage objects), `strums`, `playerStrums`, `opponentStrums`, `hud`
- any stage object's `name` from the stage file
- group numbers or names given in the stage file: add `"groups": [1, 2]` to a stage object
  (the stage editor, Stage 3, will set these without editing the file)

Timing follows the song clock. An editor test that starts mid-song first applies every earlier trigger
(and Camera Settings event) instantly, so the scene looks as it would at that point.
