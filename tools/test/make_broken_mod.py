"""Writes mods/BrokenMod/: files with the mistakes modders make (cut-off JSON, wrong types, missing pictures,
silly numbers). tools/test/broken.sh opens every screen with them; the game must say what's wrong, not crash.
usage: python3 make_broken_mod.py <game folder>"""
import json, os, shutil, sys

BIN = sys.argv[1]
M = os.path.join(BIN, "mods", "BrokenMod")
shutil.rmtree(M, ignore_errors=True)


def w(rel, text):
    p = os.path.join(M, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text if isinstance(text, str) else json.dumps(text))


def audio(song, inst=True, voices=True, junk=False):
    d = os.path.join(M, "songs", song)
    os.makedirs(d, exist_ok=True)
    src = os.path.join(BIN, "assets", "songs", "bopeebo")
    for n, on in (("Inst.ogg", inst), ("Voices.ogg", voices)):
        if not on:
            continue
        if junk:
            open(os.path.join(d, n), "w").write("this is not a sound")
        else:
            shutil.copy(os.path.join(src, n), os.path.join(d, n))


def chart(song, **over):
    base = {"song": song, "player1": "bf", "player2": "dad", "gfVersion": "gf", "stage": "stage", "bpm": 100, "speed": 1,
            "needsVoices": True, "notes": [{"mustHitSection": True, "lengthInSteps": 16, "sectionNotes": [[600, 0, 0], [1200, 1, 300]]}] * 8}
    base.update(over)
    return {"song": base}


# charts that can't be read at all (Freeplay should say so)
broken_text = {
    "b-empty": "",
    "b-cut": '{"song":{"song":"b-cut","bpm":100,"notes":[{"sectionNotes":[[0,0',
    "b-notjson": "this is a chart, trust me",
    "b-array": "[1,2,3]",
    "b-nosong": '{"hello":1}',
}
for s, t in broken_text.items():
    w(f"data/{s}/{s}.json", t)
    audio(s)

# charts that can be read but have silly values (the song should still play)
weird = {
    "b-nullnotes": chart("b-nullnotes", notes=None),
    "b-nullsections": chart("b-nullsections", notes=[None, {}, {"sectionNotes": None}, {"sectionNotes": [None, [], [1], ["a", "b"]]}]),
    "b-strings": chart("b-strings", bpm="fast", speed="2", notes=[{"mustHitSection": "yes", "lengthInSteps": "16",
                        "sectionNotes": [["600", "0", "0"], [1200, "x", -50], [1800, 99, 1e12], [-5000, 2, 0], [2400, -3, 0], [3000, 1.5, "long"]]}] * 4),
    "b-bpm0": chart("b-bpm0", bpm=0, speed=0),
    "b-negbpm": chart("b-negbpm", bpm=-120, speed=-3),
    "b-hugebpm": chart("b-hugebpm", bpm=1e9, speed=1e6),
    "b-nan": chart("b-nan", bpm=1e400 if False else 1e308, speed=1e308),
    "b-keys": chart("b-keys", extras={"keys": 0, "stride": -4}),
    "b-keys99": chart("b-keys99", extras={"keys": 99, "stride": 99}),
    "b-sections0": chart("b-sections0", notes=[{"lengthInSteps": 0, "sectionNotes": [[0, 0, 0]]}, {"sectionBeats": -4, "sectionNotes": []},
                                              {"sectionBeats": 0.001, "bpm": 0, "changeBPM": True, "sectionNotes": [[50, 1, 0]]}] * 3),
    "b-badchars": chart("b-badchars", player1="broken-file", player2="missing-sheet", gfVersion="nope-gf", stage="nope-stage"),
    "b-brokenfiles": chart("b-brokenfiles", player1="b-char-noanims", player2="b-char-types", gfVersion="b-char-cut", stage="b-stage-types"),
    "b-brokenfiles2": chart("b-brokenfiles2", player1="b-char-cut", player2="b-char-noanims", gfVersion="b-char-types", stage="b-stage-cut"),
    "b-emptychars": chart("b-emptychars", player1="", player2=None, gfVersion=123, stage=""),
    "b-events": chart("b-events", events=[None, [], [100], [200, None], [300, [["Camera Follow"]]], [400, [["Shader", "nope", "x"]]],
                                          [500, [["Change Character", "bf", "nope"]]], [600, [["Change Scroll Speed", "abc", "-1"]]],
                                          [700, [["Change Key Amount", "0", ""]]], [800, [["Play Animation", "", ""]]], ["x", "y"]]),
    "b-noaudio": chart("b-noaudio"),
    "b-junkaudio": chart("b-junkaudio"),
    "b-novoices": chart("b-novoices", needsVoices=True),
    "b-extras": chart("b-extras", extras={"camera": "zoom", "keys": "four"}, notes=[{"sectionNotes": [[600, 0, 0, "Nope Type"], [900, 1, 0, 5], [1200, 2, 0, None]], "name": 5}] * 4),
}
for s, c in weird.items():
    w(f"data/{s}/{s}.json", c)
    audio(s, inst=s != "b-noaudio", voices=s not in ("b-noaudio", "b-novoices"), junk=s == "b-junkaudio")

