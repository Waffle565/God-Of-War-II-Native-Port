# Threads and cores on the Switch

What runs where in the Switch build, how to move it, and what the idle CPU time can and cannot be used for. Sources:
ext `ps2xRuntime/include/ThreadNaming.h` (pinning by thread name), `ps2_switch_runtime.cpp` (`ps2xSwitchPinCurrentThread`),
`ps2xIOP/src/emulator/core/sound_engine.cpp` (SoundMix); the `[switch] thread <name>: ... pinned to core N, priority boost B`
lines at the start of every console log.

## Placement (default build update_ee3i)
| core | thread | priority (steps above the default) | fight load, ms per ~22 ms frame | what it does |
|---|---|---|---|---|
| 0 | GSThread | 0 | 13-16 | deko3d backend: GS draws, presentation ([gs-gpu.md](gs-gpu.md)) |
| 0 | IopRun | 1 | small | IOP on the audio clock ([iop-native.md](iop-native.md)) |
| 0 | SoundMix | 0 (`GOW_CORE_SoundMix`, `GOW_PRIO_SoundMix`) | small | mixer, keeps the output buffer filled (the caller never waits) |
| 0 | unnamed (log, clock keeper, disc prefetch, card writer) | 0 | small | libnx puts unpinned threads on the process's default core |
| 1 | GameThread | 0 | busy ~12 (EE code + inline work), the rest guest_wait (VBlank pacing) | EE (recompiled game code), DMA / VIF1 chain hand-off |
| 2 | GSWorker | 0 | 20-22 busy (90-95 %), ~2 idle waiting for EE jobs | VIF1 walk / UNPACKs, every VU1 run (packet path), GIF hand-off to the stage |
| 3 | GSStage | 1 | ~12 (2026-11-14 measure; ~35 % of core 3 free) | GS frontend: the worker's GIF packets into draw state / vertices |
| 3 | ChainCopy | 2 | ~0 since in-place chains (gow2-ee3) | the old VIF1 chain copier |

Moves without a rebuild (env.txt): `GOW_CORE_<name>=0..3`, `GOW_PRIO_<name>=0..9` (steps above the default) or `-1..-9`
(below). Core 3 needs `highest_cpu_id 3` in the npdm (port/switch/nsp/gow.json; set since sw-vu1k5); Horizon schedules
system threads there too, which the GS stage has tolerated (it moved there in GoW1's sw-vu1k5 because the deko3d thread on
core 0 was being preempted by it). Horizon does not time-slice threads of one priority on a core: a thread that must run
promptly next to a busy one needs a higher priority (GSStage, ChainCopy, IopRun do).

The limiter in fights is GSWorker, alone on core 2: no placement change can give it more time. Placement only matters
for the other threads' latency (the EE's job hand-off to the worker, the stage behind the worker).

## Can the idle time run VU1 work? (agent gow2-par1, 2026-11-16): not with an exact split
Free time per fight frame at ~22 ms: core 1 ~10 ms (GameThread ~50 % idle after gow2-ee3), core 3 ~7-8 ms, core 0 a few.
At 20 ms frames (50 fps) that shrinks to ~8 / ~5 ms, in two places. The question was whether GSWorker's runs can be
split over a second thread with output identical to the serial path. Everything below is PC-side measurement on the
recordings; no runtime code was built and the console was not used.

**1. A helper that runs some runs from the worker's VU memory** (the worker parses the VIF stream, a helper executes
runs; one shared VU memory). Two facts bound it:
- Hazards: 80-92 % of consecutive runs share the ITOP header buffer and pass values through its bookkeeping words, and
  the three input slots repeat every 3 runs, so mostly the VIF parse overlaps with a run (gow2-nat32, vu1.md
  "Optimization 7"). Re-run of `tools/vu1/pkt/parsim.py` (conservative = implementable hazards) with the helper at half
  a core (core 1 now): **-14 % (M 1.0), -8 % (M 1.15), -3.5 % (M 1.3)**; with a whole core -23 / -15 / -6 %.
  M = the helper's slowdown from reading VU memory written on another core.
