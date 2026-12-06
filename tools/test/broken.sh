#!/bin/bash
# Broken-files test: copies the game, adds mods/BrokenMod (tools/test/make_broken_mod.py: cut-off JSON, wrong types,
# missing pictures and sounds, silly numbers) and opens every screen with it. The game must not crash.
# usage: tools/test/broken.sh [filter]     (filter: only cases containing this text)
# Runs on its own screen (DISP=98) and its own save folder, so it can run next to stress.sh.
REPO=$(cd "$(dirname "$0")/../.." && pwd)
SRC=${SRC:-$REPO/export/release/linux/bin}
export WAIT=${WAIT:-12} BIN=/tmp/broken-bin DISP=${DISP:-98} OUT=${OUT:-/tmp/ce-broken} HOME=/tmp/broken-home
mkdir -p $OUT $HOME
rm -rf $BIN && cp -r "$SRC" $BIN && rm -rf $BIN/cache $BIN/logs $BIN/crashes $BIN/bug-reports
# a fresh build that could not be copied yet (the game was running) is used too
[ -f "$REPO/export/release/linux/obj/ApplicationMain" ] && cp "$REPO/export/release/linux/obj/ApplicationMain" $BIN/SylenEngine
python3 "$REPO/tools/test/make_broken_mod.py" $BIN || exit 1
rm -rf $HOME/.local/share/ninjamuffin99
SONGS="b-empty b-cut b-notjson b-array b-nosong b-nullnotes b-nullsections b-strings b-bpm0 b-negbpm b-hugebpm b-nan b-keys b-keys99
  b-sections0 b-badchars b-brokenfiles b-brokenfiles2 b-emptychars b-events b-noaudio b-junkaudio b-novoices b-extras b-extrafiles b-extrafiles2"
CASES=()
for s in $SONGS; do CASES+=("PLAY=$s BOT=1"); done
CASES+=("PLAY=b-extrafiles STORY=1" "PLAY=b-extrafiles2 STORY=1" "PLAY=bopeebo BOT=1 SET=noteSkin=b-skin" "PLAY=bopeebo BOT=1 SET=noteSkin=b-skin2"
  "PLAY=bopeebo BOT=1 SET=noteSkin=b-skin-cut" "NOTES=freeplay" "NOTES=story" "NOTES=mainmenu" "NOTES=credits" "NOTES=options" "NOTES=hud"
  "NOTES=songinfo" "NOTES=skin:b-skin" "NOTES=skin:b-skin2" "NOTES=skin:b-skin-cut" "NOTES=types" "NOTES=import" "NOTES=colors" "NOTES=weeks"
  "NOTES=menus" "NOTES=menus:intro" "NOTES=cutscene:b-extrafiles" "NOTES=cutscene:b-extrafiles2" "NOTES=cutscene:b-extrafiles2:end"
  "NOTES=modchart:b-extrafiles" "NOTES=modchart:b-extrafiles2" "DLG=b-extrafiles" "DLG=b-extrafiles2" "DLG=b-extrafiles2:end"
  "SONG=b-strings" "SONG=b-nullsections" "SONG=b-cut" "SONG=b-events" "SONG=b-keys99" "SONG=b-sections0" "CHAR=b-char-types" "CHAR=b-char-cut"
  "CHAR=b-char-noanims" "STG=b-stage-types" "STG=b-stage-cut" "STG=hub" "NOTES=hub")
# the same keys for every screen: look around, open things, scroll the lists, go back
STEPS=("sleep 3" "shot a" "key Down" "key Down" "key Return" "sleep 2" "key Down" "key Up" "key Right" "key Left" "key Return" "sleep 2"
  "click 640 360" "click 200 200" "wheel 5" "wheel -5" "key space" "sleep 3" "shot b" "key Escape" "sleep 1" "key Return" "sleep 2" "key Escape" "sleep 1" "key Escape" "sleep 2" "shot c")
fails=0
for c in "${CASES[@]}"; do
  [ -n "$1" ] && [[ "$c" != *"$1"* ]] && continue
  name="broken_$(echo "$c" | tr ' =:' '___')"
  rm -f $BIN/crashes/*.txt
  out=$(env $c "$REPO/tools/test/run.sh" "$name" "${STEPS[@]}" 2>&1)
  # a frozen game (stuck before its first picture) leaves the screen black (shot b and c)
  froze=$(python3 -c "
from PIL import Image
def black(n):
    im = Image.open('$OUT/${name}_' + n + '.png').convert('L').resize((128, 72))
    return sum(im.histogram()[25:]) < 60
print(1 if black('b') and black('c') else 0)" 2>/dev/null)
  if [ "$froze" = 1 ]; then
    echo "FROZE $c  (black screen for 20 seconds; log: $OUT/$name.log)"
    ls $BIN/crashes/*.txt >/dev/null 2>&1 && head -8 $BIN/crashes/*.txt
    fails=$((fails + 1))
  elif echo "$out" | grep -q "CRASH\|Segmentation\|Aborted" || grep -qE "Uncaught|Critical Error|Null Object|Invalid field|Invalid array" "$OUT/$name.log" || ls $BIN/crashes/*.txt >/dev/null 2>&1; then
    echo "FAIL  $c  (log: $OUT/$name.log)"
    grep -m3 -E "Uncaught|Critical Error|Null Object|Invalid|SIGSEGV" "$OUT/$name.log"
    ls $BIN/crashes/*.txt >/dev/null 2>&1 && head -15 $BIN/crashes/*.txt
    fails=$((fails + 1))
  else
    echo "ok    $c"
  fi
done
echo "broken files: $fails case(s) crashed"
exit $fails
