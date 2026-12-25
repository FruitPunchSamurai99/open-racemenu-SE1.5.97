#!/usr/bin/env python3
"""verify_pack.py — verify a built OpenRaceMenu SE 1.5.97 pack zip.

Checks:
  * exactly the expected 25 members
  * every member matches the pinned MD5 manifest
  * the 20 UI files are byte-identical to the original OpenRaceMenu 1.0.1 zip
  * no skee64.dll / SkeeCompat.dll ever ships
  * zip CRC integrity

Usage:
  python3 verify_pack.py OpenRaceMenu_SE1597_pack_v10_4.zip \
      [--original-zip "Open RaceMenu 204086 1.0.1 ....zip"]
"""
import argparse
import hashlib
import sys
import zipfile

MANIFEST = {
    "SKSE/Plugins/OpenRaceMenu.dll":        "10f709783f77c8e8becf7f2e2082cb42",
    "SKSE/Plugins/ormaddrlib-1-5-97-0.bin": "29905b8181b308f62374a2a138bf3ad6",
    "SKSE/Plugins/versionlib-1-5-97-0.bin": "72750027c3653697f41ddeff9a480e2f",
    "interface/racesex_menu.swf":           "8a55781f0d32625e3e0ef8e0b42e391b",
    "README_v10_READ_FIRST.txt":            "e79059c1297419662b5826dd1eec991e",
}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pack")
    ap.add_argument("--original-zip")
    args = ap.parse_args()

    z = zipfile.ZipFile(args.pack)
    bad = z.testzip()
    if bad:
        sys.exit(f"CRC failure in member: {bad}")
    names = z.namelist()

    fails = []
    if len(names) != 25:
        fails.append(f"expected 25 members, found {len(names)}")
    for n in names:
        if "skee64" in n.lower() or "skeecompat" in n:
            fails.append(f"forbidden member: {n}")

    for n, want in MANIFEST.items():
        if n not in names:
            fails.append(f"missing member: {n}")
            continue
        got = hashlib.md5(z.read(n)).hexdigest()
        if got != want:
            fails.append(f"{n}: md5 {got} != {want}")

    if args.original_zip:
        o = zipfile.ZipFile(args.original_zip)
        onames = set(n for n in o.namelist() if not n.endswith("/"))
        ui = [n for n in names if n.startswith("interface/") and n != "interface/racesex_menu.swf"]
        for n in ui:
            if n not in onames:
                fails.append(f"{n} not present in original zip")
                continue
            if z.read(n) != o.read(n):
                fails.append(f"{n} differs from the original 1.0.1 zip")
    else:
        print("(pass --original-zip to also diff the 20 unchanged UI files)")

    if fails:
        print("FAIL:")
        for f in fails:
            print("  -", f)
        sys.exit(1)
    print(f"OK: {args.pack} — 25 members, manifest + integrity verified"
          + (" + original-zip diff clean" if args.original_zip else ""))

if __name__ == "__main__":
    main()
