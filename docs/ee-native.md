# Native EE game functions (hand-written C++, agent gow2-ee1)

Goal (user decision 2026-11-15): 60 fps; GameThread under ~14 ms per frame in heavy fights. The rest of the EE stays
recompiled. Where the GameThread time goes: profile.md section 15. Frame pacing: play.md "Frame pacing".

## Code
`port/ee1/gow2_ee_native.cpp` (main repo). The Switch build copies it as `runner/gow2_ee_native.inc` into its inputs
and includes it at the end of the inputs' copy of `gow2_overrides.cpp` (`port/ee1/build_sw.sh`; a new `.cpp` in the
runner would shift the unity batches). It registers its own game override (`PS2_REGISTER_GAME_OVERRIDE`, applied with
gow2_overrides') and replaces each function's entry and resume PCs in the function table.

Rules for a rewrite:
- same guest-visible results as the recompiled function: GPRs / FPRs / VU0 registers / flags / `pc`, `in_delay_slot`,
  `branch_pc`, guest memory writes (values and order), the cycles charged at checkpoints, the calls it dispatches and
  the context they see;
- guest registers live in host locals; they are written back (`sync`) before every point where the runtime can look at
  the context: `dispatchGuestBranch`, `eeCheckpointDue`, the special-address slow path of a memory access, the return;
  after a dispatched call all locals are reloaded;
- memory accesses keep the generated macros' semantics (RAM direct, else scratchpad / special address with the guest
  pc published, else the mirrored fast path; LQ/SQ ignore the low 4 address bits);
- resume PCs (after a checkpoint or a call the dispatcher resumes) enter with the context as the generated code left it.

## eenat: the lots (eenat-L00, 2026-12-24)
The rewrite of the remaining functions ([ee-native-plan.md](ee-native-plan.md)) builds on this file: the dry
environment moved to `port/eenat/dry.h` (copied as `eenat_dry.h`; adds a scratchpad overlay, so 0x103C30 / 0x10D2E8
are no longer skipped, a read observer and stop points), `RealEnv` gained `lq / sq / call / callr / brk`, and the lots'
code (`port/eenat/lots/<lot>.inc`) comes in through the generated `eenat_all.inc` (REAL / DRY / GLUE sections, only
when present) with `eenat::applyLots` called from `applyEe1`. Contract, switches (`GOW_EENAT_<LOT>`, `GOW_EENAT_OFF`,
`GOW_EENAT_CAPTURE`) and the CPU-only harness: port/eenat/INTERFACE.md. The PC build now holds this file too
(port/eenat/pcbuild.sh).

## Env
- `GOW_EE_NATIVE=0` recompiled functions (A/B), `1` (default) native, `2` check mode (below).
- `GOW_EE_PACE=1`: `[ee-pace]` every 5 s from 0x18ADD0: target fps word 0x2D80B8, clock flags 0x2D80E0, the frame
  step 0x2D80D8 in fields (avg / min / max per call) and the scaled step 0x2D80DC (play.md "Frame pacing").

## Check mode (the recompiled function as the oracle)
`GOW_EE_NATIVE=2`: on every fresh entry, before the real (native) run, both versions run "dry" on copies of the
context: memory writes go into an overlay (reads see the overlay first), a dispatched call is a no-op that records the
target / source / fall-through / kind / all 32 GPRs / pc and returns to the fall-through, checkpoints are recorded and
never due. The recompiled function for the dry run is its generated file compiled a second time in the same unit with
the memory macros pointed at the overlay and `PS2Runtime` replaced by a small dry runtime (`ee1::DryRuntime`).
Compared: the write sequence (address, size, bytes), the call records, the checkpoint cycles and the whole final
`R5900Context` (memcmp). A dry run that meets a special address or a mirror access, or overflows a log, is counted
as skipped. `[ee-native] <fn> calls= checked= mismatches= skipped=` every 5 s, the first 10 mismatches in detail.
With no-op calls the dry runs check the translation on real data for every path the game takes; what a called
function does is the same in both and not part of the check.

