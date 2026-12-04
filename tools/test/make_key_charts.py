"""Make test charts for every key count from Bopeebo / Senpai, in their own folders so they never show up
as extra difficulties of the real songs (written into the build's mods folder, never into the repo):
mods/data/keytest-<song>/keytest-<song>-<k>k.json plus the .claude.json with the key count.
The chart's song name stays the original, so the original audio plays."""
import json, os, sys, random
bin_dir = sys.argv[1]
for song in ["bopeebo", "senpai"]:
    raw = open(os.path.join(bin_dir, "assets/data", song, song + "-hard.json")).read().strip()
    src = json.JSONDecoder().raw_decode(raw)[0]["song"]  # some FNF charts have junk after the JSON
    out_dir = os.path.join(bin_dir, "mods/data", "keytest-" + song)
    os.makedirs(out_dir, exist_ok=True)
    for k in range(1, 10):
        if k == 4:
            continue
        random.seed(k)
        d = json.loads(json.dumps(src))
        for sec in d["notes"]:
            for n in sec["sectionNotes"]:
                side = int(n[1]) // 4
                n[1] = side * k + random.randrange(k)
        json.dump({"song": d}, open(os.path.join(out_dir, f"keytest-{song}-{k}k.json"), "w"))
        json.dump({"keys": k}, open(os.path.join(out_dir, f"keytest-{song}-{k}k.claude.json"), "w"))

# A split-vocals test song ("keytest-split"): Bopeebo with the vocals as separate player/opponent files,
# and a -150 ms audio offset, for checking the song clock and per-side muting.
import shutil
song_dir = os.path.join(bin_dir, "mods/songs/keytest-split")
os.makedirs(song_dir, exist_ok=True)
shutil.copy(os.path.join(bin_dir, "assets/songs/bopeebo/Inst.ogg"), os.path.join(song_dir, "Inst.ogg"))
for side in ["Player", "Opponent"]:
    shutil.copy(os.path.join(bin_dir, "assets/songs/bopeebo/Voices.ogg"), os.path.join(song_dir, f"Voices-{side}.ogg"))
raw = open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip()
d = json.JSONDecoder().raw_decode(raw)[0]
d["song"]["song"] = "keytest-split"
d["song"]["offset"] = -150
out_dir = os.path.join(bin_dir, "mods/data/keytest-split")
os.makedirs(out_dir, exist_ok=True)
json.dump(d, open(os.path.join(out_dir, "keytest-split.json"), "w"))

# Camera settings + triggers test song ("keytest-fx"): Bopeebo with custom camera per side
# (.claude.json) and one of every trigger event.
out_dir = os.path.join(bin_dir, "mods/data/keytest-fx")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
ev = [[2000, "Move Group", "bf", "x=-300 time=1"], [4000, "Rotate Group", "dad", "angle=360 time=2 ease=linear"],
      [4000, "Colour Group", "stage", "color=FF4444 time=1"], [6000, "Scale Group", "gf", "scale=1.3 time=0.5 ease=snappy"],
      [7000, "Fade Group", "hud", "alpha=0.4 time=1"], [8000, "Pulse Group", "bf", "color=00FFFF"],
      [9000, "Camera Trigger", "zoom", "zoom=1.4 time=1"], [10000, "Camera Trigger", "shake", "shake=0.01 time=0.3"],
      [11000, "Camera Trigger", "reset", ""], [11000, "Follow Group", "gf", "target=bf x=1 y=0 time=3"],
      [11500, "Move Group", "bf", "x=300 time=1"], [12000, "Show/Hide Group", "gf", "hide"], [12500, "Show/Hide Group", "gf", "show"],
      [13000, "Camera Settings", "bf", "time=0.3 ease=snappy zoom=1.1"]]
d["song"]["events"] = [[t, [[n, a, b]]] for t, n, a, b in ev]
json.dump(d, open(os.path.join(out_dir, "keytest-fx.json"), "w"))
json.dump({"keys": 4, "camera": {"bf": {"time": 1, "ease": "smooth", "zoom": 1.3, "y": -50}, "dad": {"ease": "instant", "zoom": 0.7}}},
          open(os.path.join(out_dir, "keytest-fx.claude.json"), "w"))

# Character Camera triggers + Beat Zoom test song ("keytest-bz"): Bopeebo with a trigger at every turn
# (opponent: instant, zoom 0.7; Boyfriend: 1 s smooth, zoom 1.3), beat zoom off at 4.8 s, strong zoom on
# every beat from 9.6 s, back to the original from 14.4 s.
out_dir = os.path.join(bin_dir, "mods/data/keytest-bz")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
ev, prev, t = [], None, 0.0
for sec in d["song"]["notes"]:
    bf = bool(sec.get("mustHitSection", True))
    if bf != prev:
        ev.append([t, [["Character Camera", "BF" if bf else "Dad", "time=1 ease=smooth zoom=1.3" if bf else "ease=instant zoom=0.7"]]])
    prev = bf
    t += sec.get("lengthInSteps", 16) * 60000 / d["song"]["bpm"] / 4
