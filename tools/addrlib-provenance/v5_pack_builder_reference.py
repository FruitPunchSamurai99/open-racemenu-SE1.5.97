#!/usr/bin/env python3
"""Build OpenRaceMenu_SE1597_pack_v5_0.zip

v5 architecture:
  - versionlib-1-5-97-0.bin   = CLASSIC id space (converted 1:1 from the user's own
                                official version-1-5-97-0.bin) -> serves po3_PapyrusExtender
                                and every other modern CommonLib plugin on 1.5.97.
  - OpenRaceMenu.dll          = original 1.0.1 with ONE in-place same-length string patch:
                                "versionlib" -> "ormaddrlib" in the loader path, so it reads
                                Data/SKSE/Plugins/ormaddrlib-1-5-97-0.bin instead.
  - ormaddrlib-1-5-97-0.bin   = the v4-proven AE-space backport (renamed), private to
                                OpenRaceMenu. No other plugin touches this name.
  - SkeeCompat.dll            = unchanged from v1/v4 (proven to launch).
  - interface/                = unchanged OpenRaceMenu 1.0.1 UI files.

Verification battery runs BEFORE packaging; nothing ships unless all checks pass.
"""
import zipfile, hashlib, struct, sys, os, json
sys.path.insert(0, '/home/z/my-project/scripts')
from addrlib_tool import read_bin, read_bin5

W = '/home/z/my-project/work'
V5 = f'{W}/orm_v5'
UP = '/home/z/my-project/upload'
SK = f'{W}/addresslib/SKSE/Plugins'
os.makedirs(V5, exist_ok=True)

report = []
def check(name, ok, detail=''):
    report.append((name, ok, detail))
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + (f"  {detail}" if detail else ''))
    if not ok:
        print("\n*** BUILD ABORTED: verification failed ***")
        sys.exit(1)

# =====================================================================
# 1. ORIGINAL DLL ground truth
# =====================================================================
orig = open(f'{V5}/original_OpenRaceMenu.dll', 'rb').read()
check('original dll md5', hashlib.md5(orig).hexdigest() == 'c5a73c3dadf7b591bfdbe9b712e89d16',
      hashlib.md5(orig).hexdigest())

# =====================================================================
# 2. STRING PATCH  "versionlib" -> "ormaddrlib"  (10 bytes -> 10 bytes)
# =====================================================================
PAT = b'Data/SKSE/Plugins/versionlib-{}.bin'
NEW = b'Data/SKSE/Plugins/ormaddrlib-{}.bin'
assert len(PAT) == len(NEW) == 35
pos = orig.find(PAT)
check('loader string found exactly once', orig.count(PAT) == 1, f'@0x{pos:X}')
check('no other versionlib in dll', orig.count(b'versionlib') == 1)
check('no classic version- branch string', orig.count(b'version-{}.bin') == 0)

patched = bytearray(orig)
patched[pos:pos + len(NEW)] = NEW
patched = bytes(patched)
open(f'{V5}/OpenRaceMenu.dll', 'wb').write(patched)

# diff must be exactly the 7 differing bytes inside the prefix (v,e,r,s,i,o,n,l,i,b vs o,r,m,a,d,d,r,l,i,b
# -> positions 0..6 differ, 7..9 'lib' identical). Prefix starts 18 bytes into the string.
PREFIX_OFF = pos + len(b'Data/SKSE/Plugins/')
diffs = [i for i in range(len(orig)) if orig[i] != patched[i]]
check('dll size unchanged', len(patched) == len(orig))
check('dll diff = exactly 7 bytes at prefix offset',
      len(diffs) == 7 and all(PREFIX_OFF <= i < PREFIX_OFF + 7 for i in diffs),
      f'diff at 0x{diffs[0]:X}..0x{diffs[-1]:X}')
check('patched string reads correctly',
      patched.find(b'Data/SKSE/Plugins/ormaddrlib-{}.bin') == pos and patched.count(b'ormaddrlib') == 1)

# PE structural verification with pefile
import pefile
pe_o = pefile.PE(data=orig, fast_load=False)
pe_p = pefile.PE(data=patched, fast_load=False)
same_secs = [(s.Name, s.VirtualAddress, s.SizeOfRawData, s.PointerToRawData, s.Characteristics)
             for s in pe_o.sections] == [(s.Name, s.VirtualAddress, s.SizeOfRawData, s.PointerToRawData, s.Characteristics)
                                         for s in pe_p.sections]
check('PE sections identical', same_secs, f'{len(pe_o.sections)} sections')
check('PE entry point identical', pe_o.OPTIONAL_HEADER.AddressOfEntryPoint == pe_p.OPTIONAL_HEADER.AddressOfEntryPoint)
check('PE image size identical', pe_o.OPTIONAL_HEADER.SizeOfImage == pe_p.OPTIONAL_HEADER.SizeOfImage)
pe_o.parse_data_directories(); pe_p.parse_data_directories()
imp_o = sorted((e.dll, i.name) for e in pe_o.DIRECTORY_ENTRY_IMPORT for i in e.imports)
imp_p = sorted((e.dll, i.name) for e in pe_p.DIRECTORY_ENTRY_IMPORT for i in e.imports)
check('PE import table identical', imp_o == imp_p, f'{len(imp_p)} imports')
# string offset must live inside a raw data section
sec_hit = any(s.PointerToRawData <= pos < s.PointerToRawData + s.SizeOfRawData for s in pe_p.sections)
check('patched offset inside a mapped section', sec_hit)
print(f"      patched dll md5: {hashlib.md5(patched).hexdigest()}")

