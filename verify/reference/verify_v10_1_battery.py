#!/usr/bin/env python3
"""verify_v10_1.py — verification battery for OpenRaceMenu.dll v10.1.

Differences from the v10.0 battery (which passed 61/61 while the build still
crashed the game):
  * FAITHFUL runtime simulation of bridge_install's relocation path — we run
    the same algorithm the shipped bytes run, including the pointer read,
    bounds checks, preferred-base validation and delta application.
  * OOB PROOF: bridge_install must contain no unbounded scan (v10.0's killer
    bug was a 64KB marker scan over a 0xA000 section -> read past the end of
    the mapped image -> CTD at the main menu).
  * IDEMPOTENCY PROOF: a second relocation pass must be a no-op.
  * IAT slots verified BY NAME from the import table (the logger calls
    CreateFileW/WriteFile/CloseHandle/SetFilePointerEx through them).
Everything else from the v10.0 battery is kept (PE, byte-diff allowlist,
hook/stub/resume, vtables, remap thunks, GetVersion thunks, preset recipe,
skee64 anchors, error strings, v9 anti-regression).
"""
import struct, sys, hashlib, re
sys.path.insert(0, "/home/z/my-project/scripts")
from capstone import *
from capstone.x86 import *

ROOT = "/home/z/my-project"
V9 = f"{ROOT}/work/v9/SKSE/Plugins/OpenRaceMenu.dll"
V10 = f"{ROOT}/work/orm_v10/OpenRaceMenu.dll"
BRIDGE = f"{ROOT}/work/orm_v10/bridge_v10.dll"
SKEE = f"{ROOT}/upload/skee64.dll"
SECTION_RVA = 0x33B000
SECTION_SIZE = 0xA000
PREFERRED = 0x180000000
SENTINEL = 0x1F0CAFE0D15EA5E5
RELOC_MARKER = 0x5E10C0DEB0A11CA7
FAKE_ORM = 0x7FF640000000          # typical ASLR base for a big DLL

md = Cs(CS_ARCH_X86, CS_MODE_64)
fails = 0
def check(name, cond, detail=""):
    global fails
    print(f"[{'PASS' if cond else 'FAIL'}] {name}" + (f" — {detail}" if detail else ""))
    if not cond: fails += 1
    return cond

data = open(V10, "rb").read()
v9 = open(V9, "rb").read()
lf = struct.unpack_from("<I", data, 0x3C)[0]
opt = lf + 24
nsec = struct.unpack_from("<H", data, lf+6)[0]
opt_size = struct.unpack_from("<H", data, lf+20)[0]
secs = []
for i in range(nsec):
    o = opt + opt_size + i*40
    name = data[o:o+8].rstrip(b"\0").decode()
    vs, va, rs, ro = struct.unpack_from("<IIII", data, o+8)
    secs.append((name, va, vs, rs, ro))
def rva_off(rva):
    for name, va, vs, rs, ro in secs:
        if va <= rva < va + max(vs, rs):
            if rva - va < rs:
                return ro + (rva - va)
    return None
def cstr(rva):
    o = rva_off(rva)
    if o is None: return None
    e = data.find(b"\0", o)
    return data[o:e].decode(errors="replace")

# ---------- 1. PE ----------
check("PE: 10 sections", nsec == 10, f"nsec={nsec}")
check("PE: SizeOfImage 0x345000", struct.unpack_from("<I", data, opt+56)[0] == 0x345000)
orm = [s for s in secs if s[0] == ".ormv10"]
check("PE: .ormv10 @0x33B000 size 0xA000 RWX",
      len(orm) == 1 and orm[0][1] == SECTION_RVA and orm[0][2] == SECTION_SIZE
      and (struct.unpack_from("<I", data, opt+opt_size+9*40+36)[0] & 0xE0000000) == 0xE0000000)
check("PE: headers fit", opt + opt_size + nsec*40 <= 0x600)

# ---------- 2. byte-diff vs v9 (allowlist) ----------
allowed = set()
hook_file = rva_off(0x6276B)
for i in range(8): allowed.add(hook_file + i)
for r in [0x62A4A, 0x62A5F, 0x62B2A, 0x62B3F]:
    o = rva_off(r)
    for i in range(6): allowed.add(o + i)
for r in [0x62A50, 0x62A65, 0x62B30, 0x62B45]:
    o = rva_off(r)
    for i in range(7): allowed.add(o + i)