## Functions
| function | what | state |
|---|---|---|
| 0x27CB48 | walk a listener list (obj = a0 + 0x48: depth byte +1, a1 pushed on obj's stack; nodes from *(a1 + 0x80) back to a1 + 0x80) and call each handler whose id differs (table 0x362C48, handler = vt[0x84], a0 = listener + vt[0x80]); loop state in the guest frame as in the original | native, check mode; 783 host instructions incl. slow paths against 2129 generated, the loop body without context traffic |
| 0x27CC00 | the pop of 0x27CB48: s0 = obj[(int8)depth * 4] (0 if negative), depth -1, the same list walk calling vt[0x8C] (a0 = listener + vt[0x88]) of each listener whose id (*(u16 *)(e + 2) & 0xFFF) differs; returns v0 = s0 | native, check mode |
| 0x18ADD0 | wait while the GS FINISH word 0x2D8104 is 1 (busy), 20000-iteration countdown between polls | generated code + the countdown skip of gow2_overrides' 0x186E08 (`advanceQuietRepeated`: same guest cycles, the host sleeps at the scheduler deadline instead of spinning) |

## Candidates (profile.md 15)
Leaves (simplest to check): 0x1034C8 (0.17 ms/f, 291 instr, VU0), 0x179C50 (0.13, 106, segment vs triangle),
0x104580 (0.10, 1256, VU0). Short ones with one call: 0x143F28 (0.25, VU0), 0x27CC00 (0.16), 0x140FF8 (0.12),
0x145458 (0.10). The large ones (0x170DB8 0.78 ms/f / 2386 instr, 0x112380 0.27 / 4372, 0x228F90 0.14 / 2727) are
better served by the generic change (guest registers as locals in the recompiler, profile.md 15).

## Register locals (the generic lever, profile.md 15)
`port/ee1/gprcache.py` rewrites one generated function so that the guest GPRs (low 64 bits; the high halves stay in
the context, only 128-bit operations use them), vf1..vf31, ACC and f0..f31 are C++ locals: loaded at entry (before the
resume switch), written back before every statement that hands `ctx` to the runtime (dispatchGuestBranch, syscalls,
breaks, exceptions, MMI / FPU helpers) and before every return, reloaded after it; a checkpoint takes its quiet fast
path inline (EeCheckpointClock::advanceQuiet through a member pointer, ps2_runtime.h unchanged) and flushes / reloads
only around a full checkpoint. READn are inline calls instead of the macros' capturing lambdas (a captured local is
stack resident). Not flushed: the special-address slow path of a memory access (LoadN / StoreN read only ctx->pc; an
address-error exception there would see stale registers, never taken by a working game). Anything the script does not
understand leaves the function as generated.
`port/ee1/gen_xf.py <generated dir> <ee_fight.csv> <N> port/ee1/xf` transforms the hottest functions (33 of the top 40
of profile.md 15 today; skipped: f_acc users, an unusual sync statement) and writes the glue: each runs through
`xfWrap_<fn>`, `GOW_EE_XF=0` keeps the generated ones, `GOW_EE_NATIVE=2` compares both forms on dry runs
(`[ee-native] xf <fn> ...`). `port/ee1/xf/` is generated from the game code: not in git (regenerate it). The build
checks that each transformed function's source equals the build's runner file.
Static result (devkitA64 -O2): context loads about halved in small functions (0x143F28 411 -> 199, 0x140FF8 300 ->
203), code 2-25 % larger; functions with ~20+ live GPRs spill to the host stack instead (0x1759C0: 26 GPRs), so the
console A/B decides which ones keep it.

