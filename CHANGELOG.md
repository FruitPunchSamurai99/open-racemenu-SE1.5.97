# Changelog

All versions of this backport are derived from OpenRaceMenu 1.0.1 (AE build,
Nexus 204086). Versions up to v10.4 were developed and in-game tested against
Skyrim SE 1.5.97 / SKSE 2.0.20 / RaceMenu 0.4.16 + ECE.

## v10.4 (current)

* Fixed the v10.3 regression: the head-part catalogue ("+" browser with
  thumbnails for hairs/beards/brows) disappeared in v10.3 because the SWF
  patch was rebuilt on the wrong base SWF, losing the 0.4.16 part-catalogue
  shim. v10.4 = the correct SWF lineage (v10.2 base + sculpt fix).
* Everything else identical to v10.2/v10.3: sculpt Undo/Redo works, presets
  render and load, save/load safe.
* User-tested: fully working.

## v10.3

* Fixed Sculpt tab: Undo/Redo/History were permanently greyed out. skee64
  0.4.16 pushes sculpt actions through a GameDelegate callback instead of the
  root movie function the AE UI listens for; the SWF now registers the
  `AddAction` callback and normalises actions into OpenRaceMenu's history
  convention.
* Regression: rebuilt the patched SWF from the AE-original base instead of
  the already-patched SE base — the part-catalogue shim was lost (fixed in
  v10.4). DLL unchanged from v10.2.

## v10.2

* Fixed a deterministic CTD when loading a save or starting a new game after
  the preset preview actor had been created. `PreviewActor::ReleaseForLoad`
  calls `SetObjectReference(nullptr)`; on SE 1.5.97 that virtual faults with
  a null argument (AE tolerates it). Patched to a direct
  `data.objectReference = 0` store — same intent, no virtual dispatch.
* User-tested: previews render, saves load, new game works.

## v10.1

* Fixed the v10.0 main-menu CTD: the bridge's relocation-table scan read past
  the end of the injected section (out-of-bounds read on the main thread).
  Replaced with a builder-patched pointer + validate-then-apply relocation
  (bounds-checked, idempotent by construction).
* Fixed logging to use the bound IAT (the previous build read the import
  name-table, which would have crashed at the first log write).
* Fixed missing NO-OP handling for two override slots (21/32): without it,
  OpenRaceMenu's calls would have forwarded to skee64 0.4.16 slot 21 =
  `RemoveAllOverrides()` — wiping all NiOverride data game-wide. Now ORM
  callers get a no-op; 0.4.16 clients (ECE, RaceMenu) are unaffected.
* Added the unicorn x86-64 execution battery to the release gate (runs the
  shipped bytes end-to-end in emulation).

## v10.0

* New architecture: the SKEE compatibility bridge is embedded inside
  OpenRaceMenu.dll as a new PE section (.ormv10) and hooks the plugin's own
  `Connect()` so it installs right before the SKEE version checks. Only
  calls originating from OpenRaceMenu.dll get bridged behaviour; every other
  skee64 client keeps seeing the stock 0.4.16 interfaces.
* The bridge registers a "Preset" interface and upgrades the version set
  OpenRaceMenu requires (Preset 1 / Override 2 / NiTransform 3 / BodyMorph 5
  / Overlay 2), remaps the changed virtual slots, and implements preset
  loading by replicating skee64 0.4.16's own load pipeline
  (LoadJson/LoadBinary/ApplyPresetData/refresh, decoded from its binary).
* Dropped `SkeeCompat.dll` from the pack entirely.
* Had the main-menu CTD + two latent bugs fixed in v10.1 (see above).

## v9 (and v6–v8)

* Added the `.ormq` section: a rebuilt export table exposing
  `SKSEPlugin_Query` (SKSE 2.0.20 skips plugins without it — the AE build
  only exported Load/Version), plus a retry-loop bypass in
  `SKSEPlugin_Load` and lazy-Connect retry fixes in the two Resolve
  wrappers. This is the version where the plugin actually loaded and
  hair/overlay/brow/makeup thumbnails first worked on SE 1.5.97.
* First shipped the patched `racesex_menu.swf` with the part-catalogue shim.

## v5.0

* Split the address libraries: the AE-built DLL now reads a private
  `ormaddrlib-1-5-97-0.bin` (AE numbering) via a same-length filename patch,
  while `versionlib-1-5-97-0.bin` (classic numbering) serves every modern
  plugin (fixed the po3_PapyrusExtender "Invalid ID: 514315" boot crash —
  two consumers, one filename, two incompatible numbering systems).
* Ground-truth overlay of 8,861 CommonLib-verified ID mappings, including
  the three the thumbnail pipeline needs (82317 ReleaseTexture,
  215885/215887 RaceSexMenu vtable).

## v1–v4 (early attempts, superseded)

* v1: unmodified AE DLL + separate SkeeCompat bridge DLL + original UI —
  game booted, menus worked, no thumbnails (the DLL silently never loaded:
  no `SKSEPlugin_Query` export — understood only later).
* v2/v3: code injection into OpenRaceMenu.dll / skee64.dll experiments —
  game dead. Lessons: never touch skee64.dll, never inject code.
* v4: first AE-numbered address library — poisoned the shared
  `versionlib-1-5-97-0.bin` filename for other plugins (po3 crash), fixed
  properly in v5 by the two-library split.
