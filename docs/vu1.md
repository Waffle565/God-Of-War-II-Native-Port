# VU1 for God of War II (captures, compiled and native programs)

GoW II's VU1 runs through the same three engines as GoW1's port (GoW1 repo `docs/vu1-hle.md`, `docs/performance.md`):

| engine | what | exact? | how to select |
|---|---|---|---|
| exact interpreter | cycle-exact step engine (`ps2_vu1_core.cpp`) | reference | no microcode dir in the build |
| compiled programs | `vu1_generado/programa*.cpp` from `tools/vu1/generar_vu1.cpp`: every pair pre-decoded, run through the exact engine's `stepPairT` (dead MAC/status flags skipped) | by construction (checker: `GOW_VU1C_VERIFICAR=<N>`) | `GOW_VU1_NATIVE=0` (or `GOW_VU1_NATIVE_OFF=1`) in a build with a microcode dir |
| native blocks (vu1n) | `vu1n_generado/vu1n_part*.cpp` from `tools/vu1/vu1n_gen.py`: straight-line SSE blocks, immediate semantics, RZ+FTZ+DAZ | bit-exact on every recorded run (below) | **default** (gow2-vu1b) |

The hand-written native families of GoW1 (`GOW_VU1_NATIVE_RUN`, `ps2_vu1_nat*.inl`) take whole MSCAL runs of the code
they recognise before the native blocks; on by default in GoW II's PC build (exact on all recordings, below;
`GOW_VU1_NATIVE_RUN=0`: off).

## Build
Captures are game data: `port/vu1_micro/*.bin` (16 KB micro memories) and `port/vu1rec/*.rec` stay out of git
(`*.bin`, `port/vu1rec/`). Configure once:

    cmake -B out/build -DPS2X_VU1_MICROCODE_DIR=<repo>/port/vu1_micro -DPS2X_VU1_GENERATOR_SOURCE=<repo>/tools/vu1/generar_vu1.cpp

