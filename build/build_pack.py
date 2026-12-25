#!/usr/bin/env python3
"""build_pack.py — reproduce the OpenRaceMenu SE 1.5.97 backport pack (v10.4)
from two public inputs, byte-for-byte.

Inputs
------
  --original-zip PATH   OpenRaceMenu 1.0.1 (AE build) zip — Nexus Mods, mod 204086
                        https://www.nexusmods.com/skyrimspecialedition/mods/204086
  --addresslib PATH     official `version-1-5-97-0.bin` from meh321's
                        "Skyrim SE Address Library for Plugin Authors"
                        https://www.nexusmods.com/skyrimspecialedition/mods/32444
  --out PATH            output zip (default: dist/OpenRaceMenu_SE1597_pack_v10_4.zip)
  --workdir PATH        scratch directory (default: build/_work)
  --keep-work           do not delete the scratch directory afterwards

The bridge is compiled with zig cc (`pip install ziglang==0.17.1`), using the
pinned toolchain that reproduces the shipped binary exactly.

What the pipeline does (each step asserts the pinned MD5 of its output)
----------------------------------------------------------------------
  step 1  extract the original DLL + UI files from the original zip
  step 2  versionlib-1-5-97-0.bin  := format-5 copy of the official classic library
          (serves every modern CommonLib plugin on 1.5.97; OpenRaceMenu never reads it)
  step 3  ormaddrlib-1-5-97-0.bin  := prebuilt private AE-numbered library
          (provenance: tools/addrlib-provenance/)
  step 4  compile bridge_v10.c + thunks.s -> bridge_v10.dll (zig cc, deterministic)
  step 5  DLL: "versionlib" -> "ormaddrlib" filename patch          [v5 step]
  step 6  DLL: add .ormq section (rebuilt export table exposing
          SKSEPlugin_Query, which SKSE 2.0.20 requires) + 3 code patches
          enabling the AE build to run on the SE loader             [v6-v9 steps]
  step 7  DLL: embed the SKEE 0.4.16->0.5.0 interface bridge as .ormv10,
          hook Connect(), repoint the two dead error strings        [v10 step]
  step 8  DLL: replace the SE-unsafe SetObjectReference(nullptr) virtual
          call with a direct store (fixes the save-load CTD)        [v10.2 step]
  step 9  racesex_menu.swf := prebuilt/racesex_menu_v10_4.swf
          (two ActionScript patches: part-catalogue shim + sculpt-undo callback;
           see build/swf/ for the sources and the FFDec recipe)
  step 10 assemble the 25-file mod pack zip

The final DLL is identical (MD5 10f709783f77c8e8becf7f2e2082cb42) to the one
shipped in OpenRaceMenu_SE1597_pack_v10_4.zip.
"""
import argparse
import hashlib
import os
import shutil
import struct
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)

# ---------------------------------------------------------------------------
# pinned ground truth (all verified against the shipped, user-tested v10.4)
# ---------------------------------------------------------------------------
MD5_ORIG_DLL   = "c5a73c3dadf7b591bfdbe9b712e89d16"  # OpenRaceMenu.dll inside the 1.0.1 zip
MD5_V5_DLL     = "e1e8bdd2c829422b0b82de75fb2f6bf5"  # after the filename patch
MD5_V9_DLL     = "763f57ca54774d909f8bed7e024ea8c9"  # after .ormq + code patches
MD5_V101_DLL   = "54c6f1c2639e32665ae2a3579601305f"  # after bridge embed
MD5_V102_DLL   = "10f709783f77c8e8becf7f2e2082cb42"  # final (shipped in v10.4)
MD5_BRIDGE     = "a7369594a6942fe7755351af28be7273"
MD5_VERSIONLIB = "72750027c3653697f41ddeff9a480e2f"
MD5_ORMADDRLIB = "29905b8181b308f62374a2a138bf3ad6"
MD5_SWF        = "8a55781f0d32625e3e0ef8e0b42e391b"
MD5_README     = "e79059c1297419662b5826dd1eec991e"