ev += [[4800, [["Beat Zoom", "off", ""]]], [9600, [["Beat Zoom", "on", "game=0.05 hud=0 every=1 speed=2"]]], [14400, [["Beat Zoom", "default", ""]]]]
d["song"]["events"] = sorted(ev, key=lambda e: e[0])
json.dump(d, open(os.path.join(out_dir, "keytest-bz.json"), "w"))

# Custom character test ("hudtest"): Bopeebo against "testguy", a mod character (Pico's sprites) with its own
# health icon in mods/images/icons and a gold health bar colour.
import shutil
os.makedirs(os.path.join(bin_dir, "mods/characters"), exist_ok=True)
os.makedirs(os.path.join(bin_dir, "mods/images/icons"), exist_ok=True)
c = json.load(open(os.path.join(bin_dir, "assets/characters/pico.json")))
c["healthicon"] = "testguy"
c["healthbar_colors"] = [255, 200, 0]
json.dump(c, open(os.path.join(bin_dir, "mods/characters/testguy.json"), "w"))
shutil.copy(os.path.join(bin_dir, "assets/images/icons/icon-pico.png"), os.path.join(bin_dir, "mods/images/icons/icon-testguy.png"))
out_dir = os.path.join(bin_dir, "mods/data/hudtest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["player2"] = "testguy"
json.dump(d, open(os.path.join(out_dir, "hudtest.json"), "w"))

# Dialogue test song ("dlgtest"): Bopeebo with Psych-format dialogue before (normal box, Boyfriend/Dad/
# Girlfriend portraits, an angry line, a slow line, a missing portrait, music) and after (pixel box).
out_dir = os.path.join(bin_dir, "mods/data/dlgtest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
json.dump(d, open(os.path.join(out_dir, "dlgtest.json"), "w"))
def line(p, e, t, box="normal", speed=0.04, sound=""):
    return {"portrait": p, "expression": e, "text": t, "boxState": box, "speed": speed, "sound": sound}
json.dump({"dialogue": [
    line("dad", "talk", "So you're the one dating my daughter?"),
    line("bf", "talk", "Beep bop!"),
    line("dad", "talk", "WHAT DID YOU JUST SAY?!", "angry", 0.02),
    line("gf", "cheer", "Go babe!\\nYou can do it!", speed=0.06, sound="clickText"),
    line("nobody", "talk", "(a speaker with no portrait file)")],
    "box": "normal", "music": "breakfast"}, open(os.path.join(out_dir, "dialogue.json"), "w"), indent="\t")
json.dump({"dialogue": [
    line("senpai-pixel", "talk", "Not bad for a beginner."),
    line("bf-pixel", "talk", "Beep.")], "box": "pixel", "music": ""}, open(os.path.join(out_dir, "dialogueEnd.json"), "w"), indent="\t")

# Short song ("dlgshort", 8 s of Bopeebo, no vocals) with only after-song dialogue (pixel box), to test
# the dialogue after a song without waiting for a whole song.
import subprocess
song_dir = os.path.join(bin_dir, "mods/songs/dlgshort")
os.makedirs(song_dir, exist_ok=True)
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", os.path.join(bin_dir, "assets/songs/bopeebo/Inst.ogg"), "-t", "8",
                os.path.join(song_dir, "Inst.ogg")], check=True)
out_dir = os.path.join(bin_dir, "mods/data/dlgshort")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo.json")).read().strip())[0]
d["song"]["song"] = "dlgshort"
d["song"]["needsVoices"] = False
d["song"]["notes"] = d["song"]["notes"][:3]
json.dump(d, open(os.path.join(out_dir, "dlgshort.json"), "w"))
json.dump({"dialogue": [
    line("senpai-pixel", "talk", "Not bad for a beginner."),
    line("bf-pixel", "talk", "Beep.")], "box": "pixel", "music": ""}, open(os.path.join(out_dir, "dialogueEnd.json"), "w"), indent="\t")

# Stage editor part 2 test ("stagetest", Phase 3.2): stage "grouptest" (the default stage with
# Boyfriend + the back wall in group "duo", a Girlfriend camera offset and zoom, Boyfriend zoom 1.2),
# a Girlfriend Character Camera trigger, and a Move Group on "duo".
os.makedirs(os.path.join(bin_dir, "mods/stages"), exist_ok=True)
st = json.load(open(os.path.join(bin_dir, "assets/stages/stage.json")))
for o in st["objects"]:
    if o.get("type") in ("boyfriendGroup", "boyfriend") or o.get("name") == "stageback":
        o["groups"] = ["duo"]