# per-song extra files that are broken (chart itself is fine)
w("data/b-extrafiles/b-extrafiles.json", chart("b-extrafiles"))
audio("b-extrafiles")
for f in ("events.json", "dialogue.json", "dialogueEnd.json", "cutscene.json", "cutsceneEnd.json", "modchart.json", "hud.json", "songinfo.json"):
    w(f"data/b-extrafiles/{f}", '{"cut off')
w("data/b-extrafiles2/b-extrafiles2.json", chart("b-extrafiles2"))
audio("b-extrafiles2")
for f, v in {"events.json": {"song": {"events": "lots"}}, "dialogue.json": {"dialogue": [None, {"text": None}, {"portrait": "nope", "speed": -1}, 5]},
             "dialogueEnd.json": [], "cutscene.json": {"steps": [None, {"type": "Wait", "time": -1}, {"type": "Video", "file": "nope"}, {"type": "nope"}]},
             "cutsceneEnd.json": {"steps": "x"}, "modchart.json": {"moves": [None, {"lane": 99, "beat": "x"}, {"lane": -1, "time": 1e9}]},
             "hud.json": {"score": "x", "health": [None]}, "songinfo.json": {"artist": None, "colour": "purple-ish", "time": -5}}.items():
    w(f"data/b-extrafiles2/{f}", v)

# a week listing songs that don't exist, empty names, odd numbers
w("weeks/b-week.json", {"songs": [["b-extrafiles", "nope-icon", [1, 2]], ["does-not-exist", "dad", [0, 0, 0]], ["", "", []], None, "b-cut",
                                   ["b-strings"], ["b-bpm0", "dad", "red"]],
                         "weekName": None, "storyName": 5, "weekCharacters": ["nope", None], "weekBackground": "nope", "difficulties": ",,Hard,",
                         "hideFreeplay": "no"})
w("weeks/b-week-empty.json", {"songs": [], "weekName": "Empty week"})
w("weeks/b-week-cut.json", '{"songs": [["b-')
w("weeks/b-week-junk.json", "week")

# characters, stages, note skins, note types, menus
w("characters/b-char-cut.json", '{"animations": [{"anim": "idle"')
w("characters/b-char-types.json", {"image": 5, "scale": "big", "animations": [None, {"anim": None, "name": 3, "offsets": "x", "fps": -24, "indices": "1,2"}],
                                    "healthbar_colors": "red", "position": [None], "camera_position": "x", "healthicon": None})
w("characters/b-char-noanims.json", {"image": "characters/BOYFRIEND", "animations": []})
w("stages/b-stage-cut.json", '{"objects": [')
w("stages/b-stage-types.json", {"defaultZoom": "close", "boyfriend": "x", "girlfriend": [None, None], "opponent": [1e309 if False else 1e308, -1e308],
                                 "objects": [None, {"image": "nope"}, {"image": 5, "scale": [0, 0], "scroll": "x", "x": "y"}, {"type": "nope"}]})
w("images/noteskins/b-skin.json", {"image": "noteskins/nope", "scale": -1, "anims": {"left": {"note": 5}, "space": "x"}, "offsets": {"static": "x"}})
w("images/noteskins/b-skin-cut.json", '{"image": ')
w("images/noteskins/b-skin2.json", {"image": "noteskins/b-skin2", "scale": 0})
w("images/noteskins/b-skin2.xml", "<TextureAtlas imagePath='b-skin2.png'><SubTexture name='left")
open(os.path.join(M, "images/noteskins/b-skin2.png"), "w").write("not a png")
w("custom_notetypes/b-type-cut.json", '{"name": "Cut", ')
w("custom_notetypes/b-type-types.json", {"name": None, "hit": "x", "miss": [None], "color": "blue-ish", "kind": 5})
w("data/credits.txt", "::::\n\n:::::::::::\nname\n" + "x" * 2000 + "\n:a:b:c:d:e:f:g:h\n")
w("data/mainmenu.json", '{"items": [')
w("data/titlescreen.json", {"intro": [None, {"beat": "x", "text": None}, {"beat": -5}], "logo": 5})
w("data/hud.json", {"score": [None]})
w("shaders/b-shader.frag", "void main() { this is not glsl")
print("BrokenMod written to", M)