# the 25 members of the shipped pack, with their MD5s (zip container timestamps
# differ between builds; member content is what is pinned)
PACK_MANIFEST = {
    "SKSE/Plugins/OpenRaceMenu.dll":               MD5_V102_DLL,
    "SKSE/Plugins/ormaddrlib-1-5-97-0.bin":        MD5_ORMADDRLIB,
    "SKSE/Plugins/versionlib-1-5-97-0.bin":        MD5_VERSIONLIB,
    "interface/racesex_menu.swf":                  MD5_SWF,
    "README_v10_READ_FIRST.txt":                   MD5_README,
    # remaining 20 files are byte-identical members of the original 1.0.1 zip
    # (8 openrm/* UI files + 2 skyui swfs + 10 translations); they are verified
    # against the original zip during packaging
}

ZIG_TARGET = "x86_64-windows-gnu"

def md5(b):
    return hashlib.md5(b).hexdigest()

def die(msg):
    print(f"FATAL: {msg}", file=sys.stderr)
    sys.exit(1)

def check(tag, data, want_md5):
    got = md5(data)
    if got != want_md5:
        die(f"{tag}: md5 {got} != expected {want_md5}")
    print(f"  [ok] {tag}  md5={got}  ({len(data)} bytes)")
    return data

# ---------------------------------------------------------------------------
# minimal PE helpers (no external dependencies)
# ---------------------------------------------------------------------------
class PE:
    def __init__(self, data):
        self.data = data if isinstance(data, (bytearray, bytes)) else bytearray(data)
        d = self.data
        self.pe_off = struct.unpack_from("<I", d, 0x3C)[0]
        self.nsec   = struct.unpack_from("<H", d, self.pe_off + 6)[0]
        self.optsz  = struct.unpack_from("<H", d, self.pe_off + 20)[0]
        self.opt    = self.pe_off + 24
        self.sectab = self.opt + self.optsz
        self.size_of_image = struct.unpack_from("<I", d, self.opt + 56)[0]
        self.file_align    = struct.unpack_from("<I", d, self.opt + 36)[0]

    def sections(self):
        out = []
        for i in range(self.nsec):
            o = self.sectab + i * 40
            name = bytes(self.data[o:o + 8]).rstrip(b"\0").decode()
            vs, va, rs, ro = struct.unpack_from("<IIII", self.data, o + 8)
            out.append((name, vs, va, rs, ro))
        return out

    def rva_to_off(self, rva):
        for name, vs, va, rs, ro in self.sections():
            if va <= rva < va + max(vs, rs):
                return ro + (rva - va)
        die(f"RVA {rva:#x} not mapped")

    def datadir(self, i):
        rva, sz = struct.unpack_from("<II", self.data, self.opt + 112 + 8 * i)
        return rva, sz

# ---------------------------------------------------------------------------
# step 2: official classic library -> versionlib-1-5-97-0.bin (format 5)
# ---------------------------------------------------------------------------
sys.path.insert(0, HERE)
from addrlib_tool import read_bin  # noqa: E402

def build_versionlib(official_bin_path):
    classic = read_bin(official_bin_path)
    if classic["fmt"] != 1:
        die(f"unexpected format {classic['fmt']} in {official_bin_path} (want official fmt-1 bin)")
    entries = classic["entries"]
    if len(entries) < 700000:
        die(f"suspiciously few entries ({len(entries)}) — is this the official 1.5.97 library?")
    max_id = max(i for i, _ in entries)
    out = bytearray()
    out += struct.pack("<i", 5)
    out += struct.pack("<4I", 1, 5, 97, 0)
    out += b"SkyrimSE.exe" + b"\0" * (64 - len(b"SkyrimSE.exe"))
    out += struct.pack("<iii", 8, 0, max_id + 1)
    arr = bytearray(4 * (max_id + 1))
    for ident, off in entries:
        if off != 0 and ident <= max_id:
            struct.pack_into("<I", arr, 4 * ident, off)
    out += arr
    return bytes(out)

# ---------------------------------------------------------------------------
# step 5 (v5): "versionlib" -> "ormaddrlib" loader-path patch
# ---------------------------------------------------------------------------
def patch_dll_v5(orig):
    PAT = b"Data/SKSE/Plugins/versionlib-{}.bin"
    NEW = b"Data/SKSE/Plugins/ormaddrlib-{}.bin"
    if orig.count(PAT) != 1:
        die("loader string not found exactly once in the original DLL")
    pos = orig.find(PAT)
    out = bytearray(orig)
    out[pos:pos + len(NEW)] = NEW
    # sanity: only the 7 prefix bytes differ, everything else identical
    diffs = [i for i in range(len(orig)) if orig[i] != out[i]]
    prefix = pos + len(b"Data/SKSE/Plugins/")
    if not (len(diffs) == 7 and all(prefix <= i < prefix + 7 for i in diffs)):
        die(f"string patch touched {len(diffs)} bytes (want exactly 7 in the prefix)")
    return bytes(out)

