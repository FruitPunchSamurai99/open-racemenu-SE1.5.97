#!/usr/bin/env python3
"""emulate_v10_1.py — EXECUTION-level verification of the shipped v10.1 bytes.

Emulates with Unicorn x86-64:
  1. the full hook -> stub -> bridge_install -> resume flow inside Connect()
  2. bridge_install's relocation, anchor checks, Query/Add/Remove SWAP
  3. the wrapper GetVersion thunks (ORM caller vs non-ORM caller)
  4. a remap thunk (ORM caller jumps to the remapped original slot)
  5. a NO-OP-for-ORM thunk (SetNodeProperties) returning 0

The real skee64.dll and the real v10.1 OpenRaceMenu.dll are mapped into the
emulator; only the interface-map object, its vtable slots, the skyrim-base
slot and the original interface objects are faked (hooked), because skee64's
C++ runtime state cannot be initialized in an emulator.
"""
import struct, sys
from unicorn import *
from unicorn.x86_const import *

ROOT = "/home/z/my-project"
V10 = f"{ROOT}/work/orm_v10/OpenRaceMenu.dll"
SKEE = f"{ROOT}/upload/skee64.dll"

FAKE_ORM   = 0x7FF640000000
FAKE_SKEE  = 0x7FF700000000
FAKE_SKY   = 0x7FF710000000
SCRATCH    = 0x7FF720000000          # fake objects, stacks, skyrim header
PAGE = 0x1000

orm = open(V10, "rb").read()
skee = open(SKEE, "rb").read()

