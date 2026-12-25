OpenRaceMenu SE 1.5.97 Compatibility Pack — v10.4
==================================================

WHAT THIS VERSION FIXES (hair catalogue is back)
-------------------------------------------------
You reported: after v10.3, the hair slider lost its "+" — the expandable
catalogue with all the hair styles (and the same for brows, beards, etc.)
was gone; just the plain slider remained.

That was my mistake, and here is exactly what happened:
  * The SE compatibility pack ships a modified interface\racesex_menu.swf.
    Among other things, its compatibility layer contains a small translator:
    your skee64 (RaceMenu 0.4.16) does not know the "GetSliderPartData"
    call that OpenRaceMenu's catalogue needs, so the translator builds the
    part list by asking your skee64 the old way ("GetSliderData") and
    reformatting the answer. That translator is what makes the "+" and the
    catalogue work on SE 1.5.97 at all.
  * When I built v10.3 (the sculpt Undo fix), I rebuilt the menu file from
    the WRONG starting copy — the unmodified original instead of the
    already-translated one. The sculpt fix went in fine, but the translator
    fell out. Everything else still worked because the rest of the file
    really is identical to the original.
  * v10.4 re-applies the sculpt Undo fix on top of the CORRECT file.
    Translator restored, sculpt fix kept.

WHAT IS INSIDE v10.4
--------------------
* interface\racesex_menu.swf = the same SWF that shipped in v10.2 (which
  you confirmed working: catalogue, thumbnails, presets) + ONLY the sculpt
  Undo/Redo callback patch from v10.3 added on top of it.
  Verified script-by-script: all 70 scripts are bit-identical to v10.2's
  except the one main-frame script that carries the Undo fix — which is
  bit-identical to the one you already tested in v10.3.
* OpenRaceMenu.dll is UNCHANGED (v10.2 binary, md5 10f709783f77c8e8becf7f2e2082cb42)
  — the load-save crash fix from v10.2 is still in place.
* Everything else unchanged from v10.2/v10.3.

WHAT YOU SHOULD SEE NOW
-----------------------
* Hair / brows / beards / etc.: the "+" is back; expanding opens the
  catalogue with the style cards and thumbnails, exactly like v10.2.
* Sculpt tab: Undo enables after the first brush stroke, Redo after an
  undo, the History row works ("N / M", click to jump), Ctrl+Z / Ctrl+Y
  work — exactly like v10.3.
* Presets tab previews and save loading: unchanged from v10.2.

INSTALL (clean!)
----------------
1. REMOVE the previous pack version completely (Vortex/MO2: uninstall every
   file of the old "OpenRaceMenu SE1597 pack" — SKSE\Plugins\SkeeCompat.dll
   must NOT exist; this pack does not ship it).
2. Install this zip with your mod manager (no ESP, nothing in load order).
3. The mod must win the conflict on interface\racesex_menu.swf
   (below RaceMenu in Vortex / above RaceMenu in MO2 left pane).
4. skee64.dll must be the original RaceMenu 0.4.16 one
   (md5 6df8589175031c701b7fc5d2befa9f4a). This pack never touches it.
5. Keep the official Address Library installed (version-1-5-97-0.bin).

QUICK TEST
----------
1. Launch, open character creation -> Hair: the "+" shows; expand it —
   the catalogue with cards fills in (first open can take a while, cached
   after).
2. Sculpt tab: one brush stroke -> Undo enables and reverts the stroke;
   History shows "1 / 1" and grows.
3. Presets tab: previews still render.
4. Load a save: still no crash.

FILES (for the record)
----------------------
SKSE\Plugins\OpenRaceMenu.dll            v10.2 binary, unchanged (10f709783f77c8e8becf7f2e2082cb42)
SKSE\Plugins\ormaddrlib-1-5-97-0.bin     unchanged since v5  (29905b8181b308f62374a2a138bf3ad6)
SKSE\Plugins\versionlib-1-5-97-0.bin     classic library, unchanged (72750027c3653697f41ddeff9a480e2f)
interface\racesex_menu.swf               v10.4 = v10.2 SWF + sculpt Undo fix (8a55781f0d32625e3e0ef8e0b42e391b)
interface\openrm\...                     unchanged since v9
