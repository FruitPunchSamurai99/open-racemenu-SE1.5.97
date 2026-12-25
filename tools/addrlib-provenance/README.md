# ormaddrlib provenance

`prebuilt/ormaddrlib-1-5-97-0.bin` (md5 `29905b8181b308f62374a2a138bf3ad6`,
275,373 mapped IDs) is the private address library the patched OpenRaceMenu
DLL reads instead of the shared `versionlib-1-5-97-0.bin`. It maps
**AE Address-Library IDs** (the numbering the AE-built OpenRaceMenu 1.0.1
binary was compiled against) to **SE 1.5.97 RVAs**.

It is a generated data table (ID -> offset facts) built entirely from public
sources:

1. **Base reconstruction** (`build_addrlib_v4_base.py`): merged
   - the community SSE<->AE ID correspondence CSVs from the public
     [Skyrim VR Address Library](https://github.com/alandtse/skyrimvr_addresslib)
     corpus (`addrlib_src/`, ~59 MB, not committed here),
   - a binary-diff join of the official 1.5.97 and 1.6.318 address libraries,
   - symbol-name matching between AE symbol lists and 1.5.97 symbol exports.
2. **Ground-truth overlay** (`build_ormaddrlib_groundtruth.py`): every
   `RELOCATION_ID(se, ae)` / `VariantID(se, ae, vr)` constant pair harvested
   from the public CommonLibSSE headers
   ([CommonLibSSE-classic](https://github.com/CharmedBaryon/CommonLibSSE) and
   the CommonLibVR-NG tree OpenRaceMenu pins), resolved to 1.5.97 offsets
   through the official classic library. Ground truth always wins over the
   reconstruction. This step also adds the three IDs the DLL needs that pure
   matching missed: 82317 (`BSScaleformExternalTexture::ReleaseTexture`, the
   thumbnail injection path), 215885/215887 (RaceSexMenu vtable slots).
3. `v5_pack_builder_reference.py` is the original pack builder that ran the
   full verification battery (all 14 runtime-resolved IDs, round-trip checks)
   before first shipping the file.

The scripts are kept for provenance exactly as run during development; they
reference the original build environment's paths (`/home/z/my-project/...`)
and its input corpus, and are **not** needed to build the mod pack —
`build/build_pack.py` consumes the committed `prebuilt/` copy directly.

All 14 IDs the OpenRaceMenu 1.0.1 binary actually resolves at runtime on a
1.5.97 host were verified present and correct (see the audit in
`v5_pack_builder_reference.py`, REQUIRED_IDS list), and every ground-truth
entry was cross-checked against two independent CommonLib checkouts.
