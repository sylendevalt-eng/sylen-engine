#!/bin/bash
# Drive the Linux build of SylenEngine under a virtual screen and take screenshots.
# usage: run.sh <prefix> step...      (screenshots go to $OUT, default /tmp/ce-shots)
#   steps: "sleep N" | "click X Y" | "rclick X Y" | "move X Y" | "wheel N" (N down, -N up) | "drag X1 Y1 X2 Y2" | "cdrag X1 Y1 X2 Y2"
#          "key K" (K can be ctrl+z, shift+Up…) | "down K" / "up K" (hold, release) | "type TEXT" | "shot NAME"
# env: PLAY=<song>[:<chart>] starts a song (STORY=1: as a one-song story week), NOTES=colors|skin[:name]|import|types[:name] opens the note editors, MIDI=<file.mid> (with SONG=) opens the MIDI importer (NOTEIMPORT=<dir>:<name> builds a skin), SONG=<song> opens the chart editor, CHAR=<name> opens the character editor, DLG=<song>[:end] opens the dialogue editor, STG=<stage>|hub opens the stage editor / editor list,
#      SET="downscroll=true,..." overrides settings, TRACE=1 logs audio sync once a second, CAM=1 logs the game camera 20×/s, BOT=1 plays the player's notes automatically, GDB=1 runs under gdb (crash backtrace in the log), BIN=<dir> EXE=<name> pick another build,
#      WAIT=<sec> startup wait (default 6), POSES=<dir> opens the pose importer.
REPO=$(cd "$(dirname "$0")/../.." && pwd)
BIN=${BIN:-$REPO/export/release/linux/bin}; EXE=${EXE:-SylenEngine}; OUT=${OUT:-/tmp/ce-shots}
PRE=$1; shift; mkdir -p $OUT
export SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null DISPLAY=:${DISP:-99}
Xvfb $DISPLAY -screen 0 1280x720x24 >/dev/null 2>&1 & XP=$!
sleep 1; cd $BIN
ENVS="CLAUDE_TRACE_MEM=$MEM CLAUDE_SETTINGS=$SET CLAUDE_TRACE_AUDIO=$TRACE CLAUDE_TRACE_CAM=$CAM CLAUDE_BOTPLAY=$BOT CLAUDE_PLAY=$PLAY CLAUDE_STORY=$STORY CLAUDE_NOTES=$NOTES CLAUDE_MIDI=$MIDI CLAUDE_NOTEIMPORT=$NOTEIMPORT CLAUDE_EDITOR=$SONG CLAUDE_CHAREDITOR=$CHAR CLAUDE_DIALOGUE=$DLG CLAUDE_STAGEEDIT=$STG CLAUDE_POSES=$POSES CLAUDE_TEMPLATE=$TEMPLATE CLAUDE_SHADERDUMP=$SHADERDUMP"
if [ -n "$GDB" ]; then env $ENVS gdb -batch -ex run -ex bt ./$EXE > $OUT/$PRE.log 2>&1 & GP=$!
else env $ENVS ./$EXE > $OUT/$PRE.log 2>&1 & GP=$!; fi
sleep ${WAIT:-6}
press(){ IFS=+ read -ra P <<< "$1"; for k in "${P[@]}"; do xdotool keydown $k; sleep 0.05; done; sleep 0.08
         for ((i=${#P[@]}-1;i>=0;i--)); do xdotool keyup ${P[$i]}; sleep 0.03; done; sleep 0.4; }
for step in "$@"; do
  set -- $step
  case $1 in
    sleep) sleep $2;;
    click) xdotool mousemove $2 $3; sleep 0.15; xdotool mousedown 1; sleep 0.08; xdotool mouseup 1; sleep 0.3;;
    rclick) xdotool mousemove $2 $3; sleep 0.15; xdotool mousedown 3; sleep 0.08; xdotool mouseup 3; sleep 0.3;;
    move) xdotool mousemove $2 $3; sleep 0.3;;
    wheel) for ((w=0;w<${2#-};w++)); do xdotool click $([ ${2:0:1} = - ] && echo 4 || echo 5); sleep 0.08; done; sleep 0.2;;
    drag|cdrag) [ $1 = cdrag ] && xdotool keydown ctrl; xdotool mousemove $2 $3; sleep 0.15; xdotool mousedown 1; sleep 0.2
          xdotool mousemove $4 $5; sleep 0.3; xdotool mousemove $4 $(( $5 + 1 )); sleep 0.2; xdotool mouseup 1
          [ $1 = cdrag ] && xdotool keyup ctrl; sleep 0.3;;
    key) press $2;;
    down) xdotool keydown $2; sleep 0.2;;
    up) xdotool keyup $2; sleep 0.2;;
    type) xdotool type "${step#type }"; sleep 0.3;;
    shot) import -window root $OUT/${PRE}_$2.png;;
  esac
done
CRASH=$(grep -E "SIGSEGV|SIGABRT|Critical Error|Uncaught" $OUT/$PRE.log | head -1)
kill $GP 2>/dev/null; sleep 0.5; kill $XP 2>/dev/null
if [ -n "$CRASH" ]; then echo "CRASH in $PRE: $CRASH"; grep -E "^#[0-6] " $OUT/$PRE.log | head -7; exit 1; fi
