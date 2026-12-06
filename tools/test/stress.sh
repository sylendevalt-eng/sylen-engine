#!/bin/bash
# Random-input stress test: opens each screen and mashes random keys and clicks for a while.
# A crash (segfault, crash report in crashes/, "Uncaught" in the log) fails the run.
# usage: tools/test/stress.sh [seconds per screen, default 20] [seed]
# Besides keys and clicks it types strange values into whatever field it clicked (empty, negative, huge, letters,
# paths, long text), clicks the same spot several times fast (popups opening / closing), drags, and holds keys.
# The seed makes a run repeatable: the log prints it, run again with the same seed to see the same crash.
REPO=$(cd "$(dirname "$0")/../.." && pwd)
BIN=${BIN:-$REPO/export/release/linux/bin}
SECS=${1:-20}
SEED=${2:-$((RANDOM * 32768 + RANDOM))}
RANDOM=$SEED
echo "stress seed: $SEED"
WEIRD=("" "-1" "0" "-0" "99999999" "1e309" "NaN" "abc" "0.0000001" " " "../../x" "a/b\\c" ":" "{" "\"" "%s%d" "ünï" "-99999"
  "$(printf 'x%.0s' {1..300})" "12abc" ",,," "1,2,3" "0x10")
KEYS=(Up Down Left Right Return Escape space BackSpace Tab a s d f j k l w x z q e r t 1 2 3 7 8 9 minus equal F5 ctrl+z ctrl+s shift+Up)
SCREENS=("NOTES=hub" "NOTES=story" "NOTES=freeplay" "NOTES=mainmenu" "NOTES=credits" "NOTES=options" "NOTES=weeks" "NOTES=menus" "NOTES=cutscene"
  "NOTES=modchart" "NOTES=hud" "NOTES=skin" "NOTES=types" "NOTES=colors" "NOTES=import" "NOTES=countdown" "NOTES=songinfo"
  "NOTES=menus:intro" "NOTES=cutscene:bopeebo:end" "DLG=senpai" "SONG=bopeebo" "SONG=senpai" "CHAR=bf" "CHAR=dad" "STG=stage" "STG=hub"
  "PLAY=bopeebo" "PLAY=bopeebo BOT=1" "PLAY=senpai BOT=1" "PLAY=bopeebo STORY=1")
if [ -n "$ONLY" ]; then SCREENS=("$ONLY"); fi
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
    r=$((RANDOM % 20))
    x=$((RANDOM % 1280)); y=$((RANDOM % 720))
    if [ $r -lt 9 ]; then steps+=("key ${KEYS[$((RANDOM % ${#KEYS[@]}))]}")
    elif [ $r -lt 13 ]; then steps+=("click $x $y")
    elif [ $r -lt 15 ]; then
      # click a spot (maybe a field), wipe it, type something strange, confirm
      steps+=("click $x $y" "key ctrl+a" "key BackSpace" "type ${WEIRD[$((RANDOM % ${#WEIRD[@]}))]}" "key Return")
    elif [ $r -lt 16 ]; then steps+=("click $x $y" "click $x $y" "click $x $y")
    elif [ $r -lt 17 ]; then steps+=("drag $x $y $((RANDOM % 1280)) $((RANDOM % 720))")
    elif [ $r -lt 18 ]; then k=${KEYS[$((RANDOM % 6))]}; steps+=("down $k" "sleep 0.4" "up $k")
    elif [ $r -lt 19 ]; then steps+=("rclick $x $y")
    else steps+=("wheel $((RANDOM % 7 - 3))"); fi
  done
  name="stress_$(echo "$s" | tr ' =:' '___')"
  out=$(env $s "$REPO/tools/test/run.sh" "$name" "${steps[@]}" 2>&1)
  if echo "$out" | grep -q "Segmentation\|Aborted" || grep -qE "Uncaught|Critical Error|Null Object" "/tmp/ce-shots/$name.log" 2>/dev/null || ls "$BIN"/crashes/*.txt >/dev/null 2>&1; then
    echo "FAIL  $s  (seed $SEED, log: /tmp/ce-shots/$name.log)"
    ls "$BIN"/crashes/*.txt 2>/dev/null && head -12 "$BIN"/crashes/*.txt
    rm -f "$BIN"/crashes/*.txt
    fails=$((fails + 1))
  else
    echo "ok    $s"
  fi
  restore
done
echo "stress: $fails screen(s) crashed (seed $SEED)"
exit $fails
