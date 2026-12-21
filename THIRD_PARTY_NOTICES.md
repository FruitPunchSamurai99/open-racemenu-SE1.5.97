# Third-party notices

OpenRaceMenu is GPL-3.0-or-later (see `LICENSE`). Included third-party work keeps its
own license.

## In the Flash files

- **SkyUI** (SkyUI team, schlangster, SkyUI-Community contributors, doodlum),
  <https://github.com/doodlum/SkyUI-Community> at `b7a24a93`:
  `source/vendor/skyui6/bottombar.swf` and `buttonart.swf` (unchanged copies),
  `source/swf/skyui/*.xml`, the panel, selection, search, slider and item card shapes in
  `source/swf/openrm/*.xml`, and the CMake modules in `cmake/`.
- **Skyrim** (Bethesda Game Studios): Vanilla UI classes and shapes, the message box
  selection, the loading spinner and the skill icons. Reconstructed Vanilla source by
  Mardoxx, <https://github.com/Mardoxx/skyrimui>, credited to the SkyUI team.

## In the SKSE plugin

- **SKEE** (expired6978 and contributors, GPL-3.0),
  <https://github.com/expired6978/SKSE64Plugins> at `cf9f4111`: the preview renderer in
  `source/native/previews/vendor/skee-renderer` is adapted from `CDXScene`, `CDXMesh`,
  `CDXShader` and `CDXMaterial`; its two CharGen shaders are included.
  `source/native/compat/vendor/skee64/IPluginInterface.h` is SKEE's plugin interface
  header, unchanged.
- **SKSE-Example-Plugin** (SkyHorizon3, GPL-3.0): plugin bootstrap.
- **nifly** (ousnius, GPL-3.0), with Miniball (Bernd Gaertner, GPL-3.0-or-later).
- **CommonLibSSE-NG**, **fmt**, **spdlog**, **glaze**, **DirectXTK**, **DirectXTex** and
  **half**, MIT License:

  - CommonLibSSE-NG: Copyright (c) 2018 Ryan-rsm-McKenzie
  - fmt: Copyright (c) 2012 - present, Victor Zverovich and {fmt} contributors
  - spdlog: Copyright (c) 2016 Gabi Melman
  - glaze: Copyright (c) 2019 - present, Stephen Berry
  - DirectXTK, DirectXTex: Copyright (c) Microsoft Corporation
  - half: Copyright (c) 2012-2025 Christian Rau

  Permission is hereby granted, free of charge, to any person obtaining a copy of this
  software and associated documentation files (the "Software"), to deal in the Software
  without restriction, including without limitation the rights to use, copy, modify,
  merge, publish, distribute, sublicense, and/or sell copies of the Software, and to
  permit persons to whom the Software is furnished to do so, subject to the following
  conditions:

  The above copyright notice and this permission notice shall be included in all copies
  or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
  INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
  PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
  HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
  CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE
  OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Build tool

- **JPEXS Free Flash Decompiler** 25.1.3 in `tools/FFDec` (GPL-3.0, see
  `tools/FFDec/license.txt`). Not part of the mod.