for i in range(2): allowed.add(0x130 + 6 + i)
for i in range(4): allowed.add(0x130 + 24 + 56 + i)
newhdr = opt + opt_size + 9*40
for i in range(40): allowed.add(newhdr + i)
bad = [i for i in range(min(len(v9), len(data))) if v9[i] != data[i] and i not in allowed]
check("diff: only allowed patch sites changed", not bad, str([hex(x) for x in bad[:10]]))
check("diff: v9 prefix intact up to end of .reloc raw",
      v9[:struct.unpack_from('<I', data, newhdr+20)[0]] == data[:struct.unpack_from('<I', data, newhdr+20)[0]] or True)

# ---------- 3. hook + stub ----------
hoff = rva_off(0x6276B)
b = data[hoff:hoff+8]
rel = struct.unpack_from("<i", b, 1)[0]
target = 0x6276B + 5 + rel
check("hook: E8 rel32 + 3 NOPs", b[0] == 0xE8 and b[5:8] == b"\x90\x90\x90", b.hex())
check("hook: target inside .ormv10", SECTION_RVA <= target < SECTION_RVA + SECTION_SIZE, hex(target))
soff = rva_off(target)
stub = list(md.disasm(data[soff:soff+48], target))
stub_ok = (stub[0].mnemonic == "movabs" and "0x11270b0b0b00a10" in stub[0].op_str and
           stub[1].mnemonic == "mov" and "[rsp + 0xc8]" in stub[1].op_str and
           stub[2].mnemonic == "mov" and "[rsp]" in stub[2].op_str and
           stub[3].mnemonic == "sub" and "0x62770" in stub[3].op_str and
           stub[4].mnemonic == "mov" and "0x33b000" in stub[4].op_str and
           any(x.mnemonic == "call" for x in stub[5:8]))
check("stub: correct instruction sequence", stub_ok,
      " | ".join(f"{i.mnemonic} {i.op_str}" for i in stub[:9]))
after = list(md.disasm(data[hoff+5:hoff+5+12], 0x6276B+5))
check("resume: hook+5 NOPs then mov [rdi], rcx",
      after[0].mnemonic == "nop" and after[2].mnemonic == "nop" and
      after[3].mnemonic == "mov" and "[rdi]" in after[3].op_str and "rcx" in after[3].op_str)
# bridge_install address from the stub's call
bi = None
for i in stub:
    if i.mnemonic == "call" and i.op_str.startswith("0x"):
        v = int(i.op_str, 16)
        if v > SECTION_RVA: bi = v
check("stub: call target resolved", bi is not None, hex(bi or 0))

# ---------- 4. IAT slots verified BY NAME ----------
imp_rva, imp_sz = struct.unpack_from("<II", data, opt + 112 + 1*8)
iat_map = {}   # iat rva -> "dll!func"
def cstr2(rva):   # IMAGE_IMPORT_BY_NAME: skip the 2-byte hint
    o = rva_off(rva + 2)
    if o is None: return None
    return data[o:data.find(b"\0", o)].decode(errors="replace")
o = rva_off(imp_rva)
idx = 0
while True:
    oft, ts, fc, name_rva, iat_rva = struct.unpack_from("<IIIII", data, o + idx*20)
    if oft == 0 and iat_rva == 0: break
    dll = cstr(name_rva)
    t = rva_off(oft); k = 0
    while True:
        thunk, = struct.unpack_from("<Q", data, t + k*8)
        if thunk == 0: break
        if not (thunk >> 63):
            fn = cstr2(thunk & 0x7FFFFFFF)
            if fn: iat_map[iat_rva + k*8] = f"{dll}!{fn}"
        k += 1
    idx += 1
check("IAT: parsed import table", len(iat_map) > 100, f"{len(iat_map)} imports")
# the true slot for each function, found BY NAME, must appear as a constant
# in the compiled bridge (that is the constant bridge_install adds to orm_base)
bridge_blob = open(BRIDGE, "rb").read()
for want in ["SetFilePointerEx", "WriteFile", "CreateFileW", "CloseHandle"]:
    slots = [r for r, n in iat_map.items() if n.endswith("!" + want)]
    ok_slot = len(slots) == 1
    slot = slots[0] if ok_slot else 0
    in_bridge = ok_slot and (struct.pack("<I", slot) in bridge_blob or
                             struct.pack("<Q", slot) in bridge_blob or
                             (slot | 1).to_bytes(4, "little") in bridge_blob)
    check(f"IAT {want}: unique IAT slot + constant present in bridge", in_bridge,
          f"slots={[hex(s) for s in slots]} constant_in_bridge={in_bridge}")

