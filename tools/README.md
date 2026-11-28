# tools/

Developer tools (not part of the game, not shipped, not built on GitHub).

## test/ – automated testing on Linux
- `run.sh` – starts the Linux build on a virtual screen, clicks/presses keys, takes screenshots,
  and reports crashes (with `GDB=1`, a backtrace). Steps are listed at the top of the file.
  Test hooks: `SONG=x` opens the chart editor on a song, `CHAR=x` the character editor,
  `POSES=dir` the pose importer (env variables read by TitleState / CharacterEditorState).
- `smoke.sh` – one command that runs the main workflows (menus, chart editor, keybinds,
  character editor, a song from every week) and says OK or shows the crash.
- `compare.py` – puts before/after screenshots side by side.

Linux build: `source ~/tools/env.sh; haxelib run lime build linux -release`
(Haxe 4.1.5 and the pinned libraries, same as .github/workflows/build-windows.yml).
