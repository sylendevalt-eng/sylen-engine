#!/bin/bash
# One-command check that nothing crashes: menus, chart editor, character editor, playtests, songs.
# usage: tools/test/smoke.sh      (needs a Linux build; prints OK or the crash backtraces)
T=$(cd "$(dirname "$0")" && pwd); FAIL=0
run(){ GDB=1 "$T/run.sh" "$@" || FAIL=1; }
echo "1. title -> menu -> options -> credits";   run smoke_menu "sleep 1" "key Return" "sleep 1" "key Return" "sleep 4" "key Down" "key Down" "key Return" "sleep 2" "key Return" "key Escape" "key Escape" "sleep 2" "key Down" "key Return" "sleep 2" "shot credits" "key Escape" "sleep 2"
echo "2. chart editor: edit, menus, undo, playtest"; SONG=bopeebo run smoke_chart "click 700 400" "drag 744 300 744 380" "key ctrl+a" "key ctrl+m" "key ctrl+z" "key ctrl+z" "key ctrl+y" "click 35 13" "key Escape" "click 155 13" "key Escape" "key F9" "key Escape" "key F12" "sleep 4" "shot playtest" "key Escape" "sleep 3" "shot back"
echo "3. chart editor keybinds: change, cancel, done"; SONG=bopeebo run smoke_keys "click 344 13" "click 400 62" "click 470 151" "key p" "click 803 615" "click 344 13" "click 400 62" "click 610 615" "click 899 615" "sleep 0.5"
echo "4. character editor: tabs, offsets, undo, frames"; CHAR=dad run smoke_char "click 124 419" "drag 700 300 720 310" "key ctrl+z" "click 63 52" "click 256 52" "click 159 52" "click 520 588" "click 762 665" "key ctrl+z" "key W" "key S" "key G" "sleep 0.5" "shot char"
echo "5. songs from every week";  for s in tutorial bopeebo spookeez pico satin-panties cocoa senpai thorns; do SONG=$s run smoke_song_$s "key Return" "sleep 6" "shot $s"; done
echo "6. key counts 1-9 (normal + pixel stage, bot plays) and Options > Controls"
BINDIR=${BIN:-$T/../../export/release/linux/bin}; python3 "$T/make_key_charts.py" "$BINDIR"
for k in 1 3 5 6 7 8 9; do PLAY=keytest-bopeebo:keytest-bopeebo-${k}k BOT=1 run smoke_${k}k "sleep 8" "shot ${k}k"; done
PLAY=keytest-senpai:keytest-senpai-9k BOT=1 run smoke_pixel9k "sleep 10" "shot pixel9k"
SONG=bopeebo run smoke_controls "click 349 13" "click 430 62" "sleep 1" "key Right" "key Right" "key Down" "key Return" "key q" "key Escape" "sleep 1" "shot controls"
echo "7. song clock and split vocals (clock within 40 ms of the music, misses mute only the player)"
PLAY=keytest-split TRACE=1 run smoke_clock "sleep 25"
python3 - "${OUT:-/tmp/ce-shots}/smoke_clock.log" <<'PY' || FAIL=1
import re, sys
lines = [l for l in open(sys.argv[1]) if l.startswith("[audio]")]
drifts = [abs(int(m)) for l in lines for m in re.findall(r"clockDrift=(-?\d+)", l)]
muted = any("voice0:vol=0" in l and "voice1:vol=1" in l for l in lines)
ok = len(drifts) > 10 and max(drifts) <= 40 and all("offset=-150" in l for l in lines) and muted
print("   clock drift max %s ms over %d s, player-only mute seen: %s -> %s" % (max(drifts or [0]), len(drifts), muted, "OK" if ok else "FAILED"))
sys.exit(0 if ok else 1)
PY
echo "8. Freeplay (week files), HUD, settings (downscroll + middlescroll + low-end, 6 keys)"
run smoke_freeplay "sleep 1" "key Return" "sleep 2" "key Return" "sleep 4" "key Down" "key Return" "sleep 3" "key Down" "key Right" "key Left" "sleep 1" "shot freeplay" "key Return" "sleep 6" "shot song" "key Escape" "sleep 1"
PLAY=keytest-bopeebo:keytest-bopeebo-6k BOT=1 SET="downscroll=true,middlescroll=true,lowEnd=true,ghostTapping=true,scrollSpeed=2.5,hitWindow=133" run smoke_settings "sleep 9" "key s" "key d" "shot settings"
echo "8b. health bar: stationary/legacy icons x modern/legacy bar, custom mod character"
for c in "true,true" "true,false" "false,true" "false,false"; do i=${c%,*}; b=${c#*,}
  PLAY=hudtest SET="stationaryIcons=$i,modernHealthBar=$b" run smoke_hud_${i}_$b "sleep 5" "shot hud"; done
echo "9. camera settings and every trigger type"
PLAY=keytest-fx BOT=1 run smoke_fx "sleep 18" "shot fx"
echo "10. developer keys: F3 performance, F5 hot reload, F6 compatibility report; Options pages"
PLAY=keytest-split BOT=1 run smoke_dev "sleep 8" "key F3" "sleep 1" "key F5" "sleep 6" "key F5" "sleep 5" "shot dev"
run smoke_report "sleep 1" "key Return" "sleep 2" "key Return" "sleep 4" "key F6" "sleep 5" "key Down" "shot report" "key Escape" "sleep 2" "key Down" "key Down" "key Return" "sleep 3" "key Down" "key Return" "sleep 1" "key Down" "key Right" "key Down" "key Right" "key Left" "key Escape" "sleep 1" "key Down" "key Return" "sleep 1" "key Down" "key Down" "key Right" "key Left" "key Escape" "sleep 1"
echo "11. chart editor: camera triggers, event menus, searchable lists, live preview, tap tempo, find, export mod"
# Camera tab: select trigger at playhead, tick Zoom, +, Next, undo; Event tab: place a Beat Zoom, change its menu, raw values
SONG=bopeebo run smoke_editor16 "click 274 52" "click 158 162" "click 141 316" "click 290 316" "click 255 162" "key ctrl+z" "key ctrl+z" \
  "click 217 52" "click 224 83" "click 192 227" "click 1000 291" "sleep 0.3" "click 212 336" "sleep 0.3" "key Escape" "click 134 355" "click 26 477" "sleep 0.3" "shot editor16"
rm -f ~/.local/share/ninjamuffin99/ClaudeEngine/ClaudeEngine/chart_editor.sol
# Searchable lists: Player (type + Enter), Stage (a missing name), then live preview on, play, scrub, restart, move, hide
SONG=bopeebo run smoke_editor17 "click 287 263" "type pi" "key Return" "click 287 347" "type nope" "key Return" "key ctrl+z" "key ctrl+z" \
  "click 156 13" "click 190 181" "sleep 3" "click 34 650" "sleep 2" "click 1215 300" "sleep 0.5" "click 986 393" "sleep 1" "click 1054 393" "sleep 0.5" "shot editor17" \
  "click 1117 50" "sleep 0.5"
rm -f ~/.local/share/ninjamuffin99/ClaudeEngine/ClaudeEngine/chart_editor.sol  # preview off again for the next runs
SONG=bopeebo run smoke_editor15 "click 274 52" "sleep 0.5" "click 14 52" "click 276 143" "key t" "key t" "key t" "key t" "key t" "key Escape" "click 276 203" "key ctrl+z" "click 35 13" "click 90 181" "sleep 0.5" "key Escape" "sleep 0.5" "shot editor15"
echo "12. dialogue: Week 6 original box, new player before + after a song, key spamming, dialogue editor"
SOL=~/.local/share/ninjamuffin99/ClaudeEngine/ClaudeEngine
SET=freeplayDialogue=true PLAY=senpai run smoke_dlg_week6 "sleep 5" "shot box" $(for i in $(seq 12); do echo "key Return"; done) "sleep 3"
SET=freeplayDialogue=true PLAY=dlgtest run smoke_dlg_json "sleep 3" "shot box" $(for i in $(seq 10); do echo "key space"; done) "sleep 3"
BOT=1 SET=freeplayDialogue=true PLAY=dlgshort run smoke_dlg_end "sleep 13" "shot box" "key space" "key space" "key space" "key space" "sleep 3"
rm -rf "$BINDIR/mods/data/dlgedit"; cp -r "$BINDIR/mods/data/dlgtest" "$BINDIR/mods/data/dlgedit"; mv "$BINDIR/mods/data/dlgedit/dlgtest.json" "$BINDIR/mods/data/dlgedit/dlgedit.json"
DLG=dlgedit run smoke_dlg_editor "move 600 300" "click 45 273" "click 158 410" "type smoke test line" "key Return" "click 216 273" "key ctrl+z" "key ctrl+y" \
  "click 255 52" "click 290 195" "key ctrl+z" "click 158 52" "click 212 141" "click 190 185" "sleep 0.5" "click 62 52" "key space" "sleep 1" "key space" "key Escape" "sleep 0.5" \
  "key ctrl+s" "sleep 0.5" "shot editor" "key Escape" "sleep 2"
DLG=senpai run smoke_dlg_editor_txt "key Down" "key Down" "click 255 52" "click 158 52" "sleep 0.5"
echo "13. editor list (7 in main menu) and stage editor: select, drag, resize, layers, add, delete, undo, anims, save"
run smoke_hub "sleep 1" "key Return" "sleep 1" "key Return" "sleep 4" "key 7" "sleep 2" "key Down" "key Down" "key Return" "sleep 5" "key Escape" "sleep 2" "key Escape" "sleep 2"
cp "$BINDIR/assets/stages/spooky.json" "$BINDIR/mods/stages/smoke-spooky.json"
STG=smoke-spooky run smoke_stage "move 800 400" "wheel 3" "click 1000 200" "drag 1000 200 950 250" "key ctrl+z" "key ctrl+y" "key Right" "key shift+Down" \
  "click 60 102" "click 158 52" "click 270 156" "click 100 52" "click 51 52" "click 116 342" "sleep 0.5" "key Escape" "click 200 342" "key Delete" "key ctrl+z" \
  "click 216 52" "click 290 82" "sleep 0.5" "key ctrl+s" "sleep 0.5" "shot stage" "key Escape" "sleep 2"
echo "14. stage editor part 2: camera tab + markers, parallax, camera views, groups, Test this Stage and back; group + Girlfriend camera triggers in a song"
STG=philly run smoke_stage2 "click 216 52" "key p" "key 3" "sleep 0.5" "drag 794 354 834 354" "click 205 199" "key ctrl+a" "type 1.3" "key Return" "key 1" "key 2" \
  "click 43 54" "click 150 119" "click 180 561" "type sky, back" "key Return" "click 287 561" "sleep 0.5" "key Escape" "key ctrl+z" "key ctrl+y" \
  "click 446 13" "sleep 1" "click 700 85" "sleep 14" "shot test" "key Escape" "sleep 8" "shot back" "key Escape" "sleep 1" "click 640 400" "sleep 1"
PLAY=stagetest BOT=1 CAM=1 SET="cameraOnNote=false,camZooms=false" run smoke_stagetest "sleep 15" "shot groups"
python3 - "${OUT:-/tmp/ce-shots}/smoke_stagetest.log" <<'PY' || FAIL=1
import sys
cam = [l.split() for l in open(sys.argv[1]) if l.startswith("[cam]")]
gf = [c for c in cam if "target=2" in c and "zoom=1.4" in c and "follow=752,404" in c]
bf = [c for c in cam if "target=0" in c and "zoom=1.2" in c]
ok = len(gf) > 5 and len(bf) > 5
print("   Girlfriend camera (zoom 1.4, offset): %d frames, Boyfriend zoom 1.2: %d frames -> %s" % (len(gf), len(bf), "OK" if ok else "FAILED"))
sys.exit(0 if ok else 1)
PY
echo "15. Position Swap: characters + lanes swap, turn around, health bar flips, swap back, lanes only, characters only"
PLAY=swaptest BOT=1 CAM=1 run smoke_swap "sleep 4.5" "shot swapped" "sleep 9" "shot later"
python3 - "${OUT:-/tmp/ce-shots}/smoke_swap.log" <<'PY' || FAIL=1
import re, sys
L = open(sys.argv[1]).read().splitlines()
def t(l): return int(re.search(r"t=(-?\d+)", l).group(1))
cam = [l for l in L if l.startswith("[cam]")]
hud = [l for l in L if l.startswith("[hud]")]
bf_left = [l for l in cam if "target=0" in l and 3500 < t(l) < 5500 and int(re.search(r"follow=(-?\d+)", l).group(1)) < 400]
icon_left = [l for l in hud if 3500 < t(l) < 5500 and int(re.search(r"p1x=(-?\d+)", l).group(1)) < 640]
back = [l for l in hud if 6500 < t(l) < 7900 and int(re.search(r"p1x=(-?\d+)", l).group(1)) > 640]
ok = len(bf_left) > 3 and len(icon_left) > 3 and len(back) > 3
print("   camera on swapped Boyfriend: %d, Boyfriend icon on the left: %d, back to normal: %d -> %s" % (len(bf_left), len(icon_left), len(back), "OK" if ok else "FAILED"))
sys.exit(0 if ok else 1)
PY
echo "16. background effects (D&B glitch wave / pulse / distort): stage file + Stage Effect triggers, low-end stand-in, stage editor controls"
PLAY=fxtest BOT=1 run smoke_fx "sleep 9" "shot fx"
PLAY=fxtest BOT=1 SET="lowEnd=true" run smoke_fxlow "sleep 9" "shot fxlow"
STG=fxstage run smoke_fxedit "click 43 54" "click 150 101" "click 100 54" "click 27 352" "click 27 408" "sleep 1" "shot fxedit" "key ctrl+z" "key ctrl+z" "key ctrl+y" "click 43 54" "click 150 191" "click 100 54" "click 27 296" "sleep 1" "key Escape" "sleep 1" "click 640 400" "sleep 1"
echo "17. results screen (song + week total), pause menu: jump to time, practice mode, botplay, change difficulty; judgement counter"
PLAY=dlgshort BOT=1 SET="judgementCounter=true" run smoke_results "sleep 12" "shot results" "key r" "sleep 10" "shot again" "key Return" "sleep 3"
PLAY=dlgshort STORY=1 BOT=1 run smoke_week "sleep 13" "key Return" "sleep 1" "key Return" "sleep 1" "key Return" "sleep 3" "shot song" "key Return" "sleep 1" "shot week" "key Return" "sleep 3"
PLAY=bopeebo BOT=1 run smoke_pause "sleep 4" "key Return" "sleep 1" "key Down" "key Down" "key Down" "key Return" "key shift+Right" "key shift+Right" "key Left" "key Return" "sleep 5" \
  "key Return" "sleep 1" "key Down" "key Down" "key Down" "key Down" "key Return" "key Down" "key Return" "key Escape" "sleep 1" "key Return" "sleep 3" "shot practice" \
  "key Return" "sleep 1" "key Down" "key Down" "key Return" "key Down" "key Down" "key Return" "sleep 6" "shot hard"
echo "18. note looks: skins (circles, bars, pixel, made-from-pictures), colour presets, extra keys, song skin, colour editor, Note Skin Editor, Note Editor, Options Notes page"
mkdir -p /tmp/smoke-noteimg && python3 - <<'PY'
from PIL import Image, ImageDraw
for d, c in {"left": (255, 140, 0), "down": (0, 170, 255), "up": (120, 230, 60), "right": (230, 40, 90)}.items():
    im = Image.new("RGBA", (150, 150), (0, 0, 0, 0)); dr = ImageDraw.Draw(im)
    dr.regular_polygon((75, 75, 68), 6, fill=(0, 0, 0)); dr.regular_polygon((75, 75, 58), 6, fill=c)
    im.save("/tmp/smoke-noteimg/%s_note.png" % d)
PY
rm -rf "$BINDIR/mods/images/noteskins/smokehex"*
NOTES=import NOTEIMPORT=/tmp/smoke-noteimg:smokehex run smoke_noteimport "sleep 4" "shot skin" "click 213 114" "click 220 146" "sleep 0.5" "key Escape" "key Escape" "sleep 1" "click 640 400" "sleep 1"
[ -f "$BINDIR/mods/images/noteskins/smokehex.png" ] && [ -f "$BINDIR/mods/images/noteskins/smokehex.json" ] || { echo "   Note Editor did not write the skin"; FAIL=1; }
PLAY=bopeebo BOT=1 SET="noteSkin=smokehex,preset=Protanopia" run smoke_skin1 "sleep 7" "shot g"
PLAY=keytest-senpai:keytest-senpai-7k BOT=1 SET="noteSkin=circles,recolorAllSkins=true,preset=Tritanopia" run smoke_skin2 "sleep 7" "shot g"
PLAY=keytest-bopeebo:keytest-bopeebo-9k BOT=1 SET="noteSkin=bars,preset=Monochrome" run smoke_skin3 "sleep 7" "shot g"
PLAY=bopeebo BOT=1 SET="noteSkin=pixel,preset=Deuteranopia" run smoke_skin4 "sleep 7" "shot g"
NOTES=colors run smoke_colors "click 230 160" "drag 200 260 300 260" "sleep 1" "click 280 58" "sleep 1" "click 26 370" "click 70 400" "sleep 1" "shot colors" "key Escape" "sleep 2"
NOTES=skin:circles run smoke_skineditor "click 357 114" "sleep 0.5" "click 355 146" "sleep 0.5" "key Escape" "click 225 82" "sleep 1" "shot skineditor" "key Escape" "sleep 1" "click 640 400" "sleep 1"
NOTES=options run smoke_noteopts "key Down" "key Down" "key Down" "key Return" "sleep 1" "key Right" "key Down" "key Right" "key Left" "key Down" "key Down" "key Right" "key Down" "key Return" "sleep 3" "key Escape" "sleep 2"
echo "19. MIDI importer (options, preview, import, playtest), Copy last section, Countdown event / no start countdown"
SONG=bopeebo MIDI="$T/data/test.mid" run smoke_midi "sleep 2" "click 368 189" "click 377 223" "click 133 250" "click 235 305" "click 174 506" "click 1097 545" "sleep 1" "click 1201 545" "wheel 3" "shot importer" "click 1201 698" "sleep 2" "shot imported" "key ctrl+z" "key ctrl+y" "key F12" "sleep 5" "shot playtest" "key Escape" "sleep 3"
SONG=bopeebo run smoke_copylast "move 700 300" "key Next" "key Next" "key Next" "key Next" "click 101 52" "click 241 379" "click 85 408" "click 61 451" "click 172 406" "click 86 378" "move 700 300" "shot copied" "key ctrl+z" "key ctrl+y" "sleep 0.5"
PLAY=cdtest BOT=1 run smoke_countdown "sleep 4" "shot cd" "sleep 3"
echo "20. note types: starter + built-in types in a song (bot, normal + pixel stage), Note Type Editor (copy, colour, hit / miss, save, test in a song)"
PLAY=typetest BOT=1 run smoke_types "sleep 11" "shot types" "sleep 2"
PLAY=typetest:typetest-pixel BOT=1 run smoke_types_pixel "sleep 11" "shot types_pixel" "sleep 2"
NOTES=types run smoke_typeeditor "sleep 2.5" "click 937 15" "click 375 52" "click 558 140" "sleep 0.3" "click 600 393" "click 703 443" "click 806 641" "click 925 641" "click 557 52" "click 648 52" "click 466 52" "click 284 52" "key ctrl+s" "sleep 0.3" "shot typeeditor" "click 1122 15" "sleep 0.4" "click 770 93" "sleep 6" "shot typetest" "key Escape" "sleep 2" "shot typeback" "key Escape" "sleep 1"
rm -f "$BINDIR/mods/custom_notetypes/Heal Note copy.json"
echo "21. HUD: song with its own HUD file + Pixel countdown + song card; HUD Layout Editor (drag, size, save, file, test in a song, bop options); Countdown, Health Icon and Song Info editors"
PLAY=hudtest BOT=1 run smoke_hudsong "sleep 2.5" "shot countdown" "sleep 1.5" "shot card" "sleep 1"
NOTES=hud run smoke_hudeditor "sleep 2" "drag 640 650 700 600" "wheel 1" "click 640 690" "key Left" "key Tab" "shot hud" "key Tab" "key ctrl+s" "click 228 451" "sleep 0.3" "click 420 72" "sleep 0.3" "click 82 483" "sleep 0.4" "click 420 93" "sleep 6" "shot hudtest" "key Escape" "sleep 2" "click 150 410" "sleep 1" "shot bopoptions" "key Escape" "sleep 1"
rm -f "$BINDIR/mods/data/hud.json"
NOTES=countdown run smoke_countdown_editor "sleep 1.5" "click 1056 15" "click 450 107" "sleep 0.3" "click 450 149" "sleep 0.3" "click 1146 15" "sleep 1.5" "shot countdowneditor" "click 100 103" "sleep 1" "key Escape" "sleep 1"
rm -f "$BINDIR/mods/data/countdowns/Normal copy.json"
NOTES=icons run smoke_icons "sleep 1.5" "click 110 147" "sleep 0.5" "click 782 250" "click 257 286" "sleep 1" "shot icons" "key Escape" "sleep 0.5" "click 640 400" "sleep 1"
NOTES=songinfo run smoke_songinfo "sleep 1.5" "key p" "sleep 1" "shot card" "sleep 3" "click 372 323" "sleep 0.3" "key Return" "sleep 0.5" "click 280 353" "sleep 0.3" "click 280 395" "sleep 0.3" "key p" "sleep 0.8" "shot banner" "sleep 3" "key Escape" "sleep 0.5" "click 640 400" "sleep 1"
rm -f "$BINDIR/mods/data/songcards/Slide in copy.json"
[ $FAIL = 0 ] && echo "SMOKE TEST OK (screenshots in ${OUT:-/tmp/ce-shots})" || echo "SMOKE TEST FOUND CRASHES"
exit $FAIL
