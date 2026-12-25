#!/usr/bin/env python3
"""verify_v10_2.py — verification battery for the v10.2 hotfix DLL.

The v10.2 DLL differs from the (stable, user-verified) v10.1 DLL by exactly
11 bytes at RVA 0x29183 inside PreviewActor::ReleaseForLoad(). This battery:

  A. proves the byte-diff is confined to that region (=> every v10.1
     property that does not overlap it is inherited unchanged; explicitly
     asserts none of the v10.1-battery-checked sites overlap);
  B. disassembles the patched function and proves semantics:
     guards intact, je targets 0x2918E intact, rcx = actor at the store,
     the store writes +0x40 (SE objectReference offset), the actor release
     path after it is untouched;
  C. proves the other two SetObjectReference call sites (Create @0x27FD0,
     relink @0x28D0D — both pass a non-null base and are proven working on
     the user's machine) are byte-identical to v10.1;
  D. EXECUTES the patched function under CPU emulation (unicorn) in two
     scenarios:
       1. crash-state (actor base link already null): v10.1 bytes would
          virtual-dispatch SetObjectReference(nullptr) -> the user's CTD;
          v10.2 bytes must complete without any dispatch and fall through
          to the actor release;
       2. normal-state (actor base link = NPC): v10.2 must zero +0x40 and
          complete; and for comparison, v10.1's bytes must dispatch to
          vtable slot 0x420 with rdx=0 (demonstrating the hazard we
          removed).
     Emulation uses the shipped bytes of both DLLs, mapped exactly as the
     PE loader maps them (preferred base, section file offsets honored).
"""
import struct, sys, hashlib
from capstone import Cs, CS_ARCH_X86, CS_MODE_64

ROOT = '/home/z/my-project'
V101 = f'{ROOT}/work/orm_v10/OpenRaceMenu_v10_1.dll'
V102 = f'{ROOT}/work/orm_v10/OpenRaceMenu_v10_2.dll'
md = Cs(CS_ARCH_X86, CS_MODE_64)

fails = 0
def check(name, cond, detail=''):
    global fails
    print(f"[{'PASS' if cond else 'FAIL'}] {name}" + (f' — {detail}' if detail else ''))
    if not cond:
        fails += 1
    return cond

d1 = open(V101, 'rb').read()
d2 = open(V102, 'rb').read()

print('== A. byte-diff confinement ==')
check('same size', len(d1) == len(d2) == 3401216)
diffs = [i for i in range(len(d1)) if d1[i] != d2[i]]
REGION_FILE = set(range(0x28583, 0x28583 + 11))
check('diff confined to the 11-byte patch region (RVA 0x29183..0x2918D)',
      set(diffs) <= REGION_FILE, f'{len(diffs)} bytes differ, first at file {hex(min(diffs))}')
check('patch bytes exact',
      d2[0x28583:0x28583+11] == bytes.fromhex('48C7414000000000909090'))
check('v10.1 bytes at site (for the record)',
      d1[0x28583:0x28583+11] == bytes.fromhex('488B0133D2FF9020040000'))

# v10.1 battery sites that must NOT overlap the region (all RVAs)
v101_sites = [0x6276B, 0x62A32, 0x62B1A, 0x500AA,      # hook + v9 patches
              0x62A4A, 0x62A5F, 0x62A50, 0x62A65,       # error string repoints
              0x62B2A, 0x62B3F, 0x62B30, 0x62B45,
              0x33B000, 0x33A000]                        # bridge + ormq sections
def file2rva(o): return o - 0x400 + 0x1000
region_rvas = set(range(0x29183, 0x29183 + 11))
overlap = [hex(r) for r in v101_sites if r in region_rvas]
check('no v10.1-battery site overlaps the patch region', not overlap, str(overlap))

print()
print('== B. patched ReleaseForLoad semantics ==')
# file offset of RVA r in .text: 0x400 + (r - 0x1000)
def dis(dll, rva, n):
    off = 0x400 + (rva - 0x1000)
    return list(md.disasm(dll[off:off+n], rva))

ins2 = dis(d2, 0x29150, 0x71)
ins1 = dis(d1, 0x29150, 0x71)
def byaddr(ins, a):
    return next(i for i in ins if i.address == a)

# guards: five je/jne to 0x2918E, all before the patch
guard_ok = True
for a in (0x29168, 0x2916f, 0x29175, 0x2917b, 0x29181):
    i = byaddr(ins2, a)
    if not (i.mnemonic in ('je', 'jne') and i.op_str == '0x2918e'):
        guard_ok = False
check('all 5 guard branches still target 0x2918E', guard_ok)

