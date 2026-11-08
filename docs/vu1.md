# VU1 for God of War II (captures, compiled and native programs)

GoW II's VU1 runs through the same three engines as GoW1's port (GoW1 repo `docs/vu1-hle.md`, `docs/performance.md`):

| engine | what | exact? | how to select |
|---|---|---|---|
| exact interpreter | cycle-exact step engine (`ps2_vu1_core.cpp`) | reference | no microcode dir in the build |
| compiled programs | `vu1_generado/programa*.cpp` from `tools/vu1/generar_vu1.cpp`: every pair pre-decoded, run through the exact engine's `stepPairT` (dead MAC/status flags skipped) | by construction (checker: `GOW_VU1C_VERIFICAR=<N>`) | **default** when the build has a microcode dir |
| native blocks (vu1n) | `vu1n_generado/vu1n_part*.cpp` from `tools/vu1/vu1n_gen.py`: straight-line SSE blocks, immediate semantics, RZ+FTZ+DAZ | not yet on every run (see below) | `GOW_VU1_NATIVE=1` (opt-in for GoW II) |

The hand-written native families of GoW1 (`GOW_VU1_NATIVE_RUN`, `ps2_vu1_nat*.inl`) are off on PC (as in GoW1).

## Build
Captures are game data: `port/vu1_micro/*.bin` (16 KB micro memories) and `port/vu1rec/*.rec` stay out of git
(`*.bin`, `port/vu1rec/`). Configure once:

    cmake -B out/build -DPS2X_VU1_MICROCODE_DIR=<repo>/port/vu1_micro -DPS2X_VU1_GENERATOR_SOURCE=<repo>/tools/vu1/generar_vu1.cpp

