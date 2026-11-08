# Prior work: what already exists for God of War II

Web research of 2026-11-08 (nothing downloaded). Facts come from READMEs, pages and search snippets; items marked
*unverified* were not checked against the source code or the game.

## Projects (ports, recomps, decomps)
| Project | URL | Usefulness |
|---|---|---|
| ps2-web-recomp (snuri00, MIT) | https://github.com/snuri00/ps2-web-recomp | **Only known working recomp of PS2 GoW II.** EE -> C++ -> WASM, VU1 microprograms AOT-compiled to SIMD C++ (runtime JIT for unseen ones), GS on WebGPU compute + software reference rasterizer. README: plays menus -> cutscenes -> combat at 60 fps, no game-specific code. Lists GoW II pitfalls (below). Serial not stated (pnach example uses SCUS-97481). Best source to read for VU1/GS lessons. |
| andrebrumdev/gow2-recomp | https://github.com/andrebrumdev/gow2-recomp | GoW II **HD (PS3, NPUA80491)** static recomp, PPU/SPU lifting to C++, Metal renderer; Mac 45-60 fps in Rhodes. Different binary/platform; at most useful for asset/engine-level behavior (same game logic). Article: https://www.generationamiga.com/2026/09/26/god-of-war-ii-hd-on-mac-is-real-and-its-already-running-at-up-to-60fps/ |
| KIexster/god-of-war-recomp | https://github.com/KIexster/god-of-war-recomp | GoW1 only (SCUS-97399), built on our GoW1 native code; README has **no GoW II plans**. |
| Vnnc1/gow-native-pc | https://github.com/Vnnc1/gow-native-pc/wiki | Another GoW1 native PC port (PS2Recomp, VU1 recompiled + JIT + interpreter fallback, GL 4.3 renderer). Wiki: "a GoW II port does not exist yet". |
| PS2Recomp (ran-j, upstream) | https://github.com/ran-j/PS2Recomp | Upstream of our recompiler; still no VU1 support upstream. |

No PS2 GoW II decompilation (matching C) was found anywhere; no repo mentions SCUS_974.81 except via ps2-web-recomp.

## Symbols and builds
| Item | URL | Usefulness |
|---|---|---|
| Prototype May 5, 2006 ("E3", 06-19-06 label) | https://hiddenpalace.org/God_of_War_II_(May_5,_2006_prototype) | Disc image only; level select (Square on select menu). No ELF/map/symbols listed. |
| Prototype Jan 25, 2007 | https://hiddenpalace.org/God_of_War_II_(Jan_25,_2007_prototype) | Disc image only, no symbols mentioned. |
| Prototype Feb 2, 2007 23:16 | https://hiddenpalace.org/God_of_War_II_(Feb_2,_2007_prototype) | 4 days before final US build (Feb 6, 2007); near-identical code, no symbols mentioned. Could help only via unstripped leftovers (*unverified*). |
| "The Colossus Battle" demo SCUS-97482, PAL demo SCED-54680 | PCSX2 GameIndex (below) | Exist; no evidence of symbols. |
| TCRF page | https://tcrf.net/God_of_War_II | Fetch returned no usable content (page served injected junk); check manually if needed. |

Conclusion: **no symbol/map/debug ELF for GoW II is publicly documented.** Function naming must come from GoW1 signature matching (tools/survey/sigfind.py) and our own analysis.

## PCSX2 notes (GameIndex, local copy `God Of War/ref/pcsx2-src/bin/resources/GameIndex.yaml`)
SCUS-97481 (and SCES-54206, SCUS-97482, SCED-54680, SCAJ-20190, SCAJ-30011), compat 5:
- `speedHacks: mvuFlag: 0` - "Fixes enemies attacks turning into squares": the VU1 microcode needs **exact MAC/status flags** (no flag-skipping optimisation in our VU1 recompiler).
- `gsHWFixes`: halfPixelOffset 5 (bloom alignment), alignSprite 1 (water vertical lines), autoFlush 1 (sun occlusion = reads back the framebuffer mid-draw, needs flush on texture-from-RT), nativeScaling 1 (light blooms = post-process downsample passes).
- No clampModes/roundModes/gameFixes entries (default clamping works).

