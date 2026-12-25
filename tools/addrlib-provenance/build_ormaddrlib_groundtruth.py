#!/usr/bin/env python3
"""Comprehensive ground-truth harvest for the AE-space (ormaddrlib) backport.

Sources (all local, all public):
  A. CommonLibSSE-classic headers: RELOCATION_ID(<se classic id>, <ae unified id>)
  B. commonlib-ng (2024 era, 1.6.640-generation unified ids): RELOCATION_ID(<se>, <ae640>)
  C. CommonLibSSE-classic Offsets_VTABLE.h: two #ifdef blocks (AE ids / SE ids),
     joined by vtable name -> (se classic id, ae unified id) pairs
  D. CommonLibVR-NG (the EXACT CommonLib OpenRaceMenu pins) Offsets_VTABLE.h:
     VariantID(<se>, <ae>, <vr>) triples -> (se, ae) pairs, cross-checking C

All ae ids -> se classic ids -> 1.5.97 offsets via the user's OFFICIAL
version-1-5-97-0.bin. Merged into the v4 reconstruction (275,202 ids),
ground truth always wins. Writes work/orm_v5/ormaddrlib-1-5-97-0.bin.
"""
import re, sys, json, struct, zipfile
sys.path.insert(0, '/home/z/my-project/scripts')
from addrlib_tool import read_bin, read_bin5

CL = '/home/z/my-project/work/CommonLibSSE-classic'
NG = '/home/z/my-project/work/commonlib-ng'
VR = '/home/z/my-project/work/CommonLibVR-NG'   # the exact lib OpenRaceMenu pins
SK = '/home/z/my-project/work/addresslib/SKSE/Plugins'

truth = {}   # ae_id -> 1.5.97 offset
stats = {}

# ---------- A + B: RELOCATION_ID(se, ae) pairs ----------
def harvest_relocation(root, label):
    pat = re.compile(r'RELOCATION_ID\(\s*(\d+)\s*,\s*(\d+)\s*\)')
    pairs = {}
    import os
    for r, _, files in os.walk(f'{root}/include'):
        for f in files:
            if f.endswith(('.h', '.hpp')):
                txt = open(os.path.join(r, f), encoding='utf-8', errors='replace').read()
                for m in pat.finditer(txt):
                    se, ae = int(m.group(1)), int(m.group(2))
                    if se and ae:
                        pairs.setdefault(ae, se)
    stats[label] = len(pairs)
    return pairs

pairs_classic = harvest_relocation(CL, 'classic RELOCATION_ID pairs')
pairs_ng = harvest_relocation(NG, 'ng-era RELOCATION_ID pairs')

# ---------- C: VTABLE name-joined pairs from classic ----------
vt_txt = open(f'{CL}/include/RE/Offsets_VTABLE.h', encoding='utf-8', errors='replace').read()
lines = vt_txt.splitlines()
ae_block, se_block, cur = {}, {}, None
for ln in lines:
    if '#ifdef SKYRIM_SUPPORT_AE' in ln:
        cur = 'ae'; continue
    if ln.strip() == '#else':
        cur = 'se'; continue
    if ln.strip() == '#endif':
        cur = None; continue
    m = re.match(r'\s*inline constexpr std::array<REL::ID,\s*\d+>\s+(\S+)\s*\{(.+)\};', ln)
    if m and cur:
        name = m.group(1)
        ids = [int(x) for x in re.findall(r'REL::ID\((\d+)\)', m.group(2))]
        (ae_block if cur == 'ae' else se_block)[name] = ids
vt_pairs = {}
for name, ae_ids in ae_block.items():
    se_ids = se_block.get(name)
    if se_ids and len(se_ids) == len(ae_ids):
        for a, s in zip(ae_ids, se_ids):
            if a and s:
                vt_pairs.setdefault(a, s)
stats['classic VTABLE pairs'] = len(vt_pairs)

# ---------- D: VR-NG VariantID triples (cross-check + fill) ----------
vr_pairs = {}
vr_txt = open(f'{VR}/include/RE/Offsets_VTABLE.h', encoding='utf-8', errors='replace').read()
for m in re.finditer(r'VariantID\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(?:0x[0-9A-Fa-f]+|\d+)\s*\)', vr_txt):
    se, ae = int(m.group(1)), int(m.group(2))
    if se and ae:
        vr_pairs.setdefault(ae, se)
stats['VR-NG VariantID pairs'] = len(vr_pairs)

