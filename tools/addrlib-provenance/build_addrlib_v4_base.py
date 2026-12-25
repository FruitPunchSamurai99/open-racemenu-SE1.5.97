#!/usr/bin/env python3
"""Build the final versionlib-1-5-97-0.bin (backported address library).

Sources merged in priority order:
  1. se_ae.csv hand-maintained (sseid<->aeid, confidence) - HIGHEST trust, only conf>=2
  2. se-ae-attempted-match.csv (binary diff 1.5.97 <-> 1.6.318) joined via 1.6.318 lib
  3. name matches: skyrimae.rename (aeid->name) <-> 1.5.97_comments.csv (sse_addr->name)

Output: format 5 dense array (same format as official versionlib-1-7-*.bin)
"""
import csv, json, re, struct, sys
sys.path.insert(0, '/home/z/my-project/scripts')
from addrlib_tool import read_bin

W = '/home/z/my-project/work'
SRC = f'{W}/addrlib_src'
BASE = 0x140000000

# ---------- source 2: attempted-match join ----------
h318 = read_bin(f'{W}/addresslib/SKSE/Plugins/versionlib-1-6-318-0.bin')
aeid_by_318addr = {v: k for k, v in h318['entries']}
auto = {}
with open(f'{SRC}/se-ae-attempted-match.csv') as f:
    r = csv.reader(f); next(r)
    for row in r:
        sse_addr, ae_addr = int(row[0], 16), int(row[1], 16)
        aeid = aeid_by_318addr.get(ae_addr - BASE)
        if aeid is not None:
            auto[aeid] = sse_addr - BASE
print(f"[1] auto diff join: {len(auto)} ids")

# ---------- source 1: hand-maintained ----------
se_by_id = {}
with open(f'{SRC}/offsets-1.5.97.0.csv') as f:
    r = csv.reader(f); next(r)
    for row in r:
        se_by_id[int(row[0])] = int(row[1], 16)
hand = {}
hand_conf = {}
with open(f'{SRC}/se_ae.csv') as f:
    r = csv.reader(f); next(r)
    for row in r:
        sseid, aeid, conf = int(row[0]), int(row[1]), int(row[2])
        if sseid in se_by_id:
            hand[aeid] = se_by_id[sseid]
            hand_conf[aeid] = conf
print(f"[2] hand mapping: {len(hand)} ids (conf>=2: {sum(1 for c in hand_conf.values() if c>=2)})")

# ---------- source 3: name matching ----------
GENERIC = re.compile(
    r'(sub_|loc_|j_|nullsub_|Func\d+|MonitorAPO|\+\d+|::sub|\$SG|__|TlsCallback|::`|lambda|dynamic initializer)', re.I)
def clean_name(n):
    n = re.sub(r'_1[0-9A-Fa-f]{6,}$', '', n)  # strip _ADDR suffix
    return n.strip()

ae_names = {}
for line in open(f'{SRC}/skyrimae.rename'):
    parts = line.split(None, 1)
    if len(parts) == 2:
        try:
            ae_names[int(parts[0])] = clean_name(parts[1])
        except ValueError:
            pass
se_names = {}   # name -> sse offset
with open(f'{SRC}/1.5.97_comments.csv') as f:
    r = csv.reader(f); next(r)
    for row in r:
        nm = clean_name(row[1])
        if not GENERIC.search(nm) and len(nm) > 8:
            se_names.setdefault(nm, int(row[0], 16) - BASE)
name_match = {}
for aeid, nm in ae_names.items():
    if not GENERIC.search(nm) and len(nm) > 8 and nm in se_names:
        name_match[aeid] = se_names[nm]
print(f"[3] name matches: {len(name_match)} ids")

# ---------- merge with priority: hand(conf>=2) > auto > name ----------
final = {}
notes = {'hand_hi': 0, 'auto': 0, 'name': 0, 'hand_overrode_auto': 0}
for aeid, off in auto.items():
    final[aeid] = off; notes['auto'] += 1
for aeid, off in hand.items():
    if aeid in final:
        if hand_conf[aeid] >= 2 and final[aeid] != off:
            final[aeid] = off
            notes['hand_overrode_auto'] += 1
    else:
        final[aeid] = off
        notes['hand_hi'] += (hand_conf[aeid] >= 2)
for aeid, off in name_match.items():
    if aeid not in final:
        final[aeid] = off; notes['name'] += 1
print(f"merged: {len(final)} ids   {notes}")

# ---------- coverage check against everything the DLL might reference ----------
dll = open(f'{W}/openrm_original/SKSE/Plugins/OpenRaceMenu.dll', 'rb').read()
ae_space = set()
for fn in ['versionlib-1-6-640-0.bin', 'versionlib-1-6-1170-0.bin']:
    ae_space |= set(k for k, _ in read_bin(f'{W}/addresslib/SKSE/Plugins/{fn}')['entries'])
cands = set()
for i in range(len(dll) - 4):
    v = struct.unpack_from('<I', dll, i)[0]
    if 1 <= v <= 600000 and v in ae_space:
        cands.add(v)
known = set(json.load(open('/tmp/all_known_ids.json')))
uncovered = sorted(c for c in cands | known if c not in final)
print(f"dll full-scan candidates: {len(cands)}; uncovered after merge: {len(uncovered)}")
print("still uncovered (direct-call ids of interest):",
      [c for c in (15443, 24732) if c not in final])

# ---------- write format-5 bin ----------
max_id = max(511000, max(final) if final else 0)
count = max_id + 1
out = bytearray()
out += struct.pack('<i', 5)
out += struct.pack('<4I', 1, 5, 97, 0)
name = b'SkyrimSE.exe'
out += name + b'\x00' * (64 - len(name))
out += struct.pack('<iii', 8, 0, count)
arr = bytearray(4 * count)
for aeid, off in final.items():
    if aeid <= max_id:
        struct.pack_into('<I', arr, 4 * aeid, off)
out += arr
path = '/home/z/my-project/work/out/versionlib-1-5-97-0.bin'
import os
os.makedirs('/home/z/my-project/work/out', exist_ok=True)
open(path, 'wb').write(bytes(out))
print(f"WROTE {path}: {len(out)} bytes, {count} slots, {len(final)} mapped ids")

# ---------- round-trip validation ----------
d2 = open(path, 'rb').read()
fmt = struct.unpack_from('<i', d2, 0)[0]
ver = struct.unpack_from('<4I', d2, 4)
nm = d2[20:84].split(b'\x00')[0].decode()
ptr, datafmt, cnt = struct.unpack_from('<iii', d2, 84)
assert fmt == 5 and ver == (1, 5, 97, 0) and nm == 'SkyrimSE.exe' and ptr == 8
assert cnt == count and len(d2) == 96 + 4 * count
ok = 0
for aeid, off in final.items():
    got = struct.unpack_from('<I', d2, 96 + 4 * aeid)[0]
    assert got == off, f"roundtrip fail {aeid}"
    ok += 1
print(f"round-trip: {ok}/{len(final)} ids verified OK")
json.dump({str(k): v for k, v in final.items()}, open('/tmp/final_map.json', 'w'))