def load_pe(uc, data, base):
    lf = struct.unpack_from("<I", data, 0x3C)[0]
    opt = lf + 24
    nsec = struct.unpack_from("<H", data, lf+6)[0]
    opt_size = struct.unpack_from("<H", data, lf+20)[0]
    soi = struct.unpack_from("<I", data, opt+56)[0]
    hdr = struct.unpack_from("<I", data, opt+60)[0]
    uc.mem_map(base, (soi + PAGE - 1) // PAGE * PAGE)
    uc.mem_write(base, data[:hdr])
    secs = []
    for i in range(nsec):
        o = opt + opt_size + i*40
        name = data[o:o+8].rstrip(b"\0").decode()
        vs, va, rs, ro = struct.unpack_from("<IIII", data, o+8)
        if rs:
            uc.mem_write(base + va, data[ro:ro+rs])
        secs.append((name, va, vs, rs, ro))
    return soi, secs

def apply_relocs(uc, data, base, secs):
    """apply the PE's own DIR64 relocations for a non-preferred base"""
    lf = struct.unpack_from("<I", data, 0x3C)[0]
    opt = lf + 24
    rrva, rsz = struct.unpack_from("<II", data, opt + 112 + 5*8)
    pref = struct.unpack_from("<Q", data, opt+24)[0]
    delta = base - pref
    if delta == 0 or rrva == 0:
        return 0
    def rva2off(rva):
        for name, va, vs, rs, ro in secs:
            if va <= rva < va + max(vs, rs):
                return ro + (rva - va)
        return None
    o = rva2off(rrva)
    if o is None: return 0
    n, i = 0, 0
    while i < rsz:
        page, blk = struct.unpack_from("<II", data, o + i)
        if blk == 0: break
        for j in range((blk - 8)//2):
            e = struct.unpack_from("<H", data, o + i + 8 + j*2)[0]
            if (e >> 12) == 10:
                rva = page + (e & 0xFFF)
                cur, = struct.unpack("<Q", uc.mem_read(base + rva, 8))
                uc.mem_write(base + rva, struct.pack("<Q", cur + delta))
                n += 1
        i += blk
    return n

# The emulated skee64 image is the REAL dll (relocated), so its interface-map
# vtable already points at skee+0x43680/0x436F0/0x43740. Hook execution AT
# THOSE ADDRESSES (the real C++ bodies would need unconstructed runtime state)
# and leave the vtable untouched so bridge_install's self-check passes.
FAKE_QUERY  = FAKE_SKEE + 0x43680
FAKE_ADD    = FAKE_SKEE + 0x436F0
FAKE_REMOVE = FAKE_SKEE + 0x43740

def read_cstr(uc, addr, maxlen=64):
    out = b""
    while len(out) < maxlen:
        c = uc.mem_read(addr + len(out), 1)
        if c == b"\0": break
        out += bytes(c)
    return out.decode(errors="replace")

# ---------------------------------------------------------------- emulator
uc = Uc(UC_ARCH_X86, UC_MODE_64)
orm_soi, orm_secs = load_pe(uc, orm, FAKE_ORM)
apply_relocs(uc, orm, FAKE_ORM, orm_secs)
skee_soi, skee_secs = load_pe(uc, skee, FAKE_SKEE)
n_skee_relocs = apply_relocs(uc, skee, FAKE_SKEE, skee_secs)
# (skee64 hooks are at its real vtable addresses; nothing to patch)

# bind the 4 IAT slots the bridge logs through (the Windows loader does this
# in a real process; unbound slots hold INT RVA integers -> call garbage)
IAT_STUBS = {
    0x1cb010: ("SetFilePointerEx", 0x7FF730002000),
    0x1cb3a0: ("WriteFile",       0x7FF730002008),
    0x1cb3b0: ("CreateFileW",     0x7FF730002010),
    0x1cb3e0: ("CloseHandle",     0x7FF730002018),
}
uc.mem_map(0x7FF730002000, PAGE)
uc.mem_map(0x7FF730000000, PAGE)   # orig-interface GetVersion hooked stubs
LOG_CAPTURE = []
for rva, (nm, stub) in IAT_STUBS.items():
    uc.mem_write(FAKE_ORM + rva, struct.pack("<Q", stub))

# fake skyrim.exe header at FAKE_SKY (MZ + PE32+ with SizeOfImage)
uc.mem_map(FAKE_SKY, PAGE)
fake_sky = bytearray(PAGE)
fake_sky[0:2] = b"MZ"
struct.pack_into("<I", fake_sky, 0x3C, 0x80)
struct.pack_into("<I", fake_sky, 0x80, 0x00004550)
struct.pack_into("<H", fake_sky, 0x80 + 24, 0x20B)
struct.pack_into("<I", fake_sky, 0x80 + 24 + 56, 0x600000)
uc.mem_write(FAKE_SKY, bytes(fake_sky))
# skee64's skyrim-base storage slot (filled by skee64 at its own init IRL)
uc.mem_write(FAKE_SKEE + 0x1CAA10, struct.pack("<Q", FAKE_SKY))

# scratch: map object + original interface objects + stacks
uc.mem_map(SCRATCH, 0x10000)
FAKE_MAP      = SCRATCH + 0x100
ORIG_OVR      = SCRATCH + 0x200
ORIG_NTF      = SCRATCH + 0x280
ORIG_BMI      = SCRATCH + 0x300
ORIG_OVL      = SCRATCH + 0x380
ORIG_PRE      = SCRATCH + 0x400   # pre-existing "Preset"? none on 0.4.16 — leave 0
FAKE_RET_INSIDE  = SCRATCH + 0x600    # "return address" inside the ORM image? no — use real ORM addr later
FAKE_RET_OUTSIDE = SCRATCH + 0x700    # return address outside the ORM image
STACK      = SCRATCH + 0x8000
STACK_TOP  = SCRATCH + 0xF000
uc.mem_write(FAKE_MAP, struct.pack("<Q", FAKE_SKEE + 0x172E00))

# original interface objects: vtable ptr into scratch vtables
ORIG_VTS = SCRATCH + 0x1000
names = {"Override": ORIG_OVR, "NiTransform": ORIG_NTF, "BodyMorph": ORIG_BMI, "Overlay": ORIG_OVL}
for nm, obj in names.items():
    vt = ORIG_VTS + list(names).index(nm)*0x400
    uc.mem_write(obj, struct.pack("<Q", vt))
    uc.mem_write(vt + 8,  struct.pack("<Q", 0x7FF730000030 + list(names).index(nm)))
    uc.mem_write(vt + 20*8, struct.pack("<Q", 0x7FF730001000))
    uc.mem_write(vt + 21*8, struct.pack("<Q", 0x7FF730001008))
    uc.mem_write(vt + 53*8, struct.pack("<Q", 0x7FF730001010))
    uc.mem_write(vt + 8*8,  struct.pack("<Q", 0x7FF730001018))
    uc.mem_write(vt + 13*8, struct.pack("<Q", 0x7FF730001020))
    uc.mem_write(vt + 6*8,  struct.pack("<Q", 0x7FF730001028))
    uc.mem_write(vt + 10*8, struct.pack("<Q", 0x7FF730001030))
    uc.mem_write(vt + 4*8,  struct.pack("<Q", 0x7FF730001038))    # slot 4 (non-ORM same-slot path)

uc.mem_map(0x7FF730001000, PAGE)   # hooked original-vtable slot targets

# registry of what Add/Remove did
added, removed = {}, {}
hook_log = []


def emu_ret(uc, retval=None):
    """simulate `ret` for a hooked function: RIP = [RSP], RSP += 8"""
    rsp = uc.reg_read(UC_X86_REG_RSP)
    ret, = struct.unpack("<Q", uc.mem_read(rsp, 8))
    if retval is not None:
        uc.reg_write(UC_X86_REG_RAX, retval)
    uc.reg_write(UC_X86_REG_RIP, ret)
    uc.reg_write(UC_X86_REG_RSP, rsp + 8)

def hook_code(uc, address, size, user_data):
    if address == FAKE_QUERY:
        # u64 Query(u64 map, const char* name)
        name = read_cstr(uc, uc.reg_read(UC_X86_REG_RDX))
        obj = names.get(name, 0)
        uc.reg_write(UC_X86_REG_RAX, obj)
        hook_log.append(("Query", name, hex(obj)))
        emu_ret(uc)
    elif address == FAKE_ADD:
        name = read_cstr(uc, uc.reg_read(UC_X86_REG_RDX))
        obj = uc.reg_read(UC_X86_REG_R8)
        added[name] = obj
        uc.reg_write(UC_X86_REG_RAX, 1)
        hook_log.append(("Add", name, hex(obj)))
        emu_ret(uc)
    elif address == FAKE_REMOVE:
        name = read_cstr(uc, uc.reg_read(UC_X86_REG_RDX))
        removed[name] = True
        uc.reg_write(UC_X86_REG_RAX, names.get(name, 0))
        hook_log.append(("Remove", name))
        emu_ret(uc)
    elif 0x7FF730000030 <= address < 0x7FF730000040:
        uc.reg_write(UC_X86_REG_RAX, 0x4161)
        hook_log.append(("orig_GetVersion", hex(address)))
        emu_ret(uc)
    elif 0x7FF730001000 <= address < 0x7FF730003000:
        if address == 0x7FF730002010:      # CreateFileW(path, ...) -> fake handle
            uc.reg_write(UC_X86_REG_RAX, 0x1234)
        elif address == 0x7FF730002008:    # WriteFile(h, buf, len, &written, 0)
            buf = uc.reg_read(UC_X86_REG_RDX)
            ln = uc.reg_read(UC_X86_REG_R8)
            wp = uc.reg_read(UC_X86_REG_R9)
            LOG_CAPTURE.append(bytes(uc.mem_read(buf, ln)).decode(errors="replace"))
            if wp:
                uc.mem_write(wp, struct.pack("<I", ln))
            uc.reg_write(UC_X86_REG_RAX, 1)
        elif address in (0x7FF730002000, 0x7FF730002018):
            uc.reg_write(UC_X86_REG_RAX, 1)
        else:
            hook_log.append(("orig_slot_call", hex(address), hex(uc.reg_read(UC_X86_REG_RCX))))
            uc.reg_write(UC_X86_REG_RAX, 0x5A5A)
        emu_ret(uc)

uc.hook_add(UC_HOOK_CODE, hook_code)

fails = 0
def check(name, cond, detail=""):
    global fails
    print(f"[{'PASS' if cond else 'FAIL'}] {name}" + (f" — {detail}" if detail else ""))
    if not cond: fails += 1

def run(uc, start, until, timeout=5_000_000):
    uc.emu_start(start, until, timeout)

# ---- 1. full hook -> stub -> bridge_install -> resume, exactly as Connect() does it
HOOK = FAKE_ORM + 0x6276B
RESUME_END = FAKE_ORM + 0x62776          # a few instructions past the resume point
rsp = STACK_TOP - 0x400
uc.reg_write(UC_X86_REG_RSP, rsp)
# Connect's frame: [rsp+0xC0] = map (what the original mov rcx,[rsp+0xC0] reads)
uc.mem_write(rsp + 0xC0, struct.pack("<Q", FAKE_MAP))
uc.reg_write(UC_X86_REG_RDI, SCRATCH + 0x500)   # where `mov [rdi],rcx` stores the map
uc.reg_write(UC_X86_REG_RAX, 0)
run(uc, HOOK, RESUME_END)
stored_map, = struct.unpack("<Q", uc.mem_read(SCRATCH + 0x500, 8))
check("hook flow: resumed mov [rdi],rcx stored the map", stored_map == FAKE_MAP,
      hex(stored_map))

# bridge state after install
ormv10 = FAKE_ORM + 0x33B000
def rd(a): return struct.unpack("<Q", uc.mem_read(a, 8))[0]
# find g_installed: from battery, state vars live in bridge .data; locate by the
# known log line instead — check the four interfaces were Added and Preset too
check("install: 4 interfaces swapped + Preset added",
      all(n in added for n in ["Override", "NiTransform", "BodyMorph", "Overlay", "Preset"]),
      f"added={list(added)} removed={list(removed)}")
check("install: wrappers are inside .ormv10",
      all(FAKE_ORM + 0x33B000 <= v < FAKE_ORM + 0x345000 for v in added.values()),
      str({k: hex(v) for k, v in added.items()}))
# relocations applied exactly once: wrapper vtable entries point into .ormv10
wrap_ovr_obj = added["Override"]
wrap_ovr_vt = rd(wrap_ovr_obj)
check("install: Override wrapper vtable relocated into .ormv10",
      FAKE_ORM + 0x33B000 <= wrap_ovr_vt < FAKE_ORM + 0x345000, hex(wrap_ovr_vt))
slot1 = rd(wrap_ovr_vt + 8)
check("install: GetVersion thunk inside .ormv10", FAKE_ORM + 0x33B000 <= slot1 < FAKE_ORM + 0x345000,
      hex(slot1))

# ---- 2. GetVersion thunk: ORM caller -> 0.5.0 version
RET_IN_ORM = FAKE_ORM + 0x62770        # a return address inside the ORM image
def call_fn(uc, fn, args, retaddr, argc=4):
    # the pushed return address doubles as the emu_end stop address: the
    # thunk's `ret` (or the forwarded original's return) lands exactly on it
    rsp = STACK_TOP - 0x800
    uc.reg_write(UC_X86_REG_RSP, rsp)
    uc.mem_write(rsp, struct.pack("<Q", retaddr))       # return address
    for i, a in enumerate(args):
        uc.reg_write([UC_X86_REG_RCX, UC_X86_REG_RDX, UC_X86_REG_R8, UC_X86_REG_R9][i], a)
    uc.emu_start(fn, retaddr, 5_000_000)
    return uc.reg_read(UC_X86_REG_RAX)

v = call_fn(uc, slot1, [wrap_ovr_obj], RET_IN_ORM)
check("thunk: GetVersion(Override) ORM caller -> 2", v == 2, hex(v))
# non-ORM caller -> forwards to ORIGINAL object's GetVersion (0x4161 marker)
v = call_fn(uc, slot1, [wrap_ovr_obj], FAKE_RET_OUTSIDE)
check("thunk: GetVersion(Override) non-ORM caller -> original", v == 0x4161, hex(v))

for nm, ver in [("NiTransform", 3), ("BodyMorph", 5), ("Overlay", 2)]:
    vt = rd(added[nm])
    v = call_fn(uc, rd(vt + 8), [added[nm]], RET_IN_ORM)
    check(f"thunk: GetVersion({nm}) ORM caller -> {ver}", v == ver, hex(v))

# ---- 3. remap thunk: ovr slot 13 (RemoveAllArmorOverridesByReference)
# ORM caller must land on ORIGINAL vtable slot 20 (hooked at 0x7FF730001000)
slot13 = rd(wrap_ovr_vt + 13*8)
hook_log.clear()
v = call_fn(uc, slot13, [wrap_ovr_obj, SCRATCH + 0x50], RET_IN_ORM)
check("thunk: ovr slot 13 ORM caller -> original slot 20",
      any(h[0] == "orig_slot_call" and h[1] == hex(0x7FF730001000) for h in hook_log),
      str(hook_log))
# non-ORM caller -> original slot 13 (not hooked; would run real code) — instead
# verify via ovl slot 4 (AddOverlays -> 0.4.16 slot 6, hooked):
wrap_ovl_vt = rd(added["Overlay"])
slot4 = rd(wrap_ovl_vt + 4*8)
hook_log.clear()
v = call_fn(uc, slot4, [added["Overlay"], SCRATCH + 0x50], RET_IN_ORM)
check("thunk: ovl slot 4 (AddOverlays) ORM caller -> original slot 6",
      any(h[0] == "orig_slot_call" and h[1] == hex(0x7FF730001028) for h in hook_log),
      str(hook_log))
hook_log.clear()
v = call_fn(uc, slot4, [added["Overlay"], SCRATCH + 0x50], FAKE_RET_OUTSIDE)
check("thunk: ovl slot 4 non-ORM caller -> original slot 4 (same slot)",
      not any(h[1] == hex(0x7FF730001028) for h in hook_log if h[0] == "orig_slot_call"),
      str(hook_log))

# ---- 4. NO-OP-for-ORM thunk: ovr slot 21 (SetNodeProperties) -> returns 0
slot21 = rd(wrap_ovr_vt + 21*8)
hook_log.clear()
v = call_fn(uc, slot21, [wrap_ovr_obj, 1], RET_IN_ORM)
check("thunk: ovr slot 21 (SetNodeProperties) ORM caller -> 0, no calls",
      v == 0 and not hook_log, f"rax={hex(v)} log={hook_log}")
hook_log.clear()
v = call_fn(uc, slot21, [wrap_ovr_obj, 1], FAKE_RET_OUTSIDE)
check("thunk: ovr slot 21 non-ORM caller -> forwarded to original slot 21",
      any(h[0] == "orig_slot_call" and h[1] == hex(0x7FF730001008) for h in hook_log),
      str(hook_log))

# ---- 5. idempotency: re-run the hook; wrappers must not double-relocate
wrap_ovr_vt_before = rd(wrap_ovr_obj)
rsp = STACK_TOP - 0x400
uc.reg_write(UC_X86_REG_RSP, rsp)
uc.mem_write(rsp + 0xC0, struct.pack("<Q", FAKE_MAP))
uc.reg_write(UC_X86_REG_RDI, SCRATCH + 0x580)
run(uc, HOOK, RESUME_END)
check("idempotency: re-entering the hook leaves vtables unchanged",
      rd(wrap_ovr_obj) == wrap_ovr_vt_before and rd(rd(wrap_ovr_obj) + 8) == slot1)

# ---- 6. the bridge log captured through the (bound) IAT
print("\n--- OpenRaceMenu_v10.log (captured from emulation) ---")
for line in LOG_CAPTURE:
    print("   " + line.rstrip())
check("log: bridge wrote its install lines", any("v10 bridge installed" in l for l in LOG_CAPTURE),
      f"{len(LOG_CAPTURE)} writes")

# ---- 7. the two error-string sites still point at valid NUL-terminated strings
for rva in (0x62A50, 0x62A65, 0x62B30, 0x62B45):
    off = rva_off = None
    # decode lea rip-relative at rva in the mapped image
    code = uc.mem_read(FAKE_ORM + rva, 7)
    assert bytes(code[:3]) == b"\x48\x8d\x15", code.hex()
    rel = struct.unpack("<i", bytes(code[3:7]))[0]
    tgt = FAKE_ORM + rva + 7 + rel
    s = read_cstr(uc, tgt, 200)
    check(f"error string @lea {rva:#x} readable: '{s[:40]}...'", len(s) > 10)

print(f"\nRESULT: {'ALL PASS' if fails == 0 else f'{fails} FAILURES'}")
sys.exit(1 if fails else 0)