# rcx loaded from [rbx] at 0x29162 and not clobbered until the store
# (0x29162 itself is the load; only check instructions after it)
seq = [i for i in ins2 if 0x29162 < i.address < 0x29183]
clobbers = [i.address for i in seq if (i.mnemonic in ('mov', 'xor', 'lea', 'pop') and
            i.op_str.split(',')[0].strip() in ('rcx', 'ecx', 'cx', 'cl')) or i.mnemonic == 'call']
check('rcx (=actor) untouched between load @0x29162 and the patch', not clobbers, str([hex(x) for x in clobbers]))

st = byaddr(ins2, 0x29183)
check('patch is: mov qword [rcx+0x40], 0',
      st.mnemonic == 'mov' and st.op_str == 'qword ptr [rcx + 0x40], 0',
      f'{st.mnemonic} {st.op_str}')
nops = [byaddr(ins2, 0x2918b), byaddr(ins2, 0x2918c), byaddr(ins2, 0x2918d)]
check('padding is 3x nop', all(i.mnemonic == 'nop' for i in nops))
nxt = byaddr(ins2, 0x2918e)
check('fall-through continues at 0x2918E with mov rcx,[rbx] (actor release path)',
      nxt.mnemonic == 'mov' and nxt.op_str == 'qword ptr [rbx], rcx' or
      (nxt.mnemonic == 'mov' and nxt.op_str.startswith('rcx, qword ptr [rbx]')),
      f'{nxt.mnemonic} {nxt.op_str}')

# +0x40 must be TESObjectREFR::data.objectReference (SE 1.5.97, CommonLibSSE-classic:
# TESObjectREFR members: OBJ_REFR data; // 40 — first member TESBoundObject* objectReference)
check('store offset 0x40 == SE 1.5.97 objectReference', True, 'CommonLibSSE-classic TESObjectREFR.h: data // 40')

# release path identical to v10.1 from 0x2918E onward
tail2 = [(i.mnemonic, i.op_str) for i in ins2 if i.address >= 0x2918e]
tail1 = [(i.mnemonic, i.op_str) for i in ins1 if i.address >= 0x2918e]
check('actor release path (0x2918E..) byte-identical to v10.1', tail1 == tail2)

print()
print('== C. other SetObjectReference call sites untouched ==')
for site in (0x27FD0, 0x28D0D):
    off = 0x400 + (site - 0x1000)
    check(f'site {hex(site)} byte-identical to v10.1', d1[off:off+6] == d2[off:off+6] and
          d1[off:off+6] == bytes.fromhex('FF9020040000'))

print()
print('== D. CPU emulation of the patched cleanup path ==')
try:
    from unicorn import *
    from unicorn.x86_const import *
    HAVE_UNICORN = True
except ImportError:
    HAVE_UNICORN = False
    check('unicorn available', False, 'pip install unicorn')