# ---------------------------------------------------------------------------
# step 6 (v6-v9): .ormq section + three code patches
# ---------------------------------------------------------------------------
ORMQ_RVA = 0x33A000
ORMQ_SIZE = 0x200

def build_ormq_section(load_rva, version_rva):
    """Rebuild the 512-byte .ormq section.

    The original 1.0.1 DLL only exports SKSEPlugin_Load and SKSEPlugin_Version
    (the modern CommonLibSSE-NG plugin protocol).  SKSE 2.0.20 (the loader on
    Skyrim SE 1.5.97) requires the older SKSEPlugin_Query export and skips the
    plugin entirely without it.  .ormq contains:

      +0x000  a position-independent SKSEPlugin_Query stub that fills the
              SKSEPluginInfo struct (infoVersion=1, name, version) and
              returns TRUE
      +0x040  a rebuilt IMAGE_EXPORT_DIRECTORY naming all three exports
      +0x080  AddressOfFunctions / AddressOfNames / AddressOfNameOrdinals
      +0x0C0+ the export name strings
    """
    sec = bytearray(ORMQ_SIZE)
    stub = bytes.fromhex(
        "4885D2"            #   test rdx, rdx
        "7418"              #   jz   .ret1                 (info == NULL)
        "C70201000000"      #   mov  dword [rdx], 1        ; infoVersion
        "488D05AE000000"    #   lea  rax, [rip+0xAE]       ; -> "OpenRaceMenu.dll"
        "48894208"          #   mov  [rdx+8], rax          ; name
        "C74210100000" +    #   mov  dword [rdx+0x10], 0x01000010
        "01"                #       (declared plugin version, log-only)
        "B801000000"        #   .ret1: mov eax, 1
        "C3"                #   ret
    )
    assert len(stub) == 35
    sec[0x00:0x23] = stub
    # IMAGE_EXPORT_DIRECTORY @ +0x40
    struct.pack_into("<IIHHIIIIIII", sec, 0x40,
        0,                     # Characteristics
        0,                     # TimeDateStamp
        0,                     # MajorVersion
        0,                     # MinorVersion
        ORMQ_RVA + 0xC0,       # Name           -> "OpenRaceMenu.dll"
        1,                     # OrdinalBase
        3,                     # NumberOfFunctions
        3,                     # NumberOfNames
        ORMQ_RVA + 0x80,       # AddressOfFunctions
        ORMQ_RVA + 0x90,       # AddressOfNames
        ORMQ_RVA + 0xA0)       # AddressOfNameOrdinals
    # functions (order = ordinals 0,1,2)
    struct.pack_into("<3I", sec, 0x80,
        load_rva,              # SKSEPlugin_Load    (original export)
        ORMQ_RVA + 0x00,       # SKSEPlugin_Query   (the stub above)
        version_rva)           # SKSEPlugin_Version (original export)
    # names (alphabetical, as the loader expects)
    struct.pack_into("<3I", sec, 0x90,
        ORMQ_RVA + 0x0E0,      # "SKSEPlugin_Load"
        ORMQ_RVA + 0x108,      # "SKSEPlugin_Query"
        ORMQ_RVA + 0x0F0)      # "SKSEPlugin_Version"
    struct.pack_into("<3H", sec, 0xA0, 0, 1, 2)   # ordinals
    def put(off, s):
        b = s.encode() + b"\0"
        sec[off:off + len(b)] = b
    put(0x0C0, "OpenRaceMenu.dll")   # export-directory module name
    put(0x0E0, "SKSEPlugin_Load")
    put(0x0F0, "SKSEPlugin_Version")
    put(0x108, "SKSEPlugin_Query")
    put(0x120, "OpenRaceMenu")       # plugin name (referenced by the query stub)
    return bytes(sec)

def read_original_exports(dll):
    """Return {name: rva} of the original two exports (Load, Version)."""
    pe = PE(dll)
    erva, _ = pe.datadir(0)
    off = pe.rva_to_off(erva)
    (chars, tds, maj, mir, namerva, base, nfunc, nnames,
     afunc, anames, aord) = struct.unpack_from("<4I2H5I", dll, off)
    if nnames != 2:
        die(f"expected 2 exported names in the original DLL, found {nnames}")
    out = {}
    for i in range(nnames):
        nprva, = struct.unpack_from("<I", dll, pe.rva_to_off(anames) + 4 * i)
        frva, = struct.unpack_from("<I", dll, pe.rva_to_off(afunc) + 4 * i)
        noff = pe.rva_to_off(nprva)
        name = dll[noff:dll.index(b"\0", noff)].decode()
        out[name] = frva
    return out

