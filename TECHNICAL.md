# Technical notes — the SE 1.5.97 backport

This document explains every change the backport makes to the stock
OpenRaceMenu 1.0.1 (AE) release, why each exists, and how the result was
verified. It is written for maintainers; nothing here is needed to install or
use the mod.

Ground rules that shaped the whole design:

* **Never modify skee64.dll** (RaceMenu's plugin) — a modified skee64.dll
  destroyed saves in early experiments. The user's original skee64 0.4.16
  (md5 `6df8589175031c701b7fc5d2befa9f4a`) must keep working for RaceMenu,
  ECE and every other NiOverride client.
* Only mod-owned files ship; nothing in the load order; zero Papyrus; zero
  SKSE co-save footprint.
* Every change is minimal and independently verifiable at the byte level.

## 1. The problem

OpenRaceMenu 1.0.1 is built for the AE toolchain against RaceMenu 0.5.0's
skee64 (interface set: Preset 1 / Override 2 / NiTransform 3 / BodyMorph 5 /
Overlay 2, plus the `GetSliderPartData` Scaleform API). On SE 1.5.97 with
RaceMenu 0.4.16, five things break:

1. SKSE 2.0.20 skips plugins that do not export `SKSEPlugin_Query` — the AE
   build only exports `SKSEPlugin_Load`/`SKSEPlugin_Version`.
2. The plugin resolves addresses through the AE Address Library numbering,
   which is incompatible with the classic 1.5.97 numbering in the shared
   `versionlib-1-5-97-0.bin` (see §2).
3. skee64 0.4.16 registers no "Preset" interface and reports older interface
   versions (Override 1 / NiTransform 2 / BodyMorph 4 / Overlay 1), so
   OpenRaceMenu's preset pipeline refuses to resolve.
4. skee64 0.4.16's virtual method layout differs from 0.5.0's on several
   interfaces — some calls would land on unrelated methods (one is
   `RemoveAllOverrides()`, catastrophic).
5. Two SE-only runtime faults: a spin-loop in `SKSEPlugin_Load`, and a crash
   in `Actor::SetObjectReference(nullptr)` during save load (§6).

The Flash UI additionally assumes 0.5.0-only Scaleform APIs (§7).

## 2. Address libraries — one filename, two numbering systems

Modern CommonLib plugins on 1.5.97 read `versionlib-1-5-97-0.bin` expecting
**classic** IDs (778,674 entries, incl. 514315 for po3_PapyrusExtender). The
AE-built OpenRaceMenu reads the same filename expecting **AE** IDs. One file
cannot serve both; shipping the AE-numbered file there crashes every other
plugin (the v4 "Invalid ID: 514315" boot crash), shipping the classic file
leaves OpenRaceMenu without addresses.

**Fix (v5, kept ever since):** a same-length string patch inside the DLL,
`Data/SKSE/Plugins/versionlib-{}.bin` -> `.../ormaddrlib-{}.bin` (exactly 7
differing bytes at file offset 0x1D0692, verified: size, sections, entry
point and imports otherwise identical). The pack then ships both files:

| file | numbering | served to |
|------|-----------|-----------|
| `versionlib-1-5-97-0.bin` | classic (format-5 copy of the official `version-1-5-97-0.bin`) | every modern plugin |
| `ormaddrlib-1-5-97-0.bin` | AE IDs -> SE 1.5.97 RVAs, 275,373 entries | OpenRaceMenu only |

Provenance of `ormaddrlib`: community SSE<->AE ID correspondence data +
CommonLibSSE `RELOCATION_ID`/`VariantID` constant pairs resolved through the
official classic library; all 14 IDs the binary resolves at runtime were
verified (see `tools/addrlib-provenance/`).

## 3. `.ormq` — the SKSE 2.0.20 export-table fix

SKSE 2.0.20's plugin loader requires the legacy `SKSEPlugin_Query` export.
The AE build doesn't have one, so on 1.5.97 the plugin was silently never
loaded (why v1–v5 showed "no thumbnails" with no error).

The backport appends a 512-byte `.ormq` section (RVA 0x33A000) containing:

* a position-independent `SKSEPlugin_Query` stub: fills the `SKSEPluginInfo`
  struct (infoVersion 1, name, declared version) and returns TRUE;
* a rebuilt `IMAGE_EXPORT_DIRECTORY` at RVA 0x33A040 exposing all three
  exports — `SKSEPlugin_Load` (original RVA, parsed from the original export
  table), `SKSEPlugin_Query` (the stub), `SKSEPlugin_Version` (original RVA);
* the export name strings.

The header edits are: NumberOfSections 8 -> 9, SizeOfImage 0x33A000 ->
0x33B000, DataDirectory[EXPORT] -> (0x33A040, 0x28). The generator lives in
`build/build_pack.py` (`build_ormq_section`), byte-verified against the
user-tested build.

Two loader-era code patches ship in the same step:

| RVA | old | new | purpose |
|-----|-----|-----|---------|
| 0x500AA | `75 f3` (jne -13) | `eb 00` | break a retry spin inside `SKSEPlugin_Load` under the SE loader |
| 0x62A32 | `75 08` | `90 90` | lazy-Connect wrapper: retry instead of giving up with the "exchange unavailable" error |
| 0x62B1A | `75 1d` | `90 90` | same for the second wrapper |

## 4. The embedded SKEE bridge (`.ormv10`)

The compatibility bridge is compiled from `bridge/bridge_v10.c` +
`bridge/thunks.s` with zig cc (`-target x86_64-windows-gnu -shared -Os
-nostdlib ...`, no imports, no CRT) and embedded into OpenRaceMenu.dll as a
new section `.ormv10` at RVA 0x33B000 by `build/build_pack.py` step 7.

### Installation

The plugin's own `Connect()` (Appearance.cpp `Impl::Connect`, RVA 0x62720)
exchanges the SKEE interface map via SKSE's messaging system. The hook is
placed at RVA 0x6276B — immediately after the exchange Dispatch returns —
and calls the bridge stub with the map pointer and the plugin's own base
address. `bridge_install()`:

1. derives the skee64 base from the map's vtable pointer and validates a
   set of binary anchors (RTTI-verified vtable addresses of skee64 0.4.16,
   see bridge source) — on any mismatch it bails and the plugin behaves
   exactly like the unpatched build (no regression risk);
2. queries the four registered interfaces (Override, NiTransform, BodyMorph,
   Overlay), wraps them, `Remove`+`Add`s the wrappers into skee64's own
   interface map (its `Add` refuses duplicates), and registers a new
   "Preset" interface;
3. applies the bridge image's DIR64 relocations (validate-then-apply,
   idempotent by construction, so Connect retries can never double-relocate);