Patches (https://github.com/PCSX2/pcsx2_patches, file `patches/SCUS-97481_2F123FD8.pnach`, CRC 2F123FD8). Address/value as listed, patch types not checked:
- Widescreen 16:9 (CRASHARKI, nemesis2000): byte `002D86D8 = 01` (widescreen flag), floats 16/9 (`3FE38E39`) at `0032F300`, `0032F338`, `00363810` (aspect constants), code `00234A48 = 46000406` (a `mov.s`, Hor+ zoom).
- Skip cutscenes: `202D8194 = 01`.
- High-res mode (memory_fallen): NOPs at `0025A258..0025A278` enable a hidden 640x448 mode at startup.
These are direct leads for the port's 16:9 and resolution switches.

PCSX2 wiki: https://wiki.pcsx2.net/God_of_War_2 (CPU-intensive, native widescreen option).

## Formats and tools
| Tool | URL | Usefulness |
|---|---|---|
| god_of_war_browser (mogaika, Go) | https://github.com/mogaika/god_of_war_browser | **Main format reference.** Reads ISO, PAK/TOC, WAD; `-gowversion 2` for GoW II. WAD parsers in `pack/wad/` (anm, cam, collision, cxt, flp, gfx, inst, light, mat, mdl, mesh, obj, rsrcs, sbk, scr, shg, twk, txr) and `pack/wad/gow2.go` (GoW II tag table). Texture re-upload, FLP font/label editing, animations. Discord linked in README. |
| god_of_war_tools (mogaika, older) | https://github.com/mogaika/god_of_war_tools | Predecessor: PAK unpacker via GODOFWAR.TOC (auto-detects GoW1/2), WAD -> PNG/OBJ, PSS/PSW video (MPEG, audio separate), VAG/VA1-5 ADPCM sound, VPK music. Extractor "primarily supports GoW1". |
| GoW II Nexus mods | https://www.nexusmods.com/godofwar2/mods/6 | Model-swap mods built with god_of_war_browser; shows mesh/texture writing works for GoW II (page 403 to fetch). |
| Ghidra EE plugin list (RatchetModding) | https://github.com/RatchetModding/rac-modding-resources | General PS2 RE tooling pointers. |

## Talks
Nothing technical found on GoW II's PS2 renderer, VU1 usage or engine (GDC Vault has only the Ragnarök/GoW III rendering
talks). Tim Moss (lead programmer GoW1/II) GDC talk is about design/programming process:
https://gamedeveloper.com/design/gdc-i-god-of-war-i-how-the-left-and-right-brain-learned-to-love-one-another

## Useful takeaways for our port
1. GoW II runs under a generic PS2 static recompiler with no game code (ps2-web-recomp) - our GoW1 pipeline should carry over; its README lists the GoW II traps:
   - sound driver tick comes from an IOP hardware timer; if unimplemented, no samples mix;
   - intro with huge flat polygons and a render-list overflow crash; giant polygons in combat from triangles that should be culled (clipping/culling path in VU1 - see clip flags below);
   - BIOS-like boot path, an IRX module loaded from memory instead of disc, scratchpad DMA destination-chain mode;
   - recompiler: branch as last instruction of a 16 KiB unit ran its delay slot twice / ran a likely-skipped slot;
   - **VU clip flags become visible after 3 instructions, not 4** (microcode reads them early).
2. VU1 needs exact flags (PCSX2 mvuFlag 0). AOT VU1 microprograms to SIMD C++ was their main speedup, as in our GoW1 port.
3. GS: render-target readback (sun occlusion), bloom downsample passes, half-pixel alignment, sprite alignment for water - the native renderer must handle these.
4. Engine variables known from the pnach: widescreen flag 0x2D86D8, aspect floats 0x32F300/0x32F338/0x363810, hidden 640x448 mode at 0x25A258.
5. Asset formats: use god_of_war_browser (`pack/wad/gow2.go`) as the reference instead of re-reversing WAD tags.
6. No symbols exist publicly; prototypes are disc-only.