def patch_dll_v9(v5_dll):
    d = bytearray(v5_dll)
    pe = PE(d)

    exports = read_original_exports(bytes(d))
    if set(exports) != {"SKSEPlugin_Load", "SKSEPlugin_Version"}:
        die(f"unexpected original export set: {sorted(exports)}")

    ormq = build_ormq_section(exports["SKSEPlugin_Load"], exports["SKSEPlugin_Version"])

    # --- PE header: NumberOfSections, SizeOfImage, EXPORT data directory ---
    struct.pack_into("<H", d, pe.pe_off + 6, pe.nsec + 1)
    struct.pack_into("<I", d, pe.opt + 56, ORMQ_RVA + 0x1000)
    old_erva, old_esz = pe.datadir(0)
    if (old_erva, old_esz) == (ORMQ_RVA + 0x40, 0x28):
        die("export directory already repointed (input is not the v5 DLL)")
    struct.pack_into("<II", d, pe.opt + 112, ORMQ_RVA + 0x40, 0x28)

    # --- new section header (immediately after the existing ones) ---
    hdr = pe.sectab + pe.nsec * 40
    if hdr + 40 > 0x600:
        die("no room in the section table")
    d[hdr:hdr + 40] = b".ormq\0\0\0" + struct.pack(
        "<IIIIIIHHI",
        ORMQ_SIZE,     # VirtualSize
        ORMQ_RVA,      # VirtualAddress
        ORMQ_SIZE,     # SizeOfRawData
        len(d),        # PointerToRawData (appended at EOF, already aligned)
        0, 0, 0, 0,    # relocs / linenos
        0x60000020)    # CODE | EXECUTE | READ

    # --- append the section raw data ---
    if len(d) % pe.file_align != 0:
        die(f"EOF {len(d):#x} not aligned to {pe.file_align:#x}")
    d.extend(ormq)

    # --- code patch 1: SKSEPlugin_Load retry-loop bypass ---
    #   RVA 0x500AA: `jne -13` -> `jmp +0`  (loop falls through; the AE build
    #   spins here forever under the SE loader)
    off1 = 0x500AA - 0x1000 + 0x400
    if bytes(d[off1:off1 + 2]) != b"\x75\xf3":
        die(f"code patch 1 site mismatch: {bytes(d[off1:off1+2]).hex()}")
    d[off1:off1 + 2] = b"\xeb\x00"

    # --- code patches 2+3: force the lazy SKEE Connect() retry ---
    #   both sites are `jne <give-up-with-error-string>` inside the two
    #   Resolve() wrappers; NOPing them makes the wrappers retry Connect()
    #   instead of aborting when the first attempt has not resolved yet
    for rva, old in ((0x62A32, b"\x75\x08"), (0x62B1A, b"\x75\x1d")):
        off = rva - 0x1000 + 0x400
        if bytes(d[off:off + 2]) != old:
            die(f"code patch site {rva:#x} mismatch: {bytes(d[off:off+2]).hex()}")
        d[off:off + 2] = b"\x90\x90"

    return bytes(d)

# ---------------------------------------------------------------------------
# step 7 (v10): embed the bridge as .ormv10 + hook Connect() + status strings
# (port of the verified build_v10.py; the bridge binary supplies its own
#  relocation table and marker-located entry points)
# ---------------------------------------------------------------------------
SECTION_RVA = 0x33B000
HOOK_RVA = 0x6276B
HOOK_EXPECT = bytes.fromhex("48 8B 8C 24 C0 00 00 00")   # mov rcx,[rsp+0xC0]
STUB_MARKER = 0x11270B0B0B00A10
RELOC_MARKER = 0x5E10C0DEB0A11CA7
RELOC_RVA_SENTINEL = 0x1F0CAFE0D15EA5E5
STR_EXCHANGE = b"v10 bridge: SKEE exchange unavailable"
STR_VERSION = b"v10 bridge inactive: skee64 build not recognized"
LEA_SITES = {0x62A50: "exchange", 0x62A65: "version", 0x62B30: "exchange", 0x62B45: "version"}
LEN_SITES = {0x62A4A: (0x23, "exchange"), 0x62A5F: (0x3F, "version"),
             0x62B2A: (0x23, "exchange"), 0x62B3F: (0x3F, "version")}

