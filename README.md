# OpenRaceMenu

A new interface for Skyrim's character creation on top of **RaceMenu 0.5.0.0**.
RaceMenu stays installed and does the work; OpenRaceMenu replaces its menu.

## Requirements

- Skyrim 1.6.640 or later, or 1.7
- SKSE and Address Library for SKSE Plugins
- RaceMenu 0.5.0.0

## Installation

Install with a mod manager after RaceMenu.

## Building

Windows with Visual Studio 2026, CMake 4.2, Java and vcpkg
(`VCPKG_ROOT` set). vcpkg installs the packages from `vcpkg.json`; CommonLibSSE-NG and
nifly are downloaded at their pinned commits.

```
cmake --preset release
cmake --build --preset release --target package_mod
```

The archive is `build/release/OpenRaceMenu-<version>.zip`.

## License

GPL-3.0-or-later, see [LICENSE](LICENSE). Third-party work: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
