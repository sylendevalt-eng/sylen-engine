# Background effects (Stage 3, Phase 3.4)

Dave & Bambi style effects for any stage object or character. They use the same formulas as D&B
(and Psych mods built on it, such as "manny edition", whose `addGlitchEffect(picture, speed, frequency)` is the
glitch wave), so the same numbers give the same look.

| Effect | Looks like | Defaults (strength / speed / frequency) |
|---|---|---|
| Glitch wave (`glitch`) | the wavy "3D" background | 0.1 / 2 / 2 (D&B stages use frequency 2, 6 or 9) |
| Pulse (`pulse`) | colours scramble | 0.5 / 2 / 5 |
| Distort outline (`distort`) | a glitchy dark outline that wobbles | 0.03 / 2 / 10 |

All three can be on the same picture at once. On spritesheets the effect stays inside the current frame
(no bits of neighbouring frames show up).

## In the stage editor
Look tab → *Effects (Dave & Bambi style)*: tick an effect, set its strength, speed (negative = the other way) and
frequency. The view shows it live; undo works as usual. Characters (★ rows) can have effects too.
Saved on the object as `"effects": [{"type": "glitch", "amount": 0.1, "speed": 2, "frequency": 6}]`.

## During a song: the Stage Effect event
Value 1 = who (group names, object names, `bf`, `dad`, `gf`; blank = the whole stage).
Value 2 = `type=glitch amount=0.1 speed=2 frequency=6 time=1 ease=smooth for=0 out=1 reverse`

- `amount`: the strength to go to (0 = off), reached over `time` seconds with the `ease` curve.
- `speed` / `frequency`: change them (left out = keep the current ones). `reverse` = waves run the other way.
- `for`: 0 = stays until another event changes it; otherwise it fades back off after that many seconds, over `out`.
- Effects add up with every other trigger, and scrubbing / mid-song tests land in the right state.

## Low-end mode
Options → Low-end mode skips the shader: glitch wave and distort make the picture sway a little, pulse shifts
its colours. Much cheaper, still visibly "alive".