## Console results (update_ee1b, 2026-11-15, port/ee1/c1, handheld, console_hw.sh max clocks, fight t 105-330 s)
Package update_ee1b (main md5 39f1ac7f0931330f6ee55f45490982d4; ext gow2-ee1 e4934d8 + port/ee1 at a5da738, inputs
inputs-ee1 = inputs-iop + the overrides copy + gow2_ee_native.inc + 33 ee1xf_*.inc), phases `1y 1b 1x 1x 1b`, all
ACCEPT ok, default update_lang3b restored (md5 read back).
- Check (1y, GOW_EE_NATIVE=2): 0x27CB48 5819 calls checked, 0x27CC00 5816, register locals 28 functions seen,
  186 716 calls checked, **0 mismatches**; 1055 skipped (0x103C30 / 0x10D2E8: scratchpad accesses, not dry-runnable).
  `[ee-pace]`: target_fps=60, flags 0x5 (play.md "Frame pacing" confirmed at run time).
- A/B, GameThread in fights (ms/f, profsum.py):

| run | env | fps | ee | busy (ee + iop) | per VU1 run ee+iop (us) |
|---|---|---|---|---|---|
| 1b | native + register locals | 46.8 | 13.54 | 14.30 | 7.74 |
| 1x | GOW_EE_NATIVE=0 (generated) | 43.7 | 14.91 | 15.72 | 8.03 |
| 1x_2 | GOW_EE_NATIVE=0 | 40.5 | 14.99 | 15.80 | 7.43 |
| 1b_2 | native + register locals | 40.9 | 14.16 | 14.98 | 7.21 |

  **GameThread -1.1 ms/f in fights** (busy 14.64 vs 15.76 averaged; ee 13.85 vs 14.95; both pairs lower: -1.42 / -0.82),
  gameplay 12.41 vs 13.33. fps follows the content (GSWorker-bound, 87-91 %). Per VU1 run the difference is ~3 %
  (the fights differed in VU1 runs per frame), so -0.6..-1.4 ms/f is the honest range.
- Not done yet: the full handheld check (U P M 1 2 3 + paired Pb) and a per-function sampler A/B (which of the 33
  keep their gain; the big ones spill, docs above). No default change.

## Per-function sampler A/B of update_ee1b's 33 (gow2-ee2, port/ee2/s2, 2026-11-16)
Phases `1b 1x 1x 1b`, GOW_PC_SAMPLE=1000 on GameThread, 1x = GOW_EE_XF=0 (the hand-written natives on in both), fight
t 105-330 s; `port/ee2/abcmp.py` (eeprof.py per run, the xf symbols mapped to their functions): each function's ms/f
as a share of the EE code outside the set (unchanged code, so content differences cancel), on / off.
- The set: 3.68 vs 4.17 ms/f (-0.49); GameThread busy 14.52 / 14.63 (on) vs 14.79 / 15.97 (off).
- Losers: **0x228F90 +46 %** (136 call sites: every call wrote back all ~20 locals and reloaded them), 0x1034C8 +10 %
  and 0x179C50 +6 % (VU0-heavy leaves), 0x135E48 +7 %, 0x16B1D8 +7 %, 0x144E48 +2 % (noise level).
- Winners include the "spill" suspects: 0x1759C0 -15 %, 0x112380 -7 %, 0x170DB8 -8 %; best 0x24AE28 / 0x10D2E8 -43 %,
  0x140FF8 -33 %. Table: `port/ee2/ab_s2.txt`.