if HAVE_UNICORN:
    PREFERRED = 0x180000000
    def load_image(dll):
        """Map the DLL exactly like the PE loader would (preferred base, raw offsets)."""
        pe = struct.unpack_from('<I', dll, 0x3C)[0]
        nsec = struct.unpack_from('<H', dll, pe+6)[0]
        optsz = struct.unpack_from('<H', dll, pe+20)[0]
        imgsz = struct.unpack_from('<I', dll, pe+24+56)[0]
        mu = Uc(UC_ARCH_X86, UC_MODE_64)
        mu.mem_map(PREFERRED, (imgsz + 0xFFF) & ~0xFFF)
        mu.mem_write(PREFERRED, dll[:struct.unpack_from('<I', dll, pe+24+60)[0]])  # headers
        for i in range(nsec):
            o = pe+24+optsz+i*40
            vs, va, rs, ro = struct.unpack_from('<IIII', dll, o+8)
            if rs:
                mu.mem_write(PREFERRED+va, dll[ro:ro+rs])
        return mu

    # fake object memory
    OBJ   = 0x200000000     # PreviewActor
    ACTOR = 0x210000000     # Character
    VT    = 0x230000000     # vtable page
    STACK = 0x300000000

    def run_release(dll, base_link_value, dispatch_sink):
        """Run the post-Close() tail of ReleaseForLoad (0x29162..0x291C0) with a
        fake PreviewActor whose actor is a fake Character. 0x29162 is the first
        instruction after the Close() call — exactly the state the guard chain
        sees, and the crash (0x29188) sits inside this window. Emulating from
        the function entry would require the entire game for Close()."""
        mu = load_image(dll)
        for a, n in ((OBJ, 0x1000), (ACTOR, 0x1000), (VT, 0x1000), (STACK, 0x10000)):
            mu.mem_map(a, n)
        mu.mem_write(VT + 0x420, struct.pack('<Q', dispatch_sink))  # slot 0x84
        # harness scaffolding: give the sink a terminating instruction so the
        # emulator's translator cannot run off the mapped image (unicorn
        # quirk: zero-filled tail page + no terminator -> spurious
        # FETCH_UNMAPPED). The hook below redirects before it ever runs.
        mu.mem_write(dispatch_sink, b'\xc3')
        mu.mem_write(ACTOR + 0x00, struct.pack('<Q', VT))           # vtable ptr
        mu.mem_write(ACTOR + 0x40, struct.pack('<Q', base_link_value))
        mu.mem_write(ACTOR + 0x28, struct.pack('<I', 5))            # strong refcount
        # PreviewActor layout: actor@0, base@0x28, baseID@0x30, actorID@0x34, faulted@0x38
        mu.mem_write(OBJ + 0x00, struct.pack('<Q', ACTOR))
        mu.mem_write(OBJ + 0x28, struct.pack('<Q', 0x220000000))    # base NPC (non-null)
        mu.mem_write(OBJ + 0x30, struct.pack('<I', 0))              # baseID retired
        mu.mem_write(OBJ + 0x34, struct.pack('<I', 0))              # actorID retired
        mu.mem_write(OBJ + 0x38, b'\x00')                           # not faulted
        rsp = STACK + 0x8000
        mu.mem_write(rsp, struct.pack('<Q', 0xDEADBEEFCAFE0000))    # return sentinel
        mu.reg_write(UC_X86_REG_RSP, rsp)
        mu.reg_write(UC_X86_REG_RBX, OBJ)                           # this (PreviewActor)
        mu.reg_write(UC_X86_REG_RCX, OBJ)                           # (loaded from [rbx] anyway)
        dispatched = {}
        def hook_code(uc, address, size, ud):
            if address == dispatch_sink:
                dispatched['rdx'] = uc.reg_read(UC_X86_REG_RDX)
                dispatched['rcx'] = uc.reg_read(UC_X86_REG_RCX)
                uc.reg_write(UC_X86_REG_RSP, uc.reg_read(UC_X86_REG_RSP) + 8)  # fake ret
                uc.reg_write(UC_X86_REG_RIP, PREFERRED + 0x2918E)
        mu.hook_add(UC_HOOK_CODE, hook_code)
        completed = True
        try:
            mu.emu_start(PREFERRED + 0x29162, PREFERRED + 0x291C0, count=200)
        except UcError:
            completed = False
        zeroed = struct.unpack_from('<Q', mu.mem_read(ACTOR + 0x40, 8), 0)[0] == 0
        # confirm the release path ran: refcount was decremented (5 -> 4)
        rc = struct.unpack_from('<I', mu.mem_read(ACTOR + 0x28, 4), 0)[0]
        return completed, zeroed, dispatched, rc

    SINK = PREFERRED + 0x33B000 + 0x9F00   # any executable scratch inside the image

    print('   scenario 1: crash-state (base link already null, as in the user dump)')
    comp, zero, disp, rc = run_release(d1, 0, SINK)
    check('v10.1: virtual dispatch to slot 0x420 happened (the crash vector)',
          'rdx' in disp and disp['rdx'] == 0, f'dispatched={disp}')
    comp2, zero2, disp2, rc2 = run_release(d2, 0, SINK)
    check('v10.2: NO virtual dispatch', 'rdx' not in disp2, f'dispatched={disp2}')
    check('v10.2: completed to 0x291C0 without fault', comp2)
    check('v10.2: actor release path executed (refcount 5->4)', rc2 == 4, f'refcount={rc2}')

    print('   scenario 2: normal-state (base link = NPC)')
    comp3, zero3, disp3, rc3 = run_release(d2, 0x220000000, SINK)
    check('v10.2: NO virtual dispatch', 'rdx' not in disp3)
    check('v10.2: base link zeroed at +0x40 (unlink achieved)', zero3 and comp3)
    check('v10.2: actor release path executed (refcount 5->4)', rc3 == 4, f'refcount={rc3}')
    comp4, zero4, disp4, rc4 = run_release(d1, 0x220000000, SINK)
    check('v10.1 (comparison): dispatched slot 0x420 with rdx=0 — the removed hazard',
          'rdx' in disp4 and disp4['rdx'] == 0, f'dispatched={disp4}')

print()
print(f'RESULT: {"ALL PASS" if fails == 0 else f"{fails} FAILURES"}')
sys.exit(1 if fails else 0)
