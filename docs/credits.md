# Credits: outside work this port uses

## ps2-web-recomp (Samir Nuri, MIT License)
https://github.com/snuri00/ps2-web-recomp, read at commit 76554ba (2026-11-08). A generic PS2 static recompiler to
WebAssembly that plays God of War II USA (SCUS-97481) in the browser. It contains no game-specific code; what we took is
knowledge and one design, no source files were copied.

Taken:
- **PCSX2 patch application** (`scripts/pnach.py`, `runtime/src/system.cpp` `apply_patches`): lines outside any
  section plus the chosen sections, place 0 once at boot, place 1 every frame, EE data writes only; patches to code
  must be applied before recompilation. Re-implemented as `GOW_PNACH` in `port/overrides/gow2_overrides.cpp`
  ([patches.md](patches.md)).
- **GoW II hardware facts** used to check our runtime ([prior-work.md](prior-work.md), "ps2-web-recomp source
  review"): the sound driver tick comes from an IOP hard timer; the scratchpad DMA destination-chain mode is used; GoW
  II's VU1 microcode reads the clip flags with FCGET three instructions after a pair of CLIPs, with an MTIR waiting for
  its operand in between, so the clip flags must become visible 4 cycles after CLIP counting stalls (their
  `scripts/test_vu_codegen.py` test 9); the recompiler delay-slot bug at a 16 KiB unit boundary corrupted the render
  list just before gameplay.
- **Upscaled sprites read the texel of their GS pixel** (their 98d3626 and 2ac268e, `gs.wgsl` / `gpu.cpp`):
  re-written for our GL / deko3d renderer as `uNativeTexel`, `nativeTexelFor` and `coverNative` in
  `gs_hw_backend.cpp` (ext gow2, gow2-switch; GoW1's trees too) ([gs.md](gs.md)). Their JR / JALR fix (18ad888) was
  already in our runtime (KIexster's patch, inherited from GoW1).
- **Widescreen lead**: their `--widescreen` sets the OSD config screen type to 16:9 (`GetOsdConfigParam`) and
  presents 16:9; GoW II probably picks its native widescreen mode from that setting (*unverified* here).

MIT notice (applies to the parts of ps2-web-recomp we learned from):
Copyright (c) 2026 Samir Nuri. Permission is hereby granted, free of charge, to any person obtaining a copy of this
software and associated documentation files (the "Software"), to deal in the Software without restriction, including
without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the
Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions: The
above copyright notice and this permission notice shall be included in all copies or substantial portions of the
Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.

## PCSX2
Patch file `SCUS-97481_2F123FD8.pnach` (PCSX2 `resources/patches.zip`, from https://github.com/PCSX2/pcsx2_patches;
authors named in the file: CRASHARKI & nemesis2000 widescreen, Ezedequias skip cutscenes, memory_fallen high-res mode)
is read at run time from the user's PCSX2 copy; it is not stored in this repo. GameIndex fixes: see prior-work.md.

## God of War I port
Everything under "Reuse directly" in [plan.md](history/plan.md) (recompiler, runtime, native IOP, GS renderer, tools) comes
from our own GoW1 port.