- M on this hardware was measured twice and is large: GoW1's `PS2X_VU1_ASYNC` (VIF on one core, VU1 runs on another)
  made each run 9 -> 13.9 us (M ~1.5); GoW II's VIF pre-decoder (unpacked data written on core 3, read on core 2) took
  the worker's VIF part from 2.0 to 5.6 us per run (vu1.md "Fight levers"). At M >= 1.3 the gain is a few % before
  the hand-off latency. Not built.

**2. Two executors with their own VU memory** (each applies every VIF write, runs only its own runs, outputs merged in
order; nothing crosses cores but the packed chain and, where needed, forwarded run results). Measured with the replay
harness on the vu1par fight recording (6000 consecutive runs, `port/vu1rec/par_f1.*`, every VIF byte from the stream's
mask), new owner rules `GOW_VU1N_REPLAY_PAR_BY` (ext gow2-par1 9b94974, replay only; `port/par1/repl.sh`): runs whose GIF
packets differ from the serial run's because they read memory a run of the other executor wrote (each failure resynced):

| owner of a run | failing runs of 6000 |
|---|---|
| alternating single runs (gow2-vu1par) | 870 |
| groups of 128 runs (gow2-vu1par) | 40 (at 47 group starts) |
| by header buffer (ITOP 246 / 587; objects alternate the two) | **148** |
| groups of 2 / 4 objects | 270 / 195 |
| random per object | 194-198 |

Whole objects keep the header bookkeeping local (an optimistic schedule with only the d <= 3 hazards of the partest
trace, `port/par1/repsim.py`, would give -33 .. -41 %), but 2.5-4.5 % of the runs read slot data that the previous run
in the same input slot (the other executor's, at an object boundary) changed in place: 123 of the 148 are not fixed by
any single 64-qword block (`_QW=1`), i.e. they read the slot's vertex streams as the other executor's run left them.
Making that exact needs either
- forwarding the slot from the other executor at the next object's first runs, which has to wait until that executor
  has parsed up to the run, i.e. until it has finished the previous object: objects run one after the other again; or
- speculation (run on the stale slot, verify against the forwarded slot, re-run on a mismatch), which needs the exact
  read set of every kind: the memo work (gow2-nat33, not merged) has proven read sets only for kinds 2 / 4 / 7-19 / 24 /
  29 / 32, not for Skin (5 / 6 / 28), the clip kinds (3 / 31) or the generic kinds, and comparing whole regions fails
  almost always (the start memory differs in unread words in 5522 of 6000 runs).
On top, each executor would unpack every gap (~2.7 ms/f each) and a 50 / 50 split puts ~12 ms on the second core,
more than core 1 or core 3 has free at 50 fps. Not built.

**3. Data-parallel vertex loops inside a run** (GoW1's `GOW_VU1_SPLIT`, ps2_vu1_split.inl): the typed kernels run per
tag (<= 128 vertices, ~2400 tag set-ups per fight frame, a few us each) with a carry through the software-pipelined loop
and the tag's exit registers; a cross-core hand-off per tag costs about what half a tag's loop takes. Not built.

Re-check on the GPU mesh path (gpu-sh12, 2026-11-24, gpu-mesh.md s. 23): with core 3 ~83 % idle the live-stream bound
of the footprint rule is ~0 % at M 1.3 (every mesh run's ring / key-table / pool work is serial in run order); only header
speculation reaches -5 .. -9 % (M 1.5 / 1.3) before hand-off costs. Not built.

**Verdict**: the reason "second executor" was ruled out still holds with today's free time; the object-level form fails
on in-place slot data at object boundaries. GSWorker time has to come from less work per run (the GPU mesh path,
gpu-mesh.md; kernel bodies) or fewer idle gaps (the EE / worker job bubble, `PS2X_GS_WORKER_DIAG`).

Tools (gow2-par1): `port/par1/repsim.py` (replicated-memory schedule bound on a partest trace), `port/par1/repl.sh`,
`repl_all.sh`, `repl_qw.sh` (replay runs, WSL), `port/par1/hbuild.sh` (x86 harness par1x from the ext worktree
PS2Recomp-par1), `port/par1/globals.sh` (mutable globals of the VU1 run path in a Switch ELF: what a second executor
thread would have to make per-thread; list for update_ee3i in `port/par1/globals_ee3i.txt`: g_game (MainState, particle
state), the stats counters, `sv::resolveStreams`' scratch, `classifyRun` / `loopsOfModule` caches; the families'
own state is already `thread_local`).