CMake then runs the generator and `tools/vu1/vu1n_gen.py --heads port/vu1n_heads.txt --parts 6 --locals` (heads and the
edge profile `port/vu1n_profile.txt` are GoW1's: the fixed code is shared). The first configure with the microcode dir
rebuilds every runner unity file (new include dir): ~25 min with `--parallel 3`.

## Captures (2026-11-08)
`GOW_VU1_CAPTURA=<dir>` writes each distinct micro memory, but only on the compiled path: run it with
`GOW_VU1_NATIVE_OFF=1` (the native loop never reaches `compiledProgramFor`). One 480 s run (title, New Game, intro movie
with `GOW_MOVIE_NOW=1`, post-movie scenes): **989 images**.

`tools/vu1/vu1cmp.py port/vu1_micro <GoW1>/port/vu1_micro`:
- fixed code (0x0000-0x2828): GoW1's main version `405870c1` in 880 images, GoW1's `a20bd049` in 6, two new versions:
  `a34398dc` (102 images, a different program: 1172 of 1285 pairs differ) and `d501c4d9` (1, the movie program, start
  pc 0x400);
- module slots (0x350 bytes from 0x2828): 247 contents, 99 identical to GoW1's;
- distinct (pc, pair) words: 6858, 84 % also in GoW1 — the rest is GoW II's new / rebuilt code.
- 21 whole images are byte-identical to GoW1 captures.

## Exactness check (bit-exact, not the 2e-4 tolerance of `GOW_VU1N_VERIFY`)
Recordings made with the **interpreter** build (no generated code: the native loop steps the exact engine):
`GOW_VU1N_RECORD=port/vu1rec/rec_a.rec GOW_VU1N_RECORD_N=6000 GOW_VU1N_RECORD_STRIDE=97` (title -> movie, 0-260 s) and
`rec_b.rec` (`_SKIP=600000 _STRIDE=60 _N=5000`, post-movie scenes 260-333 s). Replay with the native build:
`GOW_VU1_NATIVE=1 GOW_VU1N_REPLAY=<rec>` -> `[vu1n-replay] N records, M differ` (hash of registers, ACC, Q/P/I, MAC,
CLIP, pc, data memory, GIF packets). `GOW_VU1N_REPLAY_BISECT=<n>` (new) finds the first native block whose result
differs and replays that block alone against the exact engine (`[vu1n-bisect] block X -> pc Y, native/exact: ...`;
`GOW_VU1N_BIS_VF=1,22` prints those VF registers and ACC at the block entry).

| native build | rec_a (6000) | rec_b (5000) |
|---|---|---|
| GoW1 vu1n as is | 587 differ | 641 differ |
| + MAX/MINI fix | 570 | 631 |
| + MADD/MSUB wide-path fix | **10** | **1** |

Fixes (ext `ps2_vu1_native.h`, `tools/vu1/vu1n_gen.py`), both pre-existing in GoW1's backend and hidden there by the
tolerance check:
1. **MAX/MINI with a denormal operand**: maxps/minps under DAZ compare a denormal as zero but return its raw bits; the exact
   engine normalises operands first (denormal -> signed zero). GoW II moves integer data (0x400) through MAX
   (`max.xyzw vf7, vf6, vf11` at 0x3020 of a module, the 0x1540 path of the fixed code). Now `vu1n::vmax / vmini` flush
   the operands first. (The hardware compares MAX/MINI as integers and would keep 0x400, PCSX2 mVU `MIN_MAX_PS`; the
   exact engine does not. Not changed: open question, both engines agree now.)
2. **MADD/MSUB wide path**: `maddc` checks all four lanes; one lane over FLT_MAX (typically a NaN / huge `w` outside DEST,
   e.g. vf1.w = 0xFFFF8000 in the clip loop 0x1728) sent all four lanes to `maddWide`, which evaluates in double and
   rounds once — 1 to 14 ulp off in the DEST lanes (plane distances at 0x1758/0x1760, skinning at 0x3010). Now only the
   hot lanes are evaluated wide; the others keep the exact engine's two-step RZ value (x86 and NEON paths).

**Still inexact (why native stays opt-in)**: block 0x2320 (`msub.xyz vf2, vf20, vf2` after `mulaz`), 11 of 11000 runs:
the product underflows; the native (FTZ) gets +0 with MAC Z, the exact engine (no FTZ in its float math, then
`normalizeFmacExactResult`) gets -0 with MAC S and U. The native backend does not track the U flag at all (GoW1 design,
`macVal`); the zero's sign comes from the unflushed product. To fix: in `maddc`'s slow path also catch lanes whose
product is zero while both operands are non-zero (and results below FLT_MIN), evaluate them as the exact engine does
(MXCSR without FTZ/DAZ, then the exact long-double check), and carry an underflow mark to `macVal` / the status update.

## Speed (PC, RelWithDebInfo, same build, `GOW_FPS_LOG`)
| | title / menus | in-engine scenes / gameplay |
|---|---|---|
| interpreter only (before) | ~5.5 fps | ~4 fps |
| compiled programs (default now) | 20-25 fps | 12-14 fps (combat tutorial reached at ~205 s) |
| native blocks `GOW_VU1_NATIVE=1` | 60 fps (vsync-capped) | 48-54 fps (combat tutorial, Skip Cutscenes pnach) |

## Clip-flag timing (ps2-web-recomp lead, docs/prior-work.md)
`GOW_VU1_SELFTEST=1` runs their test 9 on the exact engine at the first VU1 run (`[vu1-selftest]`): MFIR.x vf5 | CLIP ;
NOP | CLIP ; MTIR vi4, vf5x ; FCGET vi2 must give both clips (MTIR stalls on the MFIR result), and without the MTIR
only the first. GoW II's real pattern is in the fixed code at 0x1770-0x1798 (MSUB vf19 -> CLIP, CLIP -> MTIR vi10, vf19x
-> B -> FCGET in the delay slot); the native blocks give the same CLIP/FCGET results as the exact engine on all
recorded runs (no clip differences in the bisections). Self-test result: both clips seen (vi2 = 0x48); without the
MTIR the FCGET runs at cycle 3 and sees neither (0). The exact engine is right here.

## Green layer over gameplay
With the native blocks the combat tutorial renders with a translucent green layer over the environment (characters and HUD
less or not tinted), port/fps_nat/gow_pad_test_1.png - and the same with the exact engine (port/exact2/gow_pad_test_2.png):
not caused by the native blocks nor by the clip-timing case. Leads in docs/status.md (MAX/MINI hardware semantics, GS).

## Tools
- `tools/vu1/vu1cmp.py` (capture comparison), `vudis.py` / `natdis.py` (from GoW1: `vudis.py --bin <img> 0 2048 > x.dis`,
  `natdis.py <img> x.dis <from-to>`), `vu1n_gen.py` and `generar_vu1.cpp` (GoW1 copies; vu1n_gen.py carries the MAX/MINI
  change).
- Runtime: `GOW_VU1N_VERIFY=<runs>` + `GOW_VU1N_VERIFY_EXACT=1` (bit-exact instead of 2e-4) + `GOW_VU1N_VERIFY_BISECT=<n>`
  (bisect any mismatch, not only ADC words), `GOW_VU1N_REPLAY_BISECT`, `GOW_VU1N_BIS_VF`, `GOW_VU1_SELFTEST`.
