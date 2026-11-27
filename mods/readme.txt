CLAUDE ENGINE - MODS FOLDER
===========================

There are two ways to add content:

1) Put files straight into this folder, using the same layout as the game's
   "assets" folder:
     characters/<name>.json        characters (Psych Engine format)
     stages/<name>.json            stages (Psych Engine format)
     data/<song>/<song>.json       charts (also <song>-hard.json, events.json)
     songs/<song>/Inst.ogg         instrumental
     songs/<song>/Voices.ogg       vocals  (or Voices-bf.ogg + Voices-dad.ogg)
     images/...                    pictures and spritesheets
     music/  sounds/  weeks/

2) Or make one folder per mod, e.g.  mods/MyMod/  with the same layout inside.
   Psych Engine mod folders can be copied in like this.

Any file with the same path as a base-game file replaces it.

To turn a mod folder off, add a line "MyMod|0" to mods/modsList.txt.