# =====================================================================
# 3. CLASSIC versionlib-1-5-97-0.bin (serves po3 + all modern plugins)
#    Converted 1:1 from the user's own official version-1-5-97-0.bin.
# =====================================================================
classic = read_bin(f'{SK}/version-1-5-97-0.bin')
check('classic source parses', classic['fmt'] == 1 and len(classic['entries']) == 778674,
      f"entries={len(classic['entries'])} version={classic['version']}")

entries = classic['entries']
max_id = max(i for i, _ in entries)
count = max_id + 1
out = bytearray()
out += struct.pack('<i', 5)
out += struct.pack('<4I', 1, 5, 97, 0)
name = b'SkyrimSE.exe'
out += name + b'\x00' * (64 - len(name))
out += struct.pack('<iii', 8, 0, count)
arr = bytearray(4 * count)
n = 0
for ident, off in entries:
    if off != 0 and ident <= max_id:
        struct.pack_into('<I', arr, 4 * ident, off)
        n += 1
out += arr
open(f'{V5}/versionlib-1-5-97-0.bin', 'wb').write(bytes(out))
print(f"      classic versionlib written: {len(out)} bytes, {count} slots, {n} mapped ids")

# round-trip: every source id->offset must match
rt = read_bin5(f'{V5}/versionlib-1-5-97-0.bin')
rt_map = dict(rt['entries'])
src_map = dict(entries)
check('classic round-trip 100%', rt_map == src_map,
      f"{len(rt_map)} ids, mismatches={sum(1 for k,v in src_map.items() if rt_map.get(k)!=v)}")
check('id 514315 present (the po3 crash id)', rt_map.get(514315) == src_map[514315],
      f"offset 0x{rt_map[514315]:X}")
check('classic file md5 recorded', True, hashlib.md5(open(f'{V5}/versionlib-1-5-97-0.bin','rb').read()).hexdigest())

# =====================================================================
# 4. PRIVATE AE-space ormaddrlib-1-5-97-0.bin (serves OpenRaceMenu only)
#    Built by v5_repair_aemap_full.py: v4 reconstruction + 8,861 ground-truth
#    entries from CommonLib RELOCATION_ID/VTABLE dual-id constants joined
#    with the user's official classic library.
# =====================================================================
ae = read_bin5(f'{V5}/ormaddrlib-1-5-97-0.bin')
ae_map = dict(ae['entries'])
check('AE library parses (fmt5, 1-5-97-0)', ae['fmt'] == 5 and ae['version'] == (1, 5, 97, 0),
      f"{len(ae_map)} mapped ids")

# every id the OpenRaceMenu 1.0.1 binary + its pinned CommonLib resolve at runtime
# on a 1.5.97 host (AE-only build -> GetRuntime() compiles to AE; version() is live
# so the ExternalTexture ternary takes the <1.6.1130 branch):
REQUIRED_IDS = [71014, 71016, 401743, 14642, 19544, 15443, 15676, 15678, 24731, 24732,
                82317, 215885, 215887, 443440]
missing = [i for i in REQUIRED_IDS if ae_map.get(i, 0) == 0]
check('all 14 runtime-referenced AE ids resolve', not missing, f'missing={missing}')
for i in REQUIRED_IDS:
    print(f"      id {i}: -> 0x{ae_map[i]:X}")

# ground-truth subset audit: every harvested (se,ae) pair must be consistent
import json
gt = json.load(open('/tmp/ground_truth_full.json'))
bad = [int(a) for a, off in gt.items() if ae_map.get(int(a)) != off]
check('all 8,861 ground-truth entries present in shipped map', not bad, f'bad={bad[:5]}')

# =====================================================================
# 5. SkeeCompat.dll unchanged from v1/v4
# =====================================================================
v4zip = zipfile.ZipFile('/home/z/my-project/download/OpenRaceMenu_SE1597_pack_v4.0.zip')
v1zip = zipfile.ZipFile(f'{UP}/OpenRaceMenu_SE1597_pack_v1.0.zip')
sc_v1 = v1zip.read('SKSE/Plugins/SkeeCompat.dll')
sc_v4 = v4zip.read('SKSE/Plugins/SkeeCompat.dll')
check('SkeeCompat identical in v1 and v4', sc_v1 == sc_v4, f'{len(sc_v1)} bytes')
open(f'{V5}/SkeeCompat.dll', 'wb').write(sc_v1)

# interface files straight from the user's Nexus original zip
ormzip = zipfile.ZipFile(f'{UP}/Open RaceMenu 204086 1.0.1 2026-12-22T23-03Z Ae46Wdb5j.zip')
iface_names = [n for n in ormzip.namelist() if n.startswith('interface/') and not n.endswith('/')]
check('interface files present in original zip', len(iface_names) == 21, f'{len(iface_names)} files')
os.makedirs(f'{V5}/interface', exist_ok=True)
for n in iface_names:
    zp = f'{V5}/{n}'
    os.makedirs(os.path.dirname(zp), exist_ok=True)
    open(zp, 'wb').write(ormzip.read(n))
    # must be byte-identical to what v4 shipped (already proven set)
    if n in v4zip.namelist():
        assert v4zip.read(n) == ormzip.read(n), f'divergence: {n}'
check('interface files byte-identical to v4 set', True)

# =====================================================================
# 6. SUMMARY + manifest
# =====================================================================
print('\n===== BUILD OK - verification battery passed =====')
manifest = {}
for root, _, files in os.walk(V5):
    for f in files:
        p = os.path.join(root, f)
        rel = os.path.relpath(p, V5).replace('\\', '/')
        manifest[rel] = hashlib.md5(open(p, 'rb').read()).hexdigest()
json.dump(manifest, open(f'{V5}/manifest.json', 'w'), indent=1)
for k in sorted(manifest):
    if k != 'original_OpenRaceMenu.dll':
        print(f"  {manifest[k]}  {k}")