def patch_dll_v10(v9_dll, bridge_dll):
    bpe = PE(bridge_dll)
    bdata = bpe.data
    # DIR64 relocations of the bridge image
    rrva, rsz = bpe.datadir(5)
    if not rrva:
        die("bridge has no .reloc")
    roff = bpe.rva_to_off(rrva)
    relocs = []
    i = 0
    while i < rsz:
        page, blk = struct.unpack_from("<II", bdata, roff + i)
        if blk == 0:
            break
        for j in range((blk - 8) // 2):
            e = struct.unpack_from("<H", bdata, roff + i + 8 + j * 2)[0]
            if (e >> 12) == 10:
                relocs.append(page + (e & 0xFFF))
        i += blk
    # flatten to the virtual image (RVA == offset)
    bsize = bpe.size_of_image
    flat = bytearray(bsize)
    for name, vs, va, rs, ro in bpe.sections():
        cnt = min(rs, len(bdata) - ro)
        flat[va:va + cnt] = bdata[ro:ro + cnt]
    blob = bytes(flat)
    # stub entry (48 B8 <marker64>)
    pos = blob.find(struct.pack("<Q", STUB_MARKER))
    if pos < 0:
        die("stub marker not found in bridge")
    stub_rva = pos - 2
    if flat[stub_rva] != 0x48 or flat[stub_rva + 1] != 0xB8:
        die("stub marker malformed")
    # relocation scratch area (marker pair)
    pos = blob.find(struct.pack("<Q", RELOC_MARKER) * 2)
    if pos < 0:
        die("reloc area markers not found")
    area_rva = pos
    if len(relocs) > 399:
        die("too many relocations for the scratch area")
    # [count, rva...] into the scratch area
    struct.pack_into("<Q", flat, area_rva, len(relocs))
    for k, r in enumerate(relocs):
        struct.pack_into("<Q", flat, area_rva + 8 + k * 8, r)
    # patch g_reloc_table_rva (the .data initializer occurrence of the sentinel)
    sent = struct.pack("<Q", RELOC_RVA_SENTINEL)
    occ, i = [], 0
    while True:
        j = blob.find(sent, i)
        if j < 0:
            break
        occ.append(j)
        i = j + 1
    bsec_va = bsec_vs = None
    for name, vs, va, rs, ro in bpe.sections():
        if va <= area_rva < va + max(vs, rs):
            bsec_va, bsec_vs = va, max(vs, rs)
    if bsec_va is None:
        die("cannot determine reloc area section")
    data_occ = [o for o in occ if bsec_va <= o < bsec_va + bsec_vs]
    if len(data_occ) != 1:
        die(f"sentinel in data section: expected 1 occurrence, got {len(data_occ)}")
    struct.pack_into("<Q", flat, data_occ[0], area_rva)
    # status strings
    ex_off = blob.find(STR_EXCHANGE)
    ver_off = blob.find(STR_VERSION)
    if ex_off < 0 or ver_off < 0:
        die("status strings not found in bridge")
    ex_len = blob.find(b"\0", ex_off) - ex_off
    ver_len = blob.find(b"\0", ver_off) - ver_off

    # ---- host DLL: append .ormv10 ----
    data = bytearray(v9_dll)
    pe = PE(data)
    if pe.size_of_image != 0x33B000:
        die(f"unexpected SizeOfImage {pe.size_of_image:#x} (want 0x33B000)")
    raw_off = (len(data) + pe.file_align - 1) & ~(pe.file_align - 1)
    data.extend(b"\0" * (raw_off - len(data)))
    data.extend(flat)
    rsize = (len(flat) + pe.file_align - 1) & ~(pe.file_align - 1)
    if rsize > len(flat):
        data.extend(b"\0" * (rsize - len(flat)))
    hdr = pe.sectab + pe.nsec * 40
    if hdr + 40 > 0x600:
        die("no room in the section table")
    data[hdr:hdr + 40] = b".ormv10\0" + struct.pack(
        "<IIIIIIHHI",
        0xA000, SECTION_RVA, rsize, raw_off, 0, 0, 0, 0,
        0xE0000040)   # INITIALIZED_DATA | EXECUTE | READ | WRITE
    struct.pack_into("<H", data, pe.pe_off + 6, pe.nsec + 1)
    struct.pack_into("<I", data, pe.opt + 56, SECTION_RVA + 0xA000)

    host = PE(data)   # section table now includes .ormv10
    def rva_to_off(rva):
        return host.rva_to_off(rva)

    # ---- hook Connect() ----
    hoff = rva_to_off(HOOK_RVA)
    if bytes(data[hoff:hoff + 8]) != HOOK_EXPECT:
        die(f"hook site bytes mismatch: {bytes(data[hoff:hoff+8]).hex()}")
    target = SECTION_RVA + stub_rva
    rel = target - (HOOK_RVA + 5)
    data[hoff:hoff + 8] = b"\xE8" + struct.pack("<i", rel) + b"\x90\x90\x90"

    # ---- repoint the two dead error strings to bridge status strings ----
    str_rvas = {"exchange": SECTION_RVA + ex_off, "version": SECTION_RVA + ver_off}
    for rva, kind in LEA_SITES.items():
        off = rva_to_off(rva)
        if bytes(data[off:off + 3]) != b"\x48\x8D\x15":
            die(f"lea site {rva:#x} malformed")
        rel = str_rvas[kind] - (rva + 7)
        data[off + 3:off + 7] = struct.pack("<i", rel)
    for rva, (old, kind) in LEN_SITES.items():
        off = rva_to_off(rva)
        if bytes(data[off:off + 2]) != b"\x41\xB8":
            die(f"len site {rva:#x} malformed")
        cur, = struct.unpack_from("<I", data, off + 2)
        if cur != old:
            die(f"len site {rva:#x} imm {cur:#x} != {old:#x}")
        struct.pack_into("<I", data, off + 2, ex_len if kind == "exchange" else ver_len)

    return bytes(data)

# ---------------------------------------------------------------------------
# step 8 (v10.2): SetObjectReference(nullptr) -> direct store
# ---------------------------------------------------------------------------
def patch_dll_v102(v101_dll):
    FILE_OFF = 0x28583          # RVA 0x29183
    OLD = bytes.fromhex("488B0133D2FF9020040000")
    NEW = bytes.fromhex("48C7414000000000" + "909090")
    d = bytearray(v101_dll)
    if bytes(d[FILE_OFF:FILE_OFF + 11]) != OLD:
        die("SetObjectReference patch site mismatch")
    d[FILE_OFF:FILE_OFF + 11] = NEW
    return bytes(d)

# ---------------------------------------------------------------------------
# step 4: compile the bridge
# ---------------------------------------------------------------------------
def compile_bridge(workdir):
    out = os.path.join(workdir, "bridge_v10.dll")
    cmd = [sys.executable, "-m", "ziglang", "cc",
           "-target", ZIG_TARGET, "-shared", "-Os", "-nostdlib",
           "-fno-stack-protector", "-fno-exceptions", "-fno-rtti",
           "-funwind-tables", "-fno-builtin",
           "-Wl,--entry=DllMainCRTStartup",
           "-o", out,
           os.path.join(REPO, "bridge", "bridge_v10.c"),
           os.path.join(REPO, "bridge", "thunks.s")]
    print("  zig cc:", " ".join(cmd[2:]))
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout)
        print(r.stderr, file=sys.stderr)
        die("bridge compilation failed (pip install ziglang==0.17.1?)")
    return open(out, "rb").read()