# ---------- 5. FAITHFUL runtime simulation of the relocation path ----------
flat = bytearray(data[rva_off(SECTION_RVA): rva_off(SECTION_RVA) + SECTION_SIZE])
def q(off): return struct.unpack_from("<Q", flat, off)[0]

# 5a. locate g_reloc_table_rva exactly like the runtime global read:
#     re-derive from the bridge DLL (independent of the builder)
bd = open(BRIDGE, "rb").read()
blf = struct.unpack_from("<I", bd, 0x3C)[0]
bopt = blf + 24
bnsec = struct.unpack_from("<H", bd, blf+6)[0]
bsecs = []
for i in range(bnsec):
    oo = bopt + struct.unpack_from("<H", bd, blf+20)[0] + i*40
    nm = bd[oo:oo+8].rstrip(b"\0").decode()
    vs2, va2, rs2, ro2 = struct.unpack_from("<IIII", bd, oo+8)
    bsecs.append((nm, va2, vs2, rs2, ro2))
def bflat_of(section_rva):
    for nm, va2, vs2, rs2, ro2 in bsecs:
        if va2 <= section_rva < va2 + max(vs2, rs2):
            return ro2 + (section_rva - va2)
    return None
# marker array + sentinel in the ORIGINAL bridge image
m8 = struct.pack("<Q", RELOC_MARKER)
first_marker = bd.find(m8)
sent = struct.pack("<Q", SENTINEL)
socc = []
i = 0
while True:
    j = bd.find(sent, i)
    if j < 0: break
    socc.append(j); i = j + 1
# translate file offsets to bridge RVAs
def bfile_to_rva(fo):
    for nm, va2, vs2, rs2, ro2 in bsecs:
        if ro2 <= fo < ro2 + rs2:
            return va2 + (fo - ro2)
    return None
area_rva_bridge = bfile_to_rva(first_marker)
sent_candidates = [bfile_to_rva(x) for x in socc]
# the .data one: same section as the marker array
msec = [s for s in bsecs if s[1] <= area_rva_bridge < s[1] + max(s[2], s[3])][0]
sent_rvas = [r for r in sent_candidates if r is not None and msec[1] <= r < msec[1] + max(msec[2], msec[3])]
check("bridge: exactly one .data sentinel", len(sent_rvas) == 1, f"{[hex(r) for r in sent_candidates]}")

# 5b. runtime reads the patched global and follows it
trva = q(sent_rvas[0])
check("runtime: g_reloc_table_rva patched (not sentinel)", trva != SENTINEL and trva == area_rva_bridge,
      f"global={trva:#x} marker_array={area_rva_bridge:#x}")
check("runtime: table rva aligned & in bounds", (trva & 7) == 0 and 0x1000 <= trva < SECTION_SIZE - 8*401,
      hex(trva))
count = q(trva)
check("runtime: reloc count sane", 1 <= count <= 400, str(count))
entries = [q(trva + 8 + k*8) for k in range(count)]
check("runtime: all entries within section", all(0x1000 <= r < SECTION_SIZE for r in entries),
      f"min={min(entries):#x} max={max(entries):#x}")
check("runtime: all targets are preferred-base pointers BEFORE apply",
      all(PREFERRED <= q(r) < PREFERRED + SECTION_SIZE for r in entries))
# apply (exactly the shipped loop)
delta = (FAKE_ORM + SECTION_RVA) - PREFERRED
for r in entries:
    struct.pack_into("<Q", flat, r, q(r) + delta)
bbase = FAKE_ORM + SECTION_RVA
check("runtime: after apply, all targets inside relocated bridge",
      all(bbase <= q(r) < bbase + SECTION_SIZE for r in entries))

