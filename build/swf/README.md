# SWF patches (`interface/racesex_menu.swf`)

The original mod's `racesex_menu.swf` (Flash/Scaleform, ActionScript 2) needs
two patches to work against RaceMenu 0.4.16's skee64 instead of RaceMenu 0.5.0's:

| # | patch | source | what it does |
|---|-------|--------|--------------|
| 1 | part-catalogue shim | `patch-part-catalogue/__Packages/openracemenu/compat/Skee.as` | RaceMenu 0.4.16 has no `GetSliderPartData` Scaleform API. The shim falls back to enumerating head parts through `GetSliderData(sliderId, 0..max)` so the "+" part browser (hair/beard/brows catalogue with thumbnails) appears. On 0.5.0+ the original code path is used unchanged. |
| 2 | sculpt-undo callback | `patch-sculpt-undo/frame_1/DoAction.as` | skee64 0.4.16 pushes sculpt edits through a GameDelegate callback channel (`AddAction`) instead of calling a root movie function. The patch registers the callback and normalises each action into OpenRaceMenu's history convention, which makes the Sculpt tab's Undo/Redo/History buttons work. |

## SWF lineage (important)

The shipped `racesex_menu.swf` is **not** the AE original. Its lineage:

```
AE original 1.0.1 swf  (md5 73b5e0415b172aec6d6eaf9d3dd8f479, 70,864 bytes)
        |
        |  full FFDec script round-trip + Skee.as shim replacement
        v
SE-patched base        (md5 b1cacfc592136ea40e43f2c86e237ba1, 71,510 bytes)
        |
        |  FFDec -importScript of the patched frame_1/DoAction.as
        v
v10.4 shipped swf      (md5 8a55781f0d32625e3e0ef8e0b42e391b, 71,652 bytes)
```

The committed `prebuilt/racesex_menu_v10_4.swf` is the exact file shipped in
the mod pack (in-game tested). `build_pack.py` always uses that artifact.

## Rebuilding the SWF from source (`build_swf.py`, optional)

`build_swf.py` applies both patches to the AE original with JPEXS FFDec
(the same `tools/FFDec` distribution the upstream OpenRaceMenu repository
ships). The result is **functionally identical** but — due to FFDec's
run-to-run decompiler register renumbering across the other 69 scripts —
not byte-identical to the shipped artifact. That is why the release pack
uses the prebuilt file and this path is provided for source study and
future modifications only:

```
python3 build_swf.py \
    --original-swf <extracted from the 1.0.1 zip: interface/racesex_menu.swf> \
    --ffdec   <path to ffdec-cli.jar (from upstream repo tools/FFDec)> \
    --out     rebuilt_racesex_menu.swf
```

To modify the SWF going forward, patch on top of the SE-patched base
(extract `interface/racesex_menu.swf` from the shipped pack, md5
`8a55781f...`) rather than the AE original — see TECHNICAL.md ("SWF
lineage rules") for why.
