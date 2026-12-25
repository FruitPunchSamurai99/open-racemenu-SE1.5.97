# OpenRaceMenu — Skyrim SE 1.5.97 backport

An unofficial backport of [OpenRaceMenu](https://www.nexusmods.com/skyrimspecialedition/mods/204086)
(by Wuerfelhusten) to **Skyrim Special Edition 1.5.97 / SKSE 2.0.20 /
RaceMenu 0.4.16**, bringing its thumbnail previews (overlays, hairs, presets),
part catalogue and UI to the last pre-AE runtime — including setups running
ECE alongside RaceMenu.

OpenRaceMenu replaces the RaceMenu character-creation UI. RaceMenu itself
stays installed and keeps doing the work; this backport makes the AE-built
plugin and its Flash UI run correctly against the older skee64 0.4.16 that
ships with RaceMenu 0.4.16 on SE 1.5.97.

**Everything in this repository builds the mod byte-for-byte from two public
downloads** (the original mod zip and the official SE Address Library). See
[build](#building) below.

## Requirements (end user)

| component | version |
|-----------|---------|
| Skyrim Special Edition | **1.5.97** (pre-AE runtime) |
| SKSE | 2.0.20 |
| RaceMenu | 0.4.16 (SE build) — skee64.dll untouched |
| Address Library (SE 1.5.97) | official `version-1-5-97-0.bin` stays installed |

Not compatible with AE (1.6+) runtimes — use the original mod there.

## Install

1. Remove any previous version of this backport (especially older packs that
   shipped a `SkeeCompat.dll` — it must not exist).
2. Install with your mod manager (Vortex/MO2). No ESP, nothing in the load
   order.
3. The mod must **win** the conflict on `interface\racesex_menu.swf`
   (below RaceMenu in Vortex / above RaceMenu in MO2's left pane).
4. Open the character creation menu. Thumbnail previews render in the
   background on first open (can take up to a minute) and cache to
   `Data\textures\interface\openrm\cache\`.

Full details: `pack/README_v10_READ_FIRST.txt` (this file also ships inside
the mod archive).

## What was changed vs the original mod

The original mod is open source (GPL-3.0-or-later) and built for
Skyrim AE / RaceMenu 0.5.0. This backport adds no features of its own; it
adapts the stock 1.0.1 release binaries to the older platform:

* **OpenRaceMenu.dll** — the original AE binary, carrying five surgical
  binary patches: a private address-library filename, a rebuilt export table
  (SKSE 2.0.20 requires `SKSEPlugin_Query`), two loader/loop fixes, an
  embedded SKEE interface bridge (makes the AE plugin see the RaceMenu 0.5.0
  interface set that skee64 0.4.16 does not provide), and a fix for an
  SE-only crash on save load. All documented in [TECHNICAL.md](TECHNICAL.md).
* **racesex_menu.swf** — two ActionScript patches (head-part catalogue
  fallback, sculpt Undo/Redo callbacks). Sources in `build/swf/`.
* **ormaddrlib-1-5-97-0.bin** — a private AE-numbered address library so the
  plugin can resolve addresses on 1.5.97 without touching the shared
  `versionlib-1-5-97-0.bin` other plugins depend on.
* Everything else in the mod archive is byte-identical to the original 1.0.1
  release.

No ESP, no BSA, no Papyrus scripts, no SKSE co-save data. The mod writes only
thumbnail PNG caches and a diagnostic log.

## Building

Requires: Python 3.9+, Java (only if you also want to re-patch the SWF from
source), and `pip install ziglang==0.17.1` for the bridge compile.

```
cd build
python3 build_pack.py \
    --original-zip "<OpenRaceMenu 1.0.1 AE zip from Nexus 204086>" \
    --addresslib   "<official version-1-5-97-0.bin from Nexus 32444>" \
    --out          ../dist/OpenRaceMenu_SE1597_pack_v10_4.zip

# verify (recommended):
python3 verify/verify_pack.py ../dist/OpenRaceMenu_SE1597_pack_v10_4.zip \
    --original-zip "<same original zip>"
python3 verify/verify_dll.py <extracted SKSE/Plugins/OpenRaceMenu.dll>
```

Every pipeline stage asserts the pinned MD5 of the user-tested v10.4 build,
so a successful run reproduces the shipped mod exactly (zip member timestamps
aside). `python3 verify/verify_pack.py` re-checks any built archive
independently.

Repository layout:

```
build/          reproducible build (build_pack.py) + SWF patch sources + recipe
bridge/         the embedded SKEE bridge (C + generated thunks + generator)
prebuilt/       committed artifacts that are not bit-reproducible from
                sources alone (patched SWF) or are generated data with heavy
                provenance inputs (ormaddrlib)
pack/           the end-user README that ships inside the mod archive
verify/         pack/DLL verifiers + the development analysis batteries
tools/          ormaddrlib provenance (how the private address library was made)
```

## Credits & license

* **OpenRaceMenu** by [Wuerfelhusten](https://github.com/Wuerfelhusten/open-racemenu)
  (Nexus Mods 204086) — the entire mod; go endorse it.
* RaceMenu / skee64 by expired6978 and contributors (GPL-3.0).
* This backport's changes are released under the **GPL-3.0-or-later** (see
  [LICENSE](LICENSE)), the same license as the original mod, as required for
  a derivative work. Third-party components keep their own licenses — see the
  original mod's THIRD_PARTY_NOTICES.md.

The backport contains no Bethesda assets beyond what the original mod already
redistributes (its SWFs embed vanilla UI classes with credit, unchanged
here).

## Disclaimer

Binary-patched third-party software, provided as-is, in the hope it is
useful. Bugs here are the backport's, not the original author's — please do
not report backport issues on the upstream tracker. Keep rotating saves; see
"Save safety" in TECHNICAL.md for the full analysis.