# cross-check C vs D
common_cd = set(vt_pairs) & set(vr_pairs)
mismatch = [a for a in common_cd if vt_pairs[a] != vr_pairs[a]]
print(f"VTABLE cross-check classic vs VR-NG: {len(common_cd)} shared, {len(mismatch)} mismatches")
if mismatch:
    print("  mismatched ae ids:", mismatch[:10])

# ---------- merge all pairs, resolve via official classic library ----------
classic = dict(read_bin(f'{SK}/version-1-5-97-0.bin')['entries'])
all_pairs = {}
for pairs in (pairs_classic, pairs_ng, vt_pairs, vr_pairs):
    for ae, se in pairs.items():
        prev = all_pairs.get(ae)
        if prev is not None and prev != se:
            print(f"  WARNING: conflicting se id for ae {ae}: {prev} vs {se} (keeping first)")
            continue
        all_pairs[ae] = se
stats['merged unique (se,ae) pairs'] = len(all_pairs)

resolved = 0
for ae, se in all_pairs.items():
    if se in classic and classic[se] != 0:
        truth[ae] = classic[se]
        resolved += 1
stats['resolved to 1.5.97 offsets'] = resolved
for k, v in stats.items():
    print(f"  {k}: {v}")

# ReleaseTexture special case: unified 82317 (=443440) -> classic 80294
assert truth.get(443440) == classic[80294] == 0xecdee0
truth[82317] = classic[80294]
print(f"special: 82317 (=443440, BSScaleformExternalTexture::ReleaseTexture) -> 0x{truth[82317]:X}")

# ---------- merge into v4 map ----------
zf = zipfile.ZipFile('/home/z/my-project/download/OpenRaceMenu_SE1597_pack_v4.0.zip')
open('/tmp/v4lib.bin', 'wb').write(zf.read('SKSE/Plugins/versionlib-1-5-97-0.bin'))
mine = dict(read_bin5('/tmp/v4lib.bin')['entries'])

shared = [a for a in truth if a in mine]
agree = sum(1 for a in shared if mine[a] == truth[a])
print(f"\nv4 map vs {len(truth)} ground-truth entries: shared={len(shared)} agree={agree} "
      f"disagree={len(shared)-agree} missing={len(truth)-len(shared)}")

final = dict(mine)
fixed = 0
for ae, off in truth.items():
    if final.get(ae) != off:
        fixed += 1
    final[ae] = off
print(f"applied ground truth: {fixed} entries corrected/added; final map = {len(final)} ids")

# ---------- write ----------
max_id = max(final)
count = max_id + 1
out = bytearray()
out += struct.pack('<i', 5)
out += struct.pack('<4I', 1, 5, 97, 0)
out += b'SkyrimSE.exe' + b'\x00' * (64 - len(b'SkyrimSE.exe'))
out += struct.pack('<iii', 8, 0, count)
arr = bytearray(4 * count)
for ae, off in final.items():
    struct.pack_into('<I', arr, 4 * ae, off)
out += arr
path = '/home/z/my-project/work/orm_v5/ormaddrlib-1-5-97-0.bin'
open(path, 'wb').write(bytes(out))
rt = dict(read_bin5(path)['entries'])
assert rt == final, 'round-trip failed'
print(f"wrote {path}: {len(out)} bytes, round-trip OK")

# ---------- final required-id audit ----------
REQUIRED = {
    71014: 'ResourceStream::Open', 71016: 'ResourceStream::Close',
    401743: 'faceQueue', 14642: 'TESForm retire', 19544: 'CreateReference',
    15443: 'release', 15676: 'prepareSkin', 15678: 'attachSkin',
    24731: 'createHead', 24732: 'attachHead',
    82317: 'BSScaleformExternalTexture::ReleaseTexture (<1.6.1130 branch - USED on 1.5.97)',
    215885: 'VTABLE_RaceSexMenu[0] (AE branch - used on ALL runtimes by this AE-only build)',
    215887: 'VTABLE_RaceSexMenu[1] (AE branch)',
    443440: 'ReleaseTexture (>=1.6.1130 branch - unused on 1.5.97, kept for safety)',
}
print("\nFINAL required-id audit:")
ok = True
for i, what in REQUIRED.items():
    got = rt.get(i, 0)
    print(f"  {i:7d} {what[:60]:62s} -> " + (hex(got) if got else 'MISSING!!!'))
    ok = ok and got != 0
assert ok, 'required ids missing'
print("\nALL REQUIRED IDS RESOLVE.")
json.dump({str(k): v for k, v in truth.items()}, open('/tmp/ground_truth_full.json', 'w'))
