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
[ $FAIL = 0 ] && echo "SMOKE TEST OK (screenshots in ${OUT:-/tmp/ce-shots})" || echo "SMOKE TEST FOUND CRASHES"
exit $FAIL