st["camera_girlfriend"] = [0, -50]
st["camera_girlfriend_zoom"] = 1.4
st["camera_boyfriend_zoom"] = 1.2
json.dump(st, open(os.path.join(bin_dir, "mods/stages/grouptest.json"), "w"), indent=1)
out_dir = os.path.join(bin_dir, "mods/data/stagetest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
d["song"]["stage"] = "grouptest"
ev = [[0, "Character Camera", "Dad", ""], [2000, "Character Camera", "GF", "time=0.5 ease=smooth"], [4000, "Character Camera", "BF", ""],
      [5000, "Move Group", "duo", "x=-300 time=1"]]
d["song"]["events"] = [[t, [[n, a, b]]] for t, n, a, b in ev]
json.dump(d, open(os.path.join(out_dir, "stagetest.json"), "w"))

# Position Swap test ("swaptest", Phase 3.3): Bopeebo; swap both at 2 s (1 s), back at 6 s (instant),
# lanes only at 8 s, characters only without turning at 10 s.
out_dir = os.path.join(bin_dir, "mods/data/swaptest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
ev = [[2000, "Position Swap", "both", "time=1 ease=smooth"], [6000, "Position Swap", "both", "time=0"],
      [8000, "Position Swap", "notes", "time=0.5"], [10000, "Position Swap", "characters", "time=0.5 noturn"]]
d["song"]["events"] = [[t, [[n, a, b]]] for t, n, a, b in ev]
json.dump(d, open(os.path.join(out_dir, "swaptest.json"), "w"))

# Background effects test ("fxtest", Phase 3.4): stage "fxstage" (the default stage, back wall with the D&B glitch
# wave), Stage Effect triggers: pulse on the stage at 2 s, distort outline on Boyfriend at 4 s, glitch off at 6 s.
st = json.load(open(os.path.join(bin_dir, "assets/stages/stage.json")))
for o in st["objects"]:
    if o.get("name") == "stageback":
        o["effects"] = [{"type": "glitch", "amount": 0.1, "speed": 2, "frequency": 6}]
json.dump(st, open(os.path.join(bin_dir, "mods/stages/fxstage.json"), "w"), indent=1)
out_dir = os.path.join(bin_dir, "mods/data/fxtest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
d["song"]["stage"] = "fxstage"
ev = [[2000, "Stage Effect", "stage", "type=pulse amount=0.5 time=1"], [4000, "Stage Effect", "bf", "type=distort amount=0.1 speed=2 frequency=10"],
      [6000, "Stage Effect", "stageback", "type=glitch amount=0 time=1"]]
d["song"]["events"] = [[t, [[n, a, b]]] for t, n, a, b in ev]
json.dump(d, open(os.path.join(out_dir, "fxtest.json"), "w"))

# Countdown test ("cdtest", Phase 3.7): Bopeebo with no countdown at the start and a Countdown event at 4 s.
out_dir = os.path.join(bin_dir, "mods/data/cdtest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
d["song"]["countdown"] = False
d["song"]["events"] = [[4000, [["Countdown", "", ""]]]]
json.dump(d, open(os.path.join(out_dir, "cdtest.json"), "w"))

# Note type test ("typetest", Phase 3.8): Bopeebo with the starter and built-in note types mixed in.
out_dir = os.path.join(bin_dir, "mods/data/typetest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
cycle = ["Warning Note", "Heal Note", "", "Ghost Note", "Death Note", "Hurt Note", "Alt Animation", "Missing Type"]
i = 0
for sec in d["song"]["notes"]:
    for n in sec["sectionNotes"]:
        while len(n) < 4:
            n.append(0 if len(n) == 2 else "")
        n[3] = cycle[i % len(cycle)]
        i += 1
json.dump(d, open(os.path.join(out_dir, "typetest.json"), "w"))
d["song"]["stage"] = "school"
json.dump(d, open(os.path.join(out_dir, "typetest-pixel.json"), "w"))

# HUD test ("hudtest", Phase 3.9): Bopeebo with its own HUD layout, the Pixel countdown and song info.
out_dir = os.path.join(bin_dir, "mods/data/hudtest")
os.makedirs(out_dir, exist_ok=True)
d = json.JSONDecoder().raw_decode(open(os.path.join(bin_dir, "assets/data/bopeebo/bopeebo-hard.json")).read().strip())[0]
d["song"]["song"] = "Bopeebo"
d["song"]["countdownStyle"] = "Pixel"
json.dump(d, open(os.path.join(out_dir, "hudtest.json"), "w"))
json.dump({"pieces": {"healthBar": {"y": -80, "scale": 0.8, "thick": 1.5}, "score": {"color": "#FFD24A", "scale": 1.2},
                      "judge": {"x": 20}, "rating": {"x": 200, "scale": 0.7}},
           "scoreParts": {"misses": False}, "timeMode": "passed"},
          open(os.path.join(out_dir, "hud.json"), "w"))
json.dump({"artist": "Test Artist", "charter": "Test Charter", "extra": "Cover by nobody", "cardStyle": "Top banner"},
          open(os.path.join(out_dir, "songinfo.json"), "w"))
