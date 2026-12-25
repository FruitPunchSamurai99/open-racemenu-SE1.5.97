# Building the pack

## Requirements

* Python 3.9+
* `pip install ziglang==0.17.1` (compiles the bridge; the pinned version
  reproduces the shipped bridge binary byte-for-byte)
* Two downloads, passed as flags (nothing here redistributes them):
  * the original **OpenRaceMenu 1.0.1** AE zip — Nexus mod
    [204086](https://www.nexusmods.com/skyrimspecialedition/mods/204086)
  * the official **version-1-5-97-0.bin** — meh321's
    [Skyrim SE Address Library](https://www.nexusmods.com/skyrimspecialedition/mods/32444)
* Java, only for the optional SWF from-source rebuild (see `swf/README.md`)

## Build

```
python3 build_pack.py \
    --original-zip "<OpenRaceMenu 1.0.1 zip>" \
    --addresslib   "<version-1-5-97-0.bin>" \
    --out          "../dist/OpenRaceMenu_SE1597_pack_v10_4.zip"
```

Every stage pins and asserts the MD5 of the user-tested v10.4 artifacts; a
successful run is a byte-exact reproduction (independent zip timestamps
aside). Add `--keep-work` to keep the intermediates (bridge DLL, staged
DLLs) for inspection.

## Verify

```
cd ..
python3 verify/verify_pack.py dist/OpenRaceMenu_SE1597_pack_v10_4.zip \
    --original-zip "<same original zip>"
python3 verify/verify_dll.py <extracted SKSE/Plugins/OpenRaceMenu.dll>
```

## Layout

* `build_pack.py` — the whole pipeline (10 steps, each annotated and
  md5-pinned)
* `addrlib_tool.py` — address-library .bin parser/writer
* `swf/` — the two ActionScript patch sources + the optional FFDec rebuild
  recipe + lineage documentation