4. writes a four-line install report to
   `Data/SKSE/Plugins/OpenRaceMenu_v10.log` through the host DLL's already
   bound IAT (no new imports).

### Caller-aware dispatch

Every wrapper slot decides by return address: calls originating inside the
OpenRaceMenu.dll image get bridged behaviour; everyone else (ECE, RaceMenu,
NetScriptFramework plugins) gets the original 0.4.16 object and slot,
preserved byte-for-byte (tail-jmp forwarders, argument-agnostic).

For OpenRaceMenu callers the wrappers:

* `GetVersion` reports the 0.5.0 set (Preset 1 / Override 2 / NiTransform 3
  / BodyMorph 5 / Overlay 2) — this is what makes the plugin's Resolve()
  gates pass;
* remap the slots whose meaning changed between 0.4.16 and 0.5.0
  (binary-verified against the shipped ORM DLL's call sites):

| interface | ORM slot (0.5.0) | -> skee64 0.4.16 slot |
|-----------|------------------|------------------------|
| Override | 13 RemoveAllArmorOverridesByReference | 20 RemoveAllReferenceOverrides |
| Override | 21 SetNodeProperties | NO-OP (no 0.4.16 equivalent) |
| Override | 26 RemoveAllNodeOverridesByReference | 26 (exact) |
| Override | 32 SetSkinProperties | NO-OP (slot 51 is handle-based, unsafe) |
| Override | 37 RemoveAllSkinOverridesByReference | 53 (exact) |
| NiTransform | 20 RemoveAllReferenceTransforms | 8 |
| NiTransform | 22 UpdateNodeAllTransforms | 13 |
| BodyMorph | 11 ClearMorphs | 11 (exact) |
| Overlay | 4 AddOverlays | 6 |
| Overlay | 8 EraseOverlays | 10 |

  The two NO-OPs are load-bearing: forwarded naively, ORM's slot-21 call
  would hit skee64 0.4.16's `RemoveAllOverrides()` and wipe all NiOverride
  data game-wide.

* `Preset` interface: `SavePreset` returns false (unsupported); `LoadPreset`
  replicates skee64 0.4.16's own preset-load pipeline, decoded from its
  binary: allocate the 0x170-byte container, construct, ref-count,
  `LoadJsonPreset` / `LoadBinaryPreset` (Data-relative, case-insensitive
  path handling — ORM's forward-slash relative path is passed as-is),
  apply the tint mask, `ApplyPresetData(actor, 0xF)`, invoke the head
  refresh, release. The recipe and every constant are in `bridge_v10.c`.

The two dead error strings in the Resolve wrappers ("SKEE interface exchange
unavailable" / "RaceMenu 0.5.0.0 required") are repointed at bridge status
strings, turning the presets tab into an on-screen diagnostic if the bridge
ever fails to install.

### Why embed at all?

The bridge was a separate DLL (SkeeCompat) in v1–v9. SKSE's loader silently
skipped it on the target machine (mod-manager shadowing, loader quirks), so
the fix never activated. Embedding removes the third file entirely — and
hooking the plugin's own Connect() guarantees the bridge installs exactly
when the plugin needs it.

## 5. The save-load CTD fix (v10.2)

**Crash:** loading a save (or starting a new game) after the presets tab had
been opened CTDs at `Actor::SetObjectReference+12`, called from
OpenRaceMenu.dll+0x2918E during the SKSE `kPreLoadGame` message.

**Cause:** `PreviewActor::ReleaseForLoad()` calls
`actor->SetObjectReference(nullptr)` (virtual slot 0x84) to unlink the
preview actor's base form before the save is read. With a null argument and
an already-cleared base link, SE 1.5.97's implementation faults; AE's
tolerates it. The path only became reachable once presets worked (v10.1+).

**Fix (11 bytes at RVA 0x29183):** replace the virtual call with the direct
store it was trying to achieve:

```
old: 48 8B 01              mov rax, [rcx]              ; vtable
     33 D2                 xor edx, edx                ; nullptr
     FF 90 20 04 00 00     call [rax+0x420]            ; -> CTD on SE
new: 48 C7 41 40 00 00 00 00  mov qword [rcx+0x40], 0  ; data.objectReference = 0
     90 90 90                 nop x3
```

`+0x40` is `TESObjectREFR::data.objectReference` on SE 1.5.97
(CommonLibSSE-classic layout). The two other `SetObjectReference` call sites
(passing non-null bases) are untouched.

## 6. SWF patches and lineage rules

Two ActionScript patches (sources in `build/swf/`):

1. **Part-catalogue shim** (`openracemenu/compat/Skee.as`): when
   `GetSliderPartData` is unavailable (0.4.16), enumerates the catalogue via
   `GetSliderData(sliderId, 0..max)` and relaxes the "+" gating condition.
   This is what makes the hair/beard/brow browser with thumbnails appear on
   RaceMenu 0.4.16.
2. **Sculpt-undo callback** (root `frame_1/DoAction.as`): registers the
   GameDelegate `AddAction` callback skee64 0.4.16 uses and normalises
   actions into ORM's history convention (splice future entries, ring-buffer
   shift, id assignment).

**Lineage rules** (learned the hard way — v10.3 regressed the catalogue by
violating them):

* the shipped `racesex_menu.swf` is a modified artifact with its own
  lineage (AE original -> SE-patched base b1cacfc5 -> v10.4 8a55781f);
* **never** patch from the AE original — always from the latest shipped SWF;
* FFDec decompile/recompile is not bit-stable (register renumbering) —
  verify SWF changes with normalised script diffs and tag dumps, not raw
  text comparison;
* because of that, the repo ships the user-tested SWF as a prebuilt artifact
  and the from-source rebuild (documented, functional) is reference-only.

## 7. Verification methodology

Every release was gated by batteries, and the same proofs are reproducible
from this repo:

* **Static**: `verify/verify_dll.py` re-reads all patch sites, sections,
  export table and hook target of the final DLL (19 checks).
* **Packaging**: `verify/verify_pack.py` pins the 25-member manifest and
  re-diffs the 20 unchanged UI files against the original 1.0.1 zip.
* **Build determinism**: `build/build_pack.py` asserts the MD5 of every
  intermediate (v5 e1e8bdd2... -> v9 763f57ca... -> v10.1 54c6f1c2... ->
  v10.2/10.4 10f70978...), so any divergence from the user-tested bytes
  aborts the build.
* **Development batteries** (reference, in `verify/reference/`): the 61/82/24
  -check static batteries plus a full unicorn x86-64 emulation that executes
  the shipped bridge bytes end-to-end against the real skee64 0.4.16
  interface map, including the per-caller dispatch and the NO-OP slots.

## 8. Save safety

The pack contains no ESP/BSA/Papyrus and registers no SKSE serialization —
OpenRaceMenu writes zero bytes to the `.skse` co-save; skee64.dll is
untouched, so all co-save blocks keep coming from the user's own 0.4.16.
Disk writes are limited to thumbnail cache PNGs (delete-safe) and a log.
Appearance edits made through the menu serialise through the game's own
chargen flow in vanilla format. The preview actor is created unplaced, never
persistent, and retired before a save loads. Failure mode of a bug here is a
native CTD (costs the session), not save corruption; the one generic caveat
— a CTD landing exactly while the game writes a save can truncate that save
— is true of vanilla as well.

## 9. Known limitations

* `SavePreset` is unsupported (the bridge returns false); loading presets
  and all preview features work.
* The `LoadPreset` recipe runs skee64 0.4.16 internals on OpenRaceMenu's
  worker thread — the known-risk area if preset application ever misbehaves
  (the `v10 LoadPreset:` log line shows progress).
* No-OP'd: override slots 21/32 (SetNodeProperties/SetSkinProperties) —
  no 0.4.16 equivalents exist; they are no-ops for a fresh preview actor.
* AE (1.6+) users should use the original mod, not this backport.

## 10. Troubleshooting quick reference

| symptom | first check |
|---------|-------------|
| plugin "not loaded" (no thumbnails, no log) | `Data/SKSE/Plugins/OpenRaceMenu_v10.log` exists? mod manager conflict on the DLL? |
| presets tab shows a "v10 bridge ..." message | the message names the failing stage; get `OpenRaceMenu_v10.log` + `skse64.log` |
| same SetObjectReference crash as v10.1 | stale DLL installed — check the DLL md5 against `README_v10_READ_FIRST.txt` |
| no part catalogue / no sculpt undo | installed `racesex_menu.swf` md5 must be `8a55781f0d32625e3e0ef8e0b42e391b`; mod must win the SWF conflict |
| po3 "Invalid ID" style crashes at boot | another mod shipped a bad `versionlib-1-5-97-0.bin`; ours is the classic-numbered copy (md5 `72750027c3653697f41ddeff9a480e2f`) |