CMake then runs the generator and `tools/vu1/vu1n_gen.py --heads port/vu1n_heads.txt --parts 6 --locals` (heads and the
edge profile `port/vu1n_profile.txt` are GoW1's: the fixed code is shared; a heads line `<pc> <fixed-code prefix>`
adds a head only to the images with that fixed code, e.g. `400 d501c4d9`, the movie program's entry: see "Switch VU1 speed"). The first configure with the microcode dir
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
A recording holds every STRIDE-th VU1 run's input (VU1State, micro memory, data memory) and the hash of the **exact
engine's** result (registers, ACC, Q/P/I, MAC, CLIP, pc, data memory, GIF packets):
`GOW_VU1N_RECORD=<file> GOW_VU1N_RECORD_EXACT=1 GOW_VU1N_RECORD_N=<n> GOW_VU1N_RECORD_STRIDE=<s> GOW_VU1N_RECORD_SKIP=<runs>`.
`GOW_VU1N_RECORD_EXACT=1` (gow2-vu1b) computes the hash with the exact engine alone, so any build can record; before,
only an interpreter build (no generated code) gave exact hashes (rec_a / rec_b were made that way). A run that starts
with work in the pipelines or with a clip-flag chain unlike the committed CLIP (an MSCNT continuation) depends on state a
record does not hold, so it is passed over and the next run taken (`[vu1n-record] N records written (M runs passed
over ...)`; 0 in every recording so far). Replay with any native build: `GOW_VU1N_REPLAY=<rec>` ->
`[vu1n-replay] N records, M differ`; `GOW_VU1N_REPLAY_BISECT=<n>` finds the first native block whose result differs
and replays that block alone against the exact engine (`[vu1n-bisect] block X -> pc Y, native/exact: ...`;
`GOW_VU1N_BIS_VF=1,22` prints those VF registers and ACC at the block entry). The replay now also resets the clip chain
from the record's CLIP for every record, as execute() does at an MSCAL (it kept the engine's chain from before the
replay: rec_a's record 66 was "not reproducible by the exact engine" because of that).

Recordings (`port/vu1rec/`, git-ignored; gameplay ones with `GOW_PNACH` Skip Cutscenes, X every 10 s from 40 s, then
square / triangle / circle attacks and stick moves from 120 s; ~60k VU1 runs per second of game):

| recording | content | records | GoW1 vu1n as is | fixes 1-2 (a10e070) | + fix 3 | + fix 4 (now) |
|---|---|---|---|---|---|---|
| rec_a | title -> intro movie (interpreter build) | 6000 | 587 | 10 | 1 (record 66: the replay's clip chain, fixed) | **0** |
| rec_b | post-movie scenes (interpreter build) | 5000 | 641 | 1 | 0 | **0** |
| rec_g1 | `_SKIP=1500000 _STRIDE=400`: menus -> first gameplay | 8000 | | | 0 | **0** |
| rec_g2 | `_SKIP=4000000 _STRIDE=300`: combat tutorial | 8000 | | | 0 | **0** |
| rec_g3 | `_SKIP=8000000 _STRIDE=500`: fights (run cut short) | 4769 | | | 10 | **0** |
| rec_g4 | `_SKIP=13000000 _STRIDE=500`: fights, Rhodes streets | 8000 | | | | **0** |
| rec_live | `_SKIP=9000000 _STRIDE=1`: 4000 consecutive gameplay runs (`GOW_VU1N_REPLAY_LIVEIN`) | 4000 | | | 0 | **0** |

Fixes (ext `ps2_vu1_native.h`, `tools/vu1/vu1n_gen.py`), all pre-existing in GoW1's backend and hidden there by the
tolerance check:
1. **MAX/MINI with a denormal operand**: maxps/minps under DAZ compare a denormal as zero but return its raw bits; the exact
   engine normalises operands first (denormal -> signed zero). GoW II moves integer data (0x400) through MAX
   (`max.xyzw vf7, vf6, vf11` at 0x3020 of a module, the 0x1540 path of the fixed code). `vu1n::vmax / vmini` flush
   the operands first. (The hardware compares as integers: see "Green layer" for `GOW_VU1_HWMINMAX`.)
2. **MADD/MSUB wide path**: one lane over FLT_MAX (typically a NaN / huge `w` outside DEST, e.g. vf1.w = 0xFFFF8000 in
   the clip loop 0x1728) sent all four lanes to a double evaluation rounded once: 1 to 14 ulp off in the DEST lanes
   (plane distances at 0x1758/0x1760, skinning at 0x3010). Superseded by fix 3 (per lane, as the exact engine).
3. **MADD/MSUB underflow and cancellation** (gow2-vu1b): the exact engine computes product and sum as two float operations
   in round-toward-zero *without* flush-to-zero and then corrects each lane from the exact value
   (`normalizeFmacExactResult`: exact zero -> signed zero + Z, below FLT_MIN -> signed zero + Z + U, beyond FLT_MAX ->
   +-FLT_MAX + O, else the two-step value with the exact value's sign flag). The native blocks run with FTZ + DAZ, which
   gives the same bits except where a product or sum reaches FLT_MAX, a product of two non-zero factors underflows (FTZ
   flushes it: 1 ulp on a normal ACC of the other sign, or the sign of a zero result - block 0x2320 `msub.xyz vf2, vf20,
   vf2`: +0 instead of -0), or a sum is zero while both factors are non-zero (underflow -> U; cancellation against a
   rounded product -> the exact value is not zero, so no Z). `maddc`'s test catches all three (x86: `cmpeq(p,0) |
   cmpeq(r,0)` with both factors non-zero, next to the FLT_MAX test; NEON the same with `vceqzq`) and sends the call to
   `maddExact`, which repeats the exact engine lane by lane (products exact in double, a round-toward-zero float
   conversion that keeps denormals, `productSumFlagsFast`, the same long double check). The generator's fast variants,
   whose range analysis proves only the FLT_MAX half, keep the underflow half (`maddc<Sub, false>`).
4. **ADD/SUB/MUL MAC flags** (gow2-vu1b): `macVal` counted a result of exactly +-FLT_MAX as an overflow (round toward
   zero saturates an overflow there), but FLT_MAX * 1 or FLT_MAX + 0 is no overflow for the exact engine (rec_g3: 10
   runs, block 0x2250 ending with MAC O set natively on a y lane at exactly -FLT_MAX). And an FTZ-flushed result had Z
   without U. `vu1n::fcar<K>(r, a, b)` (generated for every ADD/SUB/MUL whose flags are computed, and in the families' `fadd /
   fsub / fmul`) returns r unless a lane is +-FLT_MAX or zero with a non-zero exact value; those lanes go to `fcarExact`,
   which classifies the exact value as the exact engine does.

**Flags carrier.** `maddc`'s `raw` output and the generated `q<n>` of ADD/SUB/MUL are what the MAC flags are computed from
(`macVal` in the block, `macValRt` from the flag tails after it): the result itself on the fast paths, otherwise a stand-in
with the lane's exact flags: +-Inf = O, +-0 = Z, a denormal `sign | 1` = Z + U, +-1 = only S or nothing. `macVal` /
`macValRt` / `macFlags` / NEON `macBitsNeon` take Z from exponent 0 and U from "exponent 0 and not zero" (no native
operation produces a denormal under FTZ, so only the carrier sets U). The status register's sticky product flags are not
tracked natively (the native blocks do not maintain the status register: GoW1 design; `GOW_VU1N_REPLAY_LIVEIN` finds it
dead at every run start).

The native blocks are the **default** again (`GOW_VU1_NATIVE=0` or `GOW_VU1_NATIVE_OFF=1`: the compiled programs).

## GoW1's hand-written families (`GOW_VU1_NATIVE_RUN`)
Matched by code key (`GOW_VU1_NATIVE_RUN=m`, 1.35M runs in a gameplay run: 7ab32108 556k, misc 496k, 6df5c750 202k,
39f38df4 86k, 93febeec 3.6k, 3d0d1206 3k). Checked with `GOW_VU1N_REPLAY_FAMS=<hex mask>` (gow2-vu1b, ps2_vu1_native.inl
+ `VU1NatAccess::replayRun`): every record a family takes runs through it (tryRun's classification, uncached) and is
compared field by field with the exact engine on the same input (`[vu1n-replay-fam] record r fam f ... fam/exact: ...`,
`GOW_VU1N_REPLAY_FAMS_SHOW=<n>` lines; per family "runs, differ (MAC excluded), only in the end MAC" at the end).

Fixes: 6df5c750's fixed-code loop 0x2320 (`unlit11Loop`) ran its passes with `FastOps` (plain float ops, one overflow
test per pass): the same MSUB underflow as fix 3 (-0 / +0 in vf2.x). `FastOps` now also tracks maddc's underflow test
(`tiny`), so such a pass is redone with `ExactOps`. misc (`npart`, the particle program) copied `max.x vf4, vf17, vf17`
raw (the hardware's integer compare keeps the integer 0x400; the exact engine flushes it): now `maxSelf`. **pcsx2-fix (ext gow2-cmp fa427c8)**: raw again
by default, and the exact engine agrees: `g_vuHwMinMax` (MAX / MINI of a register with itself = raw copy, as the hardware)
is on in the runtime (interpreter, compiled programs' vector form with fs == ft, npart's `maxSelf`; `GOW_VU1_SELFMINMAX=0` =
the flushed compare). The flushed copy zeroed the particle sprite's corner c UV and the menu brazier fires drew nothing
([pcsx2-compare.md](pcsx2-compare.md) item 2).

Result on the six recordings rec_a .. rec_g4 (39 769 records, 39 169 taken by a family): **every family matches the exact engine in VF,
VI, Q, P, I, CLIP, end pc, VU data memory and GIF packets**. What differs is end-of-run state no run reads: the MAC
register (the families do not maintain it; about half the runs) and, in 271 runs of 3d0d1206 / 7ab32108, ACC (the 131
printed: all the sign of a zero in ACC.y, -0 / +0). `GOW_VU1N_REPLAY_LIVEIN=1` on rec_live (4000 consecutive gameplay runs): ACC, MAC and status are dead
at the start of all 4000 runs (overwritten before any read), so neither is observable.

The families are **on by default** in GoW II's PC build and, since gow2-sw2, on the Switch (below) (`GOW_VU1_NATIVE_RUN=0`: off, `=m`: measure only,
`GOW_VU1_NATIVE_FAMS=<mask>`: a subset; liveFamilyName order 3d0d1206, 7ab32108, 93febeec, 39f38df4, 6df5c750, misc).
Under `GOW_VU1N_RECORD` / `GOW_VU1N_REPLAY` they stay off unless `GOW_VU1_NATIVE_RUN` is given: the runs a family takes
never reach the native loop's record / replay hook.

## Families on the Switch (agent gow2-sw2, 2026-11-09; ext gow2-switch 1fa9e4c)
The first console run (switch.md) had GSWorker ~95 % busy on the title screen, 6df5c750 alone ~1.9 s per 5 s
(`[vu1nat-run] ... 6df5c750 nat 0, rec 32225 x 58.7 us`): it ran on the native blocks, not as a family.

**Why**: not a port or code-key problem (the family code is in gow2-switch and matches every 6df5c750 record) but
(1) the Switch default mask was GoW1's **0x23** (3d0d1206, 7ab32108, misc: `liveFamilies` in ps2_vu1_nat.inl; GoW1's
console bench found 6df5c750, 93febeec and 39f38df4 slower than the native blocks on the A57), and (2) an **ARM64
difference**: the gow2-vu1b exact paths (`maddExact` / `fcarExact` in ps2_vu1_native.h) compute the exact value in
`long double`, which is double on MSVC but IEEE quad on AArch64, done in software (`__multf3`, `__addtf3`,
`__extendsftf2`). In GoW II's title / menu runs those paths are hot in the blocks and the family alike, so both were
~2x GoW1's per-run cost (58.7 us vs GoW1's 28.5).

**Fixes** (ext gow2-switch, not in `gow2`):
- `vu1n::ExactReal = double` in maddExact / fcarExact: on MSVC this is the same type as before (bit-identical), on the
  Switch it gives the PC's results at hardware speed. (The exact engine, ps2_vu1_core.cpp, keeps long double: it only
  runs the rare lanes its own fast tests leave, GoW1 measured ~1 % of the console's VU1 thread for it.)
- `FastOps::maddOne` (ps2_vu1_nat_lit.inl) for MADD by vf0w (litLoop p6, skinLoop q12, skin28Loop p12): the product is
  exact, so a zero sum is an exact cancellation (the exact engine's +0, Z) unless acc != -a, the only real underflow.
  The general `tiny` test flagged every cancellation, and the colour row's w lane (acc.w = -vf29.w) cancels in two thirds
  of skin28Loop's passes, each then redone with ExactOps (counted with a per-call histogram on rec_a).
- Switch default mask **0x3F** (every family; `GOW_VU1_NATIVE_FAMS=<hex>` still overrides, `GOW_VU1_NATIVE_RUN=m`
  measures the blocks).

**Measured** with the aarch64 replay harness (`tools/vu1/harness`, below): A57 instruction-count estimate
(`a57_cost` = instructions + 128-bit NEON instructions) per warm pass of 100 records taken by one family, harness
overhead (result hashing, per-record classification) removed (`icnet.py`):

| family | records | native blocks, quad | blocks, double | family (before) | family (now) |
|---|---|---|---|---|---|
| 6df5c750 | rec_a (title) | 27.3 M | 21.6 M | 24.5 M | **15.0 M** |
| 6df5c750 | rec_g2 (gameplay) | | 21.1 M | | **15.3 M** |
| 93febeec | rec_g2 | | 6.0 M | 5.7 M | **2.8 M** |
| 39f38df4 | rec_g2 | | 10.1 M | 10.5 M | **6.7 M** |
| 7ab32108 | rec_a / rec_g2 | | 6.0 / 7.5 M | 2.0 / 2.5 M | 2.0 / 2.5 M |
| misc | rec_a / rec_g2 | | 5.6 / 6.8 M | 2.9 / 3.3 M | 2.9 / 3.3 M |
| 3d0d1206 | rec_g2 | | 4.2 M | 1.0 M | 1.0 M |

Expected on the console's title screen: 6df5c750 ~0.55x of the old blocks' cost (1.9 s -> ~1.05 s per 5 s), the
VU1 thread ~4.0 -> ~3.2 s per 5 s, GSWorker ~95 % -> ~78 % (VIF ~0.7 s unchanged). 7ab32108 (0.8 s) and misc (1.1 s)
are the next largest and already run as families; their cost did not change (no quad work in them). Not measured on
the console yet. On the PC (x86, same pad script, `GOW_VU1_NATIVE_RUN=m` vs default) the families were already
faster: 6df5c750 12.2 vs 17.7 us per run on the title screen.

**Exact**: `GOW_VU1N_REPLAY_FAMS=3f` on all eight recordings (rec_a, rec_b, rec_g1-g4, rec_live, rec_hw; ~46 000
family runs), aarch64 (qemu) and x86-64: 0 family runs differ from the exact engine (MAC excluded, dead), the aarch64
exact engine equals the recorded PC hash on every family-taken record, and the native blocks give 0 differences on
x86. On aarch64 the native blocks differ from the recorded hash in a few records per recording (rec_a 9, rec_b 1,
rec_g1 9, rec_g2 1, rec_g3 12, rec_g4 22, rec_live 0), identically with quad and double: the bisected ones end in block
0x2320 with only the end MAC / status different (U flag of one lane missing on the NEON path, `mac e8/8e8`). MAC and
status are dead at run start (rec_live), and with every family on those runs are the families' anyway; not fixed.

**Harness** (`tools/vu1/harness`, from GoW1's tools/vu1_harness; WSL root, `g++-aarch64-linux-gnu`, `qemu-user`):
`build.sh arm|x86 <name> <ext worktree> <vu1n_generado>` -> `/root/vu1h/<name>` (use a GoW II-only name: GoW1's
harnesses live in the same folder; `REBUILD=1` after a header or .inl change: only .cpp times are tracked), run as
`<name> <records> [reps]` with the replay variables. Per-family recordings: `GOW_VU1N_REPLAY_FAMS=<1 << family>
GOW_VU1N_REPLAY_FAMONLY=1 GOW_VU1N_REPLAY_FAMOUT=<out.rec>`; the A57 estimate: `icount.sh <records> <arm harness>`
(qemu log, ~1 GB per 100 records; `TOP=80`, then `icnet.py` on its output), with `GOW_VU1N_REPLAY_FAMS` +
`GOW_VU1N_REPLAY_FAMONLY=1` for the family's cost instead of the blocks'.

## Speed (PC, RelWithDebInfo, same build, `GOW_FPS_LOG`)
Gameplay with Skip Cutscenes and the fight pad script (X every 10 s from 40 s, attacks and stick moves from 120 s;
game frames per second from `[gow2-fps]`, t = 85-145 s: the combat tutorial and the first fights), one run at a time:

| | title / menus | gameplay (t 85-145 s) |
|---|---|---|
| interpreter only | ~5.5 fps | ~4 fps |
| compiled programs (`GOW_VU1_NATIVE=0`) | 20-25 fps | 12-13 fps |
| native blocks only (`GOW_VU1_NATIVE_RUN=0`) | 60 fps (vsync-capped) | 39-48 fps (fps_s_nat; 42-47 in fps_q_nat) |
| **default**: native blocks + families | 60 fps | 43-54 fps (fps_s_def; 50-54 in fps_q_fam) |

(a10e070's 48-54 for the native blocks was another pad script with less fighting and the GS code before gow2-gs's
change; same-script runs vary by ~5 fps with the fight.) Cost of the exactness tests in the native blocks alone,
measured on the VU1 work without the GS (`GOW_VU1N_REPLAY_REPS=2` on rec_g2, warm passes, 8000 runs): 28-31 ms with
`VU1N_EXACT_TINY=0` (the a10e070 fast paths, 1 record differs) against 35-37 ms now: about +20 % VU1 time, mostly
maddc's underflow test in the fast variants (they had no test at all before). The generator drops `fcar` where the
flags it feeds are dead (`prune_fcar`: -1.5 ms). Next step if this matters on the Switch: one accumulated underflow
test per block with an exact redo, as the families' FastOps passes do.

## Clip-flag timing (ps2-web-recomp lead, docs/prior-work.md)
`GOW_VU1_SELFTEST=1` runs their test 9 on the exact engine at the first VU1 run (`[vu1-selftest]`): MFIR.x vf5 | CLIP ;
NOP | CLIP ; MTIR vi4, vf5x ; FCGET vi2 must give both clips (MTIR stalls on the MFIR result), and without the MTIR
only the first. GoW II's real pattern is in the fixed code at 0x1770-0x1798 (MSUB vf19 -> CLIP, CLIP -> MTIR vi10, vf19x
-> B -> FCGET in the delay slot); the native blocks give the same CLIP/FCGET results as the exact engine on all
recorded runs. Self-test result: both clips seen (vi2 = 0x48); without the MTIR the FCGET runs at cycle 3 and sees
neither (0). The exact engine is right here.

## Green layer over gameplay
Before: a translucent green layer over the environment in gameplay (characters and HUD less or not tinted), with the
native blocks (port/fps_nat/gow_pad_test_1.png) and the exact engine (port/exact2/gow_pad_test_2.png) alike.

Lead (a), MAX/MINI semantics: `GOW_VU1_HWMINMAX=1` (gow2-vu1b, ps2_vu1_upper.cpp `g_vuHwMinMaxAll`) makes every
MAX / MINI form compare the raw words as sign-magnitude integers (PCSX2 mVU `MIN_MAX_PS`: no operand normalisation, so the
integer 0x400 survives) in all three engines: the interpreter's `execUpper`, the compiled programs (their MAX / MINI go
through `execUpper` when it is set) and the native blocks (`vu1n::vmax / vmini`; their operand views map only Inf / NaN,
denormals stay raw), and in misc's `maxSelf`. Test (same build, same pad script, combat tutorial,
port/hw_nat vs port/base_nat): **no green layer in either run**, and no visible difference between them. The layer went
away, most likely, with gow2-gs's uncommitted GS change in the same tree (`gs_hw_backend.cpp`: the shadow pass's G/A channel shuffle
drawn on texel centres was rejected as a shuffle; docs/gs.md) - a GS issue, not MAX/MINI. `GOW_VU1_HWMINMAX` stays off
(default: the exact engine's normalised compare, as before); it remains as a switch for comparisons. The three engines agree under the switch: a gameplay recording made with it (rec_hw, 6000 records, exact hashes)
replays with 0 differences on the native blocks with it, and with 14 differences without it (the runs where the
semantics change a result: the integer 0x400 cases).
A large lighter-blue flat polygon over the sky (port/base_nat/gow_pad_test_0.png) is in both runs too: not MAX/MINI.

## Tools
- `tools/vu1/vu1cmp.py` (capture comparison), `vudis.py` / `natdis.py` (from GoW1: `vudis.py --bin <img> 0 2048 > x.dis`,
  `natdis.py <img> x.dis <from-to>`), `vu1n_gen.py` and `generar_vu1.cpp` (GoW1 copies; vu1n_gen.py carries the MAX/MINI
  change, `maddc<Sub, false>` in fast variants and `fcar` for ADD/SUB/MUL flags).
- `tools/vu1/run_quiet.sh <s> <name> <exe> "<stop regex>" [ENV=...]`: a minimized runner without pad_run.sh's capture
  handling (two pad_run.sh runs at once overwrite each other's `disc/gow_pad_test_*.ppm`), stopped at a log line (e.g.
  a replay's summary). Use a private copy of the exe (another agent may rebuild out/build).
- Runtime: `GOW_VU1N_VERIFY=<runs>` + `GOW_VU1N_VERIFY_EXACT=1` (bit-exact instead of 2e-4) + `GOW_VU1N_VERIFY_BISECT=<n>`
  (bisect any mismatch, not only ADC words), `GOW_VU1N_REPLAY_BISECT`, `GOW_VU1N_BIS_VF`, `GOW_VU1_SELFTEST`,
  `GOW_VU1N_RECORD_EXACT`, `GOW_VU1N_REPLAY_FAMS` (+ `_SHOW`), `GOW_VU1N_REPLAY_LIVEIN` (consecutive recording),
  `GOW_VU1_HWMINMAX`.

## Switch VU1 speed: profile, factor-bounded fast FMACs (agent gow2-vu1sw, 2026-11-09; ext gow2-switch 2d3fef9, e372a07)
**Profile** (update 3c console run, `port/switch/logs/console2/run2_log.txt`, combat tutorial with the bot attacking, one
typical 5 s window; GSWorker `job_ms` 4850 = VU1 4190 + VIF 640, idle ~170, 32-35 fps). Every run is a family run
(`[vu1nat-run]`); the misc family split by `kind` (nrun kind = 7 + index in `nmisc::kEntries`, the log clamps >= 21):

| family / entry | runs per 5 s | us per run (console) | ms per 5 s | share |
|---|---|---|---|---|
| 39f38df4 skin_lit_st (`skinLoopT`, runLit set-up) | 57.6 k | 18.4 (GoW1: 12.0) | 1060 | 28 % |
| misc kind21 = 0f4641dd (`nwind::loop0f46`, exact per-op form) | 18.9 k | 34.4 (GoW1's kind21: 11.3) | 648 | 17 % |
| 93febeec lit_st (`litLoopT`) | 58 k | 8.8 (GoW1: 6.8) | 511 | 13 % |
| misc kind11 = b45e3bab (`colDivLoop`, kCullClip) | 34.5 k | 11.9 | 411 | 11 % |
| 3d0d1206 | 83 k | 3.0 | 251 | 7 % |
| misc part (particle program) | 3.6 k | 67 | 241 | 6 % |
| misc kind12 = 9ffe612e (`colDivLoop`) | 32 k | 6.5 | 206 | 5 % |
| 7ab32108 | 13.8 k | 7.9 | 108 | 3 % |
| misc kind8-10, 13-19 | 12 k | 5-46 | ~370 | 10 % |
| non-family: a34398dc declined at 0x7d8 / 0x1ed0 ("recompiled": native blocks), modules 3ee45362 / ad23e1a7 / 5d7679c3 ("other entries") | 1.5 k | 54-96 | ~110 | 3 % |

**Where the A57 time went** (aarch64 harness, `icount.sh` + new `icsrc.py` / `icrange.py`): the gow2-vu1b tiny test
(`FastOps::u`, per FMAC: four compares, three ORs / BICs on Q registers) was ~40 % of a skin pass's instructions and the
register pressure it adds spilled ~40 loads / stores per pass; `loop0f46` still ran in the exact per-operation form
(operand normalisation + `maddc` with both tests per FMAC; GoW1 never converted it: rare there); secondMatrix's MSUB of
equal rows (an unchanged matrix: difference +0) failed the tiny test in every skin run and went to `maddExact`.

**FastOpsF** (ps2_vu1_nat_lit.inl, `nlit::x`): FastOps without the per-FMAC underflow test. Exactness argument: with every
non-zero FMAC factor at least 2^-32 in magnitude (operands normalised, FTZ + DAZ), a product of non-zero factors is at
least 2^-64, so FTZ never flushes it, and a non-zero exact sum acc + a * b (acc a float, the product a multiple of about
2^-110) is at least ~2^-110 > FLT_MIN: a sum that ends zero or denormal is an exact zero (x + -x = +0 in both engines).
The exact engine's underflow / "below FLT_MIN" corrections then never apply, and the FTZ two-step value is its value bit
for bit (`normalizeFmacExactResult` keeps it); the overflow tracking (`hot`) is unchanged. Only the MAC flags of an
inexact cancellation can differ (fast Z, exact: sign only), so FastOpsF is used where no MAC flag is produced (the vertex
loops) or, in a set-up group whose last FMAC's flags `macLast` keeps, with that one FMAC tiny-tested (`maddT` / `msubT`).
How the bound is established per loop: loop-invariant rows checked once (`bigOrZero`), ITOF results are zero or >= 2^-15,
pass results that are factors (in the same pass or the next) go through `fac()` where produced, and MAX / MIN / blends
return one of their operands. The first pass of a call reads entry registers: it takes FastOpsF only when they pass
`bigOrZero` too (skin runs: f1's x / z lanes hold small stale values, so their first pass keeps FastOps), as does every
pass after one that was redone or ran in the FastOps form unless its cross-pass factors are bounded (`trackedIn`).
Used in: `skinLoopT` (39f38df4), `litLoopT` (93febeec), `skin28LoopT` (6df5c750), `colDivLoop` (kind 11 / 12),
`loop0f46` (now in the fast form: loads and integer work first, the pass, an exact redo, then its three stores; the pass
lambda forced inline with `VU1N_LAMBDA_INLINE`: GCC left both instantiations out of line), runLit's `lightRows3` /
`scaleRows4`, and `secondMatrix` (its I is -2^-9: both products exact when the rows' non-zero lanes are >= 2^-90, so the
group's values and MAC flags are the exact engine's without any tiny test). `unlit11Loop` was tried and reverted: its
factor is a raw load (a `fac()` per pass) and the loop got slower (+10 %).

**Measured** (A57 estimate `a57_cost` per warm pass of 100 records taken by one family / kind, net = minus the harness's
own memcmp / classification; per-family recordings from rec_g2 / rec_g3 / rec_g4 with `GOW_VU1N_REPLAY_FAMOUT` and the new
`GOW_VU1N_REPLAY_FAMKIND`):

| family / kind | before (net M) | after (net M) | change | loop alone |
|---|---|---|---|---|
| 39f38df4 | 7.50 | 5.76 | -23 % | skinLoopT 4.69 -> 3.62, maddExact 0.49 -> 0, secondMatrix 0.47 -> 0.32 |
| kind 28 = 0f4641dd (console kind21) | 11.45 | 7.89 | -31 % | loop0f46 7.16 + maddExact 0.76 -> 4.63 |
| 93febeec | 2.62 | 2.12 | -19 % | litLoopT 2.08 -> 1.57 |
| kind 11 = b45e3bab | 4.37 | 3.73 | -15 % | colDivLoop 2.60 -> 1.97 (kCullClip 1.25 unchanged) |
| 6df5c750 (rec_a / g2 / g4 records) | 16.4 | ~15.3 | ~-7 % | skin28LoopT 5.69 -> 4.91 |

Expected on the console (the run2 window's mix, us per run scaled by these factors): VU1 native time ~3840 -> ~3190 ms
per 5 s at the same frame rate (39f38df4 1060 -> ~815, kind21 648 -> ~450, 93febeec 511 -> ~415, kind11 + 12 617 ->
~525); GSWorker job ~4850 -> ~4200 ms, i.e. ~84 % busy at today's 33 fps or saturated at ~38 fps. Not 50: that needs
VU1 at ~2.4 s per 5 s (see the handoff in status.md for the next levers). Not measured on the console yet.

**Exact**: `GOW_VU1N_REPLAY_FAMS=3f` on all eight recordings (rec_a, rec_b, rec_g1-g4, rec_live, rec_hw; ~46 000 family
runs) with the x86-64 harness and the aarch64 harness (qemu): 0 family runs differ from the exact engine (MAC excluded,
as before), the exact engine equals the recorded hash on every family-taken record, the native blocks give 0 differences.

**Zero-emulation check**: `GOW_VU1N_REPLAY_NONFAM=1` (non-family records run on the native blocks as in the game) with
`GOW_VU1N_DIAG=1` prints the native loop's block misses (pairs the exact engine steps): **0 in rec_g1-g4, rec_b,
rec_live**: every gameplay VU1 run is either a family or native blocks from start to end. rec_a (title -> movie) had
117, all in the movie program d501c4d9: its MSCAL entry 0x400 (and 0x408 / 0x410 after it) was no block head, 3 pairs
stepped per run. A global head at 0x400 would split ~400 blocks / traces of the main program 405870c1 (0x400 lies inside
one of its blocks), so `tools/vu1/vu1n_gen.py` now takes heads-file lines `<pc> <fixed-code prefix>` that apply only to
images whose fixed code (FNV-1a of 0x0000-0x2828, as vu1cmp.py prints it) starts with the prefix; `port/vu1n_heads.txt`
has `400 d501c4d9`. Result: 1641 distinct blocks (+1), traces unchanged, **0 misses in rec_a too**; native blocks alone
0 differences on x86 (rec_hw: its 14 HWMINMAX runs, as before) and on aarch64 the documented 9 / 1 dead-MAC records of
rec_a / rec_g2 (block 0x2320), unchanged. The Switch snapshot `/root/g2sw/inputs/vu1pregen/vu1n_generado` was
regenerated with it (old copy `/root/g2sw/vu1n_generado_before_vu1sw`; regenerating with the old heads reproduces the
old snapshot exactly, CRLF aside). The Switch build also gets `[vu1nat-run] ... interp steps N exact runs M` (steps of the exact engine inside the
native loop, runs of the compiled / interpreted fallback `runExact`, per window): both must be 0 in gameplay. The
compiled programs (`vu1_generado`) are still linked (PS2X_VU1_ORACLE=ON) as the fallback the counters watch.

**Tools added**: `tools/vu1/harness/sync_build.sh <x86 name|-> <arm name|-> [gen dir]` (rsync of the gow2-switch worktree
to /root/g2vu, rebuild), `icfam.sh <fam mask> <records> <harness> [tag]` (A57 cost of one family, parallel-safe copies),
`icsrc.py <harness built with EXTRA=-g> <function suffix>` (per source line, inline chain folded, `DEPTH=2` for callers),
`icrange.py <harness> <hex address>` (one clone of a function), and GoW1's `icann.py`, `icfun.py`, `hottb.py`,
`dumpdiff.py`. Replay: `[vu1n-replay-kind]` lines (famonly warm time per nrun kind), `GOW_VU1N_REPLAY_FAMKIND=<k>`,
`GOW_VU1N_REPLAY_NONFAM=1`, the miss summary with `GOW_VU1N_DIAG`.

## Switch fights: the ad23e1a7 entry, DEST-masked FMAC tests, kCullClip deferral (agent gow2-fps, 2026-11-09; ext gow2-switch c74f51b)
**Where a fight's VU1 thread goes** (update 5 console run 3, combat tutorial, windows t 95-140 s, ~28-34 fps; GSWorker
`job_ms` 4850-4900 per 5 s = 98 %): 6df5c750 700-1090 ms (39.7 us per run), misc 1120-1400 (kind11 450-500 = b45e3bab,
part 90-230, 0f4641dd 110-220, kind18 65-100), **"other entries" 580-870 ms** (non-family runs on the native blocks,
~68 us per run), VIF 490-630, 39f38df4 350-580, 93febeec 280-360, 3d0d1206 150-220, 7ab32108 ~100. The "other entries"
are three entries of one GoW II module (census lines in run3): **ad23e1a7** ~93 % of those runs, 5d7679c3 ~5 %,
3ee45362 ~2.5 %.

**ad23e1a7** (entry 0x108 of its module slot, 232 bytes, prime count 1; FNV 0xad23e1a767b805c6) is the entry right after
0f4641dd's in the same module, and its loop (entry + 0x18, 24 pairs, FNV of 208 bytes 0x4557223e9ffb7051) is 0f4641dd's
loop without the perspective divide: p9's DIV, p16's MULQ and p20's FTOI4 removed, p9's lower `move.xyz vf4, vf3` (XYZ
stored as floats), `loi 0x437f8000` (255.5); exit jr vi14, delay `iaddiu vi1, vi0, 1019`. `nwind::loopAd23`
(ps2_vu1_nat_wind.inl) is loop0f46's fast form with those pairs removed (same factors, tracked results, exact redo);
nmisc entry index 27 (log `kind34`), loop kind 31. 5d7679c3 / 3ee45362 (no-divide / divide variants of another loop with
vf9 / vf10 / vf30 / vf31) still run on the native blocks (~7 % of the former "other entries").

**maddcM** (ps2_vu1_native.h): `maddc` tested all four lanes for an underflow / overflow and sent the whole FMAC to
`maddExact` when any lane failed, also lanes the FMAC does not write (stale ACC.w, the integer in vf1.w of the strip
clip test): `maddcM<Sub, DEST>` tests only the DEST lanes (a lane outside DEST is blended away and has no MAC flags), so it
is exact by construction. Used in `Op::fma` (every Op-form FMAC of runLit's set-up and the fixed-code loops),
`strip1728`, the particle program's `madd<M>` / `msub<M>`, nrun's `fmadd<M>` and noDivLoop, and kCullClip's exact
branches. (sse2neon's `_mm_blend_ps` is a macro: a `maddcM<a, b>(...)` argument needs its own parentheses.)

**kCullClip deferred range checks**: GoW1's sw-dips17 patch (GoW1 port/switch/tools_dips17/kcullclip_defer.patch,
harness-checked there by sw-kcc, never shipped), applied unchanged (gow2-switch's ps2_vu1_hle.inl was byte-identical to
the patch's base, md5 ca2b3cd7).

**Measured** (aarch64 harness, `a57_cost` net per warm pass, 100 records): ad23e1a7 records (from rec_g4 / rec_g3,
`GOW_VU1N_REPLAY_NFOUT`): native blocks 20.3 M -> family 12.5 M (-38 %) -> family + maddcM 10.9 M (-46 %; maddExact
1.46 M -> 0). Per family, 100 records each (`GOW_VU1N_REPLAY_FAMOUT`, rec_g4; 7ab32108 from rec_a), before = harness
gw2sa (e372a07), after = g2fa (c74f51b), net M:

| family / kind | before | after | change |
|---|---|---|---|
| 39f38df4 | 7.56 | 5.81 | -23 % |
| 6df5c750 | 14.80 | 12.00 | -19 % |
| 93febeec | 2.66 | 2.15 | -19 % |
| kind 12 = 9ffe612e | 2.14 | 1.76 | -18 % |
| kind 11 = b45e3bab (kCullClip) | 3.57 | 3.07 | -14 % |
| 7ab32108 | 2.02 | 1.98 | -2 % |
| 3d0d1206 / particles | 0.90 / 17.10 | 0.91 / 17.25 | 0 |
| ad23e1a7 (blocks -> family) | 20.3 | 10.9 | -46 % |

Most of it is maddcM (runLit's set-up and strip1728 run in every lit / skin / colDiv run). Applied to update 5's
combat-tutorial windows (console run 3, us per run scaled): VU1 thread ~4.9 s -> ~4.1-4.4 s per 5 s at the same frame
count, i.e. fights ~36-42 fps instead of 31-38 if the VU1 thread stays the limit (not 50: see status.md).

**Exact**: x86-64 and aarch64 (qemu) harnesses, all eight recordings: `GOW_VU1N_REPLAY_FAMS=3f GOW_VU1N_REPLAY_NONFAM=1`
0 differ in every family (MAC excluded, as before) and 0 non-family differences; misc now takes 3025 (was 2664) records
of rec_g4 and 1595 (1508) of rec_g3. Native blocks alone: x86 0 differences (rec_hw: its 14 HWMINMAX runs), aarch64 the
documented dead-MAC records (rec_a 9, rec_b 1, rec_g1 9, rec_g2 1, rec_g3 12, rec_g4 22, rec_hw 21), identical to
the e372a07 harness.

**Replay tools**: `GOW_VU1N_REPLAY_NFOUT=<file>` writes the records no family takes, `GOW_VU1N_REPLAY_NFHASH=<hex>`
only those of one classifier entry hash (as `[vu1nat-census]` prints it); `[vu1n-replay-nf]` counts them per entry hash /
start pc / slot. Python note: the runtime's FNV seed is 1469598103934665603 (not the standard 14695981039346656037).
`[vu1nat-run] ... misc by entry` now lists every nmisc kind (LiveStats::kMiscSub 40; before, kinds >= 21 were summed
into `kind21`, which on GoW II was 0f4641dd = kind28 plus the rest).

## Where the fight's VU1 thread goes (agent gow2-fine, 2026-11-09; ext gow2-switch 508b738..)
Question: fps1 cut the console's per-run cost of 6df5c750 (40 -> 33 us) and of the "other entries" (~700 -> ~50 ms per
5 s), yet `[gsw-split]` stayed at vu ~4.1 s + VIF ~0.7 s per 5 s and fights at ~34 fps.

**Why the totals cannot move**: the GS worker is saturated (96-98 % busy), so its time per 5 s is always ~5 s minus idle.
A saving shows up as more frames, and frames depend on how much the scene draws: fight windows have 1550-2500 VU1 runs
per frame, depending on how many enemies and particles are on screen (update 5's run 3 had 1800-1950, the fps1 runs had
2000-2400). Compare ms per frame or us per run in the same scene, not ms per 5 s.

**Where the per-run savings went**: on the console only 6df5c750 (-17 %) and ad23e1a7 (blocks -> family) got faster. 39f38df4
(15.5 -> 15.2 us), 93febeec (7.06 -> 6.99), 7ab32108 (6.2 -> 6.3) did not change, and kind 11 / 12 got slightly slower (9.5 -> 10.2, 5.7 -> 6.2),
although the aarch64 harness estimate (`a57_cost`) said -14..-23 % (maddcM). The estimate counts instructions. maddcM
removed compares and ORs that run in parallel with the critical path. The set-up code it touched (runLit's Op form) is
bound by latency through VU1State: each op loads a register from memory, computes and stores it back. So **a57_cost
does not predict console gains for that code: measure levers on the console (PC sampling) before relying on them.**

**Measured on the console** (sky5 + GOW_PC_SAMPLE=1000, combat tutorial; fine1/2 with GOW_GSW_FINE=1, no sampler; logs
`port/switch/logs/fine1/`, not in git):
- No hidden sink. Core 2's idle time (svcGetInfo IdleTickCount) is 170-240 ms per 5 s, which is the worker's own
  idle wait (~140-190 ms) plus ~35 ms. The worker's busy wall time (~4.85 s) plus core idle equals the window, so no
  other thread preempts it. Mutexes: 0.9 % (`svcArbitrateLock` in gs_stage flushStaged). Stage-full waits: 0. PATH3
  and the job tail: ~0. Every job is one chain stream (~2 per frame). The counters are right: per-family sums =
  vu_ms minus ~6 %, which is tryRun's classification plus the code outside tryRun.
- Per native run (~360 k runs per 5 s, [vu1nat-fine]): pre 0.32 us (classification), state 0.15 (backup + FP mode), **body
  10.4** (runNative), post 0.29 (packet walk + stage commit). Outside tryRun (VU1Interpreter::run, the MSCAL lambdas):
  ~0.5 us. Overhead is ~10 % of the worker in total. The body is ~72 %.
- GSWorker PC profile (fight windows, 211 k samples; `tools/switch/pcprof_inline.py` folds inline chains to the .inl line):
  runLit set-up 12.5 % (spread thin: the Op form's `Vu::V` / `W` register loads and stores ~2.4 %, FastOps `mag` 1.1 %), skinLoopT 7.0,
  kCullClip 6.5, colDivLoop 5.9, litLoopT 6.2, idle 6.0, memmove 5.0 (kick 1.4, stage push of PATH3 1.0, runLit 1.2,
  tryRun's backup 0.5), npart 4.1, processVIF1Data 3.9 + unpackFast / unpackLinear ~7, skin28LoopT 3.7, nrun::kick 2.7,
  kUnlitSt 2.4, strip1728 2.3, the wind loops (windLoop, loop0f46, loopAd23, loop2250) ~9, tryRun 2.0, maddExact 0.9,
  classifyRun (census of declined / unknown runs) 0.6.
- EE (GameThread) profile: 20 % in one guest spin (sub_00186E08) and 15 % waiting in EeScheduler: the EE is not the limit.

**No single fix**: the time is the native bodies themselves. The levers, by size: (1) runLit's set-up in register form
instead of the Op form through VU1State (12.5 % plus strip1728 / loop2250); (2) a VIF pre-decoder on core 3 (~11 %); (3) per-run
overhead (~10 %: classification, backup, packet walk, run() wrapper); (4) kCullClip / colDiv (12 %). Measure each on the
console. The harness estimate is not enough.

**GOW_GSW_FINE=1** (env.txt, off by default; ext gow2-switch 508b738, f1f029a, 438998f): every 5 s
`[gsw-fine] wall_ms cpu_ms core_idle_ms other_ms | jobs chain_ms (items) vif_ms (items) path3_ms (items) tail_ms loop_ms
idle_ms` from the worker. While it is on, `[gsw-idle]` reads ~0 because the fine wait takes the idle time first.
`[vu1nat-fine] runs pre_ms state_ms body_ms post_ms | us/run ...` comes from the VU1 stats. `cpu_ms` (ThreadTickCount)
reads -1 on the console: the kernel refused both the pseudo handle and `threadGetCurHandle()`. core_idle_ms
(IdleTickCount of the worker's own core) works. Cost: fights 34.4 / 34.0 fps with it on, against 34.3-34.7 without.

## Fight levers: runLit set-up, VIF1 pre-decoder, per-run overhead (agent gow2-lev, 2026-11-09): none kept
Console runs (handheld, max clocks, `GOW_GSW_FINE=1`, combat tutorial with the bot attacking; [switch.md](switch.md)
"Fight-lever console runs"). Fight fps depends on the scene (1775-2100 VU1 runs per frame in these runs, 34-38 fps
for the same build), so the runs are compared by worker ms per frame and us per run (`tools/switch/fightsum.py`).

| run | build, env | fights fps | runs / frame | worker ms / frame (VU1 + VIF) | VIF us / run |
|---|---|---|---|---|---|
| r1 | update_fine2 | 37.7 | 1851 | 25.6 (21.8 + 3.8) | 2.06 |
| r2 | fine2, `GOW_VIF_PREFETCH=2048` | 34.3 | 1932 | 28.2 (24.2 + 4.0) | 2.09 |
| r3 | fine2, `GOW_VIF_PREFETCH=0` | 33.0 | 2096 | 29.4 (24.6 + 4.8) | 2.29 |
| r5 | update_pd1, `GOW_VIF_PREDEC=1` | 31.5 | 1775 | 30.9 (20.9 + **9.95**) | **5.61** |
| r6 | update_pd1, pre-decoder off | 32.1 | 2074 | 30.3 (26.1 + 4.2) | 2.00 |

**Lever 1, runLit's set-up in register form: not changed.** Line and instruction profile of the console samples (sky5
run 1, `port/switch/logs/fine1/run1_pcs_GSWorker.txt`, ELF `/root/elf_g2sky5.elf`): runLit is 12 % of the worker,
spread over 36 KB of code, no source line above 1.2 % (`Vu::W` 1.2, FastOps `mag` 1.1, `Vu::V` 0.9). The FMAC groups
(secondMatrix, lightRows3, scaleRows4, strip1728) are already NEON-local forms (nat-vu1s, sw-dips12). By runLit's own
source line: cases 0x0760-0x1030 (those groups' FMAC chains) ~4 % of the worker, the sphere-test set-up ~2 %, the pc
switch ~0.5 %. By instruction: q loads from VU1State / VU memory 16 % of runLit's samples, q spills and fills on the
stack ~14 % (register pressure in one 36 KB function), the rest ALU latency (ERLENG's fsqrt + fdiv, vector-to-GPR
flag tests). A register form of the remaining Op-form glue means rewriting runLit and every hook that takes `Op&`
(nmisc, nclip, nwind) for an estimated <= 3 % of the worker, below the run-to-run spread of fight fps: not attempted.

**Lever 2, VIF1 pre-decoder on core 3: built, exact, slower; reverted.** Ext `gow2-switch` e9a77dd (reverted by
7372dc0; the code is there for reference). `GOW_VIF_PREDEC=1`: a "VifDec" thread (core 3, priority as the chain
copier) parsed each streamed chain as the EE published it, kept the registers that sizes and destinations depend on
(CYCLE, MODE, ROW, BASE, OFST, TOPS, DBF) and wrote an 8 MB record ring: DATA = a fast-path UNPACK expanded with the
same `unpackLinear` code plus its destination (CL / WL pattern, V3 as X Y Z only), RAW = every other command as bytes
(the worker ran `processVIF1Data` on them: MSCAL, MPG, DIRECT, masked unpacks), END. A RAW unpack that changes ROW
from VU memory would have been a sync point (0 in the fights). Exactness: `GOW_VIF_PREDEC_CHECK=1` ran every DATA
record through the original code on the worker too and compared all 16 KB of VU memory and the VIF registers:
**15.4 M records, 0 differences** (r4). Speed (r5): the worker's VIF time went from 2.0 to 5.6 us per run. Why: the
decoded data is large, 1.6-1.7 M UNPACKs and 61 M qwords per 5 s (~3.5 KB per VU1 run, ~6 MB per frame), and it is
written on core 3 and read on core 2; the original reads about a third of those bytes (the 8 / 16-bit formats
expand 2-4x) and expands them in registers. The decoder itself was busy only ~0.95 s per 5 s and the worker never
waited for it (wait 5-9 ms per 5 s). Same lesson as GoW1's `PS2X_VU1_ASYNC` (GoW1 docs/performance.md, sw-dips4): what
the worker reads must not be produced on another core in a larger form. A variant that ships the compressed payload
would leave the worker the same cross-core reads and the same unpacking and save only the command parse
(`processVIF1Data` itself is 3.8 % of the worker, its own source misses included): not built.
VIF prefetch distance (`GOW_VIF_PREFETCH`): the default 512 is right (0: +11 % VIF time; 2048: no change). The hot
unpack in fights is `unpackLoop` (CL > WL), 4.4 % of the worker, its samples on the store after the source load.

**Lever 3, per-run overhead: not changed.** The per-run code in the profile: `VU1NatAccess::tryRun` 1.9 %,
`VU1Interpreter::run` 1.05, the MSCAL lambdas 0.9, codeChanged 0.27, runNativeBody 0.26, execute 0.18 (~4.5 % in
pieces of <= 2 %; sw-dips4 / dips6 already cut the backup copy, FPCR writes, timer and TLS lookups).
`[vu1nat-fine]` per run, every run of this session: pre 0.31-0.33 us, state 0.14-0.16, post 0.27-0.30. No change
found that would be measurable against the spread of the fight runs.

**Where the fight's time is** (r1, worker ms per frame 25.6): native bodies ~19 ms (10.3 us x 1851 runs), VIF ~3.8, per-run code ~2.8.
fps grows only by cutting the bodies (kCullClip + colDiv ~12 %, the skin / lit loops ~17 %, wind ~9 %, particles 4 %)
or the number of runs per frame.

## Fight bodies: kCullClip path A, colDivLoop chunk checks, in-run A/B (agent gow2-body, 2026-11-09; ext gow2-switch f6e8b95, 65e15a3, 9fd06aa)
**Method**: us per run differs between console runs by more than the changes (same build: kind12 5.26-6.57 us in
r1 / a1 / c1, because the scene sets the vertices per run). `GOW_BODY_AB=1` (env.txt) flips `vu1hle::g_ab` every
`[vu1nat-run]` window (a `[body-ab] ab=<value>` line follows each) so one run compares old (0) and new (1) forms in the
same scenes; `tools/switch/absum.py <log>` sums us per run per family / kind for both. Without the variable `g_ab` stays
true (the new forms). Unchanged families are the control (within +-0.6 %).

**Changes** (both exact: replay x86 + aarch64, all eight recordings, `FAMS=3f NONFAM=1`, 0 differ; colDivLoop also with
`-DVU1N_FORCE_REDO`, every chunk undone and redone: 0 differ; console: interp steps 0, exact runs 0 in all 76 windows):
- kCullClip path A: 0d78's FMAC (acc + r26 * f31z) in the fast form under `pathOk`, as path B already does with the same
  operands; its MAC flags never reach the ring. Its maddcM test (umaxv -> fmov -> cbnz) held ~13 % of kCullClip's
  console samples.
- colDivLoop: passes after the first in chunks of up to 32 in one FastOpsF (`hot` accumulated, one ok() per chunk), the
  chunk's stores logged (qword, old value); a failed chunk is undone newest first and rerun in the per-pass form. The
  per-pass ok() held ~26 % of colDivLoop's samples.

**Console** (update_body3, combat tutorial, 300 s fight, `port/switch/logs/body1/ab1/`; 30 ab0 / 29 ab1 windows):
kind11 (b45e3bab: kCullClip + colDivLoop) 13.74 -> 11.14 us per run (-19 %), kind12 (9ffe612e: colDivLoop) 9.83 -> 7.60
(-23 %); controls 39f38df4 -0.2 %, 93febeec +0.5, 6df5c750 0, 3d0d1206 +0.6. All native runs 11.57 -> 11.33 us (-2 %).
(Separate runs a1 / b1 / c1 could not show this: scene noise.)

**Next** (same method): the per-pass ok() deferral in skinLoopT / skin28LoopT / litLoopT / the wind loops (the same
FastOpsF pattern; the profile shows their checks less concentrated, so measure with `GOW_BODY_AB`), then particles.

## Fight bodies 2: chunk checks in the lit / skin / wind loops (agents gow2-perf5 / perf6, 2026-11-11; ext gow2-switch 574f16e, 8318f0e, 5a982d6)
**Change**: colDivLoop's deferred check (gow2-body) in `skinLoopT` (39f38df4), `litLoopT` (93febeec), `windLoop`,
`nwind::loop0f46` (kind28) and `nwind::loopAd23`: passes after the first run in chunks of up to 32 in one FastOpsF,
the chunk's stores logged in an `UndoLog` (qword, old value), one ok() per chunk; a failed chunk is undone newest
first and rerun in the per-pass form. Each behind `vu1hle::g_ab` (the old per-pass form when false; `GOW_BODY_AB=1`).
**Inlining matters**: in 574f16e GCC moved the `pass` lambdas of the three lit / skin loops and the `step` lambdas of
loop0f46 / loopAd23 out of line (now instantiated twice), a call per pass in both forms: the first A/B (`perf5/ab1`)
had the old form ~30 % slower than in body3 (39f38df4 20.45 us vs 15.5) and overstated the gain (-25 % / -39 %).
8318f0e marks them `VU1N_LAMBDA_INLINE`; the ELF then has the same out-of-line lambdas as body3 (check:
`nm -C <elf> | grep 'vu1nat::.*lambda'`).
**Exact**: replay x86-64 and aarch64 (qemu), all eight recordings, `GOW_VU1N_REPLAY_FAMS=3f GOW_VU1N_REPLAY_NONFAM=1`,
also built with `-DVU1N_FORCE_REDO` (every chunk undone and redone): 0 differ in all 32 runs. Console: interp steps 0,
exact runs 0 in every window.
**Console A/B** (update_perf6, `port/switch/logs/perf5/ab2/`, 31 ab0 / 29 ab1 fight windows; controls 3d0d1206
+1.0 %, 7ab32108 +0.5 %):

| family / kind | old us/run | new us/run | |
|---|---|---|---|
| 39f38df4 (skinLoopT) | 15.88 | 14.42 | -9.2 % (kept) |
| 93febeec (litLoopT) | 7.67 | 6.09 | -20.6 % (kept) |
| kind28 (loop0f46) | 20.21 | 18.54 | -8.3 % (kept) |
| other misc kinds 8 / 9 / 13 / 14 / 18 | | | -6 to -14 % (kept) |
| 6df5c750 (skin28LoopT) | 33.79 | 34.50 | +2.1 %: reverted (5a982d6) |
| all native runs | 11.48 | 10.90 | -5.1 % |

loopAd23 (kind34) did not run in the fight windows. kind11 / kind12 (body3's kCullClip / colDivLoop) as before
(-20 %, -22 %).
**Fight fps** (update_perf7 = 5a982d6, no A/B, `perf5/fps7/`, 300 s combat tutorial, 60 fight windows): 32.4 fps avg
(27.4-39.8 per window); VU 11.43 us/run (body3 runs 12.1-12.5), but runs per frame vary with the scene (2040-2229), so
the frame rate barely moves: the GSWorker is still saturated (job 4.86 s per 5 s).
**What 50 fps needs** (ms per frame in the fight windows of fps7): GSWorker 30.2 (VU 25.5 + VIF 4.5), EE thread 23.6,
GS deko3d thread 20.3. 50 fps = 20 ms each: the worker -34 % (with ~2200 runs per frame: VU + VIF from 13.5 to
~9.0 us per run, while the native body is already 10.0 of the 11.4 us), the EE -15 %, GS ~0. Further per-loop trims
give a few % each; the worker gap needs VU1 runs on a second core (split one frame's MSCAL runs over two workers;
core 3 is free in fights) or fewer runs per frame, plus EE time cut by ~4 ms per frame.

## Two VU1 workers: splitting a frame's runs over two cores (agent gow2-vu1par, 2026-11-11; ext gow2-switch f8f2e76): not viable, not built
Idea: both workers decode the whole VIF1 stream into their own VU memory (only reads of the packed chain cross cores),
each executes only its own MSCAL runs (groups of n consecutive runs alternating between core 2 and core 3), GIF output
merged in the original order. Exact only if a run never reads registers or VU memory that a run of the other worker
wrote. Measured with the replay harness before writing any runtime code: **runs depend on earlier runs' VU memory
writes at every distance, so no partition keeps them independent.**

**Recording**: PC build (`port/bin_vu1/sw2`), Skip Cutscenes + the fight pad script, `GOW_VIF1_REC=port/vu1rec/vif_f1.vifr
GOW_VIF1_REC_AT=150 GOW_VIF1_REC_N=6000`: 6000 consecutive runs of the combat tutorial with the VIF1 stream between
them. `tools/vu1/vifr2rec.py` turns it into a replay recording plus, per run, the bitmap of the data bytes the VIF
wrote since the previous run (parsed from the stream with the interpreter's quirks: V1 broadcasts, V2 writes XYXY, V3
keeps W, fill cycles write ROW). Check: TOPS / DBF of the parse = the recorded registers at every run, and 0 changed
bytes outside the bitmaps. All runs are GoW1's triple-buffered main program (entries 0x00 / 0x18 / 0x30: 2569 / 1903
/ 1528 runs), ~220 qwords unpacked per run, every run but one gets new input.

**Simulation** (`GOW_VU1N_REPLAY_PAR=<n,...>` in the replay, `tools/vu1/harness/parsim.sh`; two simulated workers, every
VIF write applied to both, a failed run resynced to the serial result so failures do not cascade). A run "fails" when
its GIF packets differ from the serial run's:

| what the worker's run starts from | n = 1 | n = 8 | n = 128 |
|---|---|---|---|
| its own registers, serial memory (`_MIX=2`) | 2 / 6000 | 4 | 0 |
| serial registers, its own memory (`_MIX=1`) | 870 / 6000 | 451 | 40 of 47 group starts |

- **Registers carry nothing** across runs (the 2 failures are back-to-back runs of entry 0x18).
- **Memory carries a lot**: with only the VIF's writes (every byte = its last VIF write, `_VIFIMG=1`) 585 of 6000 runs
  are right, so 90 % of runs read bytes that some earlier run wrote. By distance (`_DIST=1`: serial memory with only
  run k-d's own changes undone), runs that need run k-d: d1 288, d2 292, **d3 914** (the same input buffer), d4 195,
  d5 150, d6 471, d7 138, d8 147; 2377 of 6000 need at least one of the last 8 runs.
- Where: per triple-buffer slot (qw 0 / 341 / 683) the areas around +244..+271 and +320..+340, and qw 912-943
  (928 / 929 are the program's VI save words); with those ~150 qwords taken serial 4835 of 6000 runs are right
  (`_PERSIST=240-272,320-341,576-592,656-682,912-944`), the other 1165 read run-written bytes elsewhere in the buffers
  (the ~120 qwords per slot that the run's UNPACKs leave alone).

**Why no design is kept**: a dependency on k-1, k-2 and k-3 alike means no grouping (alternating groups of any size,
one buffer slot per worker) avoids reads of the other worker's writes. An exact version would have to either move
each run's written VU memory to the other core before the next run that may read it (per-run cross-core traffic of
kilobytes, which is what made the VIF1 pre-decoder and GoW1's `PS2X_VU1_ASYNC` slower: "Fight levers"), or track
every VU memory read in every native family and generated block to validate a speculative run (a rewrite of all
families with per-access cost on the A57, for a speculation that fails at 7-15 % of the runs). Not built, no console run.
The replay mode stays in `ps2_vu1_native.inl` (replay only; nothing changes in a normal run).
Other uses of core 3 in fights: the IOP thread (`GOW_IOP_THREAD=1 GOW_CORE_IopRun=3`, ~3.5 ms per frame off core 1:
gow2-ee); the VU1 worker itself can only get faster by cutting the bodies or the number of runs per frame.

Re-check 2026-11-16 (gow2-par1, [threads.md](threads.md)): with GameThread half idle the shared-memory helper stays at -3.5 .. -14 % (M 1.3 .. 1.0, parsim at half a core); whole objects per executor (owner by header buffer, `GOW_VU1N_REPLAY_PAR_BY=hdr`) cut the failing runs from 870 to 148 of 6000, but those read in-place slot data of the other executor at object boundaries, and forwarding it serializes the objects. Still not built.

## VU1 vertex work on the GPU (agent gow2-gpu, 2026-11-11): feasibility only
See [gpu-vu1.md](history/gpu-vu1.md): per-family data flow, `GOW_VU1N_REPLAY_PAR_KICKPOISON` (12 of 6000 fight runs read
earlier kicked vertex data), console GPU time, expected worker savings (~9.4 ms per frame if all lit / skin / clip /
wind loops move), and the staged plan.

## Native VU1 (agent gow2-nat, 2026-11-11; ext gow2-switch cb358fe)
User order: everything except the EE game code native, no emulation in the shipped path (interpreters and models only
as oracles behind flags). For VU1 that leaves three things: (1) programs still on the generated native blocks
(vu1n, a static recompilation of the microcode), (2) the emulated VU state the families work on (VU1State registers,
16 KB VU data memory, MAC / clip flags), (3) the word-by-word VIF1 decoder that stages every packet into that memory
(`processVIF1Data`, ps2_vif1_interpreter.cpp).

**(1) done for fights: 3ee45362 / 5d7679c3 as families.** The two entries of one GoW II module (slot 4 of the fight
images; 27 captured images hold it, at 0x3568 / 0x3688 in vu1_056ebf22b2b96f16.bin) were the last fight entries on the
blocks ("other entries" besides ad23e1a7). nmisc entries 27 / 28 (nrun kinds 34 / 35, prime count 1), loop kinds 32 /
33 by the loop hashes 0x60ce74536da81683 (248 bytes) / 0xa9e642bc9e7fb616 (232), `nwind::loop3ee4<Div>`
(ps2_vu1_nat_wind.inl). The loop: two position matrices blended by w (vf20-23 and vf12-15, the second matrix's product
carried into the next pass's first pair), the normal through vf24-26 and vf16-18 with `max vf11`, colour = min(vf31 +
vf10 * light, I), light = vf29 + n.z + vf9 * n.w + vf27 * n.x + vf28 * n.y, vf10 = itof0 of the previous pass's
RGBA, light.w = vf30.w. Div (3ee45362): XYZW rows, DIV / MULQ / FTOI4.xyz, I = 255 + 2^23; no Div (5d7679c3): the
position rows in XYZ only (ACC.w and vf2.w carry over), XYZ stored as floats, I = 255.5, exit delay vi1 = 1019. Form:
FastOps pass with an ExactOps redo, loads before / stores after the pass (no chunking: not tuned).
Exact (`tools/vu1/harness/natcheck.sh`, x86, all nine recordings incl. par_f1): every family 0 differ; the new kinds
taken by records: kind 34 (3ee45362) 33 records (rec_g2 / g3 / g4 / live / hw), kind 35 (5d7679c3) 40 records (par_f1,
rec_g3, rec_g4) (`natkind.sh <harness> <kind>`), x86 and aarch64 (qemu) 0 differ on those 73.
Console (switch.md "Native VU1 console run"): "other entries" 0 in every fight window, 3ee45362 14.9 us and
5d7679c3 33.9 us per run (the blocks ~55 us), no crash, the fight renders as before; on x86 (replay, the 73 records)
3.9 us per run against the blocks' 7.2.
(`tools/vu1/synth_entry.py` makes synthetic records with a module's other variant copied over an entry; not needed in
the end, both variants occur in the recordings.)

**What still ran on the generated blocks after this step** (replay `GOW_VU1N_REPLAY_NFOUT`, all recordings; both
programs are hand-written since gow2-nat2, next section):
- fixed code **a34398dc** (a second VU1 program, 102 of the 989 captured images; classifier slot none): 12 of the 6000
  fight runs (par_f1: groups of 4 runs, entry 0x00 then three 0x18, about once per frame), 3-17 per gameplay
  recording. Block path (GOW_VU1N_BLOCKPROF): 0x00 / 0x18 -> 0x1db0 -> 0x400 -> 0x428 -> 0x398 -> 0x3c0 -> 0x310
  (-> 0x5a0), ~880 VU cycles per block: camera-facing quads (CLIPW of two corners, FCAND, four corners from vf17 /
  vf18 offsets, ST / RGBA / XYZ per corner). Next to write as a family (not started).
- fixed code **d501c4d9** (the movie program, start pc 0x400): rec_a's 39 movie runs. Not in fights.
- runs a family declines (`[vu1nat-run] declined`): none in the recordings.

**(2) and (3): what the native packet path has to carry** (vif_f1.vifr, 6000 fight runs, `vifstat2.py`-style parse):
every fight run is the triple-buffered main program (buffers at qw 0 / 341 / 683, entries 0x00 / 0x18 / 0x30), ~220
qw unpacked per run, ~1.3 KB of packed source. 85 % of the unpacked qwords are interleaved vertex streams, one stream
per qword of a vertex: STCYCL CL=3 / WL=1 with V2-16, V4-16, V4-8 (unsigned) x 81 vertices, or CL=4 / WL=1 with V2-16,
V3-8, V4-16, V4-8 x 60 vertices; the rest are V4-32 CL=1 header / matrix blocks of 1-13 qw (first batch of an object:
3 + 6 + 4 + 1 qw, the later batches of the same object 2 x 1 qw) and a few V4-16 offset-mode (ROW) streams. Per family
(runs of 6000 / qw per run): unlit 3d0d1206 1467 / 208, lit 93febeec 1233 / 223, kind 11 b45e3bab 1089 / 226, skin
6df5c750 552 / 237, skin 39f38df4 375 / 233, ad23e1a7 270 / 240, 7ab32108 273 / 184, b12c8560 254 / 237, kind 12
132 / 196, the rest < 100 runs each. Carried state (gow2-vu1par's measurements, "Two VU1 workers"): registers carry
nothing across runs; VU memory does: per buffer slot qw +244..+271 and +320..+340, the shared qw 912-943 (928 / 929
the program's VI save words), and ~120 qw per slot that the UNPACKs leave alone but the run's GIF packet reuses
(tags, constant register qwords written by an earlier run in the same slot). A native parser per family therefore
needs, per family: the header / constant layout it reads, the vertex stream formats, the output packet layout with
the qwords it does not rewrite (kept per slot as explicit state), and the scratch qwords other runs read (qw 912-943,
the particle run's XYZ from 93febeec, history/gpu-vu1.md "Step 2"). Oracle for each step: the replay harness on the
recordings plus a stream replay of vif_f1.vifr (`GOW_VU1N_REPLAY_PAR` already re-applies the parsed VIF stream run by
run; a packet-path decoder can be checked there against the VU-memory path, GIF packets compared).

## Native VU1 2: the particle and movie programs (agent gow2-nat2, 2026-11-11; ext gow2-switch 9efb300, b87dfda)
After this, **every run of the nine recordings is taken by a hand-written family** (`natcheck.sh`: "no family 0"
everywhere, every family 0 differ x86; the a34398dc / d501c4d9 records also 0 differ on aarch64). The generated native
blocks are no longer reached by any recorded run.
- **a34398dc is GoW1's particle program** (`npart`, ps2_vu1_nat_part.inl): byte-identical in 0x0000-0x2828 except six
  LOI constants of the builder 0x1ed0 -> 0x1f78 (0x2068 0x3f004000 -> 0x3e804000, 0x2070 0x3ed08000 -> 0x3e608000,
  0x2078 / 0x2138 / 0x2178 65536 -> 32768, 0x2080 1/128 -> 0x3a7ffff7). npart took GoW II's runs that use no "ext"
  code, but its ext gate (one hash over the snippet 0x07d8 and the builders 0x0f28 / 0x1ed0) failed on those six
  pairs, so every run using the snippet 0x07d8 (most GoW II particle runs: a fight's 4240 of 4255 element passes) or the
  builder 0x0f28 declined to the blocks (the "recompiled" ~800 runs / 50-100 ms per 5 s in console fights). Now the
  gate accepts GoW II's ext hash 0xcbf697d92eabf622 too and `Gates::g2` selects the GoW II constants in case 0x1f78.
  Paths in the 71 test records (`tools/vu1/a343/prof.sh`, block / JR profile): set-up 0x1d08 (209 runs) or 0x0f28 (3),
  per element the snippets 0x0530 / 0x05a0 / 0x06e8 and 0x07d8 (or 0x0698), builder element 0x1db0 (or 0x0f88).
  The builder 0x1ed0 is in no recording: checked on synthetic records (`tools/vu1/a343/synth1ed0.py`: set-up word
  22.y of the 70 strip records changed to 0x1ed0/8): 0 differ x86 + aarch64, and with GoW1's constant 70 of 71 differ
  (the test sees the constants).
- **d501c4d9 is the movie program**; the EE starts it only at pc 0x0400, where it kicks the GIF packet at qw 128 and
  ends (`iaddiu vi6, vi0, 128; xgkick vi6; nop E`). `nmovie` (end of ps2_vu1_nat_part.inl) matches those four pairs
  byte for byte, sets vi6 = 128, kicks, pc = 0x0420; tryRun / replayRun offer start pc 0x0400 only when they match
  (family misc, replay kind 254). rec_a's 39 movie runs: 0 differ x86 + aarch64.
- Tools (`tools/vu1/a343/`): `recinfo.py` (record list: entry pc, VI, fixed-code hash; `--dump`), `parthash.py` (npart's
  gate hashes of an image), `prof.sh` (the 71 records in one file, exactness, profile), `armcheck.sh` (aarch64 harness
  through qemu-aarch64: binfmt is not registered after a WSL restart). Records of the GOW_VU1N_REPLAY_PAR recording
  par_f1 carry hash 0 (vifr2rec), so a plain replay reports them as "differ"; families are checked against the exact
  engine (`GOW_VU1N_REPLAY_FAMS`) instead.

## Native packet path: carried state + 3d0d1206 from the VIF stream (agent gow2-pkt, 2026-11-11; ext gow2-switch 6a15051, ps2_vu1_pkt.inl)
Goal (user order): no emulated VU state and no word-by-word VIF1 staging in the shipped path. The families above still
work on VU1State + the 16 KB VU memory that `processVIF1Data` fills. This step builds the replacement next to it and
checks it against it; nothing in the game uses it yet (shipped path unchanged, no new default).

**Carried state, per family** (`tools/vu1/pkt/deps.cpp`, par_f1 = 6000 consecutive fight runs + the VIF write masks of
vifr2rec.py): for every run of a kind, each 32-bit word the run's own UNPACKs do not write is poisoned (two patterns);
a word counts when the GIF packets or the memory left behind change. Writers: the last UNPACK / run store (how many runs
back, which kind). Check of the method: memory at every MSCAL = previous run's output + this run's VIF writes, 0 words
off in 6000 runs. Summary (`depsum.py`, words read by >= 5 % of the kind's runs; ITOP = 246 / 587, alternating):

| kinds | carried state read |
|---|---|
| 2 (3d0d1206), 3 (7ab32108), 8, 9, 10, 11 (b45e3bab), 12, 13, 14, 17, 31 | ITOP buffer only: +0 (header GIF tag, its .x stored by the previous run of that buffer), +16..19 (+ more matrices for 3 / 12 / 17 / 31), +64..69 (scale, sphere planes, flags 69), +73 / +76..78 (colours) for some. **Nothing in the input slot**: every slot qword a run reads comes from its own UNPACKs. |
| 4 (93febeec), 5 (39f38df4), 6 (6df5c750), 18, 19, 29, 33 (ad23e1a7), 35 | the ITOP buffer (matrices / lights +16..+66, +69..78) **and slot qwords from the previous use of the same slot** (TOP + 0 / 341 / 683, i.e. 3 runs back): per vertex the streams the game does not resend (e.g. 93febeec slot +2 + 4 j from that slot's earlier UNPACK) and the run's own in-place output (+3 + 4 j, "st-3"). These need per-slot vertex buffers as explicit state. |

The shared words 928..943 hold nothing across runs (`pktcheck PKT_POISON=928-943`: no run's packets or memory change;
only end registers, which are dead): 928.y / .z are written before they are read in the same run, 931..939 are the
prime pass's pipeline outputs. Registers carry nothing (gow2-vu1par / `GOW_VU1N_REPLAY_LIVEIN`).

**The native path** (ext `ps2xRuntime/src/lib/vu/ps2_vu1_pkt.inl`, included by ps2_vu1_nat.inl):
- *Parser*: the VIF1 commands between two MSCALs -> typed UNPACK descriptors (format, address with TOPS, the source bytes
  in the DMA data, CL / WL, STMOD, ROW at the command). CYCLE, MODE, MASK, ROW, COL, BASE / OFFSET / TOPS / ITOPS / DBF are
  explicit parser state; MSCAL gives TOP / ITOP / start pc. Decoding (`forEachVector`) has the interpreter's results (V1
  broadcast, V2 XYXY, V3 keeps W, offset / difference mode add ROW, V4-5 no ROW); masked UNPACKs, CL < WL, mode 3 are
  flagged unsupported (none in fights).
- *Carried state* (`MainState`): the two ITOP buffers ([246, 341), [587, 682)) and 928..943 as arrays, written by the
  UNPACKs that address them and by the native runs' stores (header tag .x = 0x8000 after the kick, 69.x low nibble
  cleared, 82..85, 928.y / .z).
- *3d0d1206* (`run3d0d`): the slot's UNPACKs decoded into the family's input (`Batch3d0d`: GIF tag, per vertex ST /
  RGBA / XYZ as the VIF writes them, the bounding sphere at +244); the set-up (prologue, sphere test, path A
  0x03a0-0x0760 with erleng / scaleRows4, path B 0x1120 matrix scale) on a run-local register file with the same float
  helpers as the families (nrun::fmul / fmadd ..., nlit::Op), the vertex loop as kUnlitSt's per-vertex operations
  without the software pipeline, the GIF packet (header packet of the ITOP buffer, tag, STQ / RGBA / XYZ per vertex)
  written directly. Culled batches: header packet + empty batch tag. Declines (reason codes in `Decline`) for what is
  not covered: multi-tag batches (0x0e30), the clip path, the second matrix, texGen, 0x0500 / 0x11d0 / 0x13f8 / 0x15d0.
- *Check* (`tools/vu1/pkt/pktcheck.cpp`, `build.sh`, `sync.sh`): vif_f1.vifr streamed through a session; at every MSCAL
  the recorded snapshot is the oracle (parser TOP / ITOP / pc, carried state before the run vs the snapshot memory,
  native packets vs the VU-memory family's, the native stores vs the family's memory after the run); runs not taken
  natively run on the family and their stores into the carried state are copied over (transitional).

**Result (vif_f1, 6000 fight runs)**: parser TOP / ITOP / pc 0 desync; **all 1467 3d0d1206 runs native** (1269 drawn:
path A 1044 + path B 225; 198 culled), **GIF packets 0 differ on x86 and aarch64** (qemu), carried state after the
native runs 0 differ (930..943 excluded: dead), before the run 1 qword in one run (928, dead). Gameplay recordings
(rec_g1 / g2 / hw) also have 3d0d1206 multi-tag batches (0x0e30 path, ~2 %): not covered; there is no VIF stream
recording of gameplay yet (`GOW_VIF1_REC` on a gameplay window would give one).

Tools: `deps.cpp` / `deps.sh` / `deps_all.sh` / `depsum.py` (carried-state map), `paths.cpp` / `paths.sh` (runLit pc paths
per kind; uses the trace hook `vu1natSetPcTrace`), `vifdump.py` (a run's VIF commands), `pktcheck.cpp` (above). Exported
for tools: `vu1natRunFamily` (one run through its family on an explicit state + memory), `vu1pkt*` (session API).
Builds: `sync.sh <programs>` (x86 harness pkx; `ARCH=arm HN=pka` for aarch64), at most 2 compiles at once (`JOBS`).

## Native packet path 2: multi-tag, carried input regions, 7ab32108 and b45e3bab (agent gow2-pkt2, 2026-11-11; ext gow2-switch 98a44d1, c944900, 4a1f72a)
Still tools-only (nothing in the game calls the packet path; console default unchanged).

**Carried state, corrected.** The table above says the header-only kinds read nothing from their input slot that their
own UNPACKs did not write. True on par_f1's record method, not on the VIF streams: some runs read slot qwords an
earlier run at the same address left there: the W lane of V3 UNPACKs (7ab32108's stride-4 vertices: ST, a V3-8 qword
for a NOP register, RGBA, XYZ), a bounding sphere (+244) the game does not resend, and the in-place outputs of the
previous run. Batches also do not sit in three fixed slots: TOP is 0 / 341 / 683 and the slot offset 0 / 341 / 683, so a
batch starts at qw 0, 341, 342, 682 or 683. `MainState` therefore keeps, besides the two ITOP buffers and 928..943, the
**input regions per address** ([0, 246), [341, 587), [682, 928)): the parser's UNPACKs write into them (V3 keeps W, skip
cycles keep the skipped qwords), a native run writes its in-place outputs back (the kicked tag and vertices, 0x1278's
summed NLOOP at the first tag, the culled batch's EOP tag). With that, **every qword below 930 of the snapshot memory
is reproduced before every run** of the three streams (pktcheck "carried state before the run: 0 qw differ"), which also
checks the parser's UNPACK decoding over the whole input memory. The header qword 84's x / y / w are a register the
previous run left when the run has no sphere test (0x0798 sq vf6) and are dead (the only reader, 0x1030's scaleRows4,
uses 84.z); the checks compare 84.z only.

**3d0d1206 multi-tag batches** (0x1278 -> 0x0e30 -> 0x0f20 -> 0x0fd8 -> 0x1030 per tag, path A only): the tags are
consecutive from +0 (0x03a0's scan stops at the one with EOP), every tag's vertices follow the last tag back to back. A
later tag's matrix is ITOP + 16 + tag.w (the 16-bit sum wraps at 1024 qw: tag.w carries flags in its high bits, e.g.
0x9024 -> rows at +52), scaled by scaleRows4 with the first tag's 83..85; the kick sends the first tag with the summed
NLOOP (16-bit isw) from the last tag's qword. Path B (0x1120) and the culled batch take one tag.

**7ab32108 (kind 3)**: the same set-up / tag walk / kicks as 3d0d1206 (runLit's kUnlit7ab), the loop nrun::noDivLoop
(per vertex: ST itof12.xy with z = vf8.z, RGBA itof0.xyzw, position M * itof4(XYZ) with the VU-clamped FMACs, no
divide; stride 3 or 4, the qword between ST and RGBA passed through). Header bit 13 with the sphere inside the second
plane pair (0x02a8, nmisc::secondPair): bit 13 cleared and the module callbacks switch vi15 to the 3d0d1206 entry's
kUnlitSt loop. **b45e3bab (kind 11)**: an nmisc entry (lit prologue, no 0x1120 path); its loop is reached only through the
same callbacks, which land on 9ffe612e's colDivLoop (per vertex in its exact form: Q = 1 / w, XYZ ftoi4, STQ, RGBA =
min(vf30 * itof0(RGBA) + vf31, 2^23 + 255)). The callbacks are decoded from the micro program (`secondPairLoop`: `jr vi14`
with `i(add|sub)iu vi15` in its delay slot, then the other entry's `jalr vi15, vi14; iaddiu vi8, vi0, prime`), checked by
the loop's code hash (kUnlitSt 160 bytes 0x2e8bdf18116c01cd, colDivLoop nmisc::kColDiv) and the prime count (3 / 2).
**9ffe612e (kind 12)**: colDivLoop at entry + 0x18 directly (its second-pair callbacks are not decoded: declined). The
packet path needs the micro program for that (`vu1pktSetCode`; in the game: the MPG uploads, not yet parsed).

**Result** (x86 and aarch64 through qemu, GIF packets and the whole carried state after the run, 0 differ everywhere):

| kind | replay records native / all (`reccheck.sh`, nine recordings) | streams native / runs (vif_f1, vif_g1, vif_g2) | declined |
|---|---|---|---|
| 2 3d0d1206 | 8374 / 8374 | 1467 / 1467, 10 / 10, 1567 / 1567 | none |
| 3 7ab32108 | 6815 / 11359 | 114 / 270, 1460 / 2520, 166 / 320 | the clip path |
| 11 b45e3bab | 3318 / 5574 | 696 / 1089, 48 / 136, 325 / 649 | the clip path |
| 12 9ffe612e | 1763 / 1763 | 132 / 132, -, 616 / 616 | none (second pair: declined, not seen) |

Not covered (decline reason 6, `kClipPath`): header bit 13 with the sphere not inside the second pair (or no sphere
test): 0x0358 -> 0x0858 nmisc::clipPath (tag scan, the cull_clip loop vu1hle::kCullClip marking the vertices outside
with VU clip flags, the clipper 0x0940 for partly-outside triangles, the callbacks again) and 0x12b0's strip clip test
0x16a8 with the output pass 0x2320. Shared by kinds 3 / 11 and the lit entries: the next piece to port.

New recordings (PC build `port/bin_vu1/sw2`, Skip Cutscenes + the fight pad script, GOW_VIF1_REC_N=6000):
`port/vu1rec/vif_g1.vifr` (GOW_VIF1_REC_AT=55: first gameplay; mostly 7ab32108 / 6df5c750 / kind 7) and `vif_g2.vifr`
(AT=100: gameplay before the fights, 3d0d1206 / 93febeec / 39f38df4 / kind 12 / 28). The streams' multi-tag batches are
kind 12's (36 in vif_f1, 42 in vif_g2); 3d0d1206's (about 2 % of its runs in rec_g1 / g2 / hw) are checked on the records.

Tools (tools/vu1/pkt): `reccheck.cpp` / `reccheck.sh <kinds>` (the packet path on every replay record of the given kinds:
`vu1pktRunRec` loads the whole carried state from the record's memory, so it is exact for every kind of the main
program; PKT_SHOWDECL, PKT_DUMPCODE=<from>,<to> code around the entry), `checkall.sh` (pktcheck on the three streams;
`ARCH=arm` for the aarch64 binaries through qemu-aarch64), pktcheck PKT_SHOWPRE, `GOW_VU1PKT_DECLSHOW=<reason>` (the
UNPACKs of declined runs). `sync.sh` now stops when the harness does not compile (it used to link the old objects).

## Native packet path 3: every run, the game's VU1 path (agent gow2-pkt3, 2026-11-11; ext gow2-switch b8dadce, 4fe6c6e)
The packet path now takes **every run** of the recordings and is the game's VU1 path (default on; `GOW_VU1PKT=0` gives
back the old path: the VIF interpreter's unpack into VU memory + VU1Interpreter::execute -> tryRun).

**Carried state = one array indexed by VU data address** (`MainState::vm`, 1024 qw; in the game a view of PS2Memory's
VU1 data block, so the EE side and the recorder see the same memory). Written only by (a) the parser's UNPACKs and (b) the
runs' own stores. The header buffers / input regions / shared words of the earlier steps are views into it (`hdr(b)`,
`io()`, `shared()`); the particle / movie programs and the clipper use other addresses, so the whole address space is
state. The pre-run check (every qword of the snapshot memory before every run, 930..943 excluded) now covers all 1024 qw.

**UNPACK (`unpackInto`)**: every form with the VIF1 interpreter's results (its general loop; the fast loops give the
same): V1 broadcast, V2 XYXY, V3 keeps the W already there and adds ROW to it in the offset modes, V4-5 never adds ROW,
STMOD 1 / 2 / 3, the write mask per cycle position and field (data / ROW / COL / protect), CL < WL fill writes (ROW where
no data is read), V1-V3 with VL 3 (raw bytes when unmasked in modes 0 / 3). Applied as the parser reads the command (the
run before has ended), so ROW carries from command to command; nothing is "unsupported" any more. **MPG**: the parser
records every MPG and the session applies it to its own micro program before the run (`Session::code`); the classifier,
the typed decoders' callback decoding and the families run on it. On the three streams the session's micro program equals
the snapshot's before every run (pktcheck "micro program differs ... 0").

**Runs the typed decoders do not take** (kinds other than 2 / 3 / 11 / 12, and their clip path) run their family's
hand-written code (`vu1nat::runNative`, the code the VU-memory path ran) **on the carried state with a run-local register
file** (`runFamily`: VF0 = (0, 0, 0, 1), TOP / ITOP / start pc from the parser, everything else zero; MAC / clip flags are
the run's own). Classification as vu1natRunFamily (movie kick 254, particle program 255, nrun kind), on the session's
micro program. Measured register live-ins, by running every run on fresh registers against the oracle on the snapshot's:
- main program (every kind, incl. the clip path / clipper / strip clip test / output pass of kinds 3 / 8 / 9 / 10 / 11 /
  17 / lit entries): **nothing**; one dead store: clipPath saves vi9 at 929.y (the previous run's leftover) and restores
  it into vi9, which 0x03a0 rewrites before reading. Compared without 929.y (like 84.x / y / w).
- movie program (254): nothing.
- **particle program (255): its 0x18 runs continue on the registers the run before left** (groups: entry 0x00, then
  three 0x18). The session keeps the particle program's register file after its last run (`Session::partRegs`,
  `Game::partRegs`) as explicit carried state; the 0x00 run reads none (the first group of a stream is exact from zero).
  Without it 1-63 particle records per recording differed (qw counters, positions).

**Result** (x86 and aarch64 through qemu; GIF packets, the whole carried state after every run, the micro program):

| check | runs | typed / family | differ |
|---|---|---|---|
| vif_f1 (fight) | 5999 | 2409 / 3590 | 0 |
| vif_g1 (first gameplay) | 5999 | 1518 / 4481 | 0 |
| vif_g2 (gameplay) | 5999 | 2674 / 3325 | 0 |
| the same, `GOW_VU1PKT_NOTYPED=1` (every run through runFamily) | 3 x 5999 | 0 / 17997 | 0 |
| nine replay recordings, every record (`reccheck.sh all`, `GOW_VU1PKT_FAMILY=1`; typed + family, and NOTYPED) | all | | 0 |

Kinds in the streams: 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 24, 28, 29, 31, 32, 33, 34, 35,
254, 255. "Typed" = the decoders of the earlier steps (2 / 3 / 11 / 12 outside the clip path); everything else runs the
family code on the explicit state. What is left of the emulated machine in the shipped path: a run-local VU1State as the
families' register file (not carried, except the particle program's), the 16 KB VU data block as the carried state,
written only by unpackInto and the runs. No VU1Interpreter call, no VIF interpreter unpack.

**Game hook** (ps2_vif1_interpreter.cpp, ps2_runtime.cpp): the VIF1 command walker (DMA streaming, DIRECT, MSKPATH3,
FLUSH, MARK, STAT bits: unchanged) hands every UNPACK to `vu1pktGameUnpack` and its MPGs go to the micro memory as before;
runVu1Native (MSCAL on the EE thread, GS worker or VU1 thread) calls `vu1pktGameRun`: classification with the code
generation (canonicalGen, so the families' hashes stay cached), runFamily on the VU1 data block (the typed decoders only
with `GOW_VU1PKT_TYPED=1`: exact, but the first console build with them on was 22 fps in the fight against 36 without),
the packets straight into the GS stage's direct buffer when there is one (as tryRun), else one PATH1 submit. unpackInto's
unmasked CL >= WL forms run one loop per (VN, VL, USN, MODE) (`unpackFastT`). A declined run (kind -1, a family decline,
MSCNT) is skipped and logged (`[vu1pkt] run declined`); `GOW_VU1PKT_FALLBACK=1` sends it to the old path;
`GOW_VU1PKT_STATS=1` prints runs / typed / family / declined every 5 s.

**Console** (handheld, max clocks; `port/vu1pkt/console_pkt.sh`, a copy of iopnat's console_snd2.sh: fight + debug save
on a card copy, intro movie, load from a fresh boot; update_def5 reinstalled and read back after each session):
- update_pkt3a (b8dadce, typed decoders on, plain submit, generic unpack): everything renders and works (title, movie
  3750 pictures / 125.6 s with sound, `missing_audible` 0, Save Complete, Load -> gameplay), `[vu1pkt]` 9.8 M runs in
  the fight session, **0 declined**; fight 21.9 fps avg (vu 16.9 us / run, vif 4.3 us).
- **update_pkt3b** (4fe6c6e: the defaults above): fight **36.4 fps avg (30.2-39.8, 36 windows)** against update_def5's
  33.1 (vu 10.7 us / run against 12.0, vif 3.0 against 2.0 us, worker 26.5 ms / frame against 29.3), 15.2 M runs, 0
  declined; intro movie 3750 pictures in 125.7 s with sound (`missing_audible` 0), Save Complete on the card copy,
  Load from a fresh boot into gameplay, 0 declined anywhere. **Installed as the console default** (main md5
  9de847bda56a0c8239659cf68d7ce4d9, npdm f5ea5ffb..., read back), replacing update_def5.

Tools: pktcheck reports the micro-program check, the classifier check, typed / family counts, per-kind packet and
carried-state differences, `PKT_SHOWPREQ=<n>` (values of the first n qwords that differ before a run), `PKT_SNAPCODE=1`
(run on the snapshot's code); reccheck `all` kinds; `GOW_VU1PKT_NOTYPED=1` (every run through runFamily),
`GOW_VU1PKT_FAMILY=1` (reccheck: declined runs through runFamily; the particle program on the record's registers).

## Native packet path 4: why the typed decoders were slow, typed on by default, SIMD unpack (agent gow2-pktt, 2026-11-12; ext gow2-switch 507f397, c0f5aac, a4a7a6f)
**Why typed was slower (update_pkt3a, fight 21.9 fps).** Two causes, neither in the vertex math:
- the typed decoders built every run's GIF packet in a run-local `std::vector` (one allocation per run) with one
  `insert` per qword (header packet, tag, three or four qwords per vertex), then copied it into the caller's buffer and
  once more back into the slot (the in-place outputs are carried state);
- update_pkt3a also had the generic UNPACK loop and the plain PATH1 submit (pkt3b's direct GS buffer and `unpackFastT`
  came with the families-by-default commit), so 21.9 vs 36.4 fps was not typed vs family alone.

**Fix.** The vertex loops (`d3::vertices` = kUnlitSt, `verticesNoDiv`, `verticesColDiv`) write their outputs in place
over the vertex's own input qwords (as the micro program's stores: the slot then holds the kicked batch), the header
packet is one insert, and the batch packet is one copy of the slot from the last tag on (`kt` + every vertex). No
per-run allocation. The typed decoders are now **on by default in the game** (`GOW_VU1PKT_TYPED=0` turns them off).

**UNPACK.** `unpackInto`'s unmasked CL >= WL forms decode each vector with SIMD (`pktVec`: the VIF interpreter's
fast-loop decode, sse2neon on ARM), CL == WL four qwords at a time between wraps (its unpackLinear), with the source
prefetch. The general loop (masks, CL < WL, V1-V3 with VL 3) is unchanged.

**Speed on x86** (`tools/vu1/pkt/pkbench.cpp`: every run timed through both forms on copies of the carried state, the
classification cached by code generation as in the game; `port/vu1pktt/bench.sh`), us / run on the runs the typed form
takes (family on the same runs):

| stream | kind 2 | kind 3 | kind 11 | kind 12 | parse + unpack per run |
|---|---|---|---|---|---|
| vif_f1 | 0.60 (0.87) | 0.70 (0.76) | 1.08 (1.73) | 1.13 (2.45) | 0.74 -> 0.44 |
| vif_g2 | 0.59 (0.80) | 0.62 (0.72) | 0.90 (1.37) | 0.85 (1.54) | |

Family time per kind on vif_f1 (6000 runs, x86, all forms; where the rest of the time goes): kind 6 (6df5c750, skin28)
2.8 ms, kind 11 2.3 ms (its clip path: the typed form takes 696 of 1089 runs), 4 (93febeec) 1.2, 33 (ad23e1a7) 1.2,
5 (39f38df4) 1.0, kinds 2 / 3 / 12 typed 0.8 / 0.4 / 0.3, the particle program 0.4, 13 / 14 0.4 each, 8 / 9 / 10 0.6.

**Exact**: pktcheck on vif_f1 / vif_g1 / vif_g2 (GIF packets, all 1024 qw of carried state before and after every run,
the micro program) 0 differ, x86 and aarch64 (qemu); `reccheck.sh all` (GOW_VU1PKT_FAMILY=1) on the nine recordings
0 differ, x86 and aarch64.

**Console** (handheld, max clocks, card copy; `port/vu1pktt/console_pktt.sh`, which now restores whatever default the
console had at the start, found by md5 among the local packages): update_pktt2 (a4a7a6f) fight **36.9 fps avg
(31.0-42.0, 36 windows)** against update_pkt3b's 36.4; per run vu 11.2 us (pkt3b 10.7), vif 2.31 us (3.03); worker
26.1 ms / frame (26.5); 1931 runs / frame, 37 % of them typed; 0 declined runs in every session; intro movie 3758
pictures with sound (`missing_audible` 0), Save Complete on the card copy, Load from a fresh boot into gameplay. The
UNPACK change is the measurable gain (vif -0.7 us / run = -1.4 ms / frame); the typed decoders' x86 gain does not show
on the A57 (vu per run within the fight-to-fight spread). Logs `port/vu1pktt/con_2`.

**What is still VU-shaped** (unchanged by this step): the carried state is the 1024-qw array indexed by VU data address
(the VIF writes its UNPACKs by address, and runs read what earlier runs or UNPACKs left at an address); the typed
decoders' set-up still runs on a run-local `VU1State` as its register file; every kind other than 2 / 3 / 12 and
11 / 3 outside the clip path runs its family code on that state.

## Native packet path 5: the clip path typed (agent gow2-clip, 2026-11-12; ext gow2-switch b720b48)
**Clip path of kinds 3 / 11** (header bit 13 still set after the sphere test, bit 14 clear: 0x0358 -> 0x0858). The
typed decoder (`runUnlit`) runs `nmisc::clipPath` on its own register file and the carried state: the tag scan (69.w =
NLOOP sum, 69.z = first vertex), per tag the cull_clip loop `vu1hle::kCullClip` (the ADC words of the triangles outside
into the vertices' XYZ.w), 929.x..w (vi8 = the entry's prime count, vi9, vi10, vi11 = tag.w + ITOP), the batch switch's
set-up again and the module callbacks (the same as the second pair's: `secondPairLoop` checks them first). The decoder
fills in what its own set-up leaves out (vi14 / vi15 / vi8 of the prologue, vi11 + ITOP, 69.x / 928.z stored before,
0x0908 reads 928.z back), then goes on as without the clip path with the callbacks' loop (kUnlitSt for 3, colDivLoop for
11). Its stores go through the families' undo log (`nrun::undo()`): any later decline restores the batch (`runKind`).
Declined to the family: header bit 14 too (`kStripClip` 23: 0x12b0's strip clip test 0x16a8 + output pass 0x2320), the
clip code's hash differing (`kClipCode` 24), a triangle partly outside (`kClipper` 25: 929.z bit 1, the copy 0x0940 and
the polygon clipper; 8 runs in vif_g1, none in the fight), clipPath's other declines (`kClipDecl` 26). The runLit pc paths
(`port/vu1clip/paths_all.sh`) show that the clip kinds' path-A runs never reach the clipper in the nine recordings; it
appears only on kind 3's 0x1120 path (header 0xb100 / 0xb106, rec_g1 / rec_hw: 1120 -> 12b0 -> 16a8 -> 1808 -> 1350).

| stream | typed runs before / after | clip path typed |
|---|---|---|
| vif_f1 | 2409 / 2958 | 549 |
| vif_g1 | 1518 / 2658 | 1140 (8 declined: the clipper) |
| vif_g2 | 2674 / 3152 | 478 |

Exact: pktcheck (GIF packets, carried state before / after every run, micro program) and `reccheck.sh all` 0 differ,
x86 and aarch64 (qemu). pktcheck's stats line lists the typed declines as `t<kind>.<reason>:<runs>`.

**Kinds 8 / 9 / 10 / 13-17** (ext gow2-switch 49ac341): the nmisc entries whose loops the earlier steps had no typed form
for. `runUnlit<K>` takes them with the lit prologue (as 11 / 12): 13 / 14 / 15 / 16 run their loop at entry + 0x18, 8 /
9 / 10 / 17 reach the loop of the entry before them through the module callbacks (second pair or clip path, checked by
`callbackLoop<K>`: code hash + prime count). The loops:
- posAbLoop (16, 17; prime count 4) per vertex (`verticesPosAb`): XYZ.xyz = ftoi4(pos * (1 / pos.w)), pos = M *
  itof4(XYZ); the rest as received.
- unlitAbLoop (10, 15; prime 3) per vertex (`verticesUnlitAb`): XYZ as posAb, ST.xyz = (itof12(S), itof12(T), z of the
  block's ST register) + 0. The block that converts a vertex's ST alternates A (vf9) / B (vf8) over every loop call of
  the run (prime + main pass per tag), so the decoder counts the blocks.
- windLoop (8, 9, 13, 14; prime 3) still as the family's kernel `nmisc::windLoop<Swap>` on the decoder's register file
  (the loop-call protocol of 0x1218: prime pass into 930+, main pass in place): its pipeline carries the last two screen
  positions and the MAC flags of the winding test from vertex to vertex (the first vertex's ADC word depends on the
  registers before the loop). One tag only (a later tag's prime pass would start on what 0x0e30-0x1030 leave).
- Also covered now: 0x0740 (`nmisc::add0740`, header bit 12 clear in kinds 10 / 15) and the nmisc entries with a
  negative header (vi7 = 0: 0x0388 -> 0x03a0, as runLit; kinds 16 / 17 have 0x9000 / 0xb000). These kinds' strides are 1
  (XYZ only: wind, posAb) or 2.

| stream | typed runs (gow2-pktt / 3 + 11 clip / + 8-17) |
|---|---|
| vif_f1 | 2409 / 2958 / 3234 |
| vif_g1 | 1518 / 2658 / 2678 |
| vif_g2 | 2674 / 3152 / 3364 |

Every kind of the three streams except 4, 5, 6, 7, 18, 19, 24, 28, 29, 31-35, movie and particle now goes through a
typed decoder (the only typed declines left: kind 3's 8 clipper runs in vif_g1). x86 timing (pkbench, vif_f1, typed vs
family on the same runs, us / run): 8 7.8 / 8.3, 9 7.9 / 8.3, 10 4.5 / 5.9, 13 5.6 / 5.8, 14 5.9 / 6.0, 17 3.8 / 5.0;
vif_g2 16 1.7 / 3.4. Exact on x86 and aarch64 (pktcheck on the three streams, `reccheck.sh all`).

**Lit entries 93febeec (kind 4) and 39f38df4 (kind 5)** (ext gow2-switch 692e844), step 2 of the gow2-pktt order begun.
`runUnlit<4 / 5>` (lit prologue: vi7 = 0, vi8 = 1; loop at entry + 0x18) now also runs, as runLit does:
- the lights 0x0500-0x05e8 (vf27-29 * vf7, the light directions 70-72, the rsqrt / ersqrt normalisation, or 0x05e0
  without them) and 0x05f0 (79-82 stored: staged, written at the end; `lightRows3<16, 20>` and `<24, 12>`);
- texGen 0x06d8 (header bit 9 clear; also for the earlier kinds: `kTexGen` no longer used);
- the second matrix 0x0428 (vf12-15 from 16(ITOP + vf1.w): `Op::secondMatrix` on an Op that reads the carried state)
  and its scaleRows4 at 0x07e8; 0x13f8 (the second matrix with the tag's stride-word bit 13) still declines, checked
  for every tag before any loop runs;
- per later tag 0x1278 -> 0x0e30 -> 0x0f20 -> 0x0fd8 -> 0x1030 -> 0x1210 as runLit (vf1 = the tag, its rows, erleng,
  the light rows from this run's 79-81, vf10 = 82, texGen, vf3 / vf6 / vf2 = 83-85, scaleRows4), vi2 = vi3 after
  each loop (0x1268);
- the loops: `nlit::litLoopT<true>` / `skinLoopT<true>` (prime + main pass fused) on the decoder's register file and the
  carried state (their passes read slot qwords the game does not resend: the state stays in the VU data block).
Batches may have more than 16 tags (skin): the tag limit is 64. 928.y uses the batch switch's vi13 (the tag walk moves it).

| stream | typed runs (gow2-pktt / clip / 8-17 / + 4, 5) | typed declines left |
|---|---|---|
| vif_f1 | 2409 / 2958 / 3234 / 4695 | kind 5 0x13f8: 129 |
| vif_g1 | 1518 / 2658 / 2678 / 2678 | kind 3 clipper: 8 |
| vif_g2 | 2674 / 3152 / 3364 / 5412 | kind 5 0x13f8: 159 |

Exact (pktcheck on the three streams, `reccheck.sh all`), x86 and aarch64. Still on the families: kind 6 (6df5c750
skin28: 0x11d0 + the strip clip test 0x16a8 / 0x1728 / 0x1bb0 and the output pass 0x2320), 33 (ad23e1a7, the same
path), 7, 18, 19, 24, 28, 29, 31, 32, 34, 35, movie, particle, kind 5's 0x13f8.

**Every main-program kind on the typed decoders** (ext gow2-switch 9f8d2d1, 7caaffd):
- kind 18 (b12c8560): litLoop through the module callbacks (`callbackLoop<18>`: kLitSt, prime count 1).
- the other nmisc entries (7, 19-35, `kGeneric`): their loops through `nmisc::loop` (the families' kernels picked by
  code hash at vi15, as runLit's loop()), the second pair's callbacks through `nmisc::moduleCall`, the second matrix,
  strides 1 / 2 allowed. A loop declines only before its first store (vi5 <= 0, excluded up front; an unknown loop on
  its first call); a later decline is reported as unrestored (kFamilyUndo) unless the clip path's log is active. The
  game sets `nrun::runGen()` before the typed decoders (nmisc::loop caches its loop kinds by it).
- kind 6 (6df5c750 skin28): skin28LoopT<true>; the lit entries' second pair through moduleCall (the loop must stay the
  entry's own).
- 0x11d0 (vi5 < 0 at 0x0720: no matrix scale, no 83-85 stores; a later tag's 0x1030 loads vf3 from memory 83) and the
  **strip clip test** (header bits 13 + 14) of the lit / generic kinds: after the loops 0x12b0 (928.y, the merged tag into
  the last tag's qword), 0x16a8's set-up, `Op::strip1728`, 0x1bb0's output routine check (0x20c8 / 0x2170 / 0x1f70 /
  0x1fd8 with their stubs) and the output pass 0x1570 (unlit11Loop at 0x2320, nwind::loop2438 / 21f8 / 2250), 0x12f8, the
  batch kick from 928.y. Runs on an Op over the carried state with the undo log holding a snapshot taken before the
  loops (the clipper 0x1808, the other strip test 0x1e80 and 0x1350 decline and restore).

| stream | runs left on the families (of 5999) | typed declines left |
|---|---|---|
| vif_f1 | 199 (movie / particle 42, the rest declines) | kind 5 0x13f8 129, kind 6 0x13f8 28 |
| vif_g1 | 455 | kind 6 0x13f8 348, kind 3 clipper 8 |
| vif_g2 | 223 | kind 5 0x13f8 159, kind 31 clipper 4 |

Exact (pktcheck on the three streams, `reccheck.sh all`), x86 and aarch64.

**Console, update_clip1** (ext 692e844: the clip path, kinds 4 / 5 / 8-17 typed; `port/vu1clip/console_clip.sh`,
handheld, max clocks, card copy; logs `port/vu1clip/con_1`): fight **36.8 fps** (30 windows, 30.8-41.8; update_gstex4
35.9 by the same count, `port/vu1clip/fps.py`), vu 10.28 us / run, vif 2.20 us / run, 85 % of the fight's runs typed,
0 declined in every session; intro movie 3758 pictures with sound (`missing_audible` 0), Save Complete on the card copy,
Load from a fresh boot into gameplay. update_gstex4 restored and read back afterwards.

x86 timing with every kind typed (pkbench, ext 7caaffd, the typed runs against the families on the same runs): vif_f1
typed 11.3 ms vs family 13.3 ms (kind 6 5.29 / 5.63 us, 4 1.25 / 1.48, 11 1.72 / 2.44, 33 4.71 / 4.95), vif_g1 9.8 vs
10.6 ms; the windLoop kinds 8 / 9 and kind 7 (generic kernels) about equal. The typed decoders save runLit's pc switch,
its undo logging and the per-op register-file round trips of the set-up; the loops are the same kernels.

**0x13f8** (ext afe1098): on the second-matrix path (0x0838) and on 0x11d0 a tag whose stride word has bit 13 runs its
loop with the stride doubled (0x13f8 `iadd vi4, vi4, vi4`), then 0x1440 restores the stride from the tag word and
0x1468 starts the next tag's vertices at vi3 - stride, or (stride-word bit 12) at this tag's first vertex + stride: the
two tags' vertices interleaved. The typed decoders take it per tag (`after1218`). With it the families run only the
movie program, the particle program and the runs whose triangles need the polygon clipper (vif_f1: 42 of 5999 runs,
vif_g1: 107, vif_g2: 64). Exact (pktcheck on the three streams, `reccheck.sh all`), x86 and aarch64.

**Console, update_clip3** (ext afe1098: every main-program kind typed; logs `port/vu1clip/con_3`): fight **39.6 fps**
(30 windows, 34.8-43.2; update_gstex4 35.9, update_clip1 36.8 by the same count), vu 9.95 us / run (gstex4 10.21),
98.8 % of the fight's runs on the typed decoders (16.7 M of 16.9 M), 0 declined runs in every session; intro movie 3758
pictures with sound (`missing_audible` 0), Save Complete on the card copy, Load from a fresh boot into gameplay.

**Console, update_clip4** (gow2-switch 33c036d = afe1098 + gow2-iop e9f21fb; logs `port/vu1clip/con_4`, `con_4b`,
`con_5a` / `con_5b`): everything works (movie with sound, Save Complete, Load, `interpreted=0`, 0 declined), but the
fights averaged 32.4 / 35.5 / 35.5 fps, and in a paired run update_iopn5 (the default, without the later typed kinds)
37.7 against clip4's 35.5 (vu 10.32 vs 11.36 us / run): not installed. The likely cost is the 16 KB snapshot the typed
strip-clip path (kinds 6 / 33 / 35) takes before its loops, where runLit logs only the loops' store ranges.

## Native packet path 6: the strip-clip undo without the 16 KB snapshot (agent gow2-clip2, 2026-11-12; ext gow2-switch 035162d)

The typed strip-clip path (header bits 13 + 14; kinds 6 / 33 / 35, ~14 % of vif_f1's runs, 20 % of vif_g1's) can decline
after its loops have rewritten the batch (the clipper 0x1808, the other strip test 0x1e80, 0x1350), so the undo log must
hold every qword the run changed. It no longer copies the 16 KB block for that; instead, as runLit's `logLoopStores`:
- the raw loops (they store straight into the block) log their store block before each call (`logLoop` in runUnlit):
  per pass from b = vi3 + k * vi4, lit pattern b + 1 .. b + vi4 (litLoopT, unlit11Loop at 0x2320), skin pattern
  b + 1 .. b + 4 (skinLoopT, skin28LoopT); both passes of the fused prime + main call (vi3 = 930 / the tag's qword);
- the generic loops of kinds 33 / 35: `nmisc::loopKind` (the hash dispatch of `nmisc::loop`, now a function) names the
  kernel; kinds 2 (litLoop), 31 (loopAd23: b + 1, b + vi4 - 1, b + vi4) and 32 / 33 (loop3ee4: b + vi4 - 1, b + vi4)
  log the lit-pattern block (`litPatternKind`), any other generic kernel still takes the snapshot before its call;
- the output pass's nwind loops and the strip test store through the Op (logged per store); the direct stores of the
  header 69, 928, 79-85 and the merged tag are logged before they are written.
A log without room (512 entries / 1056 qwords) still falls back to the snapshot (restore order stays exact).

Checks: `GOW_VU1PKT_FORCE_DECLINE=1` (tools only) makes every finished strip-clip run decline after its last store
(reason 27, `kForced`); runKind then compares the restored block with a copy taken before the run and the family
re-runs it. vif_f1 832 forced (kind 6 552, 33 270, 35 10), vif_g1 1200 (kind 6), **0 not restored**, packets and carried
state equal afterwards, x86 and aarch64. The stats line counts `strip N (snapshot M)`: vif_f1 832 / 0, vif_g1 1200 / 0.
pktcheck on the three streams and `reccheck.sh all`: 0 differ, x86 + aarch64.

The clip path's generic loops (ext 7ebed7f) log the same way: `litPatternKind` covers every nmisc kernel whose stores
stay in b + 1 .. b + vi4 per pass (texDiv, litLoop, colDiv, windLoop A / B, unlitAb, posAb: kinds 1-9; loopAd23,
loop3ee4: 31-33), the clip path's per-run snapshot of the generic kinds is gone (vif_g1 744 runs, kind 7, -> 0; vif_f1
12 / vif_g2 8 runs of kind 31 still snapshot: a kernel outside the list). Forced declines cover these runs too (the
decline before the final commits): vif_g1 1944 forced (kind 7 744), vif_f1 844, vif_g2 8, 0 not restored, x86 + aarch64.

Console: update_clip5 (035162d) fought level with update_iopn5 in A B B A runs (35.6 vs 35.5 fps; clip4 had been 2 fps
below), update_clip6 (7ebed7f) passed the full check (movie with sound, save / load) with the lowest vu time measured
(10.50 us / run). Both are in the default update_iopn6c (gow2-switch 765992f).

Step 3 starting point (not started; named typed state per decoder): the family kernels the typed decoders still call
read and write the run-local VU1State (registers named by the micro code), so every decoder keeps the register file
until its kernels take typed inputs. Registers each kernel reads or writes (static scan of `ldv(s, n)` / `s.vf[n]` /
`s.vi[n]`): litLoopT vf1-5, 7-9, 11, 16-18, 20-23, 27-29, 31, vi2-5; skinLoopT / skin28LoopT vf1-31 (all but 19 / 30),
vi1-5; unlit11Loop vf1-10, 15-23, vi1-6, 8-11, 15; windLoop vf1-5, 7, 11, 20-23, 27, 28, vi1-8; colDivLoop vf1-10, 20-23,
30, 31; posAbLoop vf1-6, 20-23, 31; unlitAbLoop vf1-10, 20-23; the nwind own loops 15-36 vf each. The constants among
them (matrix rows vf20-23, light rows, scale registers) are what the set-up computes; the rest is pipeline state that
crosses passes (and, for windLoop, tags). Order for step 3: one kernel at a time as a per-vertex function of
(set-up constants struct, input qwords) -> output qwords, checked against the kernel on the register file by
pktcheck / reccheck, then the decoder's set-up on named locals feeding that struct.

## Native packet path 7: the family kernels as typed per-vertex code (agent gow2-nat8, 2026-11-12; ext gow2-switch, `ps2_vu1_pkt_vtx.inl`)

Step 3 of the order, part 1 (one kernel at a time). Each family kernel is a software-pipelined micro-code loop: a prime
pass, then one pass per vertex that loads vertex j + 1 (or j + 2) while it finishes and stores vertex j. `vu1pkt::tv`
splits a kernel into what a vertex's loads produce (stage A: the values the pipeline carries) and what its stores need
(stage B, and C for the two-deep loop), plain functions of a **set-up struct** (the registers the set-up computes, named
by what they hold: light matrix, light colours, position rows, translation, ambient, ST row, MIN bound) and the
vertex's input qwords. A vertex's outputs are B(A(in)). The driver keeps every observable effect of the kernel: the
prime pass's stores (B of the registers before the loop: into the scratch qwords 931 + for the 0x1218 loops, into vertex
0 / 1 for 0x2320, where the main pass overwrites them unless the tag is that short), every vertex's stores in place, and
the registers the loop leaves (A of the qwords past the last vertex, B of the last vertex), so the code after the loop
reads the same register file (`clearOfScratch`: vertex 0 must not overlap the prime stores it is loaded before; addresses wrap at 1024 qw). All vertices are computed before any store (the loads of a later vertex never overlap an
earlier vertex's stores; the driver declines layouts where they could), with FastOpsF / FastOps over the whole tag and
one overflow test (the same proof as the kernels' chunks), redone with ExactOps when it fails. The ops object is a
by-value local of the inlined loop (by reference into an outlined lambda its tracking went through memory on every
operation: `__m128` stores may alias anything).

| kernel | typed form | where | calls typed (vif_f1 / vif_g1 / vif_g2) |
|---|---|---|---|
| litLoopT (kinds 4, 18 and the lit callbacks) | `tv::Lit` via `tagT` | 0x1218 prime + main pass | 1933 / 104 / 1339, all |
| skinLoopT (kind 5) | `tv::Skin` | 0x1218 / 0x13f8 | 2799 / - / 6707, all |
| skin28LoopT (kind 6) | `tv::Skin28` (carries vf2.w, a lane no store reads) | 0x1218 / 0x13f8 | 3089 / 7244 / -, all |
| unlit11Loop (0x2320, strip-clip output pass) | `tv::unlit11Tag` (both 0x1570 calls fused, two passes deep) | 0x1570 | 552 / 1200 / -, all |
| nwind::loopAd23 (ad23e1a7, nmisc kind 31: the fight bodies) | `tv::Ad23` (both generic calls fused; carries vf7.w) | 0x1218 generic | 2134 / - / -, all |
| nwind::loop0f46 (0f4641dd, nmisc kind 22) | `tv::F46` = `Ad23T<true>` (the divide) | 0x1218 generic | - / - / 2415, all |
| nwind::loop3ee4<Div> (3ee45362 / 5d7679c3, nmisc kinds 32 / 33) | `tv::Ee4T<Div>` (FastOps as the kernel; not Div carries vf2.w) | 0x1218 generic | 16 / - / 24, all |
| nmisc::texDivLoop (b66a3e7a, nmisc kind 1) | `tv::texDivTag` (two passes deep; the loads interleaved with the prime stores as the kernel) | 0x1218 generic | - / 939 / -, all |

Already per-vertex before this step (gow2-pkt / gow2-clip, `d3::vertices*`): kUnlitSt, noDiv, colDiv, posAb, unlitAb;
now fed by `d3::VtxSetup` (position rows, translation, the two ST rows, colour scale / addend) instead of the register file. Still kernels on the register file: windLoop (8 / 9 / 13 / 14:
its ADC word depends on the last two vertices' screen positions and the MAC flags, a three-vertex window), the generic
kernels behind `nmisc::loop` other than loopAd23 / loop0f46 / texDivLoop / loop3ee4 (KCHECK counts them by `loopKind`, calls: vif_f1 11:12 17:54 27:18, vif_g1 none, vif_g2 17:48 27:66), the nwind output loops (0x2438 / 0x21f8 / 0x2250), the clip path's
kCullClip, the clipper (declines), the particle and movie programs (runFamily).

Checks: `GOW_VU1PKT_KCHECK=1` (tools) runs the family kernel on copies of the register file and the 16 KB block before
every typed call and compares every qword (scratch included) and vf / vi / ACC / Q / I; the stats line prints
`kernels <name> typed/calls` and `kcheck-bad` per kernel (a planted Q error showed up at once). `GOW_VU1PKT_TV=0`
switches the typed forms off (the kernels as before). `tools/vu1/pkt/fullcheck.sh` runs pktcheck, pktcheck with KCHECK,
with FORCE_DECLINE and `reccheck.sh all`; ARCH=arm through qemu. Result: 0 packets / carried qwords differing,
kcheck-bad 0, forced declines all restored, reccheck 0 differ, x86 and aarch64.

**Console cost per kernel** (`GOW_VU1PKT_KTIME=1`, fights, `port/vu1clip/ktime.py`, sessions con_n8_43 / 44, update_nat8e =
the typed forms of update_iopn8 + KTIME): ns per call typed / family kernel: lit 2810 / 2658, skin 1155 / 1289, skin28
3130 / 2925, unlit11 **7129 / 4210**, ad23 845 / 1174, f46 962 / 1178, texdiv 5218 / 5515, 3ee4 6212 / 6954. On the
typed calls' mix the typed forms sum to about the kernels' time except unlit11, lit and skin28, which buffered every
vertex for one overflow test per tag. Fights with the same binary: `GOW_VU1PKT_TV=0` 36.3 / 35.7 fps (vu 10.41 / 11.04
us / run), typed 33.5 / 34.4 (11.44 / 10.59). Drivers now (d12fbfa): unlit11 streams in the kernel's order (vertex 0's loads, pass 0's stores, vertex 1, pass 1,
then per step the loads of vertex j + 2 and the stores of vertex j, one FastOps test per step); skin28 streams per
vertex (`K::kStream`: the prime B and vertex 0 as one step, FastOpsF while the factors stay bounded); the others
compute the whole tag into a buffer with one test (per-vertex tests made them slower). KTIME with these (update_nat8g,
session 63), typed / kernel ns per call: lit 2772 / 2658, skin 1159 / 1289, skin28 2895 / 2925, unlit11 4912 / 4210,
ad23 833 / 1174, f46 963 / 1178, texdiv 5341 / 5515, 3ee4 6215 / 6954 (-5.6 % on the fight's mix). Fights do not
resolve it: update_iopn9 (buffered drivers) vu 10.26 us / run mean of 4, update_nat8g 10.68 of 4, the kernels
(`GOW_VU1PKT_TV=0`) 10.7-11.1; one binary spreads +-0.5 us between sessions.

## Native packet path 8: the remaining loops typed, a random self-test (agent gow2-nat10, 2026-11-12; ext gow2-switch, `ps2_vu1_pkt_vtx.inl`)

Step 3 of the order, part 2: every vertex loop the typed decoders call is now typed per-vertex code (set-up struct of
named values + a pipeline struct of the vertices in flight, named by stage); the kernels on the register file run only
as the oracle (KCHECK, kself) and where a typed form declines (vskip, n < 1, a decoder state it does not expect).

| loop | typed form | depth | calls typed (vif_f1 / vif_g1 / vif_g2) |
|---|---|---|---|
| nmisc::windLoop<Swap> (kinds 8 / 9 / 13 / 14) | `tv::windTag<Swap>` (`tv::wind`: Setup, Pipe, pass) | 3: load / transform + DIV / screen + edge + winding / ADC store | 192 / - / 96, all |
| nwind::loop7137 (nmisc kind 17) | `tv::tagX<tv::L7137>` | 2 | 27 / - / 24 |
| nwind::loop66bf (kind 27) | `tv::tagX<tv::L66bf>` | 2 | 9 / - / 33 |
| nwind::loop541e (kind 11) | `tv::tagX<tv::L541e>` | 1 | 6 / - / - |
| nwind::loop2250 (strip output of 5e1e18b3, Op form) | `tv::outTag<tv::outl::L2250>` | 2 | 280 / - / - |
| nwind::loop21f8 (strip output of c79fec55) | `tv::outTag<tv::outl::L21f8>` | 3 | not in the recordings (kself only) |
| nwind::loop2438 (strip output of the winding modules) | `tv::outTag<tv::outl::L2438>` | 2 | not in the recordings (kself only) |

Each driver fuses the decoder's two calls (prime pass, then the main pass) into one stream and does per pass what the
kernel does in its order: the loads of the vertex entering the pipeline, then the stores of the one leaving it, so any
overlap of loads and stores (scratch 930 +, the 1024-qword wrap, the output loops' prime stores into the first slots)
behaves as in the kernel. Between the calls the driver applies what the call boundary does: windLoop's exit `vi8 = 3`,
the main call's first FMEQ reading the prime call's last (p12) flags, and its entry normalisation of vf2 / vf3 / vf11 /
vf27 / vf28 (an unchecked ADD / SUB can leave a denormal: kself found the missing re-normalisation); the output loops'
`vi1 = 32767`. Values: windTag uses the kernel's FastOps / ExactOps per pass (one test, exact redo); the others the exact
operations of their kernels (`x::madd` / `mul` / `add` / `mn` / `mx` / `ftoi4`; the output loops the Op form's: operands
normalised on read, `maddcM` / `clampv`, the stored register values kept as stored). MAC flags: windTag returns the
last FMAC's flags like windLoop (compared under KCHECK); outTag returns the last FMAC's raw result and DEST mask for
`Op::macLast`. Undo: windTag as before (no log), tagX takes the snapshot as the generic calls of these kinds did, outTag
logs both calls' store blocks (`logLoop`, lit pattern) as unlit11Tag.

New KCHECK ids (`GOW_VU1PKT_TV` bits): 256 wind, 512 l7137, 1024 l66bf, 2048 l541e, 4096 o2438, 8192 o21f8, 16384
o2250. With these, KCHECK's `generic` list is empty in all three streams (no `nmisc::loop` call left on the typed path).

**kself** (`tools/vu1/pkt/kself.cpp`, `vu1pktKSelfTest` at the end of `ps2_vu1_pkt.inl`; part of fullcheck.sh, built by
`sync.sh pktcheck reccheck kself`): each typed form of this step against its oracle kernel on random register files and
VU memory (ordinary, zero, tiny / denormal, huge, exponent-255 and raw-bit floats, integer qwords for the ITOF inputs;
random slot, stride, count, MAC flags in), every qword, vf / vi / ACC / Q / I and the MAC flags compared. `KSELF_AB=0`
runs the kernels without their chunk path. 100000 cases (~12500 per form, 0x2438 / 0x21f8 included): 0 differing, x86 and
aarch64.

Checks on the commits of this step: fullcheck.sh (pktcheck, KCHECK, FORCE_DECLINE, reccheck all, kself) x86 + aarch64: 0
packets / carried qwords differing, kcheck-bad 0, forced declines all restored, reccheck 0 differ, kself 0 differing.

Still on the register file: kCullClip, the clipper (declines), the particle and movie programs (runFamily); step 3b
(each decoder's set-up from named values instead of the register file) and step 4 (the carried 16 KB block).

## Native packet path 9: the clip path's cull loop and tags typed (agent gow2-nat11, 2026-11-12; ext gow2-switch c837c68, `ps2_vu1_pkt_vtx.inl`)

Task 1 / 2 of the gow2-nat10 order: **kCullClip** (the clip path's cull_clip loop 0x0cd8-0x0e10, kinds 3 / 11) as typed
per-vertex code, and the clip path's tag part (**nmisc::clipTags**, 0x0858-0x0908: 929 saved, the tag scan, per tag
its set-up + the cull loop) as typed code on named values. `nmisc::clipPath` is now `clipTags` + `clipTail` (0x0908 on:
the clipper test, the batch switch's set-up again, the callbacks: still the Op form); the typed decoders call
`tv::clipTagsChecked` + `nmisc::clipTail`, the family path (`runLit`) the Op form with `vu1hle::kCullClip` as before.
- `tv::cull` (Setup: the two clip scale rows scA = vf22 / scB = vf23, the view rows vf24-26 and translation vf27, raw and
  normalised; Pipe: the vertex window by role: view position vf29, next XYZ vf31, clip positions A vf30 / B vf15 (w =
  depth), the two before (vf16 / vf17), the negated xy (vf18 / vf19), the clip codes vi10 / vi11, their AND / OR vi8 /
  vi9, the flags vi1, the clip register). A vertex's code: behind (the depth's MAC sign, the old FMAND on B1's ring
  entry) = (outcode A << 6 | outcode B) & 0xfff, in front 3055 - (outcode -A << 6 | outcode -B) & 0xfff; a closing vertex
  stores ADC 0x8001 (AND of three codes != 0) or flags - 16384 and 929.z |= 2 (partly outside). The MAC / clip **flag
  rings and cycle counts are gone** on this path: the kernel's ring writers had no reader there (clipPath's rings were
  locals, discarded after the call; the clip register is the only flag state handed on, as a plain word).
- Values: `cull::run` = the kernel's deferred fast blocks (plain SSE, its bound checks ORed over the strip, a failed check
  or a full store log undoes the strip and redoes it with the exact operations: normalised operands, maddcM, clipValv).
- `tv::clipTagsT`: the tag scan and each tag's set-up (0x0c20: stride / count / matrix address from the tag qword, the
  rows from VU memory, vertex 0's view position, scB.xy = (64 * 65).xy * I, vf20 / vf21 / I) as locals feeding
  `cull::Setup` / `cull::Pipe`; the pipeline crosses tags as named values; the registers the code after reads are
  written once at the end. Same contract as clipTags (false: the run declines; stores logged first).

Checks: KCHECK id `ctags` (`GOW_VU1PKT_TV` bit 32768; KTIME as the others): the Op form + kCullClip on copies, every
qword, vf / vi / ACC / Q / I, the clip register and the result compared. kself case `cull`: kCullClip against
`tv::cullTag` (the register-file wrapper of cull::run) on random register files / memory / strides (-1 .. 5) / counts
/ clip words, half the cases with every register inside the fast bounds; a planted error (3055 -> 3054) showed in 1863 of
20000 cases. fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0 (ctags 732 / 1924 / 630
calls in vif_f1 / g1 / g2), forced declines all restored, reccheck 0 differ, kself 100000 cases 0 differing.

x86 speed (pkbench vif_g1, A B A B, typed us / run with ctags on / off): kind 3 1.14 / 1.13, 1.08 / 1.08; kind 11 2.16 /
2.22, 2.32 / 2.19: equal within the noise (cull::run is the kernel's own block structure; the set-up's Op round trips
were not the cost). Console: see status.md.

Still on the register file in the clip path: clipTail (0x0908-0x0c10, Op), strip1728 / the strip-clip output, the clipper
(declines, family).

## Native packet path 10: the polygon clipper on the typed decoders, fb1e98cc typed (agent gow2-nat12, 2026-11-12; ext gow2-switch fbd6d1a, `ps2_vu1_pkt.inl`, `ps2_vu1_pkt_vtx.inl`)

Task 1 of the gow2-nat11 order, first part: **no typed run declines any more** (the families run only the movie and the
particle programs: vif_f1 42, vif_g1 99 = 82 movie + 17 particle, vif_g2 60 particle of 5999 runs).
- **The clipper** (clip path with a triangle partly outside: 929.z bit 1 after the cull loop; kind 3's 8 runs in vif_g1,
  kind 31's 4 in vif_g2): `runUnlit<K>` now takes the whole flow runLit runs: `clipTail` with the packets (copy0940: the
  ITOP packet, the batch copied to 0 / 341 / 683 with every vertex's w word | 0xc000, 69.x / 69.z / 928.z / 929.z), then
  the **copy pass** on the copy (the decoder's q / base / vi13 moved to it, h69x / s928z = what copy0940 stored, vi7 = 0
  for the lit prologue's kinds: copy0940 puts vi7 into header bit 2): path A for the nmisc / lit kinds, 0x1120 -> 0x15d0 for
  the unlit entry 7ab32108 (kind 3: no matrix scale, its own loop noDivLoop twice on the registers: prime into 930 +,
  then in place; the strip test reads what it leaves, vi1 = 1049 = the output routine 0x20c8; no store to 82), then the
  strip clip test whose 0x1808 exits now run `nclip::polyClip` (the triangle clipped against the guard-band frustum, its
  polygon packet and kick) and 0x1540's restore, back to 0x1728, as runLit's state machine does. At 0x1318 (69.x bit 1)
  `nclip::secondPass` (the ITOP packet, the callbacks 0x13b0 / 0x13d0, 0x0110 on the original batch 69.z) and the
  **second pass** as the same decoder (`Cont`: the register file and MAC state the first pass left; no prologue, no
  sphere test, no clip path; the callbacks' loop for kinds with one, the lit kinds' own loop checked on vi15).
- The undo log of the clip path stays active through both passes (the strip block no longer resets it; the copy pass's
  noDivLoop calls log their store range first); runKind cuts the packets back to the run's start on any decline (the copy
  pass kicks before the decoder's own pk0). FORCE_DECLINE also forces the second pass of every kind (vif_g1 `t3.27:8`).
- **fb1e98cc** (nmisc loopKind 26, `nwind::loopFb1e`; kind 31's second pass reaches it through the callbacks, 24 calls in
  vif_g2) as `tv::tagX<tv::LFb1e>` (Setup: rows vf20-22, vf23 + 0, the colour scale / addend, I = 255.5; Pipe: vertex t
  loaded, t - 1 converted and transformed, t - 2 stored, in the kernel's load / store order). KCHECK / KTIME id `fb1e`
  (`GOW_VU1PKT_TV` bit 65536), kself case `fb1e`. With it KCHECK's `generic` list is empty again in all three streams.

Stats line: `clipper N (polyClip M)`: vif_g1 8 (12), vif_g2 4 (52). The copy pass's log fills on polyClip's single
stores, so these runs take the 16 KB snapshot (strip snapshot 8 / 4).

Checks: fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing (two first attempts showed the checks fail on
this path: the second pass with vi7 = 1 for kind 31 gave `packets differ 31:4`, the 0x15d0 path's stale store to 82 gave
`carried qw 328:12`), kcheck-bad 0, forced declines all restored (incl. the 12 clipper runs), reccheck 0 differ, kself
0 differing incl. `fb1e` (a planted error, I = 0x437f8001, showed in 3989 of 3997 kself `fb1e` cases and as KCHECK `fb1e` bad
4).

Still on the register file: the clipper code itself (nclip::polyClip / secondPass / copy0940, Op form), the copy pass's
noDivLoop (kernel, 8 runs), clipTail, strip1728, the decoders' set-up (step 3b), the carried 16 KB block (step 4), the
particle and movie programs (runFamily).

**The movie program** (kind 254, 0x0400: `iaddiu vi6, vi0, 128; xgkick vi6; E`; ext branch gow2-nat12 8ffbf7a): `runKind`
kicks the packet at qword 128 as the carried state holds it (`nrun::kick`), no register file (the family set vi6 on a
run-local VU1State the parser then discarded). vif_g1: 82 movie runs typed (stats `movie N`), exact; a planted kick of
qword 129 gave `packets differ 254:82`. With it the families run only the particle program (vif_f1 42, vif_g1 17, vif_g2
60 runs).

## Native packet path 11: the rest of the clip path typed (agent gow2-nat13, 2026-11-12; ext gow2-switch, `ps2_vu1_pkt_clip.inl`)

Task 1 of the gow2-nat12 order: **no register-file Op form left on the typed decoders' clip path**. New file
`ps2_vu1_pkt_clip.inl` (`vu1pkt::tv::tclip`, included by `ps2_vu1_pkt.inl` after `ps2_vu1_pkt_vtx.inl`). Each piece reads
the registers it needs once into named locals, works on those and VU memory (stores through the run's undo log), and
writes the registers the code after it reads once at the end (the decoders around them stay on their register file
until step 3b). The MAC state of the last FMAC goes back as (raw result, DEST mask) through `Op::macLast` (`tclip::Mac`).

| piece (Op form, still the oracle) | typed form | what it is | calls (vif_f1 / g1 / g2) |
|---|---|---|---|
| `nmisc::clipTail` (0x0908-0x0c10) + `nclip::copy0940` | `tclip::clipTail` + `tclip::copy0940` (`Copy`: the registers it leaves) | the clipper test (929.z bit 1: the batch copied to 341 / 0 / 683, w words \| 0x8000 + 0x4000, 69.x / 69.z / 928.z / 929.z, the ITOP kick), the batch switch's set-up again (first tag, rows vf20-23, vf3 = row0², MAC), the callbacks | 732 / 1924 / 634 |
| `nmisc::moduleCall` (the callbacks' trampolines) | `tclip::tramp` | `jr / jalr vi14` + NOP / `iaddiu / isubiu` in the delay slot; the target register through the caller's named locals (`reg(r)`) | (inside clipTail / secondPass) |
| `nclip::polyClip` + `restore1540` (+ `nwind::windTest`, `loop20e8`, `nwind::loop2190 / 1f90 / 1ff8`) | `tclip::polyClip` (isect / plane / outLoop lambdas), `tclip::restore1540` | the polygon clipper: winding test, the list 1004-1006, six guard-band planes, intersections in barycentric coordinates, the GIF packet into 1897 - vi13, the module's output loop, the kick; 0x1540's restore | - / 12 / 52 |
| `nclip::secondPass` | `tclip::secondPass` | 0x1350: the ITOP packet again, vi7, the callbacks, 0x0110 on the original batch | - / 8 / 4 |
| `nlit::Op::strip1728` | `tclip::strip` | the strip clip test 0x1728-0x17f8 / 0x1bc8 (codes, ADC, -> 0x1808) | 832 / 1220 / 56 |
| `nrun::noDivLoop` (kind 3's copy pass, 0x15d0) | `tclip::noDiv` (`NoDivSetup`: rows + translation; `NoDivPipe`: the vertex in flight by stage) | 7ab32108's loop: transform without divide, ST itof12, RGBA itof0 | - / 16 / - |

polyClip's working set is named by register (f1 .. f14, f31, i1 .. i15: the clipper reuses its registers for several
roles; the roles are in the Op form's comments, `ps2_vu1_nat_clip.inl`); vf15-17 (the triangle) and vf20 / 21 are read
only. The trampoline decoder takes any target register but vi14 (the Op form's rule), so a random code's callbacks
behave as the Op form's (kself found the first version declining on vi12 / vi14 sources).

Checks: KCHECK ids (`GOW_VU1PKT_TV` bits) ctail 131072, strip 262144, poly 524288, pass2 1048576, nodiv 2097152 (`opChecked`:
the Op form on copies of the register file, the block, the packets and its own undo log; result, decline pc, pc, every
qword, vf / vi / ACC / Q / I / P, the clip register, the packets and the MAC state compared; nodiv through `checked`). kself
cases `ctail`, `poly`, `pass2`, `strip`, `nodiv` (random register files / memory / code: every code pair a trampoline
word or a random one; 928.x one of the four output routines; triangles in a small range half the time). Planted errors
(KCHECK): ctail vi9 + 1: 732 / 1924 / 634 bad; poly an isect outcode + 1: 16 / 68; pass2 vi3 -8207: 8 / 4; strip vi3 = 62: 832 / 1220 / 56; nodiv
RGBA itof4: 16; kself with all five planted: 3513 of 20000 cases differ. fullcheck.sh x86 + aarch64: 0 packets / carried
qwords differing, kcheck-bad 0, forced declines all restored, reccheck 0 differ, kself 100000 cases 0 differing (ctail
704, poly 4992, pass2 152, strip 6634, nodiv 6486 compared).

Still on the register file: the decoders' set-up (step 3b), the carried 16 KB block (step 4), the particle program
(`npart::Run`, kind 255: a pc state machine on a private register copy carried across runs, `Session::partRegs`).

## Native packet path 12: the particle program typed, its carried state named (agent gow2-nat14, 2026-11-12; ext gow2-switch 5e30b77, `ps2_vu1_pkt_part.inl`)

Task 1 of the gow2-nat13 order. The particle program (kind 255, the MPG'd second microprogram, entries 0x00 / 0x18) ran
as `vu1nat::npart::Run`: hand-written native blocks, but on a private copy of the whole register file (`rf[32]`,
`rvi[16]`, ACC / I / Q / P / clip), loaded from and stored back to a `VU1State` that the packet path carried from one
particle run to the next (`Session::partRegs`, `Game::partRegs`). New file `ps2_vu1_pkt_part.inl`
(`vu1pkt::tv::tpart`, included by `ps2_vu1_pkt.inl` after `ps2_vu1_pkt_clip.inl`) runs it on named values.

**What carries between runs** (`tpart::Carry`): only the GIF packet double buffer, `buf` (vi13: the buffer the next
element builds into, 563 <-> 793), `wr` (vi11: its write pointer) and `tag` (vi7: the last tag, EOP set on it before
the kick). Entry 0x00 sets all three to 563; 0x18 continues on the run before's. Every other value the program reads it
computes in the same run before reading it (checked: reccheck feeds the typed form only vi13 / vi11 / vi7 of the
recorded register files; kself runs the oracle on fully random register files):

| typed value | was | what it holds | set |
|---|---|---|---|
| `mat0`-`mat3` | vf24-27 | the world matrix rows (0-3(TOP)), scaled by `scale` for all but 0x16d8 / 0x19f8 | set-up |
| `proj`, `projOff` | vf28, vf29 | projection (4(TOP)), its offset row (5(TOP); w cleared by the elements) | set-up |
| `scale` | vf19 | the size row (6(TOP); zw cleared by the elements) | set-up |
| `c14`-`c18` | vf14-18 | builder constants (22.z(TOP) + 0..4; 0x13d0 computes c15.xyz, 0x1ed0 / 0x1d08 c18.xy; snippet 0x0d10 reloads c17 / c18) | set-up |
| `seed` | vf30 | the random generator's state (20(TOP), advanced per random key) | run |
| `el`, `end`, `stride`, `drawn` | vi10, vi9, vi8, vi6 | element pointer / end (21.xy + TOP), element size (22.w), elements built | run |
| `age`, `p` | vf31, P | the element's age terms (t, t^2/2 ..; age.w = P for snippet 0x07d8), EEXP of age.z | element |
| `kp`, `op` | vi2, vi3 | key / track data pointer, track output pointer (265+) | element |
| `elemPc` | vi14 | the builder's element routine (stored to 22.x, read back per element) | set-up |

Everything else (vf1-13, ACC, I, Q, the clip flags, the MAC flag of the age test) is a local of the block that uses it:
the key lists (`keyCopy` / `keyRandom` / `random`), the tracks and their twelve snippets, the eight set-ups and the
eight element routines (`point` 0x1128, `sprite` 0x1488, `facing` 0x1748, `axes` 0x1a68 with `quadFrom` /
`quadCorners`, `dot` 0x0ea0, `streak` 0x0f88, `strip2` 0x1f78, `strip1` 0x1db0). The operations and their order are the
oracle's (operands normalised, results clamped, RZ + FTZ by the caller), so the result is the same bit for bit.

The packet path (`vu1pkt::runFamily`) takes kind 255 through `runPartTyped` (as runNative around npart::run: the tls
undo log, `GOW_VU1NAT_PART_DECLINE` / `GOW_VU1NAT_FORCE_DECLINE`, the Carry written only when the run is kept) on
`PartState::carry`; `PartState::regs` (the register file) is kept only for the oracle: `GOW_VU1PKT_TV` bit 22
(4194304, KId `part`) clear runs `npart::Run` on it as before, KCHECK runs it on copies first (block, packets,
registers) and compares the result / decline reason, every qword, the packets and the Carry against its vi13 / vi11 /
vi7 (the oracle's result kept). `vu1pktRunRec` (reccheck) builds the PartState from the record: regs = the recorded
registers, Carry = their vi13 / vi11 / vi7.

Checks: KCHECK id `part` 42 / 17 / 60 runs (vif_f1 / g1 / g2), 0 bad; reccheck kind 255
(GOW_VU1PKT_FAMILY=1: the typed form on the Carry of the recorded register files against the old path on the whole file):
396 records in the nine recordings, 0 packets / carried qwords differing; pktcheck with bit 22 clear (the oracle path,
`GOW_VU1PKT_TV=0x3FFFFF`) unchanged; kself case `part` (the program's header, key lists, tracks, set-ups and snippets
from its own addresses or random ones, random register file / memory incl. denormal / Inf / NaN, gates and GoW1 / GoW II
constants random, the double buffer real or random): 4711 of 100000 cases compared, 0 differing. Planted errors: the
Carry (tag + 1) shows in every KCHECK run; the sprite's LOI constant, snippet 0x0668's age lane and strip1's track
pointer give KCHECK part bad 42 / 12 / 60; kself with all four planted: 885 of 20000 cases differ. fullcheck.sh x86
and aarch64: both 0 packets / carried qwords differing, kcheck-bad 0, forced declines all restored, reccheck 0 differ, kself 0 differing.

## Native packet path 13: the decoders' set-up typed (agent gow2-nat15, 2026-11-12; ext gow2-switch 7ca22d0 / e5ec676 / d923692, `ps2_vu1_pkt_setup.inl`)

Step 3b of the order, first part. runUnlit<K> (every typed decoder: 3d0d1206 / 7ab32108 / the nmisc and nlit entries)
computed its whole set-up on a run-local register file through `nlit::Op`. New file `ps2_vu1_pkt_setup.inl`
(`vu1pkt::tv::tset`, included inside namespace vu1pkt by `ps2_vu1_pkt.inl` after namespace d3) runs the set-up pieces
on named values: each piece takes its inputs as named values (the batch, the ITOP header buffer, the run's TOP / ITOP /
slot, or the values the piece before left), computes them with the Op form's operations in its order (operands
normalised on read, results clamped, `vu1n::maddcM` for the FMACs, the same MAC flag helpers), and only at its end
writes the registers the code after it still reads (`putPro` / `putA` / `put1120`: the hand-off until the loops and the
clip path take the named values themselves).

| piece (Op form kept as the oracle) | typed form | what it computes | calls (vif_f1 / g1 / g2) |
|---|---|---|---|
| prologue + sphere test (entry .. 0x0388), `tset::proOp` | `tset::pro` -> `Pro` | slot / batch / tag address / header flags / matrix offset / prime count / the generic entries' vi14 / vi15, the tag and the matrix rows, row 0 squared, the bounding sphere's view centre and scaled radius, plane pairs 1 / 2 (64 / 65 / 67 / 68) and the verdicts inside pair 1 / pair 2 | 5957 / 5908 / 5943 |
| path A (0x03a0-0x0838), `tset::pathAOp` | `tset::pathA` on `SetA` | the header flag bits, colour scale / addend (76-78), the lights (70-75: colours, ambient, the light colour matrix, the ERSQRT / RSQRT terms, the light rows through both matrices), the second matrix (16(ITOP + tag.w)), the ST rows, texGen, 0x0740's adds, the vertex scale rows (64-66) and the matrices scaled by them, or 0x11d0's stride word; the stores 79-85 | 5063 / 3572 / 4235 |
| 0x1120 (the unlit entries with the header sign), `tset::p1120Op` | `tset::p1120` on `Set1120` | the vertex scale rows (64-66, the depth scale) and the matrix rows scaled by them, the ST rows; 0x15d0 (the clipper's copy pass): 65.xyz only | 318 / 56 / 800 |

`SetA` names the values by role (tag, scale rows s2 / s3, light colours lc[3], lit colour scale, ST rows A / B, ambient,
second matrix m2[4], light rows lr[3] / lr2[3], texGen offset, matrix m[4], light colour matrix lcm[3], colour scale /
addend, ACC, I / Q / P, the MAC state); its integers stay named by register (i1 .. i15, as polyClip's). secondMatrix /
lightRows3 / scaleRows4 have value forms now (`nlit::Op::secondMatrixV` / `lightRows3V` / `scaleRows4V`; the member
functions call them), shared by the Op form and the typed form (the groups' FastOpsF / FastOps / exact redo unchanged).
The second matrix's FMACs leave the decoder's MAC state alone in both forms (the Op form ran it on a second Op).

Checks: KCHECK ids (`GOW_VU1PKT_TV` bits) `pro` 23 = 8388608, `seta` 24 = 16777216, `s1120` 25 = 33554432: the Op form on
a copy of the register file (and MAC state), the typed form + put on the real one; every register, ACC / Q / I / P, the
MAC state, the result / decline reason and the piece's outputs (sphere verdicts, 69.x / 928.z, the stores 79-85, the path
flags, 0x15d0) compared, the oracle's kept. kself cases `pro` (random batch / ITOP qwords incl. denormal / Inf / NaN,
slot, TOP / ITOP, entry kind, prime count, 69.x, second pass), `seta` (random register file incl. header flags / ITOP /
P, the MAC state in, a random ITOP buffer, stride word, fullSetup) and `s1120` (random register file, ITOP buffer, tag,
tag count, copy pass). Planted errors: pro (pair 2's offset z, 928.z + 1 on odd TOP): KCHECK pro bad 5461 / 5480 / 5261,
kself 863 of 20000 differ; seta (texGen offset sign, the RSQRT argument lane, the MAC mask of scaleRows4): 3048 / 3500 /
2173, kself 605 of 20000; s1120 (vf2.w = 1 + 2^-23): 318 / 48 / 800, kself 464 of 20000. With the TV bits 23 / 24 clear
(the Op forms): pktcheck unchanged. fullcheck.sh x86 + aarch64 on each commit: 0 packets / carried qwords differing,
kcheck-bad 0, forced declines all restored, reccheck 0 differ, kself 100000 cases 0 differing.

Still on the register file: the per-tag set-up of later tags (0x0e30 / 0x1030, inside the lit / generic loops' tag walk),
the clip path's pieces (they read the registers the set-up's put wrote), the loops' set-up structs (`vtxSetup(r)` and the
tv forms on VU1State), the second pass (Cont: the first pass's whole register file), the carried 16 KB block (step 4).

## Native packet path 14: the later tags' set-up typed (agent gow2-nat16, 2026-11-12; ext gow2-switch 5bdfa4f, `ps2_vu1_pkt_setup.inl`)

Step 3b of the order, second part. A multi-tag batch runs a set-up per later tag inside runLit's tag walk; runUnlit<K>
ran it on the register file through `nlit::Op`. `tv::tset::tagT` (same file as path 13's pieces) runs it on `SetA`
(path A's named values) from a `TagIn`: the tag (q[t]), its slot address (base + t), the merged NLOOP of tags 0 .. t,
the first tag's 82 and 79-81 / 83-85 as this run staged them, and the two cases of the batch (full set-up or not,
0x11d0). Per tag: getA, tagT, putA (the hand-off: the loops still read the register file).

| case | what it computes |
|---|---|
| full set-up (lit / generic tag walk) | 0x1278: vi5 = the tag's word, vi13, vf1 = the tag, vi1 = the merged NLOOP; 0x0e30: MTIR of tag.w + ITOP, the tag's matrix rows (16 + tag.w of the ITOP buffer), ERLENG of row 0, the header flag bits into vi1 / 3-6 / 9 / 11, ITOF of tag.w, the second matrix when vi6 < 0 (rows from VU memory at 16 + vi11; its FMACs leave the decoder's MAC state alone, as the Op form's own Op); 0x0f20: vf10 = 82, with vi3 < 0 the light colours from 79-81 and the light rows through both matrices; 0x0fd8: the ST rows, texGen when vi1 < 0; 0x1030: the stride word into vi4-6, then either 0x11d0 (vf3 = 83 from memory) or the scale rows from 83-85 and the matrix (and with vi7 < 0 the second matrix) scaled by them |
| without full set-up | the tag's matrix rows and 0x1030's scaleRows4 with the first tag's 83-85 |

Checks: KCHECK id `stag` (`GOW_VU1PKT_TV` bit 26 = 67108864): the Op form `tset::tagOp` (the decoder's old lines) on a
copy of the register file and MAC state, the typed form + putA on the real one; every register, ACC / Q / I / P and
the MAC state compared, the oracle's kept. kself case `stag` (random register file incl. denormal / Inf / NaN, MAC state
in, random ITOP buffer and VU memory, tag, slot, NLOOP, 79-85, both cases). Planted errors (scale-row operands swapped without the full set-up, 0x11d0's 83 read as 84, the second matrix's last memory row + 1): KCHECK stag bad 7095 / 6044 / 8048, kself 715 of 20000 differ. With TV bit 26 clear (the Op form): pktcheck unchanged. fullcheck.sh x86 + aarch64: 0 packets / carried qwords differing, kcheck-bad 0 (stag 7707 / 6100 / 8546 calls), forced declines all restored, reccheck 0 differ, kself 100000 cases 0 differing (stag 4939).

What still reads the register file in runUnlit<K> (the hand-off cannot go before these take named values, and each
has an exact fallback on the register file that would need the same inputs): the typed loops (`tv::tagT<Lit / Skin /
Skin28>`: `K::setup(s)` reads vf8 / 11 / 16-18 / 20-23 / 27-29 / 31, `K::entry(s)` the set-up's leftover vf1 / 3-5 / 7 /
ACC, `K::exit` writes registers the next tag's set-up reads), their exact fallbacks (`nlit::*LoopT` on the register
file), the generic loops (`nmisc::loop` on an Op over the register file) and the family kernels behind `tv::checked`,
the unlit vertex loops (`vtxSetup(r)`: vf8 / 9 / 20-23 / 30 / 31), the clip path's typed pieces, the second pass (Cont),
the carried 16 KB block (step 4).

## Native packet path 15: the run's named values through the lit / skin / skin28 and unlit vertex loops (agent gow2-nat17, 2026-11-12; ext gow2-switch, `ps2_vu1_pkt_setup.inl`, `ps2_vu1_pkt_vtx.inl`)

Step 3b of the order, third part: one set of named values kept for the whole run. A run on path A (not 0x1120) whose
loop is lit / skin / skin28 (`kLoopLit` / `kLoopSkin` / `kLoopSkin28`) or one of the unlit vertex loops (div, noDiv,
colDiv, posAb, unlitAb) keeps path A's `SetA` (`ra` in runUnlit<K>) from path A to its end; the register file `r` is
only the base state of the oracles' local copies. Per run: no putA after path A, no getA / putA per later tag, one putA
before the strip clip test (its one reader of the registers; a run without it hands nothing back).

| piece | named form | oracle / fallback |
|---|---|---|
| path A | `pathAChecked(..., &ra)`: the typed result goes to `ra`, the registers are not written | KCHECK seta as before (the Op form's result read back into `ra`); TV bit 24 clear: the Op form, then getA |
| later tags' set-up | `tagCheckedA(ra, r, ...)`: tagT on `ra` | tagOp on a register file built from `ra` (putA into a copy of `r`), KCHECK id stag |
| lit / skin / skin28 loops | `tv::tagT<K, SetA>` (`loopA`): `OnA<K>::setup / carry / entry / exit` name which value of SetA each input is (e.g. lit: light rows `lr`, colour matrix `lcm`, matrix `m`, MAX floor `t11`, colour addend `colAdd`, ST row `stB`; the prime pass's leftovers `tag` / `acc` / `lc[0..1]` / `colLit` / `s3`) and what the loop leaves (into the same values: what the next tag's set-up and the strip clip test read) | the kernel (`nlit::*LoopT<true>`) on a register file built from `ra`: the KCHECK oracle (ids lit / skin / skin28, "(named)" in the messages) and the exact fallback where the typed form declines (none in the recordings: typed = calls) |
| unlit vertex loops | `vtxSetupA(ra)`: matrix rows, ST rows, colour scale / addend | (pktcheck: the packets) |
| the loop driver | vi2 / 3 / 4 / 5 / 9 / 11 / 14 and 0x1268 / 0x1440 (`after1218`) on `ra.i` | |

`tagT<K, St>` (ps2_vu1_pkt_vtx.inl) is the same vertex code for both states: `kSetup / kCarry / kEntry / kExit` take
K's register forms for `VU1State` and `OnA<K>` for `SetA`; the integer registers through `tvi(s)`.

Switch: `GOW_VU1PKT_TV` bit 27 (134217728, `kKRunA`, "runa" in the kernel line: named runs / runs) clear = the
register-file flow as before.

Checks: fullcheck.sh x86 + aarch64 (below), KCHECK runa 4561 / 2633 / 3773 named runs (f1 / g1 / g2), lit / skin /
skin28 kcheck-bad 0. kself case `runa` (random register file incl. denormal / Inf / NaN and memory: getA, tagT<K, SetA>,
putA against the kernel on the register file; V 3-5 and declining forms; ~4.5 % of the cases). Planted errors: lit's
exit vf3 from the dot products' MAX (KCHECK lit bad 1327 / 104 / 1090), skin28's entry vf8 from vf5 (KCHECK skin28 bad
3089 / 7244 / -), together kself 580 of 20000 differ; vtxSetupA's translation row from row 2: pktcheck f1 2301 packets
differ.

What still reads the register file (next): the 0x1120 path (Set1120 + the prologue's values: vtxSetup of its noDiv /
unlit loops, p15d0's noDivLoop), the wind loops (`tv::windTag` / `nmisc::windLoop` on `r`), the generic loops
(`nmisc::loop` on an Op) and the family kernels behind `tv::checked` there, the clip path's typed pieces (clipTags /
clipTail on `vc`), the strip clip test and the second pass (Cont holds a whole VU1State), the carried 16 KB block
(step 4).

## Native packet path 16: the wind loops, 0x1120 and its copy pass, the generic loops on the run's named values (agent gow2-nat18, 2026-11-12; ext gow2-switch, `ps2_vu1_pkt_setup.inl`, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt_clip.inl`)

Step 3b of the order, fourth part: more runs keep one set of named values (`SetA`, `ra` in runUnlit<K>) from their set-up
to their end, and more loops run on it instead of the register file.

| piece | named form | oracle / fallback | TV bit / KCHECK id |
|---|---|---|---|
| wind / wind-swap loops (one tag) | `tv::windTag<Swap, SetA>` through `tset::windA`: `WindIO<SetA>` names the loop's registers (vf1 tag, vf2 s2, vf3 s3, vf4 / vf5 lc[0] / lc[1], vf7 colLit, vf11 t11, vf20-23 m, vf27 / vf28 lcm[0] / lcm[1], vi1-8, ACC, Q, I); the MAC state in and out through `macOf` / `setMacOf` (SetA's macR / macM) | the two `nmisc::windLoop` calls on a register file from the values (`loopA`), KCHECK id wind "(named)" + the MAC flags | bit 29 (536870912) "rwind" |
| 0x1120 path (unlit entries K 2 / 3, header sign) | the run's values from the prologue's (`tset::proA`: what putPro writes, the rest zero; vi10 as the code after the prologue left it) while nothing else wrote the registers (no second pass, no clip path, no module callbacks), else from the registers they leave (getA: the clip path / second pass still run on the register file); `tset::p1120A` (p1120 on SetA's values) | KCHECK id r1120: proA against the registers putPro and the code after it left; `p1120CheckedA`: p1120Op on a register file from the values (KCHECK id s1120 "(named)") | bit 28 (268435456) "r1120" (calls = named 0x1120 runs, typed = from proA) |
| the div / noDiv loops of 0x1120 | `vtxSetupA(ra)` | (pktcheck) | bit 28 |
| 0x15d0 (the copy pass of the unlit entries) | `tset::p15d0A`: the integer set-up on `ra.i`, both passes through `tclip::noDiv<SetA>` (`NoDivIO<SetA>`: vf1-5 / 7 / 8, ACC, vf20-23) via `noDivA` | `nrun::noDivLoop` on a register file from the values (KCHECK id nodiv "(named)") | bit 28 |
| generic loops (`nmisc::loop` by its code hash, K 7 / 19-35) | the loop driver's integers on `ra.i`; ad23 / f46 / 3ee4 / 3ee4-div (nmisc kinds 31 / 22 / 32 / 33, one pass deep) as `tv::tagT<K, SetA>` (`OnA<Ad23T<Div>>` / `OnA<Ee4T<Div>>`) texDiv (kind 1, two deep) as `tv::texDivTag<SetA>` (`TexDivIO<SetA>`) and 7137 / 66bf / fb1e / 541e (kinds 17 / 27 / 26 / 11) as `tv::tagX<K, SetA>` (`XIO<K, SetA>`) through `tset::checkedA` (tv::checked's semantics on SetA: false = the generic call path) | the kernels' two calls on a register file from the values (KCHECK ids ad23 / f46 / 3ee4 / texdiv / l7137 / l66bf / fb1e / l541e "(named)"); every other generic loop (the plain nmisc::loop calls: none in the three recordings) still runs its register form on a register file built from the values (`onRegs`) until it has a named form | bit 30 (1073741824) "rgen" |

`windTag` and `tclip::noDiv` are now templates over where the state lives (`WindIO<St>` / `NoDivIO<St>`: VU1State or
SetA); the vertex code is one. The strip clip test stays the one reader of the registers (one putA before it, also
after 0x15d0).

With this every path-A run is a named run (KCHECK runa = seta: 5063 / 3572 / 4235 on f1 / g1 / g2; before 4561 / 2633 /
3773), and every 0x1120 run (r1120 294 / 25 / 780 of 318 / 56 / 800 from the prologue's values, the rest after the clip
path / a second pass from the registers). The register flows stay as the oracle (TV bits 27-30 clear).

Checks: fullcheck.sh x86 + aarch64 (0 packets / carried qwords differing, kcheck-bad 0, forced declines restored,
reccheck 0 differ, kself 100000 cases 0 differing); new kself cases rwind (windTag<Swap, SetA> vs the windLoop calls),
rnodiv (noDiv<SetA> vs nrun::noDivLoop), r1120 (proA vs putPro on random prologue inputs; p1120A vs p1120Op), rgen
(tagT<Ad23 / F46 / Ee4T<Div>, SetA> , texDivTag<SetA> and tagX<7137 / 66bf / fb1e / 541e, SetA> vs the kernels' two calls), random register files and memory incl. denormal / Inf /
NaN. Planted errors: WindIO<SetA>::exit vf11 from the edge, NoDivIO<SetA>::entry vf4 / vf5 swapped, proA's vf6 from 67,
p1120A's vf6 written to vf5, p15d0A's vi14 from 928.y: KCHECK wind bad 192 / - / 96, nodiv 16 (g1), r1120 294 / 25 /
780, s1120 318 / 56 / 800, pktcheck g1 15 carried qwords differ, kself 2302 of 20000 differ; OnA<Ad23T>::exit vf6 from
vf5, OnA<Ee4T>::setup vf27 from vf28: KCHECK ad23 2134 (f1), f46 2415 (g2), 3ee4 18 / 24, kself 682 of 20000 differ; TexDivIO<SetA>::exit vf4 from vf5: KCHECK texdiv 939 (g1), kself 151 of 20000 differ; four XIO<K, SetA> errors (7137 exit vf6, 66bf vf11, fb1e vi1, 541e entry vf7): KCHECK l7137 27 / 36, l66bf 18 / 50, l541e 6, fb1e 12, kself 336 of 20000 differ.
With TV bits 28-30 clear: pktcheck / KCHECK unchanged.

What still reads the register file (next): the plain `nmisc::loop` calls of a generic loop
no typed form takes (an Op on a register file from the values; none in the recordings), the clip path's typed pieces (clipTags /
clipTail on `vc`: then proA can be the source of every run and path A's getA goes), the second pass (Cont holds a whole
VU1State), the strip clip test and its output pass (`vm` on `r`), the hand-offs putPro / putA (pathAChecked's typed form
still starts from getA of the registers putPro wrote), the carried 16 KB block (step 4).

## Native packet path 17: the run's state in its named values from the prologue on, the clip path on them (agent gow2-nat19, 2026-11-13; ext gow2-switch, `ps2_vu1_pkt.inl`, `ps2_vu1_pkt_setup.inl`, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt_clip.inl`)

Step 3b of the order, fifth part. Until now the prologue's typed form wrote its results into the run's register file
(`putPro`) and every run whose prologue was followed by the clip path, the second pair's module callbacks or path A read
them back (`getA`). Now a run (not a second pass) keeps its state in `SetA` (`ra` in runUnlit<K>) from the prologue on:

| piece | named form | oracle (KCHECK) | TV bit / KCHECK id |
|---|---|---|---|
| prologue + sphere test | `tset::pro` only (`proChecked(..., &live)`: no putPro outside KCHECK), the run's values from `tset::proA` | `proA` against the registers putPro and the Op form left (`sameRegs`) | bit 31 (2147483648) "rpro" |
| path A | starts from `ra` (`pathAChecked`'s `seed`; the Op form / its KCHECK copy get the values through putA first) | as before (seta) | bit 31 |
| 0x1120 | starts from `ra` (also after the clip path: r1120 typed 318 / 48 / 800 of 318 / 56 / 800, the rest second passes) | as before (s1120) | bit 31 |
| the second pair's callbacks (0x02c8-0x02f8, generic / lit entries) | `tset::pairCallsA`: `tclip::tramp` on `ra.i` | `nmisc::moduleCall` twice on a register file from the values | bit 32 (2^32) "rclip" |
| the clip path's tags + cull loop (0x0858-0x0908) | `tv::clipTagsT<SetA>` (`tset::clipTagsCheckedA`) | `nmisc::clipTags` on a register file from the values and a copy of the 16 KB block (its MAC state not compared: the clip tail overwrites it) | bit 32 |
| the clip tail (0x0908-0x0c10, copy0940, callbacks 0x0be0 / 0x0c00) | `tclip::clipTailS<SetA>` (`tset::clipTailCheckedA`; MAC state = macLast(7, vf20 squared)) | `nmisc::clipTail` on copies (registers, memory, packets) | bit 32 |

How a typed piece runs on either state: `clipTagsT<St>` / `clipTailS<St>` reach the registers by number through `rv<K>`
/ `wv<K>` / `tvi` / `racc` / `wacc` / `rclip` / `wI` (and `cullEntry`): the VU1State forms in `ps2_vu1_pkt_vtx.inl`, the
SetA forms in `ps2_vu1_pkt_setup.inl` (`vfA<K>`: register number K -> the SetA field that holds it, a compile-time
mapping, so on SetA these are plain field accesses). SetA got the clip flag register (`clip`; getA / putA / sameRegs
carry it).

The register file is built from the values (`liveRegs`: putA) only before a register form that still reads it: a run that
is not named (`named` false: TV bits clear, a loop without a named form), the Op forms with their TV bits clear. The
`clipCheckedA` wrapper is the oracle pattern: the Op form on a register file built from the values (putA into a copy of
the run's base registers) with copies of the 16 KB block, the packets and an undo log of its own; memory, packets, every
register incl. CLIP, the MAC state, the result and the decline pc compared, the oracle's result kept (read back into
the values).

`GOW_VU1PKT_TV` and the KCHECK counters are 64 bits / 48 ids now (ids past 31: bit 32 = rclip).

Checks: KCHECK rpro 5957 / 5900 / 5939 (every first pass), rclip 1476 / 4043 / 1268 (ctags + ctail + pair calls)
on f1 / g1 / g2, kcheck-bad 0; plain pktcheck (no KCHECK) 0 packets / carried qwords differing; kself new cases rpro
(random prologue inputs: proA + pathA against putPro + the Op form pathAOp) and rclip (clipTail / clipTags / the pair's
callbacks on SetA from a random register file and memory against their Op forms; vi13 = vi2, so clipTags walks at
most its scan's 65 tags: a random vi13 made the aarch64 kself take hours under qemu); fullcheck.sh x86 + aarch64 on each
commit (ext 56e49df, 5a8c1ad). With TV bits 31 / 32 clear: pktcheck unchanged. Planted errors: proA's vi13 ^ 1: KCHECK rpro bad 4343 / 1476 /
3617, plain pktcheck 528 / 1846 / 223 packets differ, kself 1396 of 20000; pairCallsA vi15 - 4: KCHECK rclip 12 / 195,
kself 24 of 20000; `vfA<2>` -> s3 and cullEntry's code from vi9: KCHECK rclip 729 / 1914 / 624, kself 55 of 20000
(memory qwords and vf2). (Two first plants, cullEntry's vf16 from vf17 and the clip tail's MAC mask 3, were dead:
the cull loop rewrites vf16 before use, the squares' z lane sets no sign / zero flag.)

What still reads the register file in the shipped path (next): the strip clip test and its output pass (one putA, then
the 0x12b0 / 0x16a8 / 0x1bb0 / 0x1570 code on `vm`, tv::stripChecked / polyClipChecked / outTag / unlit11Tag on
VU1State), the second pass (Cont holds a VU1State: the 8 g1 0x1120 runs and the pass2 runs), the register forms behind
`onRegs` (plain nmisc::loop kinds: none in the recordings) and the exact fallbacks where a typed form declines.

## Native packet path 18: the carried state as a typed layout, the run scratch (agent gow2-nat20, 2026-11-13; ext gow2-nat20 fe7f3c6 / 5b538cb / 8fc90a1 / 51cbd17 (rebased on gow2-switch 4239a4b), `ps2_vu1_pkt_carry.inl`)

Step 4 of the order: what the typed packet path carries from one run to the next, measured, named and proven.

**Measurement** (`tools/vu1/pkt/carrymap.cpp` + `carrysum.py`, vif_f1 / g1 / g2, 18000 runs): for every run, each qword
its UNPACKs left as the run before left it is poisoned (all bits inverted, and xor 0x00800001; groups of 16, then single
qwords, then lanes) and the oracle family's result (ok, packets, memory) compared. What a run reads from earlier runs:

| reader | carried reads | written by |
|---|---|---|
| main-program kinds 2-35 | their input slot TOP + 0 / 341 / 683, +0..+245 (~230 qw): mostly vertex streams an earlier run's UNPACKs left there and the game does not resend, plus the run's own in-place outputs; their ITOP header buffer +0..+78 | UNPACKs of earlier runs (most), earlier runs' stores |
| particle program (255) | its own layout over qw 0..927: set-up from TOP, key lists / tracks, the GIF double buffer 563 / 793 (.zw of +2..+8 from the run before) | UNPACKs, its own stores |
| movie program (254) | its packet at qw 128..142 | before the recordings |
| kinds 3 / 31 (the clipper) | 930.w, 967.w | never written in the recordings (constants) |

Nothing else: 928 / 929 and 931..1023 (967 aside) are written before they are read in every run. pktcheck had taken
930..943 as dead (`PKT_POISON=928-943` xors only bits 0 / 23 and missed 930.w); it now compares 930.w / 967.w.

**Layout** (`ps2_vu1_pkt_carry.inl`): the three input regions and the two header buffers are exactly qw [0, 928) by VU
address, so the carried state is that range as five typed buffers at their own addresses, static_asserted:
`Carry { InBuf in0; HdrBuf hdr0; InBuf in1; HdrBuf hdr1; InBuf in2; }` with `HdrBuf { pkt[16] (header GIF packet), mat[48]
(+16 matrix rows / lights), sphA, sphB, sphC, amb, lc2, flags (+69: .y entry, .x flags), lc[3], lcm[3], colLit, colAdd, colScale, clipSave[3] (+79..81),
scale[4] (+82..85), rest[9] }`, `CarryK` (930.w / 967.w), `RunScratch { shared[16], work[80] }` (928..1023), `RunMem` =
Carry + scratch (the decoders' address space). The particle program's layout is `tv::tpart::Layout` (set-up offsets,
key lists, tracks, the double buffer), the movie's `Carry::moviePacket()`. Separate storage with per-run copies of the slot and header was
not built: ~10 KB of copies per run (~1 ms per frame on the A57) for the same data, the decoders still address it flat.

Named reads / writes (after gow2-nat19's 5a8c1ad, ext gow2-nat20 51cbd17): every header-buffer access of the typed path: classify / vu1pktEntry (`entry()`), runUnlit's prologue inputs, entry checks, header stores, undo logging and kick flag, `kickHeader`, the set-up functions (`pathA*`, `p1120*`, `tag*`: `const HdrBuf &`, the matrix rows through `row(16 + tag.w)`), kself's set-up cases; the movie kick; the particle run (`tpart::Layout`). No raw `H[n]` is left in the typed path.

**Run scratch**: `carryEndRun` after every run (session, replay record, game) takes CarryK from the scratch;
`GOW_VU1PKT_CARRYPOISON=1` (tools, or a game check run) then poisons the whole scratch with a NaN-like word per word,
and `carryBeginRun` puts CarryK back (or keeps what an UNPACK wrote there since). With the scratch poisoned between runs
nothing changes, so nothing but Carry + CarryK reaches the next run. `vu1pktCarried` reports only Carry + CarryK.
`GOW_VU1PKT_TV2` is the second mask of typed forms (GOW_VU1PKT_TV's bits are used up; default all on): bit 0 "carry"
clear = the old flow (the whole block carried, no CarryK hand-off). The shipped path costs two word loads per run.

Checks (x86 + aarch64): pktcheck 0 packets / carried qwords differing plain and poisoned; reccheck 181 lines 0 differ
poisoned (each record's scratch poisoned before its run); fullcheck.sh poisoned (KCHECK, forced declines, kself
unchanged). Planted errors: CarryK not put back: pktcheck g1 8 packets differ (kind 3's clipper runs) + carried 930 / 967
in every run; carried qwords 100.y / 300.w poisoned with the scratch: pktcheck ~4000 runs carried state differs per stream. pathA's lcm[1] read from lcm[2] (named-field plant): KCHECK seta bad 2555 / 1248 / 2248.

Tools: `port/nat20/` (sync.sh: own copy /root/g2pk20, harness pkx20 / pka20; chk.sh / chk2.sh / pk.sh / full.sh / cmap.sh /
plant.sh; head.sh: a HEAD tar for SRC=head).

## Native packet path 19: typed batch inputs, the vertex kernels on stream views (agent gow2-nat21, 2026-11-13; ext gow2-nat21, `ps2_vu1_pkt_stream.inl`, `ps2_vu1_pkt_batch.inl`)

Next step after step 4 (path 18): the decoders read their vertex streams through typed views of the run's batch instead
of VU addresses into the 16 KB block. Two layers, both views (pointers, strides, counts) into the slot's memory, no copy:

**BatchIn** (`ps2_vu1_pkt_batch.inl`, resolved once per run in runUnlit after the tag scan): the slot as what it holds:
`tag(t)` (T tags from +0), `vtx()` / `vtxLo()` / `vtxHi()` (the vertices back to back after the tags, `nVerts` = the
tags' NLOOP summed, `S` qwords each), `sphere()` (+244), `kick()` / `kickBytes()` (the last tag's qword + every vertex:
the batch's GIF packet as the loops leave the slot; the kick now goes through it). `describe(bi, layout, b3, V, n, out)`
gives one **StreamDesc** per stream of a tag: `byteOff` (into the run's VU1 data block), `stride` (bytes, V * 16),
`count` (n), `kind` (ST / normal / RGBA / XYZ), `lanes` (the lanes the family reads), `fixq` (the family's ITOF fraction
bits: ST 12, normal 15, RGBA 0, XYZ 4), `fmt` (the UNPACK format of the run, tools only). Element j = the qword at
`byteOff + j * stride`: four 32-bit lanes as the UNPACK left them (V2-16 / V4-16 sign-extended int16 per lane, V4-8u
0..255, V3: x y z with w the earlier contents). This is the form a consumer outside the CPU kernels (gow2-gpu1's GPU
path) can bind directly: the VU1 data block (or the slot range [vtxLo, vtxHi) of it) as one buffer, per stream an
offset + stride + count, no per-run repacking.

**Vertex views** (`ps2_vu1_pkt_stream.inl`, namespace `vu1pkt::sv`): each family declares its stream **Layout** (qword of
each stream in a vertex, from the vertex's base b: `kLitLayout` ST b + 1, normal b + V - 2, RGBA b + V - 1, XYZ b + V
(lit, ad23, f46, 3ee4, texdiv); `kSkinLayout` b + 1..4 (skin, skin28); `kUnlitLayout` (unlit11: no normal)). The kernels'
stage A / stores (`K::a(o, k, const sv::Vtx &)`, `K::store(const sv::Vtx &, out)`) read and write one vertex through
`sv::Vtx` (one pointer per stream: `ld<kXYZ>()`, `ilw<kXYZ>(3)`, `word<>`, `st<kST, 7>()`), not through (d, b, V). The
drivers (`tagT`, `unlit11Tag`, `texDivTag`, `tagX`) bind a **VtxView** once per tag call (vertex 0's base, stride, stream offsets:
vertex j = base + j * stride, no qa() per load) over vertices 0 .. n (+ the ones past the tag the pipelined loop loads);
where a view would wrap at 1024 qw (never in the recordings: `sv views N flat 0 wrap 0`) and for the prime pass's scratch
stores (930..) the flat addressing (`Vtx::flat`) stays. `GOW_VU1PKT_TV2` bit 1 (2) "stream" clear = the flat addressing
for every vertex (the A / B form). Covered: lit, skin, skin28, ad23, f46, 3ee4 (both), unlit11, texdiv (the tagT form) and
(step 2) 7137 / 66bf / fb1e / 541e (tagX: `K::pass(k, p, in, out)`: pass t loads vertex t of the view from vi2, stores
vertex t of the view from b3; the prime passes' stores into the scratch stay flat). Not yet on views (VU addresses, vi2 /
vi3 walking pointers): wind (windTag), the unlit kinds' vertices* loops (`Qw *at` pointers already), the clip path's cull
/ strip / polygon clipper / output loops (outTag; gow2-nat19's area), the particle program (its own layout,
tpart::Layout), the 0x1120 copy pass.

**Why the slot stays address-indexed memory** (measured, `GOW_VU1PKT_SVSTATS=1`: resolveStreams records per vertex qword
the UNPACK format of the run and how many vertices it wrote, and who last wrote what the batch reads without an UNPACK of
the run; `port/nat21/svstats.sh`): in vif_f1 / g1 / g2 every vertex qword of every typed batch is written by the run's
own UNPACKs (5381 / 3612 / 5027 batches "fresh"; the 8 / 4 others are the clipper's copy, written by the run itself), so
the vertex streams themselves are not reused across runs. What is carried by VU address:
- the bounding sphere (+244) in 2023 / 1280 / 2029 batches (38 / 35 / 40 %), of those 346 / 292 / 238 last written by a
  run at another slot base (the slot bases 341 / 342 and 682 / 683 overlap: the sphere is then an earlier run's vertex
  qword);
- the W lane of every V3 vertex qword (the normal at S4.1 is V3-8: 2539 / 3120 / 2233 batches): 142 k / 180 k / 126 k
  lanes, of those 22.6 k / 60.3 k / 14.6 k from a run at another slot base; the normal qword is kicked (NREG = S), so the
  W lane reaches the GIF packet;
- the pipelined loops' loads one vertex past the tag (into the registers the loop leaves; under KCHECK `past-end`).
Per-slot stream buffers filled from the UNPACKs would need all three by VU address across slots: the flat block (Carry's
input regions) stays their backing store; the views and StreamDescs point into it. Formats seen (S.r = format): S4: ST
V2-16, normal V3-8, RGBA V4-8u, XYZ V4-16; S3: ST V2-16 (V2-32 / V4-32 in some), RGBA V4-8u, XYZ V4-16; S1 / S2 (unlit /
XYZ only) V4-32 / V4-16 / V4-8u.

**Cost** on the shipped path: no copy; per tag call one bind (a few compares) and per vertex pointer adds instead of
qa() masks; the stream table only with GOW_VU1PKT_SVSTATS=1. x86 (pkbench, 6000 runs, A B A B, TV2 bit 1 on / off, typed ms): step 1 vif_f1 16.6 / 18.0 / 15.3 / 19.8
(another check ran meanwhile: noisy), vif_g2 12.0 / 12.2 / 12.0 / 12.2: not slower. Step 2 (cf19781, quiet machine): vif_f1 12.8 /
13.5 / 12.8 / 13.2, vif_g2 9.8 / 10.2 / 9.8 / 10.3: the views 3-5 % faster. The A57 is not measured (no console run).

Checks (x86 + aarch64, `port/nat21/full.sh both GOW_VU1PKT_CARRYPOISON=1`), step 1 (ext 7cd4df0): pktcheck plain /
KCHECK / forced declines 0 packets / carried qwords differing on vif_f1 / g1 / g2, kcheck-bad 0 on every id,
reccheck 181 lines 0 differ, kself 100000 cases 0 differing (sview 2265). Step 2 (ext 0fa560d
XIO on views; cf19781 the per-loop layouts): x86 full on 0fa560d the same (0 / 0, reccheck 181 / 0, kself 0 of 100000,
sview 2660 cases), sview bad 15 / 0 / 24 there were tags whose untouched normal stream lies on the last tag (an S 2
batch): the per-loop layouts (kPosColLayout 7137 / fb1e, kLitNoStLayout 3ee4 / 541e, kLitNoRgbaLayout texdiv) fixed it,
cf19781: x86 KCHECK pktcheck 0 / 0, kcheck-bad 0 on every id (sview 10013 / 7348 / 10566 tags), kself 0 of 100000;
aarch64 full on cf19781: 0 packets / carried qwords differing (plain,
KCHECK, forced declines; CARRYPOISON), kcheck-bad 0 on every id (sview 10013 / 7348 / 10566), reccheck 181 / 0, kself
100000 / 0 (sview 2660 cases).
New: KCHECK id **sview** (33): every tag the lit / skin / skin28 / ad23 / f46 / 3ee4 paths run, its StreamDescs inside the
run's batch (calls = tags; 0 bad); kself case **sview** (27): every view-form kernel (lit / skin / skin28 / ad23 / f46 /
3ee4 / 3ee4' / unlit11 / texdiv / 7137 / 66bf / fb1e / 541e) through the views against the flat addressing (`sv::g_flat`) on random register files
and memory (all value kinds incl. denormal / Inf / NaN), base 0..1099 (wrap: the flat form), V 1..6, n 0..69. Planted
errors (`port/nat21/plant.sh`, each on a fresh copy): a: the lit layout's RGBA one qword off -> KCHECK lit 3866 / 208 / 2678, ad23 2134, f46 2415
(g2), 3ee4 32 / 48 bad, kself 512 differing; b: the views' stride one qword long -> KCHECK lit / skin / skin28 / unlit11 /
ad23 / f46 / texdiv / 3ee4 bad in every stream (f1: 3860 / 4575 / 4956 / 552 / 3115 ...), kself aborts (writes out of
range); c: the batch's vertex start one qword late -> KCHECK sview bad 2540 / 1248 / 2215 (f1 / g1 / g2; 0 without the plant). d: tagX's store views one vertex late -> KCHECK 7137 27 / 36, 66bf 9 / 33, 541e 6,
fb1e 12 (f1 / g2: every XIO call), kself 3056 differing.
Debug: `SVDBG=1` with KCHECK prints the first sview misses.

Tools: `port/nat21/` (sync.sh: own copy /root/g2pk21, harness pkx21 / pka21; quick.sh, full.sh, chk.sh, pk.sh, svstats.sh,
svdbg.sh, plant.sh / plantall.sh, bench.sh, all.sh, build_sw.sh / head.sh as nat20's).

## Native packet path 20: the strip clip test, its output pass and the second pass on the run's values (agent gow2-nat22, 2026-11-13; ext gow2-nat22, `ps2_vu1_pkt.inl`, `ps2_vu1_pkt_clip.inl`, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt_setup.inl`)

Step 3b of the order, last part. Until now the strip clip test (0x12b0 -> 0x16a8 -> 0x1728 -> 0x1bb0 -> 0x1570 -> 0x12f8)
was the one reader of the register file left in a named run: one putA before it, then runUnlit's inline Op code and the
typed pieces on VU1State; the clipper's second pass ran on the registers too (Cont held a VU1State, and its prologue
wrote them with putPro). Now both run on the run's `SetA` (`ra`):

| piece | named form | oracle (KCHECK) | TV bit / KCHECK id |
|---|---|---|---|
| 0x12b0 -> 0x16a8 (the batch's first tag, 928.y, the clip rows vf20-23 from the ITOP buffer) | `tclip::stripHead<St>` | `tclip::stripHeadOp` (runUnlit's inline Op code, moved) | 34 (2^34) "rstrip" |
| the strip clip test loop 0x1728 (+ 0x1bc8) | `tclip::strip<St>` | `Op::strip1728` | 34 |
| the polygon clipper 0x1808 + 0x1540 | `tclip::polyClipS<St>` + `restore1540<St>` (itop: what xitop reads) | `nclip::polyClip` + `restore1540` | 34 |
| 0x1bb0 -> 0x1570 (the output routine, its loop and prime count) | `tclip::stripOutSet<St>` | `tclip::stripOutOp` | 34 |
| the output pass (0x2320 / 0x2438 / 0x21f8 / 0x2250, two calls) | `unlit11Tag<St>` / `outTag<K, St>` (setup / entry / exit templated); where they decline the kernels on a register file from the values (`tset::onRegsU`, the exact fallback: none in the recordings) | the kernels (as before) | 34 |
| the whole section, 0x12b0 .. 0x12f8 | `stripA` (runUnlit) | `stripOp`: the Op flow before (with the VU1State typed pieces and their own KCHECKs) on a register file built from ra, copies of the 16 KB block and the packets: memory, packets, every register incl. CLIP, the MAC state, the result / decline reason compared, the oracle's kept (`tset::namedCheckedA`, clipCheckedA's checker with an id) | 34 "rstrip" |
| the clipper's second pass 0x1350 | `tclip::secondPassS<SetA>`; the next pass goes on from the values (`Cont::vals`: Cont carries a SetA, no putPro for it, its r only the oracles' base) | `nclip::secondPass` on a register file from the values (namedCheckedA) | 35 (2^35) "rpass2" |

St = VU1State or SetA: the pieces reach the registers by number through `rv<K>` / `wv<K>` / `tvi` / `racc` / `wacc` /
`rclip` and (new) `rQ` / `rI` / `rP` (by reference; const overloads by value, and `tvi(const ...)`). The VU1State
instantiations keep the old forms' behaviour (the register-flow wrappers `polyClip` / `secondPass` call them with
`v.s.itop` and hand the MAC state to the Op).

With this a run in the shipped flow touches no VU register file: measured with a temporary counter in putA / getA /
putPro / put1120 (outside KCHECK) over vif_f1 / g1 / g2: 0 calls each; with TV bits 34 / 35 clear putA 832 / 1208 / 4
(the strip runs) and putPro + getA 0 / 8 / 4 (the second passes). The register forms remain as the oracles (KCHECK), the
A / B form (TV bits clear) and the exact fallbacks where a typed form declines (none in the recordings): the generic
loops no named form takes (`onRegs`), unlit11Tag / outTag outside their forms (`onRegsU`). KCHECK counts: rstrip 832 /
1208 / 4 (every strip run), rpass2 0 / 8 / 4 (every second pass), r1120 318 / 56 / 800 typed of 318 / 56 / 800 (the
second passes' 0x1120 runs now from the values too; before 318 / 48 / 800).

The run-local register file now gets the run's ITOP (`r.itop = in.itop`): `VU1State r{}` had left it 0, so a first pass's
polygon clipper (its `xitop` for the 69.x test) read qw 69 of the input slot instead of the header buffer's 69; only the
second pass set it. The recordings give the same packets either way (`port/nat22/itop.sh`: 0 / 0 on vif_f1 / g1 / g2,
12 / 52 polyClip calls on g1 / g2); the hardware's xitop reads ITOP, so the typed form passes `in.itop`.

Stream views (nat21's list, second part): the strip test's output loops (`outTag<L2250 / L21f8 / L2438>`, each with its
`kLayout`: RGBA b + V - 1 / XYZ b + V, XYZ only for 0x21f8 / 0x2438; `K::pass(k, p, in, out)` as tagX's: pass t loads
vertex t of the view and stores vertex t - P) bind a `VtxView` once per call (vertices 0 .. n + P - 1) instead of walking
VU addresses; a view that would wrap stays flat. `sv::Vtx::isw<K>(c, v)` = ISW into a lane (the value's low 16 bits,
zero-extended: a first try wrote the 32-bit value, kself sview / KCHECK wind caught it). The wind loops (windTag) were on
views too (`sv::kXyzLayout`, kself sview kinds wind / wind-swap) but measured slower on x86 (pkbench per kind: 3.1 -> 4.1
us on kinds 13 / 14, +10 % on 8 / 9; a pointer-walk form with the view / flat forms as separate instantiations was not
faster): windTag is on VU addresses again (kself sview still runs its two kinds: both sides flat now). Still on VU
addresses: windTag, the cull loop and the strip clip test loop / polygon clipper (vi2 walks; the clipper's vertex list
1004-1006 and output buffer 1897 - vi13 are VU-memory structures), the 0x15d0 copy pass (`tclip::noDiv`), the particle
program (`tpart::Layout`), the 0x1120 copy pass. `GOW_VU1PKT_TV2` bit 1 clear: the output loops take the flat addressing
too. The strip clip test block is compiled only into the entries that can reach it (`kStripK`: lit / generic, K 3).

Checks (x86 `port/nat22/chk.sh` after each step: sync, KCHECK counts, plain pktcheck, kself 30000): 0 packets / carried
qwords differing, kcheck-bad 0 on every id, kself 0 differing (rstrip 750 cases, sview 788). Full checks (`port/nat22/full.sh both GOW_VU1PKT_CARRYPOISON=1`,
x86 + aarch64) on ext 39da392 and on the final dfdb115: pktcheck plain / KCHECK / forced declines 0 packets / carried
qwords differing on vif_f1 / g1 / g2, reccheck 181 lines 0 differ, kself 100000 cases 0 differing; KCHECK (kc.sh, both
arches, CARRYPOISON) kcheck-bad 0 on every id, rstrip 832 / 1208 / 4, rpass2 0 / 8 / 4.
Planted errors (`port/nat22/plant.sh`, `plantall.sh` / `plant2.sh`, logs `port/nat22/plants*.log`, not in git):
stripHead's vf22 from 65 -> KCHECK rstrip bad on every recording, plain pktcheck 851 / 1219 / 4 packets differ, kself 60
of 20000 (rstrip: vf1 vf22 vf23); stripA's vi10 from 69.y -> KCHECK rstrip bad (vi10), plain g2 2 packets / 18 carried
differ; Cont::vals' matrix row 0 from row 1 -> plain pktcheck g1 9 / g2 4 packets differ (KCHECK: the oracles start from
the same values); the second pass's xitop ^ 1 -> KCHECK rpass2 bad (the typed form declines at 0x13b0; plain 0: the
decline goes to the family). Two first plants were dead: the second pass's vi2 (0x03a0's scan rewrites it) and its MAC
mask 3 for 7 (the squares set no sign flag; zero only for a zero lane).

Cost (x86; the host's load drifted during the session: the same build's pkbench "typed" ms moved from 13 to 16 within an
hour, so time A / B across builds is within the noise): load-independent user instruction counts (`port/nat22/icount.sh`,
perf stat over the whole pkbench process incl. its family runs, 6000 runs): baseline gow2-switch 554bdd3 / ext dfdb115
vif_f1 628.2 / 634.9 M (+1.1 %), g1 675.4 / 676.9 M (+0.2 %), g2 474.3 / 480.6 M (+1.3 %). Within the new build the named
strip flow takes fewer instructions than the register flow it replaces (`icount2.sh`, TV bits 34 / 35 clear: 635.4 /
677.6 / 480.6 M), and the extra ~1 % stays with the views off too (+1.6 / +0.2 / +1.3 %): not the new forms, the code
generation of the larger decoder functions. Time A / B in one build (`tvab.sh`): TV bits 34 / 35 on vs off neutral, views
on vs off: on faster. The A57 is not measured (no console run); a console A / B with TV bits 34 / 35 is the check.

Tools: `port/nat22/` (sync.sh: own copy /root/g2pk22, harness pkx22 / pka22, worktree ext/PS2Recomp-nat19 on branch
gow2-nat22; chk.sh, full.sh, plant.sh / plantall.sh / plant2.sh, ab.sh: pkbench A / B of two builds, bench.sh: TV-bit A / B).

Console A/B (gow2-nat23, update_nat23b = gow2-switch e5e488d, handheld fight, pad script): TV bits 34 / 35 cleared (the register
strip flow) 36.1 / 37.7 fps, VU 10.96 / 10.76 us per run; set (the named forms, default) 35.9 / 39.0 fps, 10.53 / 10.12 us. The
x86 instruction-count extra of the larger decoder does not show on the A57: the named forms stay on.

## Optimization 1: exact redos found and removed (agent gow2-nat24, 2026-11-13; ext gow2-nat24, `ps2_vu1_native.h`, `ps2_vu1_nat_lit.inl`, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt.inl`)
Start of the optimization phase (docs/profile.md). First lever: passes that the fast forms (FastOps / FastOpsF, one overflow /
tiny test per pass) gave back to ExactOps although nothing observable needed it. Found with temporary probes (per-kernel step
and fail counts, the failing test and lane; maddExact / maddN callers by return address) on the three fight / gameplay
recordings, typed path only (`PKB_TYPED_ONLY=1`).
- **skin28 (kind 6)**: 18660 of 62816 streaming steps on vif_f1 (30 %) were redone exactly, all on the overflow test of lane w.
  p7 (MADDW.xyzw vf2, vf2, vf1w) has a w lane of its own: f2.w = ACC.w + f2.w * weight (256 / 512), read only by the next
  vertex's p7 w lane and the exit's vf2; in long tags it reaches FLT_MAX within a few vertices and stays there, so every later
  step failed. Now `Skin28::p7`: the fast forms run p7 on xyz only (w inputs zeroed: nothing tracked, no tiny lane) and the w
  lane comes from `vu1n::madd1` (lane 3 of maddc in scalar: the same fast test, `maddExact1` = maddExact's lane logic); ExactOps
  unchanged. Lanes of an FMAC are independent, so the bits are maddc's.
- **unlit11Tag (the 0x1570 output loop; kind 11 most)**: 15550 of 132360 steps on vif_g1 (12 %) failed, nearly all lane w: ACC.w (the entry
  ACC's, any value) is the w addend of FMACs whose w lane is blended away, and the blended-away w lanes were tracked. New masked
  forms in the three op structs: `maddM<M>` / `msubM<M>` / `mulM<M>` track only the lanes M the caller keeps (ExactOps: the full
  operation; its M lanes are exact). Unlit11's a / b use them where the result is `bl<7>`'d, and h0 / the prime's start drop
  ACC.w (it only reaches those lanes).
- **d3::verticesColDiv (kind 12 and kind 11's callbacks)**: was ExactOps throughout (maddc's test and the clamps on every
  operation). A vertex is one pass (nothing crosses vertices): FastOpsF when the four invariant rows are bigOrZero (the other
  factors are ITOF results), else FastOps, one test per vertex, the vertex redone exactly where it fails. Stride < 3 (the colour
  qword is the ST qword, read after the ST store) keeps the kernel's order with ExactOps.
- Left: the Lit prime pass (31-36 % of Lit tags: xyz lanes of stale entry registers really overflow; the scratch qwords from
  930 carry them, so they stay exact), Ee4T (4 of 32 prime passes, lane w), the particle program (per-op maddcM / clampv, ~10-15
  maddExact calls per run: a FastOps form would be a rewrite of tpart).
- x86 pkbench (pinned to one core: `port/nat24/abk.sh`; the host's cores differ by ~25 %, unpinned A/B swing more than the
  change), typed ms per 6000 runs, before / after: vif_f1 13.05 / 12.0, vif_g1 14.05 / 12.15, vif_g2 9.9 / 9.6; kind 6 6.2 /
  4.9 us per run, kind 11 (g1) 2.33 / 2.1, kind 12 1.2 / 1.1.
- Exact: full.sh both (CARRYPOISON), x86 + aarch64: pktcheck / KCHECK / FORCE_DECLINE 0 packets / carried qwords differing,
  reccheck 181 lines, kself 100000 / 0, kcheck-bad 0. Planted error in the verticesColDiv fast path: caught (116 packets). The
  skin28 w lane is dead (no store and no later run reads vf2.w): planted errors there are not visible, by construction.
- Console (handheld, FTP, update_nat24b = gow2-nat24 ca6ea3c on e5e488d vs update_nat23b, order alternated; logs
  port/nat24/con1-con4, not in git): paired fight fps Pb / 1b 39.8 / 38.8, 39.5 / 38.7, 35.7 / 40.5, 40.0 / 41.5 (avg 38.75 /
  39.9); VU us per run 10.48 / 10.26, 11.03 / 11.02, 10.97 / 9.73, 10.41 / 10.21 (avg 10.72 / 10.31, -3.9 %). Smaller than the
  x86 gain (the fight mix on the console has less skin28 / unlit11 than vif_g1); fps within the run-to-run spread.
- Tools: `tools/vu1/pkt/pkbench.cpp` env `PKB_TYPED_ONLY=1` (no family timing: a perf profile of the shipped path),
  `PKB_KIND=<k>`, `PKB_FAMILY_ONLY=1`; `port/nat24/` (abk.sh A/B, qa.sh check + A/B, hot3.sh perf folded with nm (perf here has
  no symbol support), kinds.sh, run1.sh probe runner, mx.sh return-address census of a probed function).

## Optimization 2: the VIF walker, the CL > WL = 1 unpack, chains by reference and a second core (agent gow2-nat25, 2026-11-13; ext gow2-nat25 2577ffc / 15dbacf / e89324c, `ps2_vu1_pkt.inl`, `ps2_vif1_interpreter.cpp`)
The GSWorker's non-VU1 time (`vif` in `[gsw-split]` = job - vu: the VIF1 command walk, the UNPACKs, DIRECT / PATH2
hand-offs, the per-run MSCAL glue) was 2.3-2.5 us per run on the console (gameplay segment, update_iopn24b), ~20 % of
the worker.
- **(b) VIF walker** (`vu1pkt::walk`, ext 2577ffc): the commands between two runs that only set VIF registers or UNPACK
  (NOP, STCYCL, BASE, ITOP, STMOD, STMASK, STROW, STCOL, UNPACK) in one tight loop; it stops before every other command
  (MSCAL / MSCNT / MPG / DIRECT / OFFSET / FLUSH / MARK / MSKPATH3 / unknown), before a command with the IRQ bit and
  before a command that is not complete in the bytes given (chain streaming: processVIF1Data's general loop then leaves
  it for the next piece as before). processVIF1Data calls it at the top of each iteration on the packet path
  (`vu1pktGameWalk`; off with `GOW_VIF_WALK=0` and whenever GOW_VIF_DIAG / GOW_VIF_CYCLE_DIAG / GOW_VIF_MATDUMP are
  set); the UNPACK itself is the same `unpackInto`. The tools' parser (`vu1pkt::parse`, pktcheck / pkbench / reccheck)
  goes through the same walker, so the carried-state check against the recorded VU memory covers it. Same VIF register
  results: CODE / NUM of each command, CYCLE as the full immediate, BASE / ITOPS masked to 10 bits, MODE to 2.
- **CL > WL = 1** (`unpackFastT`, ext 15dbacf): the vertex streams' usual form (one stream of an S-qword vertex: write
  1 of every CL qwords) four vectors at a time between wraps instead of the general per-vector CL / WL counter; the same
  qwords in the same order (V3's W read and STMOD 2's running ROW unchanged).
- **MSCAL straight to the run** (ext e89324c): on the GS worker processVIF1Data calls `vu1pktGameRun` itself (with the
  `[gsw-split]` vu accounting) instead of the runtime's MSCAL callback (std::function -> lambda -> EE-context lookup,
  stop-bit enables that the packet path does not read, runVu1Native); the same call with the same arguments. Not with
  PS2X_VU1_ASYNC, GOW_VU1PKT_FALLBACK, GOW_VU1_PCSX2 or GOW_VIF1_REC; `GOW_VIF_DIRECTRUN=0` = the callback.
- Exact: full.sh both CARRYPOISON on each commit, x86 + aarch64: pktcheck plain / KCHECK / FORCE_DECLINE 0 packets /
  carried qwords differing, reccheck 181 lines, kself 100000 / 0. Planted errors: the walker's USN dropped for V4 and the
  CL > WL = 1 loop's 4th store one stride short: both caught (carried state differs in thousands of qwords).
- x86 pkbench, parse + unpack per run (noisy: a Switch build ran meanwhile): base 1.90-2.08 us, walker 1.72-1.95 us
  (the tools' parser was already a lean loop; the game's general loop has more per-command overhead than it).
- Console (handheld, gpvu.sh, logs port/nat25/, not in git): update_nat25b (walker + CL > WL = 1) vs the default
  update_iopn24b, pair b1 (`1b Pb`): VIF **1.741 / 2.403 us per run** (gameplay segment, -28 %), fight segment 1.690 /
  2.356; GSWorker gameplay 16.93 / 17.80 ms/f, fight 22.93 / 23.99 ms/f; VU us per run unchanged (9.553 / 9.550);
  fight fps 39.9 / 39.9 (content: 2009 / 1871 runs per frame). `stream_wait` 0.00: the worker never waits inside a job
  for the EE / copier to publish a streamed chain, so `vif` is the worker's own work. update_nat25d (+ direct MSCAL +
  lang2's RU line) vs update_iopn24b, three pairs (d1 `Pb 1b` after M 1 2 3, d2 `1b Pb`, d3 `Pb 1b`):
  gameplay VIF 1.667 / 2.382, 1.646 / 2.391, 1.659 / 2.408 us per run (-30 %), GSWorker gameplay 17.04 / 17.82, 16.76 / 17.67,
  16.76 / 17.67 ms/f (-5 %, runs/f within 1 %); fight worker per run 12.2 / 12.7, 11.2 / 12.4, 11.8 / 13.1 us (-8 %); fight fps
  36.4 / 39.1, 39.0 / 40.0, 40.5 / 37.5 (runs per frame 2137 / 1943, 2187 / 1939, 2052 / 1936: the candidate's fights were
  heavier in two of three). New console default (status.md CURRENT_DEFAULT).
- **(c) chains by reference: not built.** The VIF1 chain copy runs on the EE side (sendDmaChain: the ChainCopy thread on
  core 3 for large pieces, appendGuestBytes on GameThread for the rest, ~1.45 ms/f of the EE's memmove in fights) and
  the worker parses the copy. By reference the worker would read guest RAM directly, which (1) gains nothing on the
  worker, the critical thread (it reads the same bytes either way; the copy is fresh in L2, the source may not be), (2)
  needs the DMA completion the EE waits for (sceDmaSync) moved from "copied" to "parsed by the worker", i.e. the EE would
  wait for the worker where it now waits for the copy, and (3) needs VIF commands that span tags (the tag's two VIFcodes
  + the referenced block) handled across segments. It only helps once GameThread (21 ms/f) is the limit; the worker
  (26 ms/f) is not there yet.
- **(d) a second core: not viable with the present structure.** Core use in fights (profile.md 1): core 0 GSThread
  ~72 %, core 1 GameThread ~78 % (the rest guest_wait), core 2 GSWorker ~96 %, core 3 GSStage (~14.6 ms/f work + its
  100 us polling) and ChainCopy. Splitting runs over two workers was measured not viable (runs read earlier runs' VU
  memory at every distance: "Two VU1 workers"); splitting one run's vertex loop (GoW1's GOW_VU1_SPLIT,
  ps2_vu1_split.inl) costs more than it saves for ~5 us loops; a VIF / unpack stage on another core makes the worker
  read the expanded data across cores (the pre-decoder of "Fight levers": VIF 2.0 -> 5.6 us per run). The GPU path was
  slower (history/gpu-vertex.md 7). What is left for the worker is its own work: the kernels' and set-up's cost per run.

## Optimization 3: a memo of the set-up groups, measured slower (agent gow2-nat26, 2026-11-13; ext gow2-nat26 0ca167b, reverted dc4057e)
Lead (profile.md section 8): inside tset::tagT the three set-up groups `nlit::Op::scaleRows4V`, `lightRows3V` and
`secondMatrixV` take ~70 % of the samples (~45 % of pathA). They are pure functions of their input vectors, and the same
inputs come back often: a 32-entry direct-mapped memo per thread (inputs compared bit for bit, the outputs stored) hit
82-98 % (scale), 78-88 % (light), 89-93 % (second) of the calls on vif_f1 / g1 / g2 (~18 group calls per run).
- Exact by construction and by the gates: full.sh both CARRYPOISON 0 differing, reccheck 181, kself 100000 / 0; a planted
  error (one input lane not compared) caught (79 runs on vif_f1).
- **Slower.** Console (update_nat26a vs the default, pair a1 `1b Pb`, logs port/nat26/a1, not in git): gameplay VU **10.17
  vs 9.46 us per run** (+7.6 %), fight segment 11.52 vs 10.18 (+13 %). x86 pkbench (pinned, noisy host) not faster either.
  Reasons on the A57: `thread_local` is an out-of-line `__aarch64_read_tp` call on the Switch (the callers' live NEON
  registers are spilled around it; three per group call in that build), and the inlined compute plus the memo doubled
  tset::tagT (3684 -> 7582 instructions). A group costs ~50 ns; the memo's hash + compare + copies were not cheaper. A
  later attempt would need the memo without TLS (e.g. in MainState, passed in) and out of line on a miss; the x86 numbers
  (one TLS-free access, miss path out of line: still not faster) make the gain doubtful.
- Tools: `port/nat26/memost.sh` (hit counts, needed the reverted stats line), `port/nat26/tp.sh` (TLS calls per hot worker
  function of an ELF: none in the shipped kernels; vu1pktGameRun 5, tpart::run 1), `port/nat26/ab.sh` / `ab3.sh`.

## Optimization 4: bound proofs instead of per-result overflow tracking (agent gow2-nat27, 2026-11-13; ext gow2-nat27, `ps2_vu1_nat_lit.inl`, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt.inl`)
**TLS first (the brief's step 1): not a systemic cost.** On the Switch (devkitA64 GCC 16, `-mtp=soft`) every
`thread_local` access is a call to `__aarch64_read_tp` (libnx: `mrs tpidrro_el0; ldr x0, [x0, #504]; ret`). GCC
models that call as clobbering only x0 / x30: a test function with live NEON values around a TLS read compiles to
`stp x29, x30` + `bl` + `ldp`, no vector spills (nat26's "spills the NEON registers" was wrong). In update_nat25d's ELF
the shipped kernels have no TLS call at all (port/nat26/tp.sh); over the whole fight profile `__aarch64_read_tp` itself
is 0.18 % of GSWorker's samples (0.07 % GameThread, 0.04 % GSThread), i.e. ~8 calls per VU run. nat26's memo was slower
for its doubled code and its hash / compare / copies, not for TLS. Nothing to fix there.

**The lever: FastOps / FastOpsF track every result** (`hot = max(hot, |r|)`: an AND and a UMAX per FMAC, half of each
FMAC's NEON operations, and one serial UMAX chain through the whole tag). **x::BoundOps** is FastOpsF without that
tracking, for code with a written bound proof: when every FMAC factor is an ITOF result (|ITOFk(int32)| <= 2^(31-k)), a
run invariant checked once (`x::within<E>`: factors <= 2^28 = `kBoundF`, ADDA addends <= 2^100 = `kBoundA`), or an
earlier result of the same pass, every result's magnitude follows from those bounds; the kernels' comments derive it
(largest: Skin's colour FMAC < 2^122). Below FastOps' threshold 2^126, the tracked `hot` of FastOpsF could never fail on
those results, and the operations are the same, so BoundOps' results and its pass / fail are FastOpsF's, bit for bit.
Results with an unbounded factor (the products by Q = 1 / w) stay tracked (`mulT`: a plain `mul` in the other op
structs). The factor test (`fac` / `lo`, FastOpsF's 2^-32 rule) and maddOne's cancellation test are unchanged.
- Users: the Lit, Skin and ad23 / f46 tags (`K::kBound`, `K::bounded(k)`; tagT's buffered form picks BoundOps when
  facOk and bounded hold, else FastOpsF / FastOps as before; ad23 needs nrmBW <= 2^60, it reaches the light FMACs'
  factor), verticesColDiv, and the set-up groups lightRows3V / scaleRows4V / secondMatrixV (`x::bigWithin<E>(...)`: the
  bigOrZero test and the 2^28 bound of all inputs in one pass: one magnitude max / min-1 per vector and one test,
  instead of a movemask per input plus the tracking).
- cull::strip<true> (the strip cull, same idea): of its per-vertex bound tests, posB's (w = clampv(depth): cannot fail)
  and vf31's (xyz = ITOF4 results < M, w untested) went; posA.w and ACC (B1 sets them from invariants every pass, w the
  entry's) are tested in the first pass only; the front path's three Inf / NaN tests are one test of posB + negA + negB
  (an Inf / NaN lane in any input makes the sum's lane Inf / NaN; a finite sum that rounds to Inf only makes the strip
  exact).
- Per-tag set-up tests (OnA<Skin>::setup alone was 0.32 ms/f in fights): `x::bigOrZeroAll(...)` / `x::withinAll<E>(...)`
  = the AND of bigOrZero / within<E> over all the vectors as one magnitude min / max and one test (each separate test
  was a compare, sse2neon's movemask and a branch), in the lit / skin / skin28 / ad23 set-ups, bounded() and ColDiv.
- **Q four vertices at a time**: the scalar FDIV of `rcpw` was 51 % of d3::vertices' samples (17 % of ColDiv's, 10 %
  of Lit's). `vu1hle::rcpw4` / `x::rcpw4`: the w lanes of four vectors, one FDIV .4S; per lane the same IEEE quotient
  (same FPCR / MXCSR), the zero test the same compare (hle form), and for the rcpv form a lane outside [2^-126, 2^126]
  (or NaN) sends all four through the scalar rcpv. d3::vertices and verticesColDiv (BoundOps path) run four vertices
  per step (a vertex's qwords are its own, so the four loads before the stores give the kernel's values; ColDiv's
  failed test redoes the four exactly). ColDiv also lost N(Q) (Q = rcpv is always finite), N(f9) (ITOF lanes; vf8
  normalised once) and the precise MINI (x::minPosC on a non-NaN value).
- Tried and reverted (ext b2987aa / 6d1d214, reverted 648ea16): Lit / Skin `b()` split around Q (b1 / b2, four
  vertices' b1, one rcpw4, then their b2): exact (planted lane swap caught), but tagT<Skin> / <Lit> grew from 3044 /
  2492 to 6666 / 5889 instructions with 1128 / 879 q-register stack accesses (446 / 268 before): update_nat27e (with
  it) had gameplay VU 9.10 us per run vs update_nat27c's 8.86 / 8.87. Taken out with it, untested alone: DC ZVA
  (`ps2_zva::prepareAppend`) before the batch kick (`bi.kick()`, multi-tag runs), as nrun::kick does.
- Proof check: `kself <n> <seed> bound` (`vu1pktBoundTest`): random register files with lanes at and just below the
  bounds and vertex words at the int32 extremes; each vertex runs FastOpsF's operations with the Q products untracked,
  and a tracked result above 2^126 with bounded() true counts as a failure: 20000 x (Lit, Skin, ad23, f46) x 32
  vertices, 0. Planted: kBoundF = 60 -> 952363 lanes over (caught).
- Exact: full.sh both CARRYPOISON (x86 + aarch64): pktcheck plain / KCHECK / FORCE_DECLINE 0 packets / carried
  qwords differing, reccheck 181, kself 100000 / 0. Planted error in BoundOps::madd (product * (1 + 2^-23)): KCHECK
  differs in kinds 2-14 / 24 / 31 on all three recordings (the BoundOps paths run on the recordings).
  Planted lane swap in rcpw4 (w4's shuffle): caught (KCHECK kinds 2 / 3 / 11 / 255).
- x86 pkbench (pinned; noisy, a wide core hides the tracking): typed ms per 6000 runs 16.9 / 17.6 / 14.1 -> 16.5 / 17.1 /
  13.3 for the tags + cull; the set-up groups within the noise.
- Console (handheld, FTP, gpvu.sh; logs port/nat27/a1 a2 e1 f1, not in git). **update_nat27c** (ext 0708b45: all of the
  above but the reverted pieces) vs the default of the moment: pair a1 `1b Pb` (Pb = update_nat25d): gameplay VU **8.861
  / 9.480 us per run (-6.5 %)**, fight segment 9.117 / 10.220 (-10.8 %), GSWorker fight 22.19 / 24.67 ms/f, fight fps
  38.7 / 36.7 at 2208 / 2189 runs per frame; pair a2 `Pb 1b` (Pb = update_iopn27, the default from ~20:50, the same
  tree minus these changes): gameplay **8.874 / 9.520 (-6.8 %)**, fight segment 8.694 / 10.440 (-16.7 %), fight fps
  39.5 / 38.3 at 2303 / 2106 runs per frame. update_nat27e (+ split Q + zva kick) pair e1 `1b Pb` (iopn27): gameplay
  9.103 / 9.443 (-3.6 %): slower than nat27c, hence the revert. In a2's fight segment the worker is at 94 %, GameThread
  88 % (21.2 ms/f) and GSThread 84 % (20.3 ms/f): the three threads are now close; per run the worker went from 12.19 us
  (profile.md section 8) to 10.30 us. Full check f1 (`M 1 2 3 Pb 1b`, Pb = update_iopn27):
  ACCEPT ok in every run, intro movie 3758 / ended=1, 0 `989 ERROR` / OUT OF DATA / missing_audible in every log,
  save / load of the card copy; gameplay 8.849 / 9.507 (-6.9 %), fight 40.3 / 42.4 fps at 1841 / 1907 runs per frame
  (fight segment per run 9.97 / 10.01: this fight had less of the optimized kernels). **New default update_nat27c.**

## Optimization 5: the cull strip's lean pass, single-bit MAC tests, four-vector unpacks; two-loop tags measured slower (agent gow2-nat30, 2026-11-14; ext gow2-nat30, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt_clip.inl`, `ps2_vu1_pkt_part.inl`, `ps2_vu1_pkt.inl`, `ps2_vu1_native.h`)
Lead: a console profile of update_nat29i (profile.md section 10) with the samples on the disassembly
(`port/nat30/annot.py`). Kept (all exact; x86 + aarch64 full checks, planted errors caught):
- **cull::strip<true> lean pass** (every pass after the first, vf0.x = +0): posB2 = the pass before's posB1 (a finite
  `clampv(nrm(x) + 0)` y has y + 0 = y in every rounding mode), posB1 = posB + 0 and the depth from vf29 without nrm /
  clampv (both are the pass before's fast-block results, finite within the blocks' bounds, else `bad` redoes the strip
  exactly), nrm(negB) once per strip (the depth reads only negB.w, which the strip never writes); `clipFast2`: the two
  outcodes of a pair against one |w| with one sum. `GOW_VU1_CULL30=0`: the old forms (A/B). strip<true> is
  `VU1N_INLINE` now and the exact form `stripExact` out of line: with the lean pass strip<true> had grown past GCC's
  inline limit, and out of line it kept the Pipe in memory around every store through `d` (uint8_t* aliases it).
- **Single-bit MAC tests** (`vu1n::macSignW16`): an FMAND 16 after a w-lane FMAC reads only lane w's S flag, the raw
  sign bit; the cull strip's `behind`, tclip's macW and the particle program's age test computed the whole MAC value
  (macBitsNeon: ~20 NEON instructions and an ADDV) for it. The particle test's fadd<8> takes fcar's exact carrier
  only for a FLT_MAX-sized operand (the +0 addend: no underflow), whose sign is the result's.
- **Four-vector unpacks** (`unpackFastT`'s `four`): V2-16, V4-8 and V4-16 without ROW (MODE 0) as one or two 16-byte
  loads widened into four vectors, in the CL == WL and CL > WL = 1 loops (the same words; exactly 4 * bpv bytes read).
- **A/B switches as plain globals** (`tv::g_cull30`, set once by `tv::n30Switches()` from vu1pktGameRun): a guarded
  function-local static is an out-of-line call in the kernel, and every live NEON value (d8-d15 keep only 64 bits) is
  spilled around it.

Also tried and taken out (ext ddde216, reverted 74896cf): the wind loops' MAC values of lane x / x, y in general
registers (`macValX`, the formula of macBitsNeon<true> per lane): x86 checks 0 differing, but aarch64 kself 17 / 100000
(MAC 0084 vs the oracle's 0484: lane y's U flag of a denormal), not understood yet.
Tried and taken out (ext 6e8b8b6 / 7ea39c7 / 7a0c490, removed by 3e93379): **buffered Lit / Skin / Ad23 tags as two
loops** (stage A of every vertex into `mids[]`, then stage B) and **Q after the loop** (`b<false>()` + `K::fin`, Q of
four vertices per `rcpw4`, the last one to three padded with w = 1). Exact (KCHECK 0, planted errors caught in lit /
skin / ad23), and the loops were short (Skin's BoundOps loop 133 instructions per vertex with ~22 reloads of spilled
set-up rows -> stage A 50 and stage B 47 instructions, few reloads), but slower on the console: profile a2 (update_nat30b,
same binary, gameplay segment, switches off / on, ns per VU run) Skin 994 / 1107, Lit 487 / 581, Ad23 190 / 234. Skin tags
average 7-9 vertices (x86 probe on the recordings; Lit ~38) and ~44 % of the kernel's samples are per tag (prologue
spills of the set-up rows, prime pass, the store loop, exit): three loops' set-ups cost more than the shorter loops saved.
The cull lean pass in the same pair: 870 / 768 (-12 %).
- **Console** (handheld, gpvu gameplay segment, vu + vif us per run, status.md gow2-nat30): update_nat30d (the kept changes on
  129c64e) vs update_nat29i 10.22 / 10.22 vs 10.48 / 10.49 (-2.5 %: VU -2 %, VIF -5 %); update_nat30f (the same on
  gow2-switch 05cfcef) vs update_iopn31c 10.27 / 10.28 vs 10.53 / 10.49 (-2.2 %); fights within their spread. Full checks
  c1 / c2 passed (movie, save / load, ACCEPT); update_nat30f made the console default.

## Optimization 6: four vertices per vector (SoA) in the buffered kernels, measured slower; BoundOps prime pass (agent gow2-nat31, 2026-11-14; ext gow2-nat31, `ps2_vu1_pkt_soa.inl`, `ps2_vu1_pkt_vtx.inl`, `ps2_vu1_pkt_stream.inl`)
The buffered kernels' x::BoundOps pass (Lit, Skin, Ad23 / F46: tagT's `kStream = false` path when facOk and bounded()
hold) as `K::quad`: four vertices in the four lanes of each vector (`q4::tr4` / `tr3` / `tr2` transposes in, `tr4` out),
one vector per AoS lane the kernel keeps, the set-up rows by element (`q4::mulE<c>`: FMUL by element) or broadcast
(`q4::dup<c>`), Q of four vertices in one vector FDIV (`q4::rcpv4`: vu1n::rcpv per lane). `GOW_VU1_SOA31=0`: the AoS
form (namespace-scope global set at program start, read in the kernels as a plain load).
- **Why it is exact.** Under BoundOps every operation is one plain IEEE operation per lane; a lane of an AoS result
  depends only on that lane of its operands and on broadcast lanes, so the SoA form computes, for every kept lane, the
  same operation on the same two scalars (products / sums are commutative bit for bit; NaN payloads cannot occur under
  bounded(); MAX / MIN keep the kernel's operand order). The tracked values (fac / lo, maddOne's tinyOne, mulT's hot)
  are the same lanes, so a group's test is the AoS test of those vertices.
- **Per-group test, stores in place.** Each group of four has its own BoundOps test and stores its vertices in place
  only when it passes (no out[] buffer, no store loop); a failed group's vertices are redone one by one with ExactOps.
  Exact because a vertex's operations read only the tag's invariants (bounded() holds), its own inputs and its own
  results: Skin / Lit carry nothing between vertices, and Ad23's carried vf7.w enters every vertex as min(c.w, I)
  (min(min(a, I), I) = min(a, I) bit for bit, NaN included), so a vertex whose own tracked values pass has the exact
  engine's results, and the whole-tag form's results are the exact ones either way. A vertex's loads and stores lie in
  its own V qwords, so a group's stores never reach a later vertex's inputs (vertex n, loaded last, is never stored).
  Only with the stream views (`sv::VtxView`; full groups on running pointers, `Vtx::step`).
- **Tails**: three vertices: one group padded with vertex n - 1 (the same values again: the reductions unchanged, the
  padded lanes' stores rewrite vertex n - 1 with its own outputs); one or two: the AoS form per vertex with its own
  BoundOps test. (A padded group for every tail was 19 % of Skin's samples on the console: its tags average 7-9
  vertices.) The exit's registers are lane 3 of the last group (vertex n - 1), f9 / f8 from its ST loaded before the
  stores, Q lane 3.
- **Prime pass under BoundOps** (`K::primeOk`): b() of the entry registers was FastOps with its per-FMAC tiny test (95
  FCMEQs in Skin's set-up part); where the registers b() reads are zero or >= 2^-32 and within the bounds a() gives them
  (Skin: acc <= 2^100, f1.xyz <= 2^27, f1.w <= 2^13, f6 <= 2^60, f8 <= 2^31; Lit: acc, f1 <= 2^27, f4 <= 2^46; Ad23:
  f2.xyz <= 2^27, f2.w <= 2^11, f3 <= 2^101, g6 <= 2^62) the kernel's bound proof covers b() of them, so BoundOps (its
  ok() failing: FastOps as before).
- Exact: full.sh both CARRYPOISON (x86 + aarch64) 0 differing, reccheck 181, kself 100000 / 0; planted errors caught:
  skin st.z lane, lit st.y lane, ad23 carry lane, an error in the per-vertex redo path (with every other group forced
  to redo: 0 differing without the error), an error in the BoundOps prime (lit / skin / ad23 / f46).
- **Console (handheld, same binary, `GOW_VU1_SOA31` on / off; port/nat31/a1-a3, not in git)**: a1 (update_nat31b: SoA
  with padded tails, per-group stores; no sampler, `1b 1x 1x 1b`) gameplay VU 8.524 / 8.532 vs 8.552 / 8.553 us per run
  (-0.3 %). a2 (update_nat31c, sampler, ns per VU run in the gameplay segment): Skin 1013 / 960 (SoA slower), Lit 446 /
  508, Ad23<true> 202 / 206; on the instructions the padded tail group was 19 % of Skin's samples and the FastOps prime
  ~half of its 18 % set-up part. a3 (update_nat31d: + AoS tails of 1-2, BoundOps prime; sampler, two pairs): gameplay
  VU 8.896 / 8.921 vs 8.790 / 8.761 (+1.5 %); Skin 1070 / 982 and 1059 / 987, Lit 478 / 477 and 466 / 482, Ad23<true>
  220 / 205. **So the SoA forms are not faster on the A57**: Skin's SoA loop is 125 instructions per vertex against the
  AoS 134 + its store loop, but with 82 q-register spills, the transposes and the by-element FMULs it ran no faster per
  vertex, and its tags (7-9 vertices) leave a tail in most calls; Lit (tags ~38) gained in one session and not in the
  other. The SoA forms are in the source but off (`K::kQuad = false`). The BoundOps prime pass alone (update_nat31e,
  a4 `1b 1x 1x 1b`, no sampler): gameplay VU 8.742 / 8.810 vs 8.701 / 8.753 us per run: not faster either (the FastOps
  tiny tests it drops sit off the critical path). Both are off by default (`GOW_VU1_SOA31=1` enables the prime pass;
  kQuad = true per kernel for SoA): the shipped path is the AoS one, unchanged. What the A57 rewards here is fewer
  dependent operations per vertex and fewer per-tag passes, not wider vectors (apparently the AoS loops already overlap
  one vertex's chains well enough; not measured per pipe).
- **The wind loops' macValX difference (Optimization 5), explained in part**: with macValX restored and both formulas
  computed on the same value (aarch64 kself, qemu, diagnostic not kept), they disagree exactly on denormal lanes
  (0x80000001, 0x006f5642, 0x00011223, ...): macValX gives Z + U, the inlined `macBitsNeon<true>` Z without U; the x86
  oracle (SSE formula) gives Z + U, hence x86 0 differing. The inputs are identical; the out-of-line `macValRt` instance
  (integer CMEQ / CMTST) computes U correctly, and the MAC formula instances next to windTag's ADDVs are integer
  compares too (no FCMEQ #0.0 fold found), so the cause is still open: next step a lane-by-lane dump of the inlined
  instance's operands (or the same check on the console, not under qemu). The recordings never hit such a lane (full
  checks 0 differing on both). macValX stays out until the two forms agree on such lanes.
- Loop sizes (devkitA64, `port/nat31/soaloops.sh`): Skin's SoA loop 458 instructions per four vertices with the stores
  (AoS: the BoundOps loop 134 per vertex + the store loop), Lit 366, F46 385.
## Optimization 7: structural levers on the recordings - footprints, a second executor, memo of runs (agent gow2-nat32, 2026-11-14; tools only)
Question (brief): is there a lever worth >= 15-20 % of the GS worker besides the kernels, exact: a second VU1 executor
with ordered GS output (re-evaluating "Two VU1 workers" on the packet path's typed carried state), memoized runs, the
VIF / kick copy off the worker? Measured on vif_f1 (fight), vif_g1, vif_g2 (gameplay), 6000 runs each, x86 harness
pkx32 (`port/nat32/sync.sh`), `tools/vu1/pkt/partest.cpp` (build.sh x86 pkx32 partest) and `parsim.py`. Breakdown and
core loads: [profile.md](profile.md) section 12.

**Footprint of a run.** F = the input region the batch starts in (base = TOP + 0 / 341 / 683 by entry pc 0x00 / 0x18 /
0x30: [0, 246), [341, 587) or [682, 928)) + its ITOP header buffer ([itop, itop + 95)); the scratch 928..1023 carries
nothing but CarryK (Optimization 1 / CARRYPOISON), so it could be per executor. Proof per run: vu1pktRunRec on the
snapshot and on the snapshot with every carried qword outside F poisoned (two patterns): same packets, same memory in
F, the poison outside F untouched. **17 786 of 18 000 runs pass**; the rest: the particle program (255, its own layout
over all of qw 0..927), the movie program (254), and kind 3's / 31's clip path (the clipper writes outside F: 8 + 4
runs). No gap of VIF writes reaches CarryK (930.w / 967.w).

**Hazards between runs** (per pair k-1 / k, and k-2 / k-3 in the trace): the VIF gap before run k writes into F(k-1)
in only 17-41 pairs of 6000, and nothing reaches another input region (the three slots are triple-buffered by the entry
pc). But **consecutive runs share the header buffer** in 80-92 % of the pairs (one object drawn as several batches;
TOP and ITOP stay, the pc rotates the slot), and runs write its bookkeeping words: 0.x (the header tag sent: 0x8000),
69 (flags, low nibble cleared), 79-81 (the clip path's saves), 82-85 (the scale rows; 84.x / y / w dead). Run k reads
run k-1's live writes there (poison test) in 850-1351 pairs per recording (0: 196-331, 69: 654-1310, 79-81: 97-220,
82: 128-372, 84: 55-269); run k writes into F(k-1) in 1303-2097 pairs. The input slot repeats every 3 runs (st-3 /
V3 W lanes carried), so at most ~2 runs can be in flight, and only where the header words allow.

**Two-executor schedule** (`parsim.py <trace> P M Hcap`, PAR_TRACE from partest: per run its kind, x86 ns, and hazard
bits against the last 3 runs; the worker parses every gap (P = 0.18 x the mean run, the console's vif / vu ratio),
an eligible run goes to the helper when the helper is idle, helper cost x M, helper busy time <= Hcap of the span):

| model (conflict = ...) | M 1.0, Hcap 1.0 | M 1.3, Hcap 1.0 | M 1.3, Hcap 0.35 | self-unpack, M 1.0, Hcap 0.35 | self-unpack, M 1.1, Hcap 1.0 |
|---|---|---|---|---|---|
| footprint (implementable: gap write into F or any F overlap) | -20 .. -24 % | -1 .. -6 % | -1 .. -3 % | -8 % | -10 % |
| oracle (gap write, a live RAW, a WAR: per word, as observed) | -32 .. -34 % | -18 .. -25 % | -11 .. -14 % | -18 % | - |

(f1 / g1 / g2; "self-unpack": the helper does its run's UNPACKs, the worker only scans the commands at 0.3 P.) Core 3
has ~35 % free in fights (GSStage's poll + wait, profile.md section 12) and a helper there reads the worker's unpacked
data across cores (M >= 1.3 by the pre-decoder's numbers) or unpacks itself (then the worker still scans). The
implementable model gives -3 .. -8 %, before the dispatch / wake latency (a helper sharing core 3 with GSStage answers
between GIF packets at best) and the ordered GS hand-off (the helper's packets into the stage after the worker's
earlier ones). The oracle model would need, per kind, which header words a run reads and writes on which path, i.e.
the run split into a serial header part and a parallel vertex part (tags' set-up and kernels are interleaved and the
kernels' returns steer the path). **Not built**: no form reaches 15 % on this core budget.

**Memo of whole runs.** Keys hashed per run (FNV over the bytes; equal packets checked on every hit):
(a) pc / TOP / ITOP + all of F: 0 hits; (b) kind + the batch's qwords (base .. + the kicked qwords + 2, the sphere
+244) + the header buffer without 0 / 69 / 79-85: 0 hits; (c) a declared read set (batch, sphere, header 0..15 +
64..94, the tags' matrix rows 16 + tag.w .. +7): 0 hits. Equal *packets* (> 256 B) as an earlier run: 799 / 5337
(fight), 1 / 3588, 1615 / 4978; every one of them ~one frame back (distance > 1500 runs: a still camera and still
objects). Their inputs differ (`PAR_MEMODIFF=<n>` prints them): header rows the batch does not use (another object's
leftovers in the same buffer), the bookkeeping words, and vertex lanes the kernel does not read (e.g. qword x lanes
of a kind's pass-through stream). So an exact memo needs the exact read set per kind (which header rows, which lanes,
which flag bits) and a store policy (store on the second sighting); upper bound ~15 % of the fight's larger runs. Not
built. Also 8-15 % of the output vertex records repeat inside a run (strip joints), from other inputs (the next tag's
matrix): no shortcut.

Tools: `tools/vu1/pkt/partest.cpp` (footprint proof, pair hazards with the header word histogram, memo keys and
packet repeats, PAR_TRACE / PAR_MEMODIFF), `tools/vu1/pkt/parsim.py` (the schedule; SELFUNPACK=1 SCAN=0.3), traces
`port/nat32/par/` (not in git).
## Optimization 8: memos of exact results - the later tags' set-up (tagT) and whole runs frame to frame (agent gow2-nat33, 2026-11-14; ext gow2-nat33, `ps2_vu1_pkt_setup.inl`, `ps2_vu1_pkt_memo.inl` (new), `ps2_vu1_pkt.inl`)
Brief: stack exact gains on the GS worker (profile.md section 12): (1) reuse the per-tag / per-run set-up within an
object, (2) a frame-to-frame memo of whole runs with a proven read set per kind. `GOW_VU1_MEMO33` = bits (read at
start, plain global `tv::tset::g_memo33`): 1 the tagT memo (default on), 2 the run memo, 8 verify every run memo hit and
store (the run as well on the real block, compared: packets, qw 0..927, 930.w / 967.w; the run's result kept), 16 store
on the first sighting (tools), 32 every kind of the run memo's rule (tools). The 5 s `GOW_VU1PKT_STATS=1` line ends with
`tag memo <hits>/<calls>` and the run memo's counters.

**Where the set-up repeats** (x86 probes on vif_f1 / g1 / g2, `-DVU1PKT_PROBE33`, not kept): tagT (1.11 ms/f, ~2400
calls per fight frame, ~460 ns each) sees the same matrix rows, flags and run context as the last call on the same
header buffer and matrix offset in 73 % / 70 % / 74 % of its calls (`same rows` = the same tag matrix of the next batch
of the same object: one object is drawn as several batches on one header buffer); its other outputs (the integers, the
blends) are batch-specific and cheap. pathA (0.73 ms/f, once per run) sees equal inputs in 44 % / 62 % / 41 %, but its
expensive part is a few calls among ~40 dependent short operations: not done. pro (0.51 ms/f) reads the batch's tag and
sphere: never equal.

**(1) tagT's memo (`tset::TagRec`, `TagCache`).** tagT's expensive results are pure functions of values: ERLENG of the
first row, the second matrix (`secondMatrixV`), the light rows of both matrices (`lightRows3V`), the scaled rows of
both (`scaleRows4V`). Their inputs: the tag's four rows H.row(16 + tag.w + 0..3), the run's l362 / l456 (the first
tag's 83-85 / 79-81, the same for every tag of a run), the second matrix's rows in memory, constants (the loi values),
and the path (vi10's flag bits, full, p11d0). Per header buffer (two slots by address) a cache keeps the run's context
(l362 / l456 bits; another context bumps its generation: every entry empty) and 128 entries by matrix offset & 127,
each with the rows' bits, vi10, full / p11d0, the second matrix's rows and the results of every call its path made
(acc and the MAC raw value with each). A call whose rows, vi10 and path are the entry's bits takes the results, site
by site in the code's order; at the second matrix's site its rows must also be the entry's, else the call computes and
records from there on (the results before are still the entry's: same inputs). Everything else of tagT runs as before
(the integers, `a.tag`, the blends, texGen's products, the stride). Bits compared, never hashed. Exact: x86 + aarch64
full checks (pktcheck, KCHECK: stag compares every typed tagT, now through the memo, with the Op oracle; FORCE_DECLINE,
reccheck 181, kself 100000 / 0 with half of the stag cases replaying a recorded entry), CARRYPOISON; planted errors
caught by KCHECK (stag): P x (1 + 2^-23) on a hit (5336 / 4199 / 6074 bad), a lane of the replayed light rows, lane w of
the replayed scaled row 3. Hit rate (pktcheck): 70.5 % (f1), ~100 % (g1), 72 % (g2).

**(2) the run memo (`vu1pkt::memo`).** A run of the main program depends on its footprint (input region + ITOP header
buffer, Optimization 7), its kind and TOP / ITOP / pc; its effects are its packets and its stores into the footprint.
- *Repeats* (`tools/vu1/pkt/memotest.cpp`, x86 ns per run): runs whose packets + stores equal an earlier run's are 8.0 %
  (f1) / 11.2 % (g1) / 15.0 % (g2) of the packet path's time (7.7 % / - / 5.8 % with TOP / ITOP / pc in the result);
  kinds 4 / 5 / 6 / 33 (lit, skin, the generic loops: half the fight's time) never repeat. The inputs of such pairs
  differ in header rows the batch does not use (another object's matrices), the bookkeeping rows 79-85, 69.y / z / w,
  stream lanes the loops never read.
- *Read sets* (`memoscan.cpp`: every word of the footprint changed alone, three patterns, every run of the three
  recordings: per kind which places a run reads): rows 79-94 never; 0..15 (the header packet), 64..68, 69.x (69.y for
  the generic entries), 70..78 or 76..78 by kind, each tag's matrix 16 + tag.w + 0..3 and the second matrix (rows
  16..19 when 69.x bit 14 is set: its address 16(ITOP + (float(tag.w) + 2^33)) = ITOP + 16 under round-to-zero),
  tag 0 whole and the later tags' x / y / w, the sphere, the vertex streams but s0.z (and s0.xyz / s2 for the kinds
  7 / 29 / 32). `memo::readSet` builds R from that rule (kinds 2, 4, 7-19, 24, 29, 32; never 3 / 31 (the clipper writes
  outside the footprint), 5 / 6 / 28 / 33-35 (whole bone palettes), 254 / 255).
- *Proof* (`memorule.cpp`, every memoizable run of vif_f1 / g1 / g2): (a) complement: everything in the footprint
  outside R changed at once, four patterns (NaN-like poison, mantissa change, sign flip, the run before's words): the
  same return, packets and stores (a changed word stored by neither run or by both with the same value), 0 differing in
  all 43 434 memoizable runs of the three VIF streams (10 895) and the nine replay recordings par_f1, rec_a / b / g1-g4 /
  live / hw (32 539; `port/nat33/rulerec.sh`); (b) key: runs whose R bits (and kind / pc / TOP / ITOP) equal an earlier run's have its effects (packets;
  every word either run stored holds the same value after both), 0 differing. The first form of the rule (rows 1..15
  only while the header packet's tag is not marked sent) failed (a): rows 1..15 are read in every run.
- *The memo*: a direct-mapped table (8192 slots) by a sampled hash of R (every qword of spans up to 8, every 4th of the
  vertex block; a hit compares the whole key bit for bit); the first sighting notes the hash, the second stores (the
  key bits, the run's packets, its stores as 32-bit words), the third on takes them. The stores come from a run on the
  block with every footprint word outside R poisoned (R's proof: the same packets and stores as on the real words): a
  store = a poisoned word the run left different or a word of R it changed (a store of the value already there is a
  word of R: equal on every hit), then the poisoned words it did not store are put back. Only kinds 2 / 12 / 16 / 24 are
  memoized in the game (`kindOn`: the kinds whose runs repeat with equal R bits on the recordings; for the others the
  key costs more than their repeats give).
- Exact on the recordings: pktcheck with the memo on (bits 0x13: store on the first sighting, hits applied, every run's
  packets and carried state compared with the family oracle) 0 differing; verify mode (0x1b) 0 mismatches in 4465 /
  2180 / 4249 memo runs (stores + hits); x86 + aarch64 full checks with the memo on (CARRYPOISON).
- Hits on the recordings: kind 2 runs whose R repeats: 4.1 % (f1) / 3.0 % (g2) of the packet path's x86 time, kind 12
  0.2 %; g1 0 (kinds 3 / 7: different R each run). Upper bound of the run memo in the fight ~4 % of the packet path.
**Console (handheld, gpvu gameplay segment VU us per run; same binary, `GOW_VU1_MEMO33` per phase; port/nat33/a1-a3, not
in git).** a1 (update_nat33b, `1b 1x 1x 1b`, 1 vs 0): 9.422 / 9.021 vs 9.066 / 9.029. update_nat33b had tagT's two
memo lambdas out of line (calls with the live NEON registers spilled; the harness's aarch64 objects showed them as
functions); update_nat33c (gow2-nat33 73ed95c on gow2-switch 982d175: build branch gow2-nat33-swc 0bd28e8) inlines them (`VU1N_LAMBDA_INLINE`, one copy of
each call: tagT 15.4 KB, before 14.0 KB). a2 (update_nat33c, `1b 1x 1y 1y 1x 1b` = 3 / 1 / 0 / 0 / 1 / 3): **memo 3 (tag +
run memo) 9.980 / 10.007, memo 1 9.054 / 8.984, memo 0 9.068 / 9.012**; fight fps 35.7 / 37.3, 40.1 / 37.6, 45.6 / 44.2
(the fight's own spread). a3 (sampler, GSWorker, fight / gameplay segments, ns per VU run, memo 0 vs 1):
`tset::tagT` 532 -> 472 / 499 -> 444 (-11 %), everything else equal; GSWorker busy 10 884 / 10 888 and 10 484 / 10 463.
Console tag memo hit rate 71.6 % (`tag memo` counters, 213 k tagT calls per 5 s).
- **tagT memo: exact, -11 % of tagT, ~-0.5 % of the worker per run: below the run-to-run spread; no default change.**
  Why so little: on the samples (port/nat33/ann_tagT_off.txt / _on.txt, `annot.py`) tagT is 4247 instructions with a
  768-byte stack frame; 43 % of its samples are stores (`stp` / `str`: the spills of the inlined set-up groups and the
  stores into SetA), 11 % the bound tests' `umaxv`, the FP products 2 %; the two hottest single instructions follow the
  ERLENG square root / divide. With the memo the replayed results cost loads of the entry (cold: 128 entries of ~600 B per
  header buffer) and of the second matrix's rows (`ldr q24, [x2, w10, uxtw]` 4.4 %). What would pay is a tagT with
  fewer spills (tagT is ~4.9 % of the worker in fights), not reuse.
- **Run memo: exact, measured +10 % VU per run (memo 3 vs 1) -> off (`GOW_VU1_MEMO33` bit 2 clear by default).** Its
  stores are the cost: each second sighting copies the 16 KB block, poisons and diffs the footprint word by word (~1400
  words) and allocates the entry (key ~3.4 KB, packets); in the fight and in gameplay most stored runs do not reach a
  third sighting (moving camera / objects), so stores outnumber the hits that would repay them, and the sampled hash +
  slot lookup is paid by every kind-2 / 12 / 16 / 24 run. With the upper bound at ~4 % of the packet path (kind 2's
  repeats), a cheaper store (footprint-only copies, SIMD lane masks, a store on the third sighting) could at best break
  even in fights; not pursued.

## Optimization 9: guarded statics off the run path, the set-up groups' and kernels' cold paths out of line (agent gow2-nat34, 2026-11-15; ext gow2-nat34, `ps2_vu1_pkt*.inl`, `ps2_vu1_nat_lit.inl`, `gs_stage.cpp`, `ps2_memory.cpp`)
Input: the re-profile on update_iopn35b ([profile.md](profile.md) section 14): fights are GSWorker-bound alone (96 %).
- **Change 1, the switches** (cf6b686): every environment switch the run path reads (tv::tvOn / kcheckOn / ktimeOn,
  sv::tv2Mask / svStatsOn, carryPoisonOn, pktForceDecline, the particle decline, vu1pktGameRun's typed / stats / n30
  switches; vu1pkt::stats() and game() as namespace-scope objects; the GS stage's stage() / maxQueuedBytes and
  PS2Memory::gifDirectBuffer's switch) is a plain global read on first use (byte -1 = not read, as vu1hle::timeKernels)
  instead of a function-local static. A guarded static costs an acquire load (LDAR) on every call (2.0 % of the worker's
  fight samples sat on them) and, where the accessor was not inlined (tvOn, tv2Mask, svStatsOn, stats() ... 0.41 ms/f in
  the accessors alone), a call that spills the caller's live NEON values. The environment is read once either way, so
  the values are the same; no env off switch is possible.
- **Change 2, the set-up groups** (e9efb80): nlit::Op::secondMatrixV / lightRows3V / scaleRows4V (shared by tset::tagT,
  pathA, the Op forms) keep only their BoundOps path inline; the FastOpsF / FastOps paths and the exact redo are the whole
  group as before in one cold out-of-line `...VFull`, re-run from the by-value inputs (pure functions: the same results).
  tset::tagT 15.5 -> 4.8 KB, pathA 16.3 -> 7.3 KB in the Switch ELF (nat33: 43 % of tagT's samples were stores, the spills
  of the three inlined forms + redo). `GOW_VU1_SET34=0`: every call through VFull (set by n30Switches; the tools keep 1).
- **Change 3, the buffered kernels' tag** (4414121): tv::tagT<K> for the kernels with a bound proof (Skin, Lit, Ad23)
  keeps only the BoundOps loop inline; FastOpsF / FastOps and the exact redo (same choice, same order) run in one cold
  out-of-line lambda. BoundOps takes 95-98 % of the tags (recordings: f1 skin 2649 / 150, ad23 2098 / 36, lit 1933 / 0).
  tagT<Skin> 12.2 -> 3.9 KB, <Lit> 9.9 -> 3.6, <Ad23> 12.0 -> 4.1. No env switch (the inline copies would have to stay).
- Exact: full.sh both CARRYPOISON (x86 + aarch64) after change 2 and after change 3: pktcheck / KCHECK / FORCE_DECLINE 0
  packets / carried qwords differing, reccheck 181 lines, kself 100000 / 0. Planted: lightRows3V's hot path with row m0
  for row 1 (g1: 105 packets, 1288 runs' carried state), the kernels' cold lambda doing nothing (f1 84 / g2 280 packets,
  KCHECK ad23 / f46). Not observable on the recordings: scaleRows4V's MAC source from row 2 instead of row 3 (no code
  reads those flags before the next FMAC). KCHECK cannot see errors inside the groups (the Op oracle shares them); the
  recordings and reccheck do.
- **Console c1** (update_nat34c, handheld, FTP, `1b Pb Pb 1b 1x 1y`, port/nat34/c1, not in git; all `ACCEPT ok`; restored
  update_iopn35b, read back cd8942d6...). gpvu gameplay segment (same path every run), us per VU1 run vu + vif:
  **1b 8.316 + 1.598 = 9.91 / 8.337 + 1.538 = 9.88 vs Pb 8.731 + 1.552 = 10.28 / 8.695 + 1.608 = 10.30: -3.9 % (VU -4.5 %)**;
  fight segment (profsum t = 105-330 s) vu + vif per run 10.18 / 10.41 vs 10.83 / 10.84 (-5.0 %), worker 19.99 / 19.60 vs
  20.35 / 21.26 ms/f, **fight fps 47.2 / 48.0 vs 46.6 / 44.7** (runs per frame 1965 / 1883 vs 1880 / 1961). 1x (change 2
  off, `GOW_VU1_SET34=0`): gameplay VU 8.462, i.e. change 2 ~-1.6 % of VU, changes 1 + 3 ~-2.9 %. 1y (sampler, GSWorker,
  memmove's callers by `GOW_PC_SAMPLE_LR`): memmove 1.36 ms/f = the kick copy into the stage buffer (vector insert from
  runUnlit<N>) ~38 %, ps2_gs_stage::push <- GifArbiter::submitAndDrain (DIRECT / PATH2 packets) ~25 %, pathAChecked's SetA
  copies ~4 %, the rest small pieces.
- **Trial 4, measured slower, not kept** (ext gow2-nat34-c4 679ccf6, update_nat34d = changes 1-3 + 4 on fb40159): the set-up
  groups' cold calls by value (a Rows4 struct returned) so the caller's raw / acc / rows never have their address taken
  (tagT stored its MAC source `raw` to one stack slot 4 times). Console d1 (`1b Pb 1b`, Pb = update_iopn36b, port/nat34/d1):
  gameplay VU per run 8.420 / 8.527 vs Pb 8.596 (-1.5 %; update_nat34c measured 8.316 / 8.337 / 8.379, -3.9..4.5 %): the
  struct return and the by-value calls added more spills elsewhere (tagT 42 sp stores / 65 loads vs 48 / 50).
- **Check e1** (update_nat34e = gow2-nat34-sw f5c1285, main 18c0bc7c..., vs update_iopn36b; `M M 1 2 3 1b Pb Pb 1b 1y`,
  port/nat34/e1, not in git): ACCEPT ok x8 test runs, irx_reached=0, 0 989 ERROR / OUT OF DATA and missing_audible 0 in all
  9 runs, movie ended=1 x2, save (run1), Load slot 2 (run2), migrated card (run3) -> gameplay (shots). gpvu gameplay vu +
  vif per run **1b 8.495 + 1.552 = 10.05 / 8.461 + 1.586 = 10.05 vs Pb 8.716 + 1.579 = 10.30 / 8.603 + 1.556 = 10.16:
  -1.8 % (VU -2.0 %)**; fight (profsum t = 105-330 s) fps 44.6 / 46.9 vs 47.4 / 40.8, per run 11.41 / 10.50 vs 10.82 /
  10.89 us (fight content noise; runs per frame 1869 / 1926 vs 1847 / 2152). The merged build gains less than
  update_nat34c did against update_iopn35b (-3.9 %); update_nat34c against update_iopn36b in c2 / d1: -2.5..3.1 %; the
  rest is the merged binary's layout (same VU1 sources). 1y (sampler, 4 threads): fights still GSWorker-bound (94 %),
  GameThread 63 % (IOP 0.78 ms/f), GSThread 72 %.
- **New default update_nat34e**: CURRENT_DEFAULT committed first (56c080a), installed by the restore-only session `inst`
  (port/nat34/inst34e.out): main md5 read back 18c0bc7cefd884d7c26d6bf88556cedf. SD switch/gow2 after every session:
  log.txt, log_prev.txt, users, lang. WSL keeps /root/elf_update_nat34e.elf (the default's); my other ELFs / packages
  deleted (update_nat34a-d), harness copies /root/g2pk34h / g2pk34p deleted (/root/g2pk34 + pkx34 / pka34 kept).
- **Merge request**: gow2-nat34-sw f5c1285 into gow2-switch (a fast-forward from 8472cef; my files only:
  ps2_vu1_pkt.inl, ps2_vu1_pkt_vtx.inl, ps2_vu1_pkt_stream.inl, ps2_vu1_pkt_batch.inl, ps2_vu1_pkt_carry.inl,
  ps2_vu1_nat_lit.inl, gs/gs_stage.cpp, ps2_memory.cpp (gifDirectBuffer only)). Not merged by me (merge-only).
- **Next** (fresh agent): fights are still worker-bound (94-96 %), ~2-5 % short of 50 fps in light fights, ~20 % in heavy
  ones. Left on the worker (fight, ms/f): tagT<Lit> / <Skin> / Skin28 ~1.5 each (per-vertex FMAC chains near their floor;
  Skin28 still streams with FastOpsF / FastOps / exact inline per vertex: the same cold-path outlining as change 3 may
  help it), memmove 1.4-1.5 (kick copy ~38 %, DIRECT / PATH2 stage pushes ~25 %: one copy each, the chain buffer is
  reused), clipTagsT 1.3, tpart::run 1.2 (48 KB, per-op exact), tset::tagT 1.1 (ERLENG's sqrt + divide ~11 % of it),
  condvar (EE jobs) 1.2. By-value cold calls (trial 4) were slower: GCC's spills move rather than vanish.

## Optimization 10: code layout, address-free hot state, the particle program's clean values (agent gow2-nat35, 2026-11-15; ext gow2-nat35)
- **Layout** (switch/hot_order.ld, docs/switch.md "Code layout"): the sampler profile's hot functions first in .text
  (GSWorker, GSStage, GSThread, GameThread) by `ld --section-ordering-file`. Console s1: gameplay VU1 run vu + vif
  9.94 / 9.97 vs 10.06 / 10.05 us (-1.0 %) against update_nat34e with identical object code: nat34's merged-vs-branch
  gap was layout. But against update_iopn37c (pair e2) the full candidate update_nat35e is -0.1 %: that binary's
  unordered layout happens to be as good; the ordering removes the layout lottery, it does not beat a good draw.
- **clipTagsT**: the fast cull strip on copies of the Pipe / Setup (the originals go by reference to the out-of-line
  stripExact, so they lived in memory and every byte store through d reloaded them); cull::run VU1N_INLINE (left out of
  line it made the store hook an indirect call).
- **Skin28** (the only streaming kernel): only the FastOpsF step inline, FastOps / the exact redo in one cold lambda on
  copies of the step's state (same choice and order); fastIn inline. tagT<Skin28> 11.6 -> 8.2 KB.
- **tpart**: `C` / `CM<M>` types for values with no exponent-255 lane (add / sub / mul results, madd / msub's written
  lanes): n() of them is the value (nrm is the identity there); mat0-3 / proj normalised once per run, the seed kept
  normalised, each loaded value normalised once. The compiler enforces it (a V never converts to C, put<M> into a C only
  from lanes clean in the source). 48.5 -> 45.5 KB.
- **VU1N_COLD** (noinline + cold) on the exact fallbacks (maddExact, maddExact1, fcarExact, stripExact, logFull).
- Exact: full.sh both CARRYPOISON 0 differing, reccheck 181, kself 0; a planted sprite lane error: KCHECK part 9 / 17 /
  16 runs. **Measured: the code changes together ~0** on top of the layout (s1: 9.97 / 9.97 vs layout-only 9.94 / 9.97):
  the static sp-access counts moved (Skin28 538 / 342 -> 380 / 266 loads / stores) but the hot loops were already
  limited by their live NEON values, not by these spills. GOW_CHAIN_STREAM_FIRST_KB=16 (the worker starts a chain
  earlier) ~0: the worker's idle is EE time between chains, not the first piece's latency.
- Not done: tset::tagT's sqrt / divide (exact only as IEEE sqrt + div; one vector sqrt of two lanes would save ~0.05
  ms/f); memmove (the kick copy is the one copy out of VU memory, which the kernels must write anyway; the DIRECT / PATH2
  stage pushes would need the stage to own the chain buffer: not removable without changing its buffer ownership).