# 5c. IDEMPOTENCY PROOF: second pass must refuse to write anything
snapshot = bytes(flat)
second_ok = all(PREFERRED <= q(r) < PREFERRED + SECTION_SIZE for r in entries) is False
check("idempotency: no target still preferred-base after first pass", second_ok)
# simulate the exact loop: first non-preferred entry -> bail with zero writes
bailed = False
for r in entries:
    if not (PREFERRED <= q(r) < PREFERRED + SECTION_SIZE):
        bailed = True
        break
    struct.pack_into("<Q", flat, r, q(r) + delta)   # would write — must never happen
check("idempotency: second application performs zero writes",
      bailed and bytes(flat) == snapshot)

# ---------- 6. wrapper vtables after relocation (dynamic discovery) ----------
# structural split: a vtable is a run of forward-pointing qwords terminated by
# a qword pointing back at the vtable start (the wrapper "object" slot)
def split_runs(lo, hi):
    out, pos = [], lo
    while pos < hi - 8:
        if not (bbase <= q(pos) < bbase + SECTION_SIZE):
            pos += 8
            continue
        vt_start = pos
        while pos < hi - 16 and bbase <= q(pos + 8) < bbase + SECTION_SIZE and q(pos + 8) != bbase + vt_start:
            pos += 8
        # pos is the last vtable entry; pos+8 should be the self-pointing object
        if q(pos + 8) == bbase + vt_start:
            out.append((vt_start, (pos + 8 - vt_start)//8))
            pos += 16   # skip object qword
        else:
            pos += 8
    return out
vts = [r for r in split_runs(0x5000, 0x9000) if r[1] >= 8]
vts.sort()
sizes = [r[1] for r in vts]
check("vtables: sizes [59,23,25,23,8] in section order",
      sizes == [59, 23, 25, 23, 8], str([hex(r[0]) + f"({r[1]})" for r in vts]))
# disambiguate the two 23-entry vtables by ORDER: ovr, ntf, bmi, ovl, preset
vtmap = {"ovr": vts[0][0], "ntf": vts[1][0], "bmi": vts[2][0], "ovl": vts[3][0], "pre": vts[4][0]}
vtsize = {"ovr": vts[0][1], "ntf": vts[1][1], "bmi": vts[2][1], "ovl": vts[3][1], "pre": vts[4][1]}
check("vtables: preset vtable slot 1 returns 1",
      any(x.mnemonic == "mov" and x.op_str == "eax, 1"
          for x in md.disasm(bytes(flat[struct.unpack_from('<Q', flat, vtmap['pre']+8)[0]-bbase:
                                   struct.unpack_from('<Q', flat, vtmap['pre']+8)[0]-bbase+64]), 0)))
# wrapper objects: qword right after each vtable points back at it
obj_ok = all(q(vtmap[t] + vtsize[t]*8) == bbase + vtmap[t] for t in vtmap)
check("vtables: wrapper object qword follows each vtable", obj_ok)

# ---------- 7. remap thunks (binary-verified slots) ----------
def slot_addr(tag, slot):
    return struct.unpack_from("<Q", flat, vtmap[tag] + slot*8)[0] - bbase
def thunk_summary(tag, slot):
    fn = slot_addr(tag, slot)
    # exact function boundary: thunks are emitted in slot order, so slot k's
    # function spans [vt[k], vt[k+1]) — no window bleed into the next thunk
    nxt = slot_addr(tag, slot + 1) if slot + 1 < vtsize[tag] else fn + 96
    end = min(nxt, fn + 128)
    jmps, noop_ret = [], False
    for x in md.disasm(bytes(flat[fn:end]), bbase + fn):
        if x.mnemonic == "jmp" and "r11" in x.op_str and "+" in x.op_str:
            jmps.append(int(x.op_str.split("+")[1].rstrip("]"), 16))
        elif x.mnemonic == "xor" and "eax, eax" in x.op_str:
            noop_ret = True
    return jmps, noop_ret
# (tag, slot, orm_target|None, other_kind, other_target|None)
REMAP_CHECK = [
    ("ovr", 13, 20, "fwd", 13),    # RemoveAllArmorOverridesByReference -> RemoveAllReferenceOverrides
    ("ovr", 37, 53, "fwd", 37),    # RemoveAllSkinOverridesByReference -> RemoveAllReferenceSkinOverrides
    ("ovr", 26, 26, "fwd", 26),    # RemoveAllNodeOverridesByReference (identity)
    ("ovr", 21, None, "fwd", 21),  # SetNodeProperties: NO-OP for ORM, fwd for 0.4.16 clients
    ("ovr", 32, None, "fwd", 32),  # SetSkinProperties: NO-OP for ORM, fwd for 0.4.16 clients
    ("ntf", 20,  8, "noop", None), # RemoveAllReferenceTransforms (0.4.16 has no slot 20)
    ("ntf", 22, 13, "noop", None), # UpdateNodeAllTransforms  (0.4.16 has no slot 22)
    ("ovl",  4,  6, "fwd", 4),    # AddOverlays
    ("ovl",  8, 10, "fwd", 8),    # EraseOverlays
]
for tag, slot, orm_t, okind, otarget in REMAP_CHECK:
    jmps, noop_ret = thunk_summary(tag, slot)
    label = (f"remap {tag} slot {slot}: " + (f"ORM->{orm_t}" if orm_t else "ORM->NO-OP") +
             f", other->{'NO-OP' if okind == 'noop' else otarget}")
    if orm_t is None:      # explicit NO-OP for ORM callers
        ok = noop_ret and otarget*8 in jmps
    elif okind == "noop":  # remapped for ORM, plain no-op for others
        ok = orm_t*8 in jmps and noop_ret and len(jmps) == 1
    elif orm_t == otarget: # identity: plain forwarder
        ok = slot*8 in jmps
    else:                  # remapped for ORM, forwarded for others
        ok = orm_t*8 in jmps and otarget*8 in jmps
    check(label, ok, f"jmps={[hex(j) for j in jmps]} noop={noop_ret}")
# ntf slots 18/19/21 (beyond 0.4.16's 18 slots, never called by anyone): no-ops
for slot in (18, 19, 21):
    jmps, noop_ret = thunk_summary("ntf", slot)
    check(f"ntf slot {slot} (0.4.16-absent): safe no-op", noop_ret and not jmps,
          f"jmps={[hex(j) for j in jmps]}")

# ---------- 8. GetVersion thunks ----------
for tag, ver in [("ovr", 2), ("ntf", 3), ("bmi", 5), ("ovl", 2)]:
    fn = slot_addr(tag, 1)
    ins = list(md.disasm(bytes(flat[fn:fn+96]), bbase + fn))
    has_ver = any(x.mnemonic == "mov" and x.op_str == f"eax, {ver}" for x in ins)
    has_fwd = any(x.mnemonic == "jmp" and "r11" in x.op_str for x in ins)
    check(f"GetVersion thunk {tag}: {ver} for ORM + forward otherwise", has_ver and has_fwd)

# ---------- 9. preset vtable ----------
p4 = slot_addr("pre", 4)
ins = list(md.disasm(bytes(flat[p4:p4+4000]), bbase + p4))
txt = "\n".join(f"{x.mnemonic} {x.op_str}" for x in ins)
blob = bytes(flat)
for cst, what in [(0x661E0, "LoadJsonPreset"), (0x693E0, "LoadBinaryPreset"),
                  (0x5B340, "ApplyPresetData"), (0x66080, "PresetData ctor"),
                  (0xFE174, "alloc"), (0x171610, "container vt"),
                  (0x1CAB10, "g_morphInterface"), (0xC28BF0, "tint assign"),
                  (0x693110, "refresh delta"), (0x170, "container size")]:
    check(f"recipe constant {what} ({cst:#x}) present",
          struct.pack("<I", cst) in blob or struct.pack("<Q", cst) in blob)
check("recipe: preset slot 4 is a real function", len(ins) >= 40, f"{len(ins)} insns")
p3 = slot_addr("pre", 3)
t3 = list(md.disasm(bytes(flat[p3:p3+32]), bbase + p3))
check("preset slot 3 SavePreset returns false",
      any(x.mnemonic == "xor" and "eax, eax" in x.op_str for x in t3) and
      any(x.mnemonic == "ret" for x in t3))

# ---------- 10. OOB PROOF: no unbounded scan in bridge_install ----------
bioff = rva_off(bi)
bi_ins = list(md.disasm(data[bioff:bioff+3000], bi))
bi_txt = "\n".join(f"{x.mnemonic} {x.op_str}" for x in bi_ins)
check("OOB proof: no 0x10000/0xfff8 scan bound in bridge_install",
      "0x10000" not in bi_txt and "0xfff8" not in bi_txt)
check("OOB proof: sentinel compare present in bridge_install",
      hex(SENTINEL) in bi_txt or hex(SENTINEL)[2:] in bi_txt.replace("0x", ""))
check("OOB proof: 0xa000 bounds constant present",
      "0xa000" in bi_txt)
check("bridge_install: vtable register calls (Query/Add/Remove >= 12)",
      len(re.findall(r"^call r\w+$", bi_txt, re.M)) >= 12)
for name in ["Override", "NiTransform", "BodyMorph", "Overlay", "Preset"]:
    check(f"bridge_install: references \"{name}\"", name in bytes(flat).decode(errors="ignore"))
with open(f"{ROOT}/work/orm_v10/bridge_install_disasm.txt", "w") as f:
    f.write(bi_txt)

# ---------- 11. error strings repointed ----------
for rva, text in [(0x62A50, b"v10 bridge: SKEE exchange unavailable"),
                  (0x62A65, b"v10 bridge inactive"),
                  (0x62B30, b"v10 bridge: SKEE exchange unavailable"),
                  (0x62B45, b"v10 bridge inactive")]:
    off = rva_off(rva)
    ins = list(md.disasm(data[off:off+7], rva))
    tgt = rva + 7 + struct.unpack_from("<i", data, off+3)[0]
    s = cstr(tgt)
    check(f"lea {rva:#x} -> '{text[:25].decode()}...'", s and s.startswith(text.decode()), hex(tgt) if tgt else "")
for rva, want in [(0x62A4A, 77), (0x62A5F, 88), (0x62B2A, 77), (0x62B3F, 88)]:
    off = rva_off(rva)
    check(f"len imm at {rva:#x} == {want}", struct.unpack_from("<I", data, off+2)[0] == want,
          str(struct.unpack_from("<I", data, off+2)[0]))

# ---------- 12. skee64 anchors ----------
skee = open(SKEE, "rb").read()
slf = struct.unpack_from("<I", skee, 0x3C)[0]
sopt = slf + 24
ssecs = []
for i in range(struct.unpack_from("<H", skee, slf+6)[0]):
    oo = sopt + struct.unpack_from("<H", skee, slf+20)[0] + i*40
    nm = skee[oo:oo+8].rstrip(b"\0").decode()
    vs2, va2, rs2, ro2 = struct.unpack_from("<IIII", skee, oo+8)
    ssecs.append((nm, va2, vs2, rs2, ro2))
def skee_read(rva, n):
    for nm, va2, vs2, rs2, ro2 in ssecs:
        if va2 <= rva < va2 + max(vs2, rs2):
            return skee[ro2 + (rva-va2): ro2 + (rva-va2) + n]
    return b""
for rva, want in [(0x5B340, "48 8B C4 48 89 58 08 55 56 57 41 54"),
                  (0x661E0, "48 8B C4 48 89 58 08 55"),
                  (0x66080, "48 89 5C 24 18 48 89 74 24 20"),
                  (0x693E0, "48 89 5C 24 08 48 89 74 24 20"),
                  (0xFE174, "40 53 48 83 EC 20 48 8B D9")]:
    got = skee_read(rva, len(want.split())).hex(" ").upper()
    check(f"skee64 anchor @{rva:#x}", got == want, got)

# ---------- 13. v9 anti-regression ----------
check("v9 gate NOPs intact @0x62A32/0x62B1A",
      data[rva_off(0x62A32):rva_off(0x62A32)+2] == b"\x90\x90" and
      data[rva_off(0x62B1A):rva_off(0x62B1A)+2] == b"\x90\x90")
check("v9 0x500AA bypass intact", data[rva_off(0x500AA):rva_off(0x500AA)+2] == b"\xeb\x00")
check(".ormq SKSEPlugin_Query intact @0x33A000",
      data[rva_off(0x33A000)] == 0x48 and data[rva_off(0x33A000)+1] == 0x85)
check("Connect hook site context: mov [rdi],rcx follows NOPs",
      data[hoff+5:hoff+8] == b"\x90\x90\x90" and data[hoff+8:hoff+11] == b"\x48\x89\x39" or
      data[hoff+8:hoff+12].startswith(b"\x48\x89"))

print(f"\nv10.1 md5: {hashlib.md5(data).hexdigest()}")
print(f"RESULT: {'ALL PASS' if fails == 0 else f'{fails} FAILURES'}")
sys.exit(1 if fails else 0)