## Register locals in the recompiler (gow2-ee2)
The gprcache.py rules as a recompiler pass, for every function: ext branch gow2-ee2, `ps2xRecomp/src/lib/register_locals.cpp`
(run on each emitted function in `CodeGenerator::generateFunction`), config `[general] register_locals = true`,
`register_locals_skip = [<entry>, ...]` (functions left as emitted; GoW II: the hand-written 0x27CB48 / 0x27CC00, whose
plain files the check mode needs). Runtime side: `ps2xRuntime/include/ps2_register_locals.h` (the SET_GPR_* forms on
locals, READn as inline calls, `ps2RlQuiet` = `PS2Runtime::eeCheckpointQuiet`, the quiet checkpoint made public).
Differences to gprcache.py:
- **write back only what may differ**: a forward dataflow over the emitted lines (a local is clean after the entry
  load and every reload, dirty where a line may write it: SET macro, assignment, address taken; joins at labels from
  every goto, at block ends with the block's entry, at #else / #endif with the #if's entry; the quiet checkpoint's slow
  branch is transparent). Each write-back stores only the dirty set; on anything it cannot follow (unbalanced braces, a
  goto to an unknown label) the function writes back all locals. A call site then stores the few registers set since
  the last reload (arguments, ra) instead of all of them (0x228F90's loss above).
  `PS2RECOMP_RL_ALL_FLUSH=1` (environment of the recompiler) writes back all locals: that output equals gprcache.py's
  text for all 6335 functions both transform (`port/ee2/cmp_py.py`; the recompiler skips 79 more that use no register).
- functions keep their names; a function with no register is left as emitted; any GPR macro left unconverted makes
  the function stay as emitted.
GoW II: 6333 of 6585 functions transformed (`port/ee2/gen_out.sh` runs the WSL build of the recompiler,
`port/ee2/build_recomp.sh`, on port/recomp.toml with the extra lines into /root/ee2-out-<tag>; the plain output equals
the default build's inputs, `port/ee2/cmpdir.sh`).
Check mode: `port/ee2/gen_check.py` puts the plain function (`ee2plain_<fn>.inc`) and the runner's register-locals
function into gow2_ee_native.cpp's dry section for the N hottest functions (`port/ee2/check_fns.csv`, N = 60): with
`GOW_EE_NATIVE=2` their table entries go through a wrapper comparing both on dry runs (`[ee-native] xf <fn> ...`);
otherwise nothing is wrapped. `port/ee2/build_sw.sh <update>` builds it all (inputs-ee2 = inputs-iop + the
register-locals runner files + the overrides with gow2_ee_native.inc + the check glue).

## Dispatch: call-target cache (gow2-ee2)
dispatchGuestBranch was 0.98 ms/f in fights (update_ee1b s2 run1b), 28 % of its samples on one load: the generated
function table entry (`g_ps2RecompiledFunctionTable`, 482 755 slots = 3.9 MB, one per guest word), a cache miss on
most calls. A direct-mapped cache of the call targets seen (4096 entries, 64 KB, `cachedFunctionForCall` in
ps2_runtime.cpp) sits in front of it; every table write (replaceFunction, start-up only) clears it.

## Console results (update_ee2a, 2026-11-16, handheld, max clocks, fight t 105-330 s)
update_ee2a (main md5 98e2bb64d83394f48f4aef26ff5e1592; ext gow2-ee2 8ce8845, port/ee2/build_sw.sh with the
dirty-only register-locals output rl2, 6333 functions, check glue for the 60 hottest; dispatch call cache) against the
installed default update_lang3b (Pb). Logs port/ee2/c1, s3 (not in git).
- Check (c1 1y, GOW_EE_NATIVE=2): 48 checked functions seen (register locals + the two natives), **512 146 calls
  checked, 0 mismatches**, 1011 skipped (scratchpad / special addresses).
- Paired fights (c1, no sampler): GameThread busy **13.69 / 14.31 vs 14.76 / 15.58 ms/f (-1.17)**, per VU1 run ee+iop
  7.16 / 6.86 vs 8.01 / 7.70 us (-11 %); fps 43.9 / 40.3 vs 45.4 / 45.0 (GSWorker-bound, 92 %: follows the content).
- Sampled pairs (s3, GOW_PC_SAMPLE=1000 on GameThread; abcmp2.py, port/ee2/ab_s3.txt): EE code 8.81 vs 10.85 ms/f
  (incl. the natives' 0.53), busy 13.99 / 13.79 vs 15.69 / 15.83, fps 46.0 / 46.8 vs 45.1 / 44.5. 0x228F90 now gains
  (-5 %: the dirty-only write-back). Losers > +4 %: 0x1034C8 +14 %, 0x18B010 +13 %, 0x16B1D8 +12 %, 0x13C010 +7 %,
  0x144E48 / 0x103C30 +5 %, and 0x179C50 (+2 %, +6 % in s2): skipped from update_ee2b on (`port/ee2/gen_rl3.sh`).
- dispatch / scheduler unchanged (1.21 vs 1.24 ms/f): the call cache's own entry load missed as the table had
  (25 % of dispatchGuestBranch's samples on it): the guest code streams enough data between two calls to the same
  target to evict a 64 KB cache. Hence direct calls (below).

## Direct calls (gow2-ee2, `direct_calls = true`)
A JAL whose target is a function the recompiler generates (its renamed functions) is emitted as
`runtime->dispatchDirectCall(rdram, ctx, sub_X, target, source, fall)`: dispatchGuestBranch(DirectCall) with the
function handed in as an immediate, so no table load. Overrides: replaceFunction over a slot that held another
function sets a bit in a 512-byte hashed set (always in L1: read on every direct call); a set bit sends the call
through the table (exact; collisions only cost the table path). Everything else of the dispatch (ring, checkpoint,
dispatch history, guestEntry, the fall-through rules) is the same code (`dispatchResolvedCall`). GoW II: 19 655 JAL
sites, none left on the table path. Check mode: the dry runtime records a direct call as the DirectCall dispatch it
replaces, so the plain function stays the oracle.

## Console results (update_ee2b, 2026-11-16, handheld) - the candidate
update_ee2b (main md5 fc12db4c8f9427da468dc4b30317ed1e; ext gow2-ee2 aa3bed7 on gow2-switch 336e648; generated code
`port/ee2/gen_rl3.sh`: register locals in 6327 functions + direct calls; check glue for the 60 hottest;
`port/ee2/build_sw.sh` on inputs-ee2 = the default's inputs-iop, so lang patch / overlay as the default) against the
installed default update_lang3b. Logs port/ee2/c2, c3 (not in git).
- Full check (c2, max clocks, phases `1y M M 1 2 3 1b Pb Pb 1b`): every phase ACCEPT ok (movie, new game + debug
  save, load of the console save, migrated card, fights); check mode (1y): 46 functions seen, **473 533 calls checked,
  0 mismatches** (709 skipped); default restored, md5 read back, SD = logs / users / lang.
- GameThread in fights, ms/f (profsum.py, t 105-330 s):

| clocks | ee2b busy | default busy | diff | per VU1 run ee+iop (us) | fps ee2b / default |
|---|---|---|---|---|---|
| max (c2) | 14.05 / 14.06 | 15.87 / 15.02 | **-1.39** | 7.09 / 7.04 vs 7.56 / 7.95 | 43.8 / 43.9 vs 43.1 / 46.9 |
| default (c3, EMC 1331 / GPU 307) | 14.95 / 14.64 | 16.44 / 15.98 | **-1.41** | 7.84 / 7.74 vs 8.32 / 8.25 | 41.2 / 45.3 vs 46.2 / 42.1 |

  Gameplay (t 35-60 s, default clocks) 12.58 / 12.47 vs 13.66 / 13.92 (-1.26). fps: no change beyond the run-to-run
  noise in 8 pairs (GSWorker 86-95 % busy is the frame limit; its time per VU1 run is the same in both builds).
- Direct calls (s4: one sampled ee2b fight against s3's two ee2a runs): dispatch / scheduler **1.00 vs 1.21 ms/f**
  (-0.21); EE code 8.66 vs 8.81; sampled busy 13.50 vs 13.99 / 13.79.
- Not done: the VIF1 chain memmove (1.4 ms/f) is the copy that lets the game reuse a chain's sources as soon as
  sendDmaChain returns (the transfer completes at once for the game); skipping it needs proof that no source changes
  before the GS worker reads it (gpu-mesh.md phase 4), left open.

## VIF1 chain copy: can it be skipped? (gow2-ee2, 2026-11-16)
The EE copies every VIF1 chain's RAM blocks into one buffer before sendDmaChain returns (1.4 ms/f in fights): the
transfer completes at once for the game, which may then reuse the sources while the GS worker has not read them yet.
`GOW_CHAIN_VERIFY=1` (ext gow2-ee2 84e31fa, `PS2Memory::chainVerify`): after the worker has run a chain, every block
the EE copied is compared with guest RAM. Console update_ee2v (= update_ee2b + this switch, port/ee2/v1, phases
`M 1b 2`, all ACCEPT ok): intro movie 9 825 chains / 4.0 M blocks / 8.0 GB, fight 29 218 / 32.5 M / 40.3 GB, gameplay
8 604 / 7.5 M / 11.3 GB: **0 blocks changed** while the worker could still read them. So in these scenarios reading the
blocks in place gives the same bytes. It is evidence, not a proof (the game's completion waits are what makes it hold:
the per-frame GS FINISH wait, 0x18ADD0, is tied to the worker). The skip itself is not built: the worker parses one
contiguous buffer and VIF commands straddle DMA tags, so it needs the VIF1 parser on a list of segments (copy only
the pieces a command straddles); keep GOW_CHAIN_VERIFY on in its A/B runs.

## In-place VIF1 chains (gow2-ee3, `GOW_CHAIN_INPLACE`, default on)
Ext branch **gow2-ee3** (worktree ext/PS2Recomp-ee3, from gow2-switch c5e7783). With the GS worker (and no VU1 thread),
sendDmaChain no longer copies a VIF1 chain's RAM blocks: blocks of >= `GOW_CHAIN_INPLACE_MIN` bytes (default 256,
physical RAM, no wrap) become `ChainSeg{addr, n, ram}` entries (adjacent blocks merged); the tags' VIFcodes,
scratchpad / mirror / small blocks still go into the item's byte buffer as inline segments. The worker's
`runVif1Segments` parses the segments in order: every segment but the last in streaming mode (processVIF1Data stops
at the header of a command not complete in it). A command with only its 4-byte header left (the usual case: the
VIFcodes of a tag, the UNPACK payload in the block it references) continues in the next segment with the header handed
in (`m_vif1PendingCmd`), its payload read in place; any other straddling command is assembled in `m_vif1Join` (only
its bytes); a DIRECT with part of its payload in the segment is collected as before. No chain streaming, no chain
copier for in-place chains. `GOW_CHAIN_INPLACE=0`: the copy as before. `[chain-inplace]` every 5 s: chains, segments,
pending headers, joins, RAM bytes read in place.
- Fight (console a1): 785 segments per chain, 2.0 M pending headers, **0 joins**; 42 GB read in place.
- Safety net `GOW_CHAIN_VERIFY=1`: the EE also copies the in-place blocks; the worker compares each RAM segment with
  its copy right before and right after parsing it (`[chain-segverify]`), and every block after the chain
  (`[chain-verify]`, first changed addresses printed).
- Console a1 (update_ee3a, main md5 c965c518..., one binary, `1b` = in place, `1x` = `GOW_CHAIN_INPLACE=0`, order
  b x x b, handheld, max clocks, fight t 105-330 s, logs port/ee3/a1, not in git): every phase ACCEPT ok (movie M too),
  no cut / bad-stream messages, screenshots normal.

| run | mode | fps | GameThread busy ms/f | per VU1 run GameThread / GSWorker (us) | GSWorker vif ms/f |
|---|---|---|---|---|---|
| 1b | in place | 43.9 | **12.06** | 6.14 / 10.53 | 3.48 |
| 1x | copy | 42.9 | 13.87 | 7.03 / 10.88 | 3.05 |
| 1x_2 | copy | 39.3 | 15.44 | 7.05 / 10.40 | 3.30 |
| 1b_2 | in place | 45.0 | **11.89** | 6.33 / 10.71 | 3.34 |

  GameThread per VU1 run -12 % (busy 11.97 vs 14.66 ms/f on average; the two copy runs met heavier content); the
  sampler (s1) puts libc memcpy at 0.13 ms/f (1.46 with the copy) and the chain walk at 0.30 (0.77). The GSWorker
  (the frame limit) costs the same per VU1 run: fps unchanged within noise.
- a1 `1y` (in place + GOW_CHAIN_VERIFY=1, a slow run: 29 fps): 22 344 chains, 8.8 M blocks: **4 blocks (981 bytes)
  of one chain changed** by the time of the after-chain compare, during a loading phase (worker idle 96 %). Whether
  the worker read them before or after the change: the per-segment compare below.
- v2 (update_ee3v, main md5 39a2ff4b..., = ee3a + the per-segment compare; GOW_CHAIN_VERIFY=1, phases `M 1b 2`, all
  ACCEPT ok, logs port/ee3/v2): movie 885 k / fight 6.98 M / gameplay 1.64 M RAM segments: **0 changed before parse,
  0 after parse**, after-chain compare 0 changed blocks (34 k chains, 42 GB). The worker reads the same bytes the copy
  held.

- Full check of update_ee3v (the candidate; GOW_CHAIN_VERIFY off = in place, no extra work), handheld, logs
  port/ee3/c1 (max clocks, `M M 1 2 3 1b Pb Pb 1b`) and c2 (default clocks EMC 1331 / GPU 307, `1b Pb Pb 1b`): every
  phase ACCEPT ok; default update_ee2b restored, md5 read back, SD = logs / users / lang.

| clocks | ee3v busy ms/f | default busy | per VU1 run GameThread (us) | per VU1 run GSWorker (us) | fps ee3v / default |
|---|---|---|---|---|---|
| max (c1) | **11.97 / 11.77** | 14.00 / 13.66 | 6.09 / 6.43 vs 6.83 / 7.22 | 10.78 / 10.73 vs 11.73 / 10.46 | 42.9 / 46.1 vs 38.7 / 46.3 |
| default (c2) | **12.62 / 13.42** | 15.09 / 14.70 | 6.82 / 6.40 vs 7.57 / 7.78 | 11.20 / 11.34 vs 10.32 / 10.50 | 43.8 / 38.6 vs 44.5 / 46.1 |

  GameThread -1.96 (max) / -1.88 (default clocks) ms/f. c2's GSWorker per VU1 run (+8 %) was content: d1 (one
  binary, default clocks, `1b 1x 1y 1y 1x 1b`, 1x = copy, 1y = GOW_CHAIN_INPLACE_MIN=4096; port/ee3/d1) gives the
  GSWorker 10.75 / 10.32 us per VU1 run in place vs 10.38 / 10.69 with the copy (same), GameThread 6.12 / 6.63 vs
  7.59 / 7.14 us (busy 13.59 / 12.83 vs 14.95 / 15.89 ms/f), fps 38.3 / 45.2 vs 44.8 / 39.1 (content noise). MIN=4096
  (1y): GameThread 7.12 / 7.10 us, less gain, no GSWorker difference: the default 256 stays.

## GPR-only register locals (gow2-ee3, recompiler `register_locals_gpr_only = [entries]`)
The listed functions get GPR locals only; their VU0 / FPU registers stay ctx accesses (for functions whose vector
locals spill anyway). update_ee3b (`port/ee3/gen_rl4.sh`: the 15 hot functions with >= 6 VU0 locals) against
update_ee3a, sampler pairs s1b / s1a (port/ee3, `abcmp2.py`): EE code 8.89 vs 8.97 ms/f, within the run-to-run noise
(unchanged functions move +-5-14 %). 0x170DB8 -5.5 %, 0x228F90 -6 %, 0x16A578 -5 %; 0x143F28 +4 %, 0x146818 +6 %,
0x135E48 +7 %, 0x160088 +6 %, 0x143D48 +12 %. No gain worth a check: not used (the option stays).

## 0x170DB8 (top function, 0.60 ms/f after register locals): assessment
2386 guest instructions, 25 calls, 33 loop back-edges, 652 VU0 macro instructions translated to plain NEON (no VU0
flag work; the blend masks are constants). PC samples of update_ee2b (port/ee2/s4) spread over the whole function:
the hottest 512-byte piece of its host code holds 5 % of its samples. An exact hand rewrite would have to redo all of
it for at most a part of 0.6 ms/f; register locals already took 15-30 % (its locals spill: 8 239 stack accesses in
the host code, mostly the VU0 registers). Cheaper next steps: GPR-only locals for VU0-heavy functions (a recompiler
option, A/B per function), then hand rewrites of short hot leaves.
