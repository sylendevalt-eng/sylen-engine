"""Make test charts for every key count from Bopeebo / Senpai (written into the build's mods folder,
never into the repo): mods/data/<song>/<song>-<k>k.json plus the .claude.json with the key count."""
import json, os, sys, random
bin_dir = sys.argv[1]
for song in ["bopeebo", "senpai"]:
    raw = open(os.path.join(bin_dir, "assets/data", song, song + "-hard.json")).read().strip()
    src = json.JSONDecoder().raw_decode(raw)[0]["song"]  # some FNF charts have junk after the JSON
    out_dir = os.path.join(bin_dir, "mods/data", song)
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
        json.dump({"song": d}, open(os.path.join(out_dir, f"{song}-{k}k.json"), "w"))
        json.dump({"keys": k}, open(os.path.join(out_dir, f"{song}-{k}k.claude.json"), "w"))
