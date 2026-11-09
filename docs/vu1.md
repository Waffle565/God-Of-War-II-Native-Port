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
raw (the hardware's integer compare keeps the integer 0x400; the exact engine flushes it): now `maxSelf`, raw only with
`GOW_VU1_HWMINMAX=1`.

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