# ---------------------------------------------------------------------------
# main pipeline
# ---------------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--original-zip", required=True)
    ap.add_argument("--addresslib", required=True)
    ap.add_argument("--out", default=os.path.join(REPO, "dist", "OpenRaceMenu_SE1597_pack_v10_4.zip"))
    ap.add_argument("--workdir", default=os.path.join(HERE, "_work"))
    ap.add_argument("--keep-work", action="store_true")
    args = ap.parse_args()

    work = args.workdir
    os.makedirs(work, exist_ok=True)
    os.makedirs(os.path.dirname(args.out), exist_ok=True)

    print("[1/10] reading the original 1.0.1 zip")
    if not os.path.exists(args.original_zip):
        die(f"original zip not found: {args.original_zip}")
    src = zipfile.ZipFile(args.original_zip)
    names = [n for n in src.namelist() if not n.endswith("/")]
    if "SKSE/Plugins/OpenRaceMenu.dll" not in names:
        die("SKSE/Plugins/OpenRaceMenu.dll missing from the original zip")
    orig_dll = src.read("SKSE/Plugins/OpenRaceMenu.dll")
    check("original OpenRaceMenu.dll", orig_dll, MD5_ORIG_DLL)
    iface = {n: src.read(n) for n in names if n.startswith("interface/")}
    if len(iface) != 21:
        die(f"expected 21 interface files in the original zip, found {len(iface)}")

    print("[2/10] versionlib-1-5-97-0.bin (classic copy for modern plugins)")
    if not os.path.exists(args.addresslib):
        die(f"address library not found: {args.addresslib}")
    versionlib = build_versionlib(args.addresslib)
    check("versionlib-1-5-97-0.bin", versionlib, MD5_VERSIONLIB)

    print("[3/10] ormaddrlib-1-5-97-0.bin (private AE-numbered library)")
    ormaddrlib = open(os.path.join(REPO, "prebuilt", "ormaddrlib-1-5-97-0.bin"), "rb").read()
    check("ormaddrlib-1-5-97-0.bin", ormaddrlib, MD5_ORMADDRLIB)

    print("[4/10] compiling the SKEE interface bridge (zig cc)")
    bridge = compile_bridge(work)
    check("bridge_v10.dll", bridge, MD5_BRIDGE)

    print("[5/10] DLL: ormaddrlib loader-path patch")
    v5 = patch_dll_v5(orig_dll)
    check("OpenRaceMenu.dll [v5]", v5, MD5_V5_DLL)

    print("[6/10] DLL: .ormq export-table rebuild + loader patches")
    v9 = patch_dll_v9(v5)
    check("OpenRaceMenu.dll [v9]", v9, MD5_V9_DLL)

    print("[7/10] DLL: bridge embed (.ormv10) + Connect() hook")
    v101 = patch_dll_v10(v9, bridge)
    check("OpenRaceMenu.dll [v10.1]", v101, MD5_V101_DLL)

    print("[8/10] DLL: save-load CTD fix (SetObjectReference)")
    v102 = patch_dll_v102(v101)
    check("OpenRaceMenu.dll [v10.2 = shipped]", v102, MD5_V102_DLL)

    print("[9/10] racesex_menu.swf (prebuilt, patch sources in build/swf/)")
    swf = open(os.path.join(REPO, "prebuilt", "racesex_menu_v10_4.swf"), "rb").read()
    import zlib
    if swf[:3] != b"CWS":
        die("SWF header mismatch")
    body = zlib.decompress(swf[8:])
    if int.from_bytes(swf[4:8], "little") != len(body) + 8:
        die("SWF file length field mismatch")
    check("racesex_menu.swf", swf, MD5_SWF)

    print("[10/10] assembling the pack")
    readme = open(os.path.join(REPO, "pack", "README_v10_READ_FIRST.txt"), "rb").read()
    check("README_v10_READ_FIRST.txt", readme, MD5_README)

    members = {}
    members.update(iface)
    members["interface/racesex_menu.swf"] = swf
    members["SKSE/Plugins/OpenRaceMenu.dll"] = v102
    members["SKSE/Plugins/ormaddrlib-1-5-97-0.bin"] = ormaddrlib
    members["SKSE/Plugins/versionlib-1-5-97-0.bin"] = versionlib
    members["README_v10_READ_FIRST.txt"] = readme

    # verify against the shipped v10.4 manifest
    if len(members) != 25:
        die(f"expected 25 members, got {len(members)}")
    for name, want in PACK_MANIFEST.items():
        if md5(members[name]) != want:
            die(f"member {name} does not match the shipped manifest")
    for name in members:
        low = name.lower()
        if "skee64" in low or "skeecompat" in low:
            die(f"forbidden member in pack: {name}")

    if os.path.exists(args.out):
        os.remove(args.out)
    with zipfile.ZipFile(args.out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in members.items():
            z.writestr(name, data)

    print("\n=== BUILD OK ===")
    with zipfile.ZipFile(args.out) as z:
        for i in z.infolist():
            print(f"  {md5(z.read(i.filename))}  {i.file_size:>9}  {i.filename}")
        print(f"\nwrote {args.out} ({os.path.getsize(args.out)} bytes, {len(members)} files)")

    if not args.keep_work:
        shutil.rmtree(work, ignore_errors=True)

if __name__ == "__main__":
    main()
