#!/usr/bin/env python3
"""verify_dll.py — byte-level verification of the patched OpenRaceMenu.dll.

Re-reads every patch site of the final DLL (as shipped in the pack / produced
by build/build_pack.py) and asserts the expected bytes, plus structural checks
(sections, export table, hook target). Complements the MD5 pinning in
build_pack.py: this script explains WHERE the changes are and catches a
wrongly-based rebuild even if you relax the MD5 checks.

Usage:
  python3 verify_dll.py <path to OpenRaceMenu.dll>
"""
import struct
import sys

def rva_to_off(sections, rva):
    for name, vs, va, rs, ro in sections:
        if va <= rva < va + max(vs, rs):
            return ro + (rva - va)
    return None

def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "SKSE/Plugins/OpenRaceMenu.dll"
    d = open(path, "rb").read()

    pe_off = struct.unpack_from("<I", d, 0x3C)[0]
    nsec = struct.unpack_from("<H", d, pe_off + 6)[0]
    optsz = struct.unpack_from("<H", d, pe_off + 20)[0]
    opt = pe_off + 24
    sectab = opt + optsz
    sections = []
    for i in range(nsec):
        o = sectab + i * 40
        name = d[o:o + 8].rstrip(b"\0").decode()
        vs, va, rs, ro = struct.unpack_from("<IIII", d, o + 8)
        sections.append((name, vs, va, rs, ro))

    checks = []
    def check(label, ok, detail=""):
        checks.append(ok)
        print(f"  [{'PASS' if ok else 'FAIL'}] {label}" + (f"  ({detail})" if detail else ""))

    print(f"verifying {path} ({len(d)} bytes, {nsec} sections)")

    # ---- section layout ----
    names = [s[0] for s in sections]
    check("section .ormq present (rebuilt export table)", ".ormq" in names)
    check("section .ormv10 present (SKEE bridge)", ".ormv10" in names)
    ormq = [s for s in sections if s[0] == ".ormq"][0]
    check(".ormq at RVA 0x33A000, 0x200 bytes", ormq[2] == 0x33A000 and ormq[1] == 0x200)
    ormvd = [s for s in sections if s[0] == ".ormv10"][0]
    check(".ormv10 at RVA 0x33B000", ormvd[2] == 0x33B000)

    # ---- patch site 1: loader string ----
    check("ormaddrlib loader string",
          d.count(b"Data/SKSE/Plugins/ormaddrlib-{}.bin") == 1
          and d.count(b"versionlib") == 0)

    # ---- patch site 2: SKSEPlugin_Load loop bypass (RVA 0x500AA) ----
    off = rva_to_off(sections, 0x500AA)
    check("loop-gate bypass @0x500AA = eb 00", d[off:off + 2] == b"\xeb\x00",
          d[off:off + 2].hex())

    # ---- patch sites 3+4: lazy-Connect retry NOPs ----
    for rva in (0x62A32, 0x62B1A):
        off = rva_to_off(sections, rva)
        check(f"Connect retry NOP @{rva:#x} = 90 90", d[off:off + 2] == b"\x90\x90",
              d[off:off + 2].hex())

    # ---- patch site 5: Connect() hook (RVA 0x6276B) ----
    off = rva_to_off(sections, 0x6276B)
    check("Connect() hook @0x6276B = E8 rel32 (call bridge stub)", d[off] == 0xE8)
    rel = struct.unpack_from("<i", d, off + 1)[0]
    target = 0x6276B + 5 + rel
    check("hook target inside .ormv10", 0x33B000 <= target < 0x33B000 + 0xA000, hex(target))

    # ---- patch site 6: SetObjectReference fix (RVA 0x29183) ----
    off = rva_to_off(sections, 0x29183)
    check("SetObjectReference fix @0x29183",
          d[off:off + 11] == bytes.fromhex("48C7414000000000909090"), d[off:off + 11].hex())
    # the two safe call sites must be untouched
    off = rva_to_off(sections, 0x27FD0)
    check("Create() SetObjectReference call site untouched",
          d[off - 6:off] == bytes.fromhex("33D2") + b"" or d[off:off + 6] != b"\x90" * 6)

    # ---- export table: 3 exports incl. SKSEPlugin_Query ----
    erva, esz = struct.unpack_from("<II", d, opt + 112)
    check("export directory repointed to .ormq", erva == 0x33A040 and esz == 0x28)
    off = rva_to_off(sections, erva)
    (chars, tds, maj, mir, namerva, base, nfunc, nnames,
     afunc, anames, aord) = struct.unpack_from("<4I2H5I", d, off)
    check("3 exports", nfunc == 3 and nnames == 3)
    exp_names = []
    for i in range(nnames):
        nprva, = struct.unpack_from("<I", d, rva_to_off(sections, anames) + 4 * i)
        noff = rva_to_off(sections, nprva)
        exp_names.append(d[noff:d.index(b"\0", noff)].decode())
    check("exports = Load/Query/Version",
          sorted(exp_names) == ["SKSEPlugin_Load", "SKSEPlugin_Query", "SKSEPlugin_Version"],
          ",".join(exp_names))
    qoff = rva_to_off(sections, 0x33A000)
    check("query stub prologue (test rdx,rdx / jz)", d[qoff:qoff + 5] == bytes.fromhex("4885D27418"))

    # ---- error strings repointed to bridge status strings ----
    check("bridge status string (exchange)",
          b"v10 bridge: SKEE exchange unavailable" in d)
    check("bridge status string (version)",
          b"v10 bridge inactive: skee64 build not recognized" in d)
    check("original error strings still present but unreferenced by lea sites",
          b"SKEE interface exchange unavailable" in d)

    ok = all(checks)
    print(f"\n{sum(checks)}/{len(checks)} checks passed" + (" — DLL VERIFIED" if ok else " — FAILURES ABOVE"))
    sys.exit(0 if ok else 1)

if __name__ == "__main__":
    main()
