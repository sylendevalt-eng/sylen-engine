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
