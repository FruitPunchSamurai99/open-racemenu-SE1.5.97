#!/usr/bin/env python3
"""build_swf.py — apply the two ActionScript patches to racesex_menu.swf (FFDec).

Optional tool: the release pack uses the committed, in-game-tested
prebuilt/racesex_menu_v10_4.swf. This script exists so the SWF changes are
reproducible from their ActionScript sources with JPEXS FFDec.

NOTE: output is functionally identical to the shipped artifact but not
byte-identical (FFDec decompiler register noise). See build/swf/README.md.
"""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))

def run(cmd):
    print("  $", " ".join(cmd))
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout)
        print(r.stderr, file=sys.stderr)
        sys.exit(f"command failed: {cmd[0]}")
    return r

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--original-swf", required=True,
                    help="racesex_menu.swf extracted from the OpenRaceMenu 1.0.1 zip")
    ap.add_argument("--ffdec", required=True,
                    help="path to ffdec-cli.jar (upstream repo: tools/FFDec/ffdec-cli.jar)")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    for p in (args.original_swf, args.ffdec):
        if not os.path.exists(p):
            sys.exit(f"missing input: {p}")

    work = tempfile.mkdtemp(prefix="ormswf_")
    try:
        # ---- step 1: export the full script tree from the AE original ----
        tree = os.path.join(work, "scripts")
        run(["java", "-jar", args.ffdec, "-export", "script", tree, args.original_swf])

        # ---- step 2: overlay our two patched scripts ----
        for patch in ("patch-part-catalogue", "patch-sculpt-undo"):
            src = os.path.join(HERE, patch)
            for root, _, files in os.walk(src):
                for f in files:
                    rel = os.path.relpath(os.path.join(root, f), src)
                    dst = os.path.join(tree, "scripts", rel)
                    os.makedirs(os.path.dirname(dst), exist_ok=True)
                    shutil.copyfile(os.path.join(root, f), dst)
                    print(f"  patched: {rel}")

        # ---- step 3: import the whole tree back ----
        run(["java", "-jar", args.ffdec,
             "-importScript", args.original_swf, args.out, os.path.join(tree, "scripts")])

        if not os.path.exists(args.out):
            sys.exit("FFDec produced no output")
        print(f"\nwrote {args.out} ({os.path.getsize(args.out)} bytes)")
        print("NOTE: functionally equivalent to the shipped SWF but not byte-identical;")
        print("      the release pack ships prebuilt/racesex_menu_v10_4.swf.")
    finally:
        shutil.rmtree(work, ignore_errors=True)

if __name__ == "__main__":
    main()
