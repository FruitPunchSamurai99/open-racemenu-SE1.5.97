# Development verification batteries (reference)

These are the exact static-analysis and CPU-emulation batteries that were run
on the shipped binaries during development of the backport. They are kept here
unedited for transparency. They hardcode paths from the original build
environment (`/home/z/my-project/...`) — adapt the path constants at the top of
each script to your own layout if you want to run them.

| script | what it proved |
|--------|----------------|
| `verify_v10_0_battery.py` | v10.0 build: PE structure, byte-diff allowlist vs v9, hook/stub flow, vtable layouts, all remap thunks, bridge_install semantics (61 checks). (The shipped v10.0 had a separate runtime bug caught only by emulation — see TECHNICAL.md.) |
| `verify_v10_1_battery.py` | v10.1: everything above plus the bounded relocation-table lookup, idempotency proof, IAT-by-name cross-check, remap-thunk disassembly (82 checks). |
| `verify_v10_2_battery.py` | v10.2: the SetObjectReference patch — byte diff allowlist plus unicorn x86-64 emulation of the patched path from the crash-state entry, both crash-state and normal-state scenarios (24 checks). |
| `emulate_v10_1_unicorn.py` | Full unicorn execution of the shipped v10.1 bytes: hook -> stub -> bridge_install -> resume, interface swap into a real skee64 0.4.16 interface map, per-caller GetVersion dispatch, remap forwarding, NO-OP behaviour, log writes through the bound IAT. Requires `pip install unicorn capstone pefile` and the skee64.dll 0.4.16 binary. |

The batteries that gate a release today are the fast, portable ones in the
parent directory: `verify_pack.py` (pack manifest) and `verify_dll.py`
(byte-level patch-site audit).