## ps2-web-recomp source review (agent gow2-web, 2026-11-08, commit 76554ba)
MIT licensed (reuse allowed; credited in [credits.md](credits.md)). Read as untrusted data, nothing of it was run. It
has **no game-specific code at all**: no GoW II addresses, overrides, hooks or skipped functions. Every GoW II fix it
made is a generic emulator fix, so what it gives us is knowledge, compared here with our runtime:

| Their GoW II fix | Our state |
|---|---|
| IOP hard timer (timrman AllocHardTimer / SetTimerHandler, scheduled interrupt) drives the sound driver tick | Covered: ps2xIOP `iop_timrman.cpp` (handler + compare), title and movie sound mix samples. |
| Scratchpad DMA destination-chain mode | Covered: `processScratchpadChain` (GoW1, bone palette) and interleave MOD 2 (ext cd65fb1). |
| IRX loaded from memory, BIOS-like boot path | Covered (boot reaches title / movie / in-engine scenes). |
| Render list ran past the end of memory just before gameplay and overwrote the vblank handlers | Not reached yet by us; their cause was the recompiler delay-slot bug below. |
| PCSX2 pnach support (`--pnach`, `--pnach-section`) | Ported as `GOW_PNACH` ([patches.md](patches.md)); code patches need a recompile. |
| `--widescreen`: OSD config screen type 16:9 (`GetOsdConfigParam`, value 2<<1) + 16:9 present | Not ported (16:9 is a later goal); our `GetOsdConfigParam` is in ext `Kernel/Syscalls/System.cpp`. |

### For the VU1 / recompiler owner (gow2-vu1)
- **Clip-flag timing, corrected**: the earlier "latency 3" note above is imprecise. Their model
  (`runtime/include/ps2/vu_ops.hpp` `clip()`): clip flags reach FCAND/FCOR/FCEQ/FCGET **4 cycles after CLIP, stalls
  included**. GoW II's culling reads them with an **FCGET three instructions after a pair of CLIPs, with an MTIR in
  between that waits 1-2 cycles for its operand (written by an MFIR)**; their old model counted 4 *instructions* and
  missed the stall, so FCGET saw stale flags and triangles that should be culled were drawn as giant polygons. Their
  unit test `scripts/test_vu_codegen.py` test 9 is the exact pattern: `MFIR.x vf5,vi0 | CLIP vf1,vf3w` ;
  `NOP | CLIP vf1,vf0w` ; `MTIR vi4,vf5x` ; `FCGET vi2` -> vi2 must hold **both** clips. Our interpreter queues clip
  writes with readyCycle = m_cycle + kFmacLatency (4) on a stall-aware cycle counter (`ps2_vu1_core.cpp`
  `pushFlagEntry` / `decodeLowerUsage`), so it should be right if the MTIR-on-MFIR VF hazard stalls; not checked.
  Native VU1 programs must keep the same "both clips" result at that FCGET.
- **Their symptom matches ours**: "the intro after the difficulty menu was a mess of huge flat polygons", then giant
  polygons over parts of the screen in combat (culling). Our flat green environment after the intro movie
  (port/play23/gow_pad_test_7.png) is the same place in the game.
- **Delay slot at a unit boundary**: their recompiler splits code into 16 KiB units; a branch as the last instruction
  of a unit continued the not-taken path at the delay slot (running it twice, or running a likely-skipped slot). Ours
  emits per function, so the analogous case is a branch(-likely) as the last instruction of a function whose not-taken
  path falls through into the next function start. The effect in GoW II was a corrupted linked render list (overrun
  past the end of memory into the vblank handlers) when gameplay begins.

### Other lessons (speed, GS)
- VU1 AOT to SIMD C++ plus GS on GPU compute took them from ~3 fps to ~70 fps natively (GT4); same lever as ours.
- GS batching: hoisting texture / CLUT uploads ahead of independent triangles cut ~650 dispatches per frame to ~80; a
  16 MB cache of recently uploaded texture contents cut per-frame upload traffic by ~60 % (GT4).
