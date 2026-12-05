#!/bin/bash
# Random-input stress test: opens each screen and mashes random keys and clicks for a while.
# A crash (segfault, crash report in crashes/, "Uncaught" in the log) fails the run.
# usage: tools/test/stress.sh [seconds per screen, default 20]
REPO=$(cd "$(dirname "$0")/../.." && pwd)
BIN=${BIN:-$REPO/export/release/linux/bin}
SECS=${1:-20}
KEYS=(Up Down Left Right Return Escape space BackSpace Tab a s d f j k l w x z q e r t 1 2 3 7 8 9 minus equal F5 ctrl+z ctrl+s shift+Up)
SCREENS=("NOTES=hub" "NOTES=story" "NOTES=freeplay" "NOTES=mainmenu" "NOTES=credits" "NOTES=options" "NOTES=weeks" "NOTES=menus" "NOTES=cutscene"
  "NOTES=modchart" "NOTES=hud" "NOTES=skin" "NOTES=types" "SONG=bopeebo" "CHAR=bf" "STG=stage" "PLAY=bopeebo" "PLAY=bopeebo BOT=1")
fails=0
rm -f "$BIN"/crashes/*.txt 2>/dev/null
# random keys can save files and change settings: put everything back afterwards
SAVES="$HOME/.local/share/ninjamuffin99"
rm -rf /tmp/stress-backup && mkdir -p /tmp/stress-backup
cp -r "$BIN/mods" /tmp/stress-backup/mods 2>/dev/null
cp -r "$SAVES" /tmp/stress-backup/saves 2>/dev/null
restore() { rm -rf "$BIN/mods" && cp -r /tmp/stress-backup/mods "$BIN/mods"; rm -rf "$SAVES" && cp -r /tmp/stress-backup/saves "$SAVES"; }
trap restore EXIT
for s in "${SCREENS[@]}"; do
  steps=("sleep 1")
  n=$((SECS * 4))
  for ((i = 0; i < n; i++)); do
    r=$((RANDOM % 10))
    if [ $r -lt 6 ]; then steps+=("key ${KEYS[$((RANDOM % ${#KEYS[@]}))]}")
    elif [ $r -lt 9 ]; then steps+=("click $((RANDOM % 1280)) $((RANDOM % 720))")
    else steps+=("wheel $((RANDOM % 7 - 3))"); fi
  done
  name="stress_$(echo "$s" | tr ' =:' '___')"
  out=$(env $s "$REPO/tools/test/run.sh" "$name" "${steps[@]}" 2>&1)
  if echo "$out" | grep -q "Segmentation\|Aborted" || grep -qE "Uncaught|Critical Error|Null Object" "/tmp/ce-shots/$name.log" 2>/dev/null || ls "$BIN"/crashes/*.txt >/dev/null 2>&1; then
    echo "FAIL  $s  (log: /tmp/ce-shots/$name.log)"
    ls "$BIN"/crashes/*.txt 2>/dev/null && head -12 "$BIN"/crashes/*.txt
    rm -f "$BIN"/crashes/*.txt
    fails=$((fails + 1))
  else
    echo "ok    $s"
  fi
  restore
done
echo "stress: $fails screen(s) crashed"
exit $fails
