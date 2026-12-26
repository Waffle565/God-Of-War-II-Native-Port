# Optimization plan (GoW II Switch, fights): per-frame breakdown and ranked candidates

Agent gow2-opt, 2026-12-22. Input for the optimization phase (user order: GPU transfers -> optimization -> clock sweep;
goal fights >= 50 fps stable, then 60, then lower clocks). Measurement only: no runtime code or default changed.
Builds named here: the console default update_comb3 (gow2-switch 99d7b3c, main c009ed51, symbols
`port/mile/syms_update_comb3.txt.gz`, ELF WSL `/root/elf_update_comb3.elf`).

## Sources and method
- **Console d1** (agent gow2-comb, 2026-11-29, `port/comb/d1/run1b*`): update_comb3, plain (no sampler), handheld,
  console_hw.sh fight t = 105-330 s: the reference thread loads (`tools/switch/profsum.py`, `port/gpu11/gssum.py`).
- **Console p1** (this agent, 2026-12-22, `port/opt/p1`, not in git; scripts `port/opt/con1.sh`, `runcon.sh`):
  the default package itself as the test build, handheld, same fight. `1x` = sampler 1000 Hz on GameThread / GSWorker /
  GSStage / GSThread (`GOW_PC_SAMPLE=1000`; costs ~2-3 fps); `1y` = `GOW_DK_GPU_TIME=1 GOW_GSW_FINE=1` (GPU spans per
  frame and per vertex stage). Grouping: `port/opt/stages2.py <worker|gsthread|stage|ee> <pcs> <syms> 105000 330000
  <frames>` (port/gpu12/stages.py extended with the GPU-mesh worker side, the GS thread's groups and template-argument
  stripping); tables `port/opt/p1_{worker,gsthread,ee}.txt`, GPU `port/opt/p1y_gputime.txt` (`port/sh7/gputime.py`).
  Montage `port/opt/p1_montage.jpg` (1x | 1y): pictures correct (menu, intro, fight).
- **Console p2** (this agent, `port/opt/p2`, `port/opt/con2.sh`): the same fight at the **shipped clock rates**
  (`GOW_EMC_MHZ=0 GOW_GPU_MHZ=0` = the system's handheld rates EMC 1331 / GPU 307.2 MHz; CPU 1785 as always), 1b plain
  and 1x with GPU spans. Results in "Clocks" below.
- Every console number in the project's history (325 logs) ran with `GOW_EMC_MHZ=max GOW_GPU_MHZ=max` from
  console_hw.sh's env.txt (EMC 1600, GPU 460.8 MHz); the runtime without env.txt leaves EMC / GPU at the system rate
  (`ps2_switch_runtime.cpp` clockWantedHz: CPU 1785 by default, EMC / GPU 0 = untouched). See "Clocks".
- All runs keep `GOW_PERF_DIAG=1` (the per-5 s lines); its per-batch GS-thread timers are on only then
  (`cpuTimed`, gs_hw_backend.cpp), so the GS thread's clock reads (~0.5 ms/f in the sampler) are a measuring cost the
  user's runs do not pay. PC timings were not needed: the console sampler answered every split.

## 1. Thread loads in the fight (update_comb3, handheld, EMC 1600 / GPU 460.8 / CPU 1785)
| thread (core) | d1 plain: 51.6 / 52.0 fps, 19.37 ms, 1838 runs/f | p1 1x sampler: 44.7 fps, 22.35 ms, 1973 runs/f | p1 1y GPU spans: 49.4 fps, 20.24 ms |
|---|---|---|---|
| **GSWorker (2)** | **17.85 ms/f (92 %)** = vu 14.21 + vif 3.64, idle 1.52; 9.71 us / run | 19.71 (88 %), idle 2.64 | 18.44 (91 %) |
| GSThread (0) | 15.39 / 16.08 (79-83 %) | 17.20 (77 %; sampler: 15.1 on CPU + 2.8 GPU-fence waits) | 17.13 (85 %) |
| GameThread (1) | 12.24 busy (ee 11.60 + iop 0.64), guest_wait 7.13 | 12.53, guest_wait 9.83 | 12.48, guest_wait 7.77 |
| GSStage (3) | 2.64 (`gs_ms`) | sampler busy 3.86, **waiting 18.5 ms/f (83 %)** | 2.96 |
| **GPU** | (not timed) | | **17.97 ms/f busy (89 %)**: draw 15.31, shuffle 2.12, scale 0.32, present 0.10 |

**Who limits (max rates; at the shipped rates the GPU alone, section 2).** At 50 fps the worker is the limiter (92 % busy; its 1.5 ms idle is the frame gap, gpu-mesh.md s. 17).
The GPU (89 % at the *max* GPU clock) and the GS thread (80-85 %) are close behind. For **60 fps (16.7 ms)** all three
are over budget: worker busy <= ~15.2 ms (-15 %, keeping the 1.5 ms gap), GSThread <= ~14.5 ms (-10 %), GPU <= ~15.5 ms
at 460.8 MHz (-14 %). GameThread (12.2-12.5 busy) and GSStage (3-4 busy) have room: **core 3 is ~18 ms/f idle, core 1
~7-10 ms/f** (the EE's VBlank pacing / FINISH waits). The EE's code is on the critical path only inside the frame gap
(~0.5 ms/f: the main chain walk 0.39 + handler, s. 17), so EE speed-ups do not move fight fps now; they matter only
for the clock sweep after the worker / GS thread / GPU are below it.

### 1a. GSWorker (core 2), p1 1x, fight, busy 20.25 ms/f sampled (10.3 us / run)
| group | ms/f | % busy | main symbols (ms/f) |
|---|---|---|---|
| GPU-mesh worker side: tag keys / constants, KeyTab, finishes, packing on a miss | **5.54** | 27 % | meshu::tag 0.82, mesh::tag Skin 0.49 / Lit 0.37, stripPos 0.41 (families 13 / 14 positions), KeyTab::find 0.31, tagDefer 0.26, meshs / meshsa / meshg tags 0.55, meshu::finish 0.23, mesh::finish 0.16, packAll 0.17, setupRows 0.15 |
| CPU kernels still on the worker | **4.04** | 20 % | tpart::run 0.98 + replay 0.06 (particles), clip-path cull 1.09 (cull::run 0.55, classify 0.42, skipBody 0.12), strip clip 0.49 (tclip sClassify 0.25, strip 0.18, stripSkip0 0.06), tagT<Skin28> 0.27, tagT<Ad23> 0.27, clipTagsT 0.16, verticesColDiv 0.08 |
| per-run / per-tag set-up | 2.51 | 12 % | pathA 0.89, tagT 0.58, pro 0.57, OnA<Skin>::setup 0.15 |
| UNPACKs | 2.04 | 10 % | unpackFastT V4-32 0.44 / V3-8 0.33 / V2-16 0.28 / V3-16 0.28 / V3-32 0.25, unpackInto 0.34 |
| runUnlit<K> bodies (inlined loops / kick) | 1.92 | 9.5 % | runUnlit<2> 0.26, <5> 0.32, <4> 0.21, <11> 0.17, <6> 0.14 |
| output (copies into the GS stage, kick headers) | 1.48 | 7 % | memmove 0.93, stage push / commitDirect / gifDirectBuffer 0.24, kickHeader 0.07 |
| VIF walk / parse | 1.26 | 6 % | vu1pktGameWalk 0.66, processVIF1Data 0.49 |
| classify / per-run glue | 1.18 | 6 % | vu1pktGameRun 0.55, runKind 0.18, isProgram 0.11, canonicalGen 0.10, codeInfoFor 0.09 |
| other | 0.29 | 1 % | __aarch64_read_tp 0.13 (thread_local left in vu1nat), memcmp 0.06 |
| (wait, not busy) | 2.12 | | condvar in gsWorkerLoop 91 %, stage mutex in flushStaged 8 % |

The worker's time has no dominant item: the largest single symbol is 0.98 ms/f (4.8 %). Compared with gpu-mesh.md s. 22
(update_sh10, 20.6 ms/f): the mesh side 6.8 -> 5.5, CPU kernels 4.1 -> 4.0, set-up 2.45 -> 2.5, unpack 1.97 -> 2.0, VIF
walk 1.31 -> 1.26, runUnlit bodies 1.75 -> 1.9, output 1.19 -> 1.48, glue 1.06 -> 1.18 (content 1973 vs ~2000 runs/f).

### 1b. GSThread (core 0), p1 1x, busy 15.07 ms/f on the CPU + 7.3 waiting (2.8 of it GPU fences)
| group | ms/f | main symbols |
|---|---|---|
| GPU-mesh commands | **3.57** | submitMesh 1.54 (slot records, ring / pool bookkeeping), **gsmesh::setupRows 0.96** (deferred Skin / Lit set-up rows, once per tag), gsmesh::skin 0.67 + ExpandMesh 0.26 (CPU model of batches expanded on the CPU: joined-cpu / fallbacks) |
| memmove / memset | **2.84** | submitMesh's slot / pool writes, draw vertex uploads, texture uploads (gpu-mesh.md s. 16 / 17 callers) |
| textures / CLUT | **2.69** | BeginTransfer 0.47, LoadClut 0.46 + 0.36, recordHash 0.25, newRecord 0.21, BlockHash 0.18, fmt 0.11, cellOf 0.11, readRect 0.10, completeRecord 0.10, ClutHash 0.09 |
| draw state / programs | ~2.2 | Impl::draw 0.73, useDrawProgram 0.49, meshWrapPlan 0.25, bindProgramResources 0.25, GSDrawState== 0.17, prepareDraw 0.11, flushPendingDraw 0.12 |
| deko3d / kernel | ~1.0 | svcSendSyncRequest 0.37 (nvioctl kick-offs, bufferqueue), armDCacheFlush 0.18, dk* binds 0.29 |
| clock reads (PERF_DIAG timers) | ~0.54 | steady_clock / clock_gettime: absent without GOW_PERF_DIAG |
| CPU vertex conversion (kicks / runs / sprites) | 0.35 | the raw / pulled paths took nearly all of it (gs-gpu.md) |
| queue (Execute) | 0.30 | |
System calls: 29 % + 7 % of its svc records are `eventWait <- nvFenceWait` / from submitMesh: the GS thread waits
for the GPU (ring / pool reuse, the 3-frame limit), ~2.8 ms/f. That is the GPU being near its limit, not CPU work.

### 1c. GSStage (core 3): busy 3.86 ms/f
Its loop 1.10, processGIFPacket 0.46, drawState 0.19, writeRegister 0.18, memmove 0.40, SubmitMesh 0.27, vertexKick
0.10; **waiting 18.5 ms/f**. Since the GPU mesh path the GS frontend has little left (profile.md s. 18).

### 1d. GameThread (core 1): busy 12.68 ms/f, waiting 9.69
Recompiled EE code 9.55 (sub_00170DB8 0.76, sub_001759C0 0.30, native27CB48 0.24, sub_00112380 0.23, sub_00143F28
0.19, sub_001034C8 0.18, sub_00166D50 0.16, ... flat as in profile.md s. 15), dispatch / scheduler 1.20
(dispatchResolvedCall 0.44, dispatchDirectCall 0.23, cachedFunctionForCall 0.11, EeScheduler 0.35), IOP 0.57, VIF /
DMA chain 0.39, allocator 0.16, copies 0.15. The waits are svcWaitProcessWideKeyAtomic in processDueDeadlines (pacing)
and the FINISH wait.

### 1e. GPU (p1 1y, 460.8 MHz, per fight frame, 43 windows)
busy 17.97 ms: draw 15.31 (plain GS draws, i.e. CPU-converted / raw / pulled batches, 4.27; the GPU-mesh vertex-stage
keys f87a9390 2.64, 3e54028e 2.31, da8afa0d 1.36, 81ba4ff8 1.33, 6196f4da 0.57, 542e78bb 0.39, ce2dbc14 0.38, ... ~9.3
ms together), shuffle 2.12, scale 0.32, present 0.10. The mesh families' vertex stages are the GPU's largest block:
they emulate the VU's round-toward-zero arithmetic per operation (`mz` / `az`, ~15-20 instructions per float op,
gpu-mesh.md s. 12).

## 2. Clocks: the shipped rates make the fights GPU-bound at ~35 fps
The package runs at what the runtime sets without env.txt: CPU 1785 MHz, **EMC 1331 and GPU 307.2 MHz (the system's
handheld rates)**. Console p2 (same default build, same fight, `GOW_EMC_MHZ=0 GOW_GPU_MHZ=0`; ACCEPT ok, montage
`port/opt/p2_montage.jpg` correct, SD left with logs / users / lang + the default, md5 read back):

| | max rates (d1 / p1, every test so far) | **shipped rates (p2 1b plain)** | shipped + GPU spans (p2 1x) |
|---|---|---|---|
| fight fps | 51.6 / 52.0 | **36.7** (min 32.2, max 40.8) | 33.1 |
| gameplay fps | 54.1 / 53.6 | **42.5** | |
| GSWorker job | 17.85 ms/f (92 %) | 19.61 (72 %), idle 7.7 | 21.0 (69 %) |
| GSThread | 15.4-16.1 (80 %) | **26.9 (99 %)**, mostly waiting for GPU fences | 29.0 (96 %) |
| GameThread busy / gsq_wait | 12.2 / 1.8 | 12.9 / 17.1 (the stage waits for room in the GS thread's queue) | |
| GPU busy per fight frame | 17.97 ms (460.8 MHz) | | **28.4 ms** (307.2 MHz): draw 24.5 (mesh vertex stages ~15: f87a9390 4.72, 3e54028e 3.88, da8afa0d 2.38, 81ba4ff8 2.18, 6196f4da 1.39; plain GS draws 6.30), shuffle 3.18 |

GPU time scales with the clock (28.4 / 18.0 = 1.58 for a 1.50 GPU clock ratio and 1.20 EMC ratio). So **for the user
the fights run at ~35 fps and the GPU is the only limit**; the "~48-52 fps" of every report is the max-rate figure.
Two ways out, not exclusive: set EMC / GPU to the handheld maximum by default (the runtime already raises the CPU; 460.8
MHz is Nintendo's top handheld GPU rate; cost: battery / heat, a user decision), and cut the GPU's work (#2 below),
which the later clock sweep needs anyway.

## 3. Ranked candidates
Gains are ms per fight frame on the named resource; fps moves only when the largest of worker / GS thread / GPU moves.
"Exact" = no change to any value the GS sees (the PC oracle checks: CHECK / KEYCHK / VSTATE / VCHK / SETCHK, fight tees
0 / 121 with and without RAWCPU). Effort: S <= 1 day, M 2-4 days, H a week or more (agent days).

| # | candidate | resource | expected gain | exactness risk | effort | evidence / notes |
|---|---|---|---|---|---|---|
| 1 | **EMC / GPU at the handheld maximum by default** (`clockWantedHz` defaults 1600 / 460.8 instead of 0; env.txt `GOW_*_MHZ=0` keeps the system rates) | GPU, memory | fights 36.7 -> ~51 fps, gameplay 42.5 -> ~54 (section 2) | none | S (one line + console check) | user decision (battery / heat); every A/B of the optimization phase should run at the rates that ship |
| 2 | **Native `.RZ` / `.FTZ` float ops in the mesh vertex stages** (DKSH post-pass on deko3d's compiled stages: plain `precise` FADD / FMUL / FFMA get Maxwell's round-toward-zero / flush-to-zero bits instead of the `mz` / `az` integer emulation) | GPU | -3 .. -6 of the ~9.3 ms mesh vertex stages at 460.8 MHz, -5 .. -9 of ~15 ms at 307.2 MHz | **medium**: the PC GL oracle cannot run the patched binary; needs a console-side check (vertex outputs written to a storage buffer in a check variant, compared with the CPU model `gsmesh::vertex`, as VCHK does on PC) | H | gpu-mesh.md s. 12 "What would change that"; status.md gow2-mile row "exact RZ via Maxwell .RZ/.FTZ (DKSH post-pass)". At the shipped 307 MHz the mesh vertex stages are ~15 of the GPU's 28.4 ms per fight frame: this is the lever for the shipped rates, for 60 fps (18 ms/f at max) and for any lower GPU clock in the sweep |
| 3 | **Profile-guided optimization (GCC `-fprofile-generate` / `-fprofile-use`) of the runtime** (vu / gs / gs-gpu sources, not the generated EE code): one instrumented console fight writes .gcda to sdmc (`-fprofile-generate=sdmc:/switch/gow2/pgo`, `-fprofile-update=atomic`), the rebuild uses it (`-fprofile-partial-training`) | worker, GS thread, stage (all CPU threads) | worker -0.9 .. -1.8 (5-10 %), GS thread -0.7 .. -1.5 | none in principle (same source, `-ffp-contract=off` kept; only a compiler bug could differ): rerun the aarch64 VU1 harness (tools/vu1/harness) bit-exact replays + one console montage | M | never tried (GoW1 noted only "clang PGO: we use GCC"); the worker is ~250 small branchy functions at their instruction floor (profile.md s. 10-13): code layout / inlining / branch-weight gains are what is left there; toolchain check: an instrumented libnx program links (`port/opt/pgotest/t.sh`: devkitA64 GCC 16.1, `-fprofile-generate=sdmc:/... -fprofile-update=atomic`, libgcov present; not run on the console); the game is left via HOME (no exit), so the instrumented build must call `__gcov_dump()` itself (e.g. at `GOW_PGO_DUMP_AT=<s>`) |
| 4 | **Move deferred set-up work to core 3**: (a) the GS thread's `gsmesh::setupRows` (0.96) done by GSStage in `GSThreadedBackend::SubmitMesh` (rows written in place into the ring's tag record, kSetDefer cleared: every later reader, GS thread, CPU model, checks, sees final rows); (b) then widen the worker's deferral (tagDefer) to more of pathA / pro / tagT's outputs that only feed GPU constants, computed on GSStage instead of the worker | (a) GS thread; (b) worker | (a) GS thread -0.9; (b) worker -0.5 .. -1.5 (of set-up 2.5 + tag constants) | low (a: the same function, same RZ / FTZ scope; b: SETCHK covers the deferred forms) | (a) S, (b) M-H | core 3 has ~18 ms/f idle; unlike the ruled-out second executor / core-3 prefetch this moves *output-side* work that already crosses to the stage (no extra cross-core reads by the worker). (a) also shortens the stage lag of the frame gap (the stage waits for room in the GS thread's queue: GameThread `gsq_wait` 1.8-3.3 ms/f) |
| 5 | **Particles on the GPU** (family 16 step B is PC-exact; another agent is on it) | worker | -0.7 .. -1.0 (tpart::run 0.98 + replay) | per that work's checks | (in progress) | only listed for the budget |
| 6 | **GS-thread texture store / CLUT bookkeeping on the stage side** (record creation / hashing / BlockHash / LoadClut's array build done when GSStage enqueues BeginTransfer / Upload / LoadClut; the GS thread only binds) | GS thread | -1.0 .. -1.5 (of 2.7) | low-medium (the store's state at each draw must stay in stream order: one owner per structure) | M-H | needed for 60 fps (GS thread -10 %); same core-3 argument as #4 |
| 7 | **Worker output copies by reference**: DIRECT / PATH2 payloads (in-place chain bytes, stable until the chain completes) handed to the stage as (pointer, length) instead of copied by the worker; the stage copies / parses | worker | -0.3 .. -0.5 (memmove 0.93: ~30 % stage pushes, gpu-mesh.md s. 16) | low (byte stream unchanged; lifetime rule = the chain-stream's) | M | small; do after #3 / #4 |
| 8 | **GS-thread copies into GPU memory written in place** (submitMesh slot records / pool vertices built in the mapped ring instead of a staging vector + memcpy; `meshSlotStage` is filled then copied) | GS thread | -0.5 .. -1.0 (of 2.8 memmove) | none (bytes unchanged) | M | `GOW_DK_CACHED_SSBO=1` (cached storage) was slower (s. 17): keep write-combined memory, write sequentially once |
| 9 | **EE: frame-gap code** (the chain walk 0.39 ms before the main kick, the FINISH handler) and **EE throughput for the clock sweep** (top functions 0x170DB8 0.76, dispatchResolvedCall 0.44 + DirectCall 0.23) | GameThread | fps: <= 0.3 ms of the gap; throughput: -1 .. -2 ms of 12.5 | per function check mode (ee-native.md) | M per item | the EE has ~7-10 ms/f of slack in fights; rank it up only when the clock sweep makes GameThread the limit (at 1224 MHz it would be ~18 ms/f) |
| 10 | **Memory / cache**: the worker's KeyTab (256 KB), the unpack expansion (~8 MB of qwords per frame) and the GS thread's copies share the A57's 2 MB L2; huge-page / TLB behaviour of the 32 MB guest RAM mapping unknown | worker | unknown | none | S to measure (a run with the GS thread's copies cut, e.g. `GOW_GS_HW_...` off, is not exact; a synthetic L2-thrash thread on core 3 would show the sensitivity) | no PMU access from user mode on Horizon: only indirect A/B |

**Not recommended (evidence against, or already ruled out):** composing GS shuffle chains into native passes
(gow2-shuf, [native-inventory.md](native-inventory.md) #6: GoW II's chains write disjoint channels, no fragment saving),
fragment / barrier reduction, SEGSUBMIT, a second VU1
run executor on core 3 (`GOW_VU1_PAR2SIM`), core-3 prefetch / VIF pre-decode, deeper EE / worker pipelining, GOW_VU1_LAZY
(and any variant that keys static streams by address / write generation instead of content: it needs the same
"materialize before any reader" bookkeeping that made LAZY slower), clip cull on the GPU, whole-draw caching across
frames, GPU sprite expansion (SPRPULL), MESHGRP, GOW_GS_HW_SPRRUN, per-line polishing of single kernels, set-up memos
(tagT memo exact but slower on the A57, profile.md s. 13), skipping UNPACKs nobody reads by per-slot record lists with
source-byte keys (gow2-vifnat offline gate: ceiling 16-34 % of the UNPACK time, key alone ~2x that, cheapest bookkeeping
already slower than expanding; native-inventory.md #8).

### Order for the optimization phase
1. #1 decided with the user (battery / heat): every later A/B then runs at the rates that ship.
2. #2 native RZ in the mesh vertex stages: the only lever at the shipped GPU rate, the next wall at 60 fps, the first
   one when the GPU clock drops in the sweep.
3. #3 PGO (broad, exact, moves all CPU threads at once) and #4a (S, GS thread) in parallel with #2.
4. #4b / #6 (core 3 takes set-up and texture bookkeeping), #5 when the particle work lands, then #7 / #8.
5. Clock sweep: CPU first only after the worker is below ~15 ms; the EE (#9) becomes relevant there.

## 4. Prototypes
None built: the cheap ones still need a PC tee pass (2 x 121 shots) and paired console phases to show anything, and
none of them moves the frame at the shipped rates (GPU-bound). Ready to build first: #4a (GSStage computes the deferred
`gsmesh::setupRows` in `GSThreadedBackend::SubmitMesh`, in place in the ring's tag record under `gsfp::RzScope`, clears
kSetDefer; `setupRows` itself returns the rows unchanged once the flag is clear, so the GS thread, the CPU model and the
checks need no change; env flag off by default). Toolchain check for #3 only (`port/opt/pgotest/t.sh`).

## 5. #4a / #4b built: deferred set-up on GSStage (core 3), agent gow2-c3
Ext branch **`gow2-c3`** (worktree `ext/PS2Recomp-c3`, off gow2-switch 99d7b3c = the update_comb3 sources): cc7245d,
127dd2d, 52e8611, aeedcd2. Both parts behind env flags, **off by default** (the build without them behaves as before).
- **#4a `GOW_GS_SETUP_STAGE=1`**: `GS::meshDraw` (GSStage, before `SubmitMesh`) runs `gsmesh::setupRows` for every
  deferred Skin / Lit tag (kSetDefer) of the batch under `gsfp::RzScope` and writes the rows **in place** into the ring's
  tag record, clearing kSetDefer (the other flag bits and rows 20-23 stay). The GS thread's resolve in `submitMesh` then
  finds no deferred tag; every later reader (slot copy, CPU model `ExpandMesh`, the checks) sees the final rows. The
  worker is done with the record at the kick, nothing reads it before GSStage, and a batch drawn twice finds the flag
  already clear. `=2` check mode: GSStage keeps each record's original (keyed by ring address + the command's seq), the GS
  thread recomputes `setupRows` from it in its own RZ / FTZ scope and compares rows / record (`[gs-setstage-chk]`).
- **#4b `GOW_GS_SETLAST_STAGE=1`** (the part of "more worker set-up on core 3" that needs no new deferred forms): the
  Skin / Lit / kinds `mesh::finish` leaves `gsmesh::setLast` (the batch's last vertex through the model, `Cmd::last*`) to
  GSStage (`Cmd::pad2` bit `kPendLast`; GS::meshDraw computes it from the pool's copy of that vertex, in RZ / FTZ, after the
  rows are resolved), and `tagDefer` then also takes the run's **last** tag (setLast was the only worker-side reader of its
  rows: the Skin / Lit mesh runs never reach the strip clip test, and the tail is skipped / poisoned). `=2`: the worker
  computes setLast too, GSStage compares (`[gs-setlast-chk]`).

**PC exactness** (port/c3/bin2 = aeedcd2; `port/c3/seq1.sh` / `seq2.sh`, runs port/gen/runs/c3a* / c3b*): check mode
(`=2` both) on the fight: VCHK=3 + SETCHK: setstage 1.31 M tags 0 differing, setlast 1.44 M batches 0 differing, SETCHK
61 k 0 bad (the last tags deferred too), VCHK 6.4 M vertices 0 bad; VCHK=4: setstage 2.69 M / setlast 2.95 M 0 differing,
37.2 M vertices 0 bad. (bin = 52e8611 had false setstage differences from a stale map entry at a reused ring address: an
earlier command never drawn through `submitMesh`; aeedcd2 keys the entry by the seq too.) Shipping form (`=1` both, bin):
fight tees RAWCPU 0 / 121, without 0 / 121, menu tee 0 / 11 + VCHK=4 0 bad. CHECK / KEYCHK / VSTATE (stage 1) do not
exercise the deferral (CHECK turns it off). fullcheck --quick (port/c3/seq3.out, `port/c3/fc/state.json`): stopped by
gow2-rz at the user's PC-run pause (2026-12-22 13:05) after 7 of the quick levels (ATLAS230, BOG30, CMBT11, ISLE10,
PAL17, PEGA10, PEGA50): all 7 IRXCODE (IOP IRX code ran, 989snd batch stop `w13c0/7958`: the base's known IOP IRX
issue, the same on every level, not a #4a / #4b difference); no level reached the tee / picture checks. Not a pass: to be
re-run when PC runs are allowed (on a base without the IRXCODE stop).

**Console** (update_c3c, main md5 7e7490d24d836b2e1d8ca396bace51d0, = 52e8611; handheld, max EMC / GPU, session c1
`M 1b 1x Pb Pb 1x 1b 1b 1x Pb`, ACCEPT ok, default restored and read back c009ed51; montages port/c3/c1_montage_1b.jpg /
c1_montage_1x.jpg looked at: correct), fight (gssum 105-330 s):

| | fps (3 runs) | mean | GSThread ms/f | GSStage ms/f | worker ms/f |
|---|---|---|---|---|---|
| default update_comb3 (Pb) | 49.4 / 43.8 / 51.6 | 48.3 | 17.77 / 18.70 / 16.19 (17.55) | 3.12 / 3.54 / 2.72 (3.13) | 18.26 / 20.42 / 17.70 (18.79) |
| #4a (1b) | 47.6 / 47.7 / 49.5 | 48.3 | 17.13 / 16.49 / 15.58 (16.40) | 4.75 / 4.37 / 4.29 (4.47) | 19.15 / 19.13 / 18.62 (18.97) |
| #4a + #4b (1x) | 42.2 / 48.1 / 49.4 | 46.6 | 16.07 / 15.48 / 16.70 (16.08) | 4.66 / 4.90 / 5.35 (4.97) | 19.23 / 18.51 / 18.28 (18.67) |

The GS thread loses ~1.2 ms/f (#4a, the 0.96 of the profile plus its cache misses) and ~1.5 with #4b; GSStage takes
+1.3 / +1.8 (core 3 has the room). fps: a tie. At the max rates the worker (core 2, ~92 %) is the limit, not the GS
thread, and #4b's worker saving (tagT of the last tags + one model vertex per batch) is below the run-to-run noise
(18.67 vs 18.79 ms/f). So #4a / #4b only pay once the worker is under the GS thread (or for 60 fps, where the GS thread
must be <= ~14.5 ms/f); they stay env-gated.

Tie-break c3 (max rates, `Pb 1b 1x 1x 1b Pb`, ACCEPT ok, restored c009ed51, montages port/c3/c3_montage.jpg /
c3_montage_1b.jpg correct): #4a 52.5 / 48.1, #4a+#4b 51.5 / 43.4 (Kratos died in that run: "SEI MORTO" in its last shot,
a content outlier), default 49.4 / 51.8; GS thread 13.3 / 14.5, 14.6 / 14.7 vs 18.3 / 15.0 ms/f. **Over 5 rounds: #4a
49.1, #4a+#4b 46.9, default 49.2 fps**: #4a a tie, #4b not better (its two low runs are a death and a 42.2). Shipped
rates: c2 one pair #4a+#4b 38.4 vs 35.9; c4 (`Pb 1b 1b Pb`, #4a only) in the handoff. Recommendation: keep both off
for now; #4a is the cheap, exact GS-thread saving to switch on when the GS thread becomes the limit (60 fps work, or the
shipped rates if c4 confirms a gain there); #4b adds GSStage work on the stage → GS-thread path for no measurable
worker gain.

## 6. #2 built: native round-toward-zero in the mesh vertex stages (agent gow2-rz)
Ext branch **`gow2-rz`** (worktree `ext/PS2Recomp-rz`, off gow2-comb4 e0079f4 = update_comb7's sources): 1842c0b, 95ec98a,
cc7479a. Tools in this repo: `tools/switch/dksh_rz.py` (the post-pass), `tools/switch/dk_shaders.py` (builds and patches the
native stages); scripts `port/rz/` (build_sw.sh / build_bg.sh, con1.sh check session, con2.sh fps session). Env flags,
**off by default**: `GOW_GPU_MESH_NATRZ=1` draws with the native stages; `GOW_GPU_MESH_RZCHK=1` = NATRZ + the check draws.

**Feasibility (phase A).** Maxwell's FADD / FMUL / FFMA carry the rounding mode per instruction (RN / RM / RP / RZ: bits
39-40, FFMA 51-52) and uam (nouveau codegen) already emits `.FTZ` on every fp32 operation of our stages (nvdisasm of the
Skin stage: every FADD / FMUL / FFMA / FSETP is .FTZ), so flush-to-zero was never emulated, only the rounding. GLSL cannot
ask for RZ and uam has no option for it, so the path is a **post-pass on uam's DKSH output** (no toolchain change):
- The native text (`#define MESH_NATIVE_RZ 1` after the #version line; kVsMeshHead / gs_mesh_kinds.cpp under #ifdef) has
  `mz` / `az` / `mzk` / `azk` as plain `precise` operations (no contraction: the Skin stage keeps 6 FFMA, all explicit fma
  calls), `rcpZ` as MUFU.RCP + the largest neighbour c (r - 2 .. r + 2) with `fma(-|w|, c, 1) >= 0` (the sign of the exact
  residual survives any rounding), and every operation that must stay round-to-nearest written with one operand through
  the tag product `rnT(x) = x * uRnOne` (uRnOne = 1.0, a new draw uniform, last in the GSU block so no other uniform moved):
  meshOut's nearest-mode x / y (slot word 87), the Z quotient (q0, both fma steps), `1 - z`, the clip transform.
- `dksh_rz.py`: decodes the stage (64-bit words, every 4th a scheduling word), finds the tags (FMUL with c[2][uRnOne]),
  their one reader each (the first float op reading the tag's register before it is written again; predicated selects
  handled: the complementary side is not a reader), leaves tags + readers RN and sets every other FADD / FMUL / FFMA
  (register / c[] / imm19 forms) to `.RZ`. Errors (stage rejected, build fails): a tag without reader, a reader under
  another predicate, a 32-bit-immediate form (FADD32I / FMUL32I / FFMA32I have no rounding field) outside the RN set, no
  tags at all. Checked with CUDA 12.8 `nvdisasm -b SM53` (raw Maxwell code; `--nvdisasm <exe>`): the patched code
  disassembles to the original with `.RZ` added on exactly the patched instructions, nothing else changed.
- Families: 0 (Skin / Lit), 8-15, 17, 18, 20, 21 (not the particle families 16 / 22: gow2-part's; not the all-kinds /
  replay stages). Per family: the native stage, its MESH_STORE form, and the two check stages.

| stage (uam, native vs emulated) | code | float ops set to RZ | RN (13 tags + readers) |
|---|---|---|---|
| Skin / Lit (0) | 6 KB vs 22 KB (~490 vs ~2000 instructions) | 160 | 26 |
| kinds 8-21 | 5-1.3 K instructions (family 11 the largest) | 52-186 | 26 |
The emulated stages' instructions are unchanged by the new text (nvdisasm of family 0 before / after: identical; only
scheduling words differ, as between any two uam runs).

**Exactness check (console).** `GOW_GPU_MESH_RZCHK=1`: before every mesh draw run (`drawRange`, per family run) two extra
draws over the same indices, nothing rasterized: the emulated stage with `MESH_RZCHK 1` writes each vertex's outputs
(gl_Position x y z, colour, STQ + slot + gl_VertexID) to check records after the fail-pass output region (storage buffer 3,
uvec4 4653056 on), a storage barrier, then the native stage with `MESH_RZCHK 2` compares its outputs bit for bit (11
words) and counts vertices / differing / skipped (record of another slot or vertex id), with up to 64 samples (both
outputs); every 4096 checks the backend reads the header back and prints `[gs-rzchk] checks .. verts .. bad .. skip ..`
and the samples. `GOW_GPU_MESH_RZCHK_TAG=<f>` sets uRnOne to f (negative control: the RN operations become inexact,
the check must count differences). The PC cannot run the patched code (GL rounds to nearest): no PC check.

**Console session 1 (update_rz1, main aa7d3d49, handheld, max clocks; `port/rz/con1.sh`).** r1 (fight + negative control)
did not run: another session's crash left the console on its error dialog ("game did not start", pgo's session failed
the same way just before). r2 (Load RHOD50, LOAD_STAY 120) and r3 (Load BOG80): ACCEPT ok, LOADCHK ok, default restored
and read back c009ed51; montage `port/rz/r2_montage.jpg` (Kratos, the arena, the Colossus wing, Zeus close up: correct,
drawn by the native stages). **But the check counted nothing** (`[gs-rzchk] checks 77824 verts 0 bad 0 skip 0`): the
nvdisasm of the native check stage showed `RED.E.ADD [base + 0x8]` for `atomicAdd(mipw[18612226u], 1u)`: uam folds a
constant index's byte offset (0x4700008) into ATOM / RED's 20-bit immediate unchecked (truncated: the counters went to
pool words 0-3). Fixed (ext b301f00): the header index `hb = 18612224 ^ (id >> 31)` in a register, the SASS now
`LOP32I.XOR R20, R16, 0x11c0000` + `ISCADD` per counter. con1 stopped after r3; the check runs again on update_rz2.

**Session k1 (update_rz2, main ffcfb459 = ext b301f00; `1b 1x 1y`, ACCEPT ok x3, default restored c009ed51; montage
`port/rz/k1_montage.jpg`: native stages (1y, left) and check run (1b) correct; Kratos died in 1y's fight).** The check
counts now: 1b (fight) 70.6 M vertices compared, 4.0 M skipped (a record overwritten by another slot of the same draw),
**1800 differing, all family 9, all colour r g b only** (mask 038, e.g. native 51 77 102 vs emulated 3 4 6, alpha /
position / STQ equal). Family 9's colour is integer-only (rgbaK / the slot's draw-time RGBAQ: no float operation, nothing
the post-pass touches; nvdisasm of the three family-9 stages: only FADD / FMUL / FFMA carry .RZ), so not a rounding
difference: a record left by an earlier draw (same slot number and vertex id, a past frame of a fading effect) compared
where this draw's emulated write was not seen. Negative control 1x (`GOW_GPU_MESH_RZCHK_TAG=1.0000001`): 793 M of 973 M
vertices differ (x / y): the detector works. Fix (ext 8f2ee4c): a compared record is consumed (its id word inverted), and
full barriers (deko3d DkBarrier_Full + L2 / image invalidation) around the two check draws. 1y (native stages only, no
check), one fight at max clocks: 52.7 fps (first reading, not a pair).

**Session m1 (update_rz3, main bf082f91 = ext 8f2ee4c; `1b 1b`).** Both fights crashed ~35 s in ("the software was
closed because of an error"; ACCEPT MISSING, default restored), the only change against update_rz2 being the full
barriers (deko3d `DkBarrier_Full` + L2 invalidation, the backend's compute-dispatch barrier) and the record consumption:
the barrier taken back (ext 7072a62). Before the crash the check still counted family-9-only colour differences, now
the other way round (native 3 4 6, emulated 51 77 102): so not a stale record either. Ext 7072a62 adds a fourth record
row, a fingerprint of the stage's inputs (the pool vertex's 8 words and the slot's 28 rows): a vertex whose inputs
differ between the emulated and the native check draw is counted as `inputs-changed` and not compared.

**Session n (update_rz4, main 2cdc77c9 = ext 7072a62; `port/rz/con1.sh` PFX=n: 2 fights + 6 level Loads, check on).** Fights
(ACCEPT ok both): 783.8 M / 797.9 M vertices compared, 58.9 M / 67.2 M skipped (record of another slot of the same draw),
262.6 k / 261.4 k with changed inputs between the two check draws (counted apart), **28011 / 25390 differing, every
sample family 9, colour r g b only** (mask 038: the native and the emulated colour of the same vertex 51 77 102 vs
3 4 6 = c vs c >> 4, both ways round). Position and STQ (every float output) never differed in the samples. With the
inputs fingerprinted equal and family 9's colour integer-only (`rgbaK` / slot RGBAQ, no float operation, nothing
`dksh_rz.py` changes), these cannot be rounding; the A/A control (update_rz5, ext 9e6abd0: `GOW_GPU_MESH_RZCHK_AA=1`
compares the emulated stage against itself) decides whether the check harness alone shows them, and header words 5 / 6
now give the exact sets of families with position / STQ and with colour-only differences (not only the 64 samples).
Level Loads: see the handoff (the session was still running).
Session n level Loads so far: n2 RHOD50 (ACCEPT ok, LOADCHK ok, default read back c009ed51): 211.2 M vertices, 20141
differing, again family 9 colour only (64 / 64 samples). Fight montage port/rz/n_montage.jpg. The remaining Loads
(BOG80, PEGA50, ATLAS220, ZEUS10, PAL80 = n3..n7) were still queued on the console at the handoff.
Session n, level Loads n3..n7 (BOG80, PEGA50, ATLAS220, ZEUS10, PAL80; each ACCEPT ok, LOADCHK ok, default read back
c009ed51; montages port/rz/n_levels_montage.jpg (n3 BOG80 / n5 ATLAS220) and n_levels2_montage.jpg (n6 ZEUS10 / n7
PAL80): correct): 661.8 / 659.5 / 404.2 / 360.6 / 517.9 M vertices compared, 45321 / 29416 / 32787 / 7131 / 36185
differing, every sample (64 / 64 per run) family 9 colour r g b only, as in the fights. Session n total: about 4.6 G
vertices compared over 2 fights and 6 levels; no sampled position / STQ difference. Open: the A/A control and the exact
family masks (update_rz5) to show the family 9 colour differences are the harness's, not the native stages'.

**Sessions S1 / S2 (update_rz5, main 1403a563 = ext 9e6abd0; `port/rz/sess.sh`: one console lock per session, default
read back c009ed51 after each, every run ACCEPT ok).** Check q1 (fights, max clocks, `python -I port/rz/chksum.py`):
| run | compared | differing | families with position / STQ differences | colour-only |
|---|---|---|---|---|
| 1b native vs emulated | 789.7 M | 27358 | 00000000 (none) | 00200201 (0, 9, 21) |
| 1x **A/A**: emulated vs emulated | 719.2 M | 24201 | 00000000 (none) | 00200201 (0, 9, 21) |
The A/A control, whose comparing stage is the plain emulated text (no `MESH_NATIVE_RZ`, not post-passed), shows the same
colour-only differences at the same rate (35 vs 34 per M) with the same c vs c >> 4 pattern both ways round (samples
57 / 5 vs 50 / 13): they come from the check harness (the two check draws seeing different colour inputs that the
fingerprint does not cover), not from the native stages. **Verdict: exact**: over ~790 M vertices no family has any
position / STQ (float output) difference, and the colour path is integer-only and shows only the harness's own differences.
Fps pairs (fight, gssum; 1b = `GOW_GPU_MESH_NATRZ=0`, 1x = `=1`; S3 = tie-breaks p1d + p2c; montages port/rz/q1 / p1a /
p1c / p1d / p2a / p2c_montage.jpg:
pictures correct, differences only fight timing):
| clocks | NATRZ=0 | NATRZ=1 | GSThread ms/f 0 vs 1 |
|---|---|---|---|
| max (p1a 2 rounds + p1c + p1d) | 42.6 / 42.5 / 51.9 / 44.4 (45.4) | 49.5 / 50.8 / 52.4 / 47.4 (50.0) | 15.1-19.3 vs 13.8-15.4 |
| GPU 307.2 MHz (p2a + p2c, 4 rounds) | 36.8 / 38.8 / 40.1 / 35.8 (37.9) | 40.0 / 40.2 / 42.1 / 42.9 (41.3) | 24.6-27.8 vs 22.2-24.8 |
NATRZ=1 won all 8 pairs (+4.6 fps at max clocks, +3.4 at GPU 307.2 MHz, beyond the ~3 fps noise of a mean of three); the GS
thread is 1-5 ms/f cheaper (the stages are ~4x smaller). Recommendation: NATRZ=1 into the default (coordinator's call).

**In the comb9 candidate (agent gow2-comb9, 2026-12-23).** Ext `gow2-comb9` (worktree ext/PS2Recomp-comb9) = gow2-comb8
fb1ab6b + merge of gow2-rz 9e6abd0 (ee3caaa, no conflict: comb8 touches no gs file) + 6dde917: `meshNatRzOn()` is **on
by default on deko3d** (`#if defined(PS2X_DK)`: on unless `GOW_GPU_MESH_NATRZ=0`), still off by default on GL (the PC
cannot run the RZ code; `=1` there only for experiments, not exact), and prints `[gs-natrz] native RZ mesh stages on|off`
once. Package update_comb9 (main 5cd0ba7e2cb0b0a3d58904a28a63057e, `port/comb9/build_bg.sh`). Console at the runtime's
default clocks, 4 fight pairs vs update_comb8: 48.4 vs 50.2 fps (inside the noise; the fights are worker-bound there,
GSWorker 18-21 ms/f), GS thread 14.8 vs 16.8 ms/f, gameplay 53.8 vs 52.6 fps; 4 Loads correct. So NATRZ's GS-thread
saving shows, but it raises fight fps only where the GS thread is the limit. Details and the PC queue: the gow2-comb9
handoff in [history/status-2026-11.md](history/status-2026-11.md).

## 7. #3 built: profile-guided optimization of the runtime (agent gow2-pgo)
Ext branch **`gow2-pgo`** (worktree `ext/PS2Recomp-pgo`, off gow2-comb4 e0079f4 = update_comb7's sources): f12f423, fc2ec57.
Scripts `port/pgo/` (build_sw.sh / build_bg.sh with the private WSL copies `/root/src-pgo` + `/root/pgo-switch-build`,
console_hw_pgo.sh, con1-3.sh, merge.sh, fetchlog.sh, synchk.sh).
- **Scope**: CMake `PS2X_PGO=GEN|USE` (switch/build.sh passes env `PS2X_PGO` / `PS2X_PGO_DIR`) applies only to the
  `ps2_runtime` library: the GS frontend / stage / threaded backend / deko3d backend, the VU1 packet path (worker, GPU-mesh
  glue, unpack, particles, clip), the VIF walk, memory / DMA, kernel stubs. The generated game code (runner, VU1 parts,
  IOP) and `ps2_switch_runtime.cpp` are never instrumented. `-ffp-contract=off` stays; `-fprofile-use` changes layout,
  inlining, unrolling and branch weights, not float semantics.
- **GEN**: `-fprofile-generate=sdmc:/switch/gow2/pgo -fprofile-update=single -fno-profile-values`; the .gcda names are the
  objects' mangled paths (`#root#gow2-switch-build#ps2xRuntime#CMakeFiles#ps2_runtime.dir#src#lib#...gcda`, 71 files), so
  the USE build must use the same build folder path (the private copy is bind-mounted there). The game never exits (HOME),
  so `ps2_switch_runtime.cpp` (under `PS2X_PGO_GEN`) runs a thread on core 3 that calls `__gcov_dump()` + `__gcov_reset()`
  at the env.txt times `GOW_PGO_DUMP_AT=<s>,<s>..` (each dump merges into the files; logs `[pgo] dump k at .. s: .. ms, n
  .gcda files`). The console script pulls `switch/gow2/pgo` after every run into `<run>/pgo` and deletes it from the SD.
- **libgcov pitfall**: the first GEN build (update_pgogen) crashed at start ("software closed because of an error"):
  libgcov's indirect-call profiler (`__gcov_indirect_call_profiler_v4`) reads its thread-local slot with `mrs tpidr_el0`
  (the hardware thread pointer), which libnx never sets (the runtime is built `-mtp=soft`). `-fno-profile-values` (GEN and
  USE alike, so the counters match) removes value profiling; update_pgogen2 has no `tpidr_el0` access left (objdump).
- **USE**: `-fprofile-use=<dir> -fno-profile-values -fprofile-partial-training -fprofile-correction -Wno-missing-profile`
  (partial training: code the profile never ran keeps the normal -O2 / -O3 optimisation instead of being optimised for size).

- **Profile** (console, handheld, max clocks, update_pgogen2 = ext fc2ec57, `port/pgo/con1.sh`): title -> movie (M), two
  fights (1x), RHOD50 and BOG80 Load + 120 s stay (phase 3 on fullcheck level cards); two dumps per run; 5 runs merged with
  `aarch64-none-elf-gcov-tool merge` (`port/pgo/merge.sh`) into 68 .gcda. The instrumented fight ran at 36.8 fps.
  Every run ACCEPT ok, LOADCHK ok, pictures correct (port/pgo/p1_montage.jpg, p23_montage.jpg). The whole-folder FTP pull
  lost 6-9 random files per run: the console script now pulls file by file and checks the listing's sizes.
- **USE package update_pgouse** (main md5 8bd15d661a24dcb701560d865040142b): no coverage-mismatch warnings; the hot
  functions are laid out differently (vu1pktGameRun 0x266c -> 0x3c08 bytes, 131 vs 73 `.part` clones).
- **Measurement** (session m1, `port/pgo/con3.sh`, handheld, max clocks, same session, order
  `1b 1c Pb Pb 1c 1b 1b Pb 1c`: 1b = PGO, 1c = update_comb7 = the same sources without PGO, Pb = default update_comb3;
  fight window 44-45 s, gssum):

  | run | fight fps (3 rounds) | mean | worker ms/f | GSThread ms/f | gameplay fps | gameplay worker / GSThread |
  |---|---|---|---|---|---|---|
  | PGO (1b) | 53.4 / 47.2 / 48.9 | **49.8** | 15.95 / 17.66 / 16.64 = **16.75** | 17.14 / 19.07 / 19.57 = 18.59 | 52.3 / 53.8 / 53.2 | 11.66 / 12.57 |
  | comb7 (1c) | 48.9 / 45.3 / 49.3 | 47.8 | 18.26 / 20.10 / 18.43 = 18.93 | 18.27 / 17.88 / 16.68 = 17.61 | 53.5 / 53.6 / 53.8 | 13.14 / 11.88 |
  | default (Pb) | 49.3 / 49.8 / 45.1 | 48.1 | 18.12 / 18.10 / 20.49 = 18.90 | 18.62 / 16.91 / 15.72 = 17.08 | 53.3 / 53.3 / 52.5 | 13.17 / 12.02 |

  The worker gains **-2.2 ms/f in the fight and -1.5 ms/f in gameplay** (every PGO run below every other run: above the
  plan's -0.9..-1.8 estimate). The fps gain (+2.0 vs comb7, +1.7 vs the default) is inside the ±3 noise. The GS thread
  got **slower**: +1.0 ms/f in the fight, +0.7 ms/f in gameplay, although its draw share fell (3.2 vs 3.8 ms/f). With
  the worker no longer the limit, the GS thread now bounds the fight. Open: profile the GS-thread code apart, or apply
  PGO only to the worker's objects (vu/, VIF walk), and compare again.
- **Exactness**: same sources, compiler only (`-ffp-contract=off` kept, no value profiling). Console: KCHECK on the PGO
  build (run 1y) shows only the base's 6 skin + 6 lit "(named) differs" lines (the same as update_ppart2's k1 without
  PGO), no `part differs`; montage port/pgo/m1_montage_pgo.jpg (PGO vs default) is correct. The VU1N replay (`GOW_VU1N_REPLAY`,
  phase R) does not run on this build: the replay hook sits only on the old native path, and VU1 runs now take the
  vu1nat / packet path. The aarch64 VU1 harness cannot read a GCC 16 console profile. **PC exactness checks still
  pending** (PC runs paused).
- **Worker-only scope (gow2-pgo2, ext 466b2a7)**: CMake `PS2X_PGO_SOURCES` (a list; `port/pgo/build_sw.sh` takes it
  comma-separated because wsl.exe splits a command line at ";") puts the USE flags on the listed sources only; every
  other ps2_runtime object is compiled exactly as without PGO (not even `-fprofile-use`'s side flags: unrolling,
  peeling, tracer, which it would get with a missing .gcda). Package **update_pgow1** (main md5
  cc585cc5120b9b5cc8a596c91ef02023, /root/elf_update_pgow1.elf) = `src/lib/vu/ps2_vu1_core.cpp` (the VU1 packet path
  with its .inl files: GPU-mesh worker glue, unpack, particles, clip, kick) + `src/lib/ps2_vif1_interpreter.cpp` (VIF
  walk), same merged profile /root/pgo-data. nm check: vu1pktGameRun / GameWalk have update_pgouse's sizes (0x3c08 /
  0xc0c), while the GS thread's code (GSHwBackend / texture store / threaded backend / dk / gsmesh symbols) has
  update_comb7's sizes (2 extra worker-side clones of gsmesh helpers inlined into the vu1 core; update_pgouse differs
  from comb7 in 495 of those lines). Console session m2: `port/pgo/con5.sh` (1b = update_pgow1, 1c = update_comb7,
  `1b 1c 1c 1b 1b 1c 1y`, 1y = KCHECK), summary `bash port/pgo/m2sum.sh`.
- **Session m2** (2026-12-23 06:52-08:05, one lock, ACCEPT ok on all 7 runs, default read back c009ed51, SD: log_prev,
  log, users, lang; fight window 44-45 s, gssum):

  | run | fight fps (3 rounds) | mean | worker ms/f | GSThread ms/f | gameplay fps | gameplay worker / GSThread |
  |---|---|---|---|---|---|---|
  | worker-only PGO (1b, update_pgow1) | 50.3 / 45.5 / 51.1 | **49.0** | 17.25 / 18.83 / 16.12 = **17.40** | 17.08 / 19.09 / 18.57 = 18.25 | 52.4 / 53.2 / 53.2 | 11.61 / 12.88 |
  | comb7 (1c) | 42.1 / 44.3 / 50.7 | 45.7 | 18.01 / 19.68 / 18.02 = 18.57 | 17.64 / 21.22 / 16.42 = 18.43 | 52.8 / 53.6 / 53.2 | 13.23 / 12.25 |

  Kratos died in comb7's first fight (1c: "SEI MORTO" in fight_end, 6002 vertices / f vs ~8000): without it comb7 is
  47.5, so the fps gain is +1.5..+3.3, still about the noise. The worker gains -1.2 ms/f in the fight and **-1.6 ms/f
  in gameplay** (the same -1.5 as the whole-runtime PGO); the GS thread does **not** lose in the fight (18.25 vs 18.43)
  but is again +0.6 ms/f in gameplay with its code identical to comb7's: so m1's GS-thread +1.0 was not (only) the GS
  objects' compilation, rather the faster worker handing it work sooner / run-to-run noise. KCHECK (1y): only the base's
  6 skin + 6 lit `(named)` lines, no `part differs`. Montages port/pgo/m2_montage.jpg (1b left / 1c right: correct, the
  1c death screen last) and m2_montage_y.jpg (1y left = KCHECK, pictures wrong as always under KCHECK: the oracle's
  result is kept; 1c_2 right). Tie-break m3 (`port/pgo/con6.sh`, BAABBA, ~65 min) prepared, run on a console turn.
- **Tie-break m3** (`port/pgo/con6.sh`, 2026-12-23 ~12:00-13:20, `1c 1b 1b 1c 1c 1b`, one lock, ACCEPT ok on all 6,
  restored the new default update_comb8 and read back 31ea707b, SD: log_prev, log, users, lang): fight fps worker-only
  PGO 50.7 / 46.8 / 53.5 = **50.3** (46.8 = Kratos died: "SEI MORTO", montage port/pgo/m3_montage_2.jpg) vs comb7
  44.8 / 50.3 / 46.2 = 47.1; worker 16.24 / 16.96 / 15.95 = **16.38** vs 20.62 / 18.40 / 19.36 = 19.46 ms/f (gameplay
  11.69 vs 13.17); GSThread 18.80 vs 16.81 (gameplay 12.91 vs 12.14). Montages m3_montage.jpg / m3_montage_2.jpg correct.
- **m2 + m3, 6 paired rounds**: fight **49.7 vs 46.4 fps (+3.3)**, without the two deaths 50.2 vs 47.3 (+3.0); worker
  **16.89 vs 19.02 ms/f (-2.1)**, gameplay -1.5 in all 6 PGO runs; GSThread 18.52 vs 17.62 in fights (+0.9) and +0.7 in
  gameplay although its code is comb7's byte for byte (nm): the GS thread's extra time comes with the faster worker
  (more work per unit of time / shared L2 and memory with the worker's core), not from the profile, so scoping PGO
  further (per function, step 2) cannot remove it. **Recommendation: layer worker-only PGO (`PS2X_PGO=USE
  PS2X_PGO_SOURCES=src/lib/vu/ps2_vu1_core.cpp,src/lib/ps2_vif1_interpreter.cpp`, profile /root/pgo-data) on comb8**;
  same sources, compiler only, KCHECK clean; the profile must be regenerated (GEN session) if the vu1 core / VIF walk
  sources move far from gow2-comb4's (a changed function's counters no longer match: GCC's -Wcoverage-mismatch, on by default and an error, stops the
  build).

- **Layering on comb10 (agent gow2-comb10, 2026-12-23)**: the USE build of ext gow2-comb10 (comb9 + iopnat3 + snd +
  ppart + gow2-pgo) on the old profile stopped with **123 coverage-mismatch errors**, all in ps2_vu1_core.cpp's TU
  (ps2_vu1_pkt.inl 71, nat_misc 33, nat_wind 11, pkt_part 7, nat 2: comb8's gow2-vu1vis and gow2-ppart moved the hot
  vu1pktGameRun / GameWalk / runFamily / tpart::run); ps2_vif1_interpreter.cpp still matched. `-Wno-error=coverage-mismatch`
  would have dropped the profile of exactly the hot functions, so the profile was **generated again on comb10**:
  update_comb10gen (cc590994, GEN on the whole ps2_runtime as before), console session 1 = the same p1 / p2 / p3 at max
  clocks (`port/comb10/sess1.sh`, 57 / 57 .gcda per run, all ACCEPT / LOADCHK ok), merged with port/pgo/merge.sh into
  /root/pgo-data (the comb7 profile kept as /root/pgo-data-c7 until comb10 is judged). Rule for later layerings: any
  change in the VU1 core's TU (ps2_vu1_core.cpp and every .inl it includes) or the VIF walk needs a new GEN session
  (~80 min on the console incl. the FTP pulls, plus a ~1 h -j1 GEN build). **Result**: update_comb10 (d3e05ae0) fights
  53.9 vs update_comb8 45.8 fps (3 pairs, all to comb10: +5.7 .. +10.8), worker 16.1 vs 19.5 ms/f, GSThread 15.7 vs 19.0,
  KCHECK clean; details in the comb10 handoff in docs/history/status-2026-11.md.

## 8. Clocks shipped by default (agent gow2-comb4, ext gow2-comb4 e0079f4, update_comb7)
User decision 2026-12-22: ship the handheld maximum memory / GPU rates now (candidate #1), lower them later in the
clock sweep. `ps2_switch_runtime.cpp` `startClocks`: without env.txt the runtime sets **CPU 1785, EMC 1600 and GPU the
mode's top rate** (460.8 MHz handheld, 768 docked; `modeMax`: the 2 s keeper thread follows a dock change and logs
`[switch] gpu clock: mode changed, top rate ...`). Sweep overrides in env.txt: `GOW_CPU_MHZ` / `GOW_EMC_MHZ` /
`GOW_GPU_MHZ` = MHz (decimals allowed), `max`, or `0` (leave the system's rate). Rates found at start are restored at
exit. Console scripts: `port/comb4/console_hw_clk.sh` writes the usual `GOW_EMC_MHZ=max GOW_GPU_MHZ=max` lines unless
`CLOCK_ENV=` (empty: none; any other value replaces them).
- Console c17 (update_comb7, handheld, env.txt with no clock line): `[switch] mode handheld; clocks (Hz, start -> now):
  cpu 1020000000 -> 1785000000 (rc=0), emc 1331200000 -> 1600000000 (rc=0), gpu 307200000 -> 460800000 (rc=0)`;
  fight fps 43.7 / 51.6 / 48.6 (mean 48.0; the same range as every max-rate run: comb5 vs comb3 paired 48.9 vs 48.6
  over 6 rounds), against 36.7 at the old shipped rates (section 2). Load from the menu (RHOD50 / BOG80) reached
  gameplay; montages port/comb4/c17_montage.jpg, c17_fight_montage.jpg, c18_bog80_montage.jpg.

## 9. Per-function worker profile of update_comb9 in fights (agent gow2-wprof, 2026-12-23)
Measurement only: no runtime code, build or default changed. Console session `port/wprof/sess.sh` (one lock hold
13:25-14:02, handheld, runtime default clocks = CPU 1785 / EMC 1600 / GPU 460.8, test build update_comb9 5cd0ba7e,
default update_comb8 restored, md5 read back): `w1` = fights `1x 1y 1x`, 1x = `GOW_PC_SAMPLE=1000
GOW_PC_SAMPLE_THREADS=GSWorker GOW_PC_SAMPLE_CORE=3` (only the worker, sampler thread on the idle core 3), 1y =
`GOW_GSW_FINE=1`. All three ACCEPT ok; montages `port/wprof/w1_run1x_montage.jpg`, `w1_run1x_2_montage.jpg`,
`w1_run1y_montage.jpg`: menu, intro, save menu, Rhodes fight drawn correctly.
- Fight fps 47.3 / 48.5 (1x) and 52.6 (1y); `[gsw-split]` job 4686 / 4677 ms per 5 s (1x) vs 4654 (1y), ~1960 runs per
  frame, **10.1 us per run in all three**: the sampler on core 3 costs the worker nothing measurable (the fps spread is
  the fight's own, as in comb9's c5 pairs).
- **No special build**: the Switch ELFs carry full DWARF, so every sampled PC is mapped with its inlined call chain
  (`aarch64-none-elf-addr2line -i` on `/root/elf_update_comb9.elf`). Tools: `port/wprof/wprof.py` (stage table, top
  symbols with / without template arguments, top "inline-aware" functions = innermost non-intrinsic frame; caches the
  chains as `<pcs>.a2l.gz`), `port/wprof/linesplit.py` (one symbol's samples by source statement),
  `port/wprof/keysum.py` (the mesh tag functions split into key loop / rest). Symbols
  `port/mile/syms_update_comb9.txt.gz` (gitignored like the others). Outputs `port/wprof/w1_prof.txt` (both 1x runs,
  425 k samples), `w1x1_prof.txt`, `w1x1_tags.txt`.

**Stages** (both 1x runs averaged, sampled 20.9 ms/f, busy 19.4; a PC counts for the first stage, in this order of
priority, that any frame of its inline chain matches: wait, particles, clip, mesh key, UNPACK, mesh rest, VIF, output,
set-up, kernels, runUnlit, glue):
| stage | ms/f | % busy | main parts (ms/f) |
|---|---|---|---|
| GPU-mesh tag side except the key (constants, rows, finish, stripPos, tagDefer, setupRows, family tags) | 3.71 | 19 | mesh::tag<> 0.22, mesh::finish 0.18, stripPos (families 13 / 14 positions) 0.26, tagDefer 0.16, meshu::finish 0.15, setupRows 0.15, gsmesh::skin 0.13, gsmesh::check 0.12 |
| set-up per run / tag (tset::pathA, pro, tagT, OnA::setup: light / matrix rows in VU arithmetic) | 2.78 | 14 | pathA 0.86 (symbol), pro 0.57, tagT 0.56; inside: vu1n::nrm 0.31, bl 0.25, clampv 0.15, within / bigWithin 0.25 (exactness range tests) |
| UNPACK expansion | 1.88 | 10 | unpackFastT<VN, VL> V2-16 0.40, V4-8 unsigned 0.29, V3-8 0.29, V4-16 0.28, V4-32 0.20; pktVec 0.41, pktPrefetch 0.19, unpackInto 0.29 |
| clip (cull, classify, strip clip) | 1.79 | 9 | cull::strip 0.41, cullc::eval 0.29, cull::classify 0.13, tclip::sClassify 0.09, Undo::log 0.09 |
| runUnlit<K> bodies (own code: tag scan, flags, per-run state) | 1.72 | 9 | runUnlit<5> 0.27, <4> 0.26, <2> 0.25, <11> 0.16, <6> 0.12: no line above 0.03 ms/f |
| **mesh key: compact + hash** (key loops, packV / packAll, KeyTab) | **1.69** | 9 | see below |
| GIF emit / output copies | 1.40 | 7 | memmove 0.87, vector range_insert 0.12, memset 0.09, prepareAppend 0.07, kickHeader 0.06 |
| classify / per-run glue | 1.21 | 6 | vu1pktGameRun 0.32, runKind 0.12, isProgram 0.10, kindOf + codeInfoFor 0.11, fpEnter / fpLeave 0.07 |
| VIF walk / parse | 1.18 | 6 | walk<> (vu1pktGameWalk) 0.54, processVIF1Data 0.36 |
| particles (tpart) | 1.00 | 5 | tpart::run 0.94 (symbol) |
| CPU vertex kernels (tagT<>, nlit, Skin28) | 0.81 | 4 | tagT<Skin28> 0.21, tagT<Ad23> 0.17 |
| other | 0.23 | 1 | __aarch64_read_tp 0.13, memcmp 0.05 |
| (wait, not busy) | 1.49 | | condvar 1.25, stage mutex 0.17 |

**Top 30 functions** (symbol containing the PC, both runs, ms/f): tpart::run 0.94, memmove 0.87, tset::pathA 0.86,
meshu::tag 0.78, vu1pktGameWalk 0.65, vu1pktGameRun 0.57, tset::pro 0.57, cull::run 0.56, tset::tagT 0.56,
mesh::tag<Skin> 0.50, processVIF1Data 0.46, unpackFastT<V2-16> 0.40, cull::classify 0.39, mesh::tag<Lit> 0.36,
unpackInto 0.29, unpackFastT<V4-8 unsigned> 0.29, KeyTab::find 0.29, unpackFastT<V3-8> 0.29, unpackFastT<V4-16> 0.28,
runUnlit<5> 0.27, tagDefer 0.27, runUnlit<4> 0.26, stripPos<false> 0.26, runUnlit<2> 0.25, meshu::finish 0.22,
tagT<Skin28> 0.21, meshs::tag 0.21, mesh::finish 0.20, tclip::sClassify 0.20, unpackFastT<V4-32> 0.20 (then runKind
0.20, meshg::tag 0.18, OnA::setup 0.18, meshw::loopT 0.17, tagT<Ad23> 0.17, meshu::packAll 0.16, setupRows 0.16).
Still no dominant item: the largest is 4.5 % of the worker, as in section 1a.

**The meshu::tag / mesh::tag key (gow2-vifnat's question): ~1.3 ms/f, not well above 1.5.** By source line
(`keysum.py`, run 1 / run 2): the key loops of the tag functions (raw-input loads, masks, AES rounds `aabs`, fit test,
the particle-quad test, the quad vertices' packV: meshu::tag 0.61, mesh::tag 0.48, meshw 0.15, meshs 0.07, meshsa
0.03) **1.32 / 1.27**, of which the per-vertex particle-quad test `quadHit` is 0.15 (not hashing); the compaction of
misses `packAll` 0.16; the table lookups `KeyTab::find` 0.29 (+ `hint` 0.19 inlined in the finishes). So hash +
compact = ~1.3-1.45 ms/f, lookups another ~0.5. A key taken from the UNPACK source bytes would replace at most the
~1.1 ms of hashing and needs gow2-vifnat's per-slot records, whose bookkeeping alone was slower than expanding:
**the mesh-key lever stays closed** (native-inventory.md #8).

**Small exact item found**: per-call guards of function-local `static const` env flags (each a load-acquire on the
A57) and thread_local reads in the hot path: gsmesh::check 0.14, tvOn 0.08, tailMode 0.05, gsmesh::on 0.03,
meshcensus::on 0.03, ps2_perf::enabled 0.03, kcheckOn 0.02, nrun::tls 0.02, timeOn 0.02, __aarch64_read_tp 0.13:
~0.55 ms/f of samples.

### 9a. Three native-rewrite targets from this profile (proposed, not built; the coordinator decides)
| # | target | what changes | expected worker gain | exactness risk | effort |
|---|---|---|---|---|---|
| A | **Flags and thread-locals out of the per-tag / per-run path** | the env flags read once into a plain global struct at start (`gsmesh::check / on / tailMode / timeOn`, `tv::tvOn / kcheckOn`, `meshcensus::on`, `ps2_perf::enabled`, mesh::tag's `rawKey`, ...: no guard, no barrier), the vu1nat thread_locals (`nrun::tls`, `__aarch64_read_tp`) passed down as a pointer from the worker loop | 0.3-0.5 ms/f (of ~0.55 sampled; part of it is skid from the loads before the guard) | none (same values, same code paths; the PC tees / KEYCHK unchanged by construction) | S |
| B | **Worker output by reference + one emit path** (= section 3 #7, now measured): DIRECT / PATH2 payloads and kick packets handed to GSStage as (pointer, length) into the in-place chain / run buffers instead of memmove + vector range_insert + memset into the stage buffer | 0.4-0.6 ms/f (memmove 0.87 + range_insert 0.12 + memset 0.09 + prepareAppend 0.07; the stage then copies on core 3, which has ~18 ms/f idle) | low (byte stream unchanged; the risk is lifetime: the chain bytes must stay until the stage consumed them, the chain-stream rule) | M |
| C | **Per-segment run plans for the VIF walk + per-run glue** (native replacement of the walk for repeated segments): the first walk of a chain segment records its run list (VIFcode words, program → kind / code info, UNPACK descriptors, MPG uploads); a later segment whose **VIFcode words** (not the data) compare equal replays the plan: no per-code dispatch, no runKind / isProgram / kindOf / codeInfoFor lookups, the UNPACKs issued straight from the plan | 0.5-0.8 ms/f (of walk 0.54 + processVIF1Data 0.36 + vu1pktGameRun 0.32 + runKind / isProgram / kindOf / codeInfoFor 0.33 + part of runUnlit's own 1.7) | medium: VIF register state (CYCLE / MASK / ROW / COL / STMOD / ITOP / BASE / OFST) and MPG uploads must be in the key or invalidate the plan; check mode = walker and plan side by side on every segment (as KEYCHK), PC tees | M-H |
Smaller exact trims seen: `quadHit` per vertex -> one interval test per tag (~0.13), KeyTab slot prefetch / smaller
entries (~0.1-0.2 of 0.48). Not proposed again (ruled out above or elsewhere): set-up memos / deferral (#4b a tie), the
source-byte key, UNPACK skipping, particles (#5 in progress), clip cull on the GPU. Even A + B + C (~1.2-1.9 ms/f) leave
the worker at ~16 ms/f in these fights: 60 fps needs a step of a different kind (fewer runs, e.g. the native object
renderer of native-render.md), not more trims.

## 10. Proposal A + the two small trims built (agent gow2-trim, ext gow2-trim, 2026-12-23)
Ext branch `gow2-trim` from gow2-comb10 a09a0fe (the no-PGO merge = update_comb10a's source), commit dcee3f8. All
changes are exact by construction (same values, same code paths); none touches a header the generated game code
includes (`ps2_runtime.h` -> `gs_frontend.h` -> `gs_backend.h` -> `gs_mesh.h` -> `ps2_perf.h` -> `ps2_inline.h`: a change
there rebuilds every generated unity file on both platforms), so the builds stay incremental.
- **Env switches without guards** (`runtime/ps2_envonce.h`, `PS2X_ENV_ONCE(T, init)`): a function-local
  `static const T v = [] {...}();` is a guard check on every call (LDAR on the A57). The macro keeps the same init
  lambda's value in one constant-initialized `std::atomic<int64_t>` (unset = INT64_MIN, outside every <= 4-byte T): a
  relaxed load and a compare. `port/trim/envonce.py` rewrote the function-local bool / int / uint32_t switches of the
  VU1 TU (`ps2_vu1_core.cpp` and its .inl files), `ps2_vif1_interpreter.cpp`, `ps2_memory.cpp` and `gow_mesh_census.h`
  (meshcensus::on); a few `static const T v = expr;` ones on the worker path by hand; processVIF1Data's six statics
  (per chain segment) are one bit set read once. Not converted: the GS backend files (not the worker), types > 4 bytes.
- **gsmf:: mesh accessors** (`src/lib/vu/ps2_vu1_meshflags.h`, used by the VU1 .inl files instead of gsmesh::):
  check / tailMode / vstate / timeOn read with PS2X_ENV_ONCE (same variables, same parsing as gs_mesh.h: keep both in
  step); `on(family)` reads the thread_local `g_suppress` only when GOW_GPU_MESH_VSTATE=1 (the only mode that sets it:
  meshVstate / partVstate), so no `__aarch64_read_tp` call per on(); `store()` = gsmesh::store()'s object through a
  pointer published once (release) and read relaxed (address dependency), not the guarded static per call (KeyTab::find,
  setupRows, the finishes).
- **Particle-quad test once per tag** (`meshu::quadList`): the two vector key loops of meshu::tag built the list of
  vertices whose first / last qword lies in q565..571 / q795..801 by two table tests per vertex; now by interval
  arithmetic once per tag (same list, same order). Exhaustive host check `port/trim/quadlist_test.sh` (the function's
  text extracted from the .inl): a0 < 1024, S 1..32, n 0..256 = 8.4 M cases, 0 differing.
- **KeyTab**: no slot-layout change (the lookup is a memory latency; the hint prefetch is already there); its guarded
  `store()` per find is gone with gsmf::store.
- **Proposal B not built yet**: the profile's `memmove` 0.87 ms/f is not only output copies: in the Switch ELF `memcpy`
  and `memmove` are one function (same address, newlib's aarch64 memcpy.S), so the symbol counts every out-of-line
  memcpy on the worker. The XGKICK copy (VU memory -> GS stage buffer, `nrun::kick`, `kickHeader`) cannot be handed over
  by reference (VU memory is rewritten by the next UNPACKs long before the stage reads it). The trim1 console session
  samples the callers (`GOW_PC_SAMPLE_LR` on memcpy and __aarch64_read_tp, `port/sh6/lrsym.py`) before B is designed.
- Checks / results: PC queue `port/trim/pcq.sh` (comb10's steps 1-2 + comb4 checks stage 1), console `port/trim/sess.sh`
  (3 pairs update_trim1 vs update_comb10a at max clocks, KCHECK run, LR-sampled run, tie-break): see below when done.
- **Switch build update_trim1** (gow2-trim2, 2026-12-23 20:32-20:38, `port/trim/build_bg.sh`, WSL -j1 nice 19, PGO off,
  inputs-ee2 + lang patch, PS2X_DK_DEBUG unset, ORACLES=OFF): 37 ninja steps (33 C++ objects), EXIT 0, exefs/main md5
  **9ee047260bf03d177c79f0ea30c756a0** (compare update_comb10a a6170cd8, also no PGO); ELF text 69644505 / bss 18565240;
  WSL used RAM peak 3.64 GB (20 s samples), Windows free >= 9.2 GB, no pause; overlay upper /root/trim-ov 1.4 GB (kept
  for trim2); ELF /root/elf_update_trim1.elf, syms port/trim/syms_update_trim1.txt.gz. Not run yet (PC / console next).
- **PC queue on the trim exe** (gow2-trim2, 2026-12-24, `port/trim/pcqsup.sh`, one unit at a time; exe 0ad95b44 from ext
  gow2-trim e9dc695 = dcee3f8 + an MSVC-only source fix, then d90cfeb7 = + the DISPLAY2 window cherry-pick 0a22bc0 for s6r /
  l2): **all PASS**. s1 check bad 0, KEYCHK 0 differing, chain-stream bad 0, VSTATE only qwords 931 / 933 / 934; tee RAWCPU
  0 / 121; tee without RAWCPU 1 / 121 (max diff 1, 0.0004 % of one shot) then 0 / 121 on the rerun (s6r): run-to-run noise;
  VCHK=3 + SETCHK and VCHK=4 bad 0; menu CHECK / KEYCHK / VCHK 0, menu tee 0 / 6; level tees PEGA50 66 shots / BOG80 69
  shots 0 differing. Outputs port/trim/pcqu/*.out, port/trim/pcq_2.out. Console session (sess.sh) next.
- **Console session t1** (gow2-trim2, 2026-12-24 02:18-03:52, `port/trim/sess.sh`, handheld, runtime default clocks, ABBAAB):
  fight fps update_trim1 47.1 / 47.5 / 47.0 (mean **47.2**) vs update_comb10a 51.6 / 46.5 / 50.9 (mean **49.7**); worker
  20.00 / 19.82 / 20.11 (**19.98 ms/f**) vs 18.10 / 20.25 / 18.42 (**18.92**); gameplay 53.5 / 51.7 / 53.9 vs 53.8 / 54.0 /
  53.6. Pairs -4.5 / +1.0 / -3.9 fps: no gain, if anything slower (no tie-break: the session was over its time cap).
  8 / 8 ACCEPT ok, KCHECK (1y) = the base's 6 skin + 6 lit `(named)` lines, identical to comb10's c5; montages
  port/trim/t1_pair_*_montage.jpg correct; default update_comb10 restored + read back d3e05ae0. **Verdict: the trims
  (env switches without guards, gsmf accessors, quadList) are not adopted**; the guard / TLS loads were not the cost.
  LR sampling (1x, `port/sh6/lrsym.py t1/run1x/pcs_GSWorker.txt.gz`): of the samples in memcpy / __aarch64_read_tp,
  77.8 % come from __syscall_cond_wait (idle wait, read_tp), then KeyTab::rehome 5.3 %, ps2_gs_stage::push 4.8 %,
  pthread_mutex_lock 3.2 %, runUnlit<6> 1.2 %, meshw::finish / kickHeader 0.8 % each: the out-of-line memcpy is mostly
  KeyTab::rehome (record moves when a slot fills) and the stage push copy - proposal B's candidates.
- **Closed** (coordinator, 2026-12-24): trims rejected; code kept on ext branch `gow2-trim` (0a22bc0 = dcee3f8 + MSVC fix
  e9dc695 + DISPLAY2 cherry-pick). Deleted: update_trim1, /root/elf_update_trim1.elf, /root/trim-ov, ext/PS2Recomp-trim/out,
  port/fullcheck/bin_trim, port/trim/bin. Lesson: guard / TLS loads on the worker path cost nothing measurable on the A57;
  the worker's memcpy time sits in KeyTab::rehome and the stage push (proposal B), not in the switches.

## 11. Candidates 2026-12-24 (lower clocks, battery life) (agent gfx-cand, desk study)
Read-only study: nothing built, run or changed. Goal (coordinator, 2026-12-24): today's fight speed (~52 fps, later 60)
at lower clocks, toward stock CPU 1020 / GPU 307.2 / EMC 1331 (update_comb10 ships 1785 / 460.8 / 1600), and, refined
during the study, **battery life** (the console lasts just over 30 min on battery at today's clocks). Sources: the M0
GPU run port/ab2/r07_comb10_gt (`[gs-dk-gpu]` / `[gs-dk-gpu-vs]` lines, fight window 105-330 s, 44 windows), the ab2 /
ab3 pair tables (gs-worker-lots.md s. 5, ee-native-plan.md s. 5), s. 1-10 above, gpu-mesh.md s. 18-22, threads.md,
native-inventory.md #6, fmv.md; code in ext `PS2Recomp-comb10/ps2xRuntime` (paths below relative to `src/lib/`).

### 11.0 What lower clocks cost today (comb10 fights, per frame)
| unit | at comb10 clocks | at stock clocks (x1.75 CPU, x1.5 GPU, ~x1.05 more for EMC 1331) | at 52 fps (19.2 ms) needs |
|---|---|---|---|
| GS worker (core 2) | 16.8-17.5 | ~30 | <= ~16.8 busy |
| GS thread (core 0) | 15.5-16.4 | ~28 | <= ~16.8 |
| GameThread (core 1) | 12.3 | ~21.5 | <= ~16.8 |
| GPU | 15.6 (draw 13.0, shuffle 2.0, scale 0.3) | ~24.6 (s. 2 measured 28.4 / 18.0 = 1.58 for GPU + EMC together) | <= ~17 |
The GPU's draw time by vertex stage (r07, top-10 per window, so a lower bound): plain GS draws (stage 3b5a0c37: the
barrier runs + plain draws) **4.28** ms/f for 2.81 M fragments, the mesh families' stages ~7.4 (f4f8c0f6 2.27, b277d635
2.24, 8ebd988b 1.01, 79502dfe 0.85, f41ff93c 0.47, 3ea47acd 0.28, 4e1d8b28 0.18), shuffles (d09ee034) 2.02 for 1.18 M
fragments, scale 0.30. **Stock clocks at 52 fps are out of reach** for any list of 3-5 trims: every unit would have to
lose ~40 %. What the candidates below can buy is one or two clock steps per unit (e.g. CPU 1581, GPU 384 at ~52 fps),
or the stock clocks with a 30 fps lock (11.2 #2).

### 11.1 Waste beyond the clocks (code read, comb10)
| item | what the code does (file) | verdict |
|---|---|---|
| GSStage idle spin (core 3) | polls 100 us with the `yield` hint before each condvar sleep, Switch default (`gs/gs_stage.cpp` ~136-213, `GOW_GS_STAGE_SPIN_US`) | the only default-on spin of a whole thread. Its cost is <= the stage loop's sampled ~1.1 ms/f (s. 1c), i.e. <= ~6 % of core 3: small. Env test only, no build |
| IOP thread spin 50 us (`ps2_iop_thread.cpp` ~166, `GOW_IOP_SPIN`) | the spin runs only in thread mode | **not active**: the console default runs the IOP inline on the EE thread with the audio watchdog (log `[IOP:thread] IOP inline on the EE thread ...`, `thread_ms=0.0 (0 batches)`); the watchdog wakes every 2 ms (`wait_for(2 ms)`, ~500 wakes/s on core 0, which the GS thread keeps busy anyway): negligible |
| worker waits | gsWorkerLoop sleeps on a condvar; `runChainStream` / the VIF stream reader (`ps2_memory.cpp` ~2855, `ps2_vif1_interpreter.cpp` ~600) and `gsmesh::waitConsumed` (`include/runtime/gs/gs_mesh.h` ~293) spin with `yield` / `std::this_thread::yield()` without a sleep, but only while the EE's chain walk is in progress (~0.4-0.5 ms/f) or under ring back-pressure (bounded, counted) | small; leave |
| GS thread | condvar for its queue (`gs/gs_threaded_backend.cpp` ~497), blocking `dkFenceWait` for the GPU (`gpu/gs_dk.cpp` ~536); the ring-full path `AppendKicksRingLocked` yields in a loop (rare) | fine |
| off by default | ChainCopy (`GOW_CHAIN_COPIER`), VU1 split helper (`GOW_VU1_SPLIT`, 2 ms spin), VU1 async (`PS2X_VU1_ASYNC`, 300 us spin) | not running in the default: no waste |
| SD log | log ring, drained every 100 ms (`ps2_switch_runtime.cpp` logThreadMain); a diagnostic console run (PERF_DIAG + traces) wrote ~1.5 KB/s in ~3 writes/s (`[switch-log]`); normal play writes less | negligible (milliwatts) |
| clocks in menus / movies / pause / loading | fixed: `startClocks` sets CPU 1785 / EMC 1600 / GPU mode top at start, the keeper thread re-applies them every 2 s whatever the scene (`ps2_switch_runtime.cpp` 106-250) | **the real waste**: see 11.2 #1 |
| clocks on sleep / HOME / exit | no applet hook; `stopClocks` restores the start rates only on a normal exit (`ps2_switch_runtime.cpp` 252, called at 937); closing the game from HOME kills the process without it. The keeper's comment says the system itself resets the rates when the game leaves / returns from HOME (the keeper re-applies them on return) | probably fine (the system applies its own rates to the HOME menu and the next app), **unverified**: read the clocks in the HOME menu after a HOME-close once (sys-clk / Status Monitor overlay) |

### 11.2 Ranked candidates (by estimated battery gain; graphics trims ranked by the clock step they buy)
Power figures are **estimates** (no power was ever measured on this console; T210 power ~ f x V^2, so CPU 1785 vs 1020 is
~2-2.5x the CPU's power, GPU 460.8 vs 307.2 ~1.6-1.9x the GPU's). The 30-min battery life is far below what even max
clocks should give on a healthy battery (16 Wh / 0.5 h = 32 W, about three times a Switch's handheld draw), so the
battery itself may be worn: #0 tells which.

| # | candidate | unit, ms/f saved at comb10 clocks | at stock / lower clocks | battery gain (est.) | exactness risk | effort (agent days) | verify |
|---|---|---|---|---|---|---|---|
| 0 | **Power meter in the runtime** (prerequisite): `[switch-power]` every 5 s = battery current / voltage from the fuel gauge (MAX17050 AvgCurrent / AvgVCell over i2c, as the Status Monitor overlay reads them; needs `i2c` in the npdm's service list) or, coarser, `psmGetBatteryChargePercentage` over time | none | - | 0, but it is how every other row gets ranked by measured mW instead of guesses; also shows whether the battery is worn (charge % vs time at a known draw) | none (reads only) | S (1) | a console run idle in the menu vs a fight: plausible mW, stable over windows |
| 1 | **Dynamic clocks (governor in the keeper thread)**: every 250-500 ms read each thread's CPU time (`svcGetInfo(InfoType_ThreadTickCount)` per thread: no instrumentation) and the GPU busy (`GOW_DK_GPU_TIME`'s timestamps, cost not visible in sw-ab2's runs); per unit u = busy / 16.7 ms. Step a clock down one table step (CPU 1785 / 1581 / 1428 / 1224 / 1020, GPU 460.8 / 384 / 307.2) when the predicted u at the lower step stays < ~0.75 for 2 s; jump to the top at once when any u > ~0.9 or a frame was late. Scene hints: movie playing (`g_gowLastMoviePictureNs`, already used for `appletSetMediaPlaybackState` in `ps2_runtime.cpp` ~3350) = floor clocks; EMC moved only at scene changes (EMC changes stall memory) | none directly; spends the slack where it exists: menus, movies (libmpeg2 30 pictures/s), pause, loading waits, quiet rooms; fights stay at the top until 3-6 cut work | the whole point: the clocks follow the load | menus / movies / pause at stock clocks: ~-35..-45 % system power there; overall for a mixed session ~10-20 % longer play (more if much time is spent in menus / movies; ~0 in continuous fights) | none for the picture (same code); **stutter risk** when the load rises before the clock does: one or two late frames per up-switch (mitigation: eager up, lazy down, the up decision on the first late frame, clkrst calls only on the keeper thread); EMC / GPU change latency must be measured | M (3-4) + 1-2 console sessions | power meter per scene type; frame-time histogram around every switch (`[switch] clock ... ->` lines with timestamps); fight fps unchanged vs fixed clocks (ABBA); movie sound in sync at the floor clocks |
| 2 | **Battery profile (user option): stock clocks + a steady 30 fps lock** (present every second VBlank when the profile is on; env.txt / a menu setting) | - | at 1020 / 1331 / 307.2 every unit fits 33.3 ms (worker ~30, GS thread ~28, GPU ~24.6, GameThread ~21.5); today the stock clocks give an uneven ~37 fps (s. 2) | the largest per minute: ~-35..-45 % system power (CPU ~2x less, GPU ~1.7x less, EMC lower) -> ~1.5-1.8x play time | the game's own timing at a locked 30 fps must be checked (it already runs at ~37 at stock clocks without visible speed errors); no picture change | S-M (2) | power meter; fight / level / menu montages; game speed (timers, animation) vs 60 fps by eye and by the EE's VBlank count |
| 3 | **Own-pixel barrier runs with `DkBarrier_Tiles` instead of `DkBarrier_Fragments`** (`gpu/gs_dk.cpp` texture barrier ~2347): the barrier runs of batches that read their target only at the pixel they write (DATE, shader blend, Z alias: the RUNEXACT class, gpu-mesh.md s. 19) need only a by-region dependency (deko3d.h: Tiles "orders the processing of tiles (similar to Vulkan subpasses)", Fragments "... renderpasses"); texSelf runs (glow blur, T8H) keep Fragments. Not the ruled-out barrier *count* reduction (s. 21: the count is minimal): this lowers each barrier's cost | GPU: the ~340-410 barriers / frame cost 2.2-2.9 ms/f (sh8 `GOW_DK_NOBARRIER` diagnostic); if ~half to two thirds are own-pixel and a Tiles barrier costs about half: **-0.7 .. -1.5 ms/f** | x1.5 at 307.2: -1.0 .. -2.3 ms/f; buys GPU 460.8 -> 384 at today's fps together with #6 or alone at ~50 fps | ~1 GPU step: ~-0.3..-0.6 W while the GPU is the limit | **medium**: correct only if a Tiles barrier also makes the ROP writes visible to the next draw's texture fetch at the same pixel (Vulkan's input-attachment case, not its sampled-texture case); the PC (GL) cannot run it | M (3-5) | console check mode: each eligible run also drawn with Fragments into a GPU copy of the target, a compare pass counts differing pixels into a storage word read at present (must be 0 over fights / levels / menus); then GPU spans (`[gs-dk-gpu]` draw) + ABBA fps |
| 4 | **W1: set-up into the mesh vertex stage** (gs-worker-lots.md s. 3 lot 3: pathA / pro / first and last tags' tagT of Skin / Lit, then the strip families' stripPos / tagT<Skin28> / <Ad23>) | worker **-1.0 .. -2.0**; GPU +0.2 .. +0.5 | worker -1.75 .. -3.5 at 1020; GPU +0.3 .. +0.75 at 307.2 (moves CPU work, which scales x1.75, onto the GPU, x1.5) | with #5: CPU 1785 -> 1581 at today's fps: ~-0.3..-0.6 W | medium-high (ERSQRT / ERLENG / DIV under native RZ bit-exact; the PC runs the emulated text only) | H (6-8) + one PGO GEN session | SETCHK, VCHK=3 / 4, VSTATE, tees 0 / 121; console RZCHK-style check draws with A/A control |
| 5 | **Trim C: VIF segment plan replay** (s. 9a C, gs-worker-lots.md lot 2) | worker **-0.5 .. -0.8** | -0.9 .. -1.4 at 1020 | part of #4's step | medium (stale plan; the VIF registers and MPG uploads in the key) | M-H (4-6), shares #4's PGO GEN | walker and plan side by side on every segment (as KEYCHK), chain-stream check, VSTATE, tees; console ABBA |
| 6 | **Full-frame shuffles over the consumer's read region only** (native-inventory.md #6's open idea; gs-worker-lots lot 1(c), the part of lot 1 that was never built, not 1a / 1b that failed): `A <- Z[15:8]` and `A <- G` run over the whole frame; run them only over the region the next consumer reads, known from its queued draws | GPU: 0 .. -1.0 of the 2.02 ms/f, **unknown until a census** shows whether the fog / bloom consumers read the full frame (if they do: 0) | x1.5 | <= ~0.2-0.4 W, likely less | medium (the region must be a proven superset of every later read before the next overwrite) | S census (PC, 1) + M (3) | PC census of consumer read rectangles vs the shuffled area first; then tees 0 / 121 and console GPU spans |
| 7 | **EMC 1331 instead of 1600** (env only: `GOW_EMC_MHZ=1331.2`) | GPU: s. 2's 1.58x for GPU + EMC vs 1.5x for the GPU clock alone suggests ~+5 % GPU time; worker / GS thread memory-bound parts unknown | - | ~-0.2..-0.4 W (memory) if the fps holds | none | S (console only, ABBA) | ABBA fps + power meter; if fps drops > 1 keep 1600 |
| 8 | **GSStage spin 100 -> ~20 us** (env `GOW_GS_STAGE_SPIN_US`, no build) | core 3 busy <= ~1 ms/f less; GSStage latency behind the worker may rise | - | ~tens of mW | none | S | ABBA fps (worker / frame unchanged) + power meter |
| 9 | **EE functions that build the graphics data** (hand rewrites, a few at a time): 0x170DB8 (0.758 ms/f, per-object VU0 maths feeding the builders, 8 239 host stack accesses: the spill case where a rewrite can win; lot L02), the draw methods 0x1759C0 (0.301, REF tags built per frame) and 0x173B28 (0.136) (lot L03), 0x16C3E8 (0.066, the builder with the MSCAL constant, L09); the VIF packet API 0x14CF60 / 0x14D000 / 0x14D440 is too small to matter (native-render.md s. 1) | GameThread: <= -0.3 .. -0.5 of ~1.26 for the four (an exact rewrite keeps the game's RAM loads; 0x27CB48 gained ~5 %, een2's 113 natives are at parity) | x1.75 at 1020: GameThread 21.5 -> ~20.7; it limits only once the worker / GS thread are below it | ~0 until then | per-function check mode (C0 replay, INT) | 1-2 per function (lots L02 / L03 / L09 are already assigned to eenat agents: rank inside them, not new lots) | eenat workflow (ee-native-plan.md s. 4); console GameThread ms/f ABBA |
Not proposed again: lot 1a / 1b (GSStage set-up rows, slot records in the mapped ring: sw-ab2, no GS-thread gain), the
trims of s. 10, the closed list in gs-worker-lots.md s. 1 (UNPACK skipping, address keys / LAZY, shuffle chains,
TEXBK, second executor, fail-draw fragment skip, barrier-count reduction).

Items #0 and #1 built 2026-12-24 (agent pwr-dyn, ext gow2-pwr, package update_pwr1, env GOW_PWR_LOG=1 / GOW_DYNCLK=1,
both off by default): performance.md "Power". #1 became a two-axis governor that also lowers the fight clocks while
the top-rate fps holds (scope 2026-12-24: 50-60 fps in fights at stock clocks; no battery tests).
Desk estimate of the fight-clock steps (sw-clk3, performance.md "Estimate: CPU 1428, GPU 384"): 1428 / 460.8 / 1600 saves ~0.9-1.5 W (+3..+7 min on a 30-35 min battery), 1428 / 384 / 1600 ~1.2-2.2 W (+4..+11 min); no watts measured.
Battery health MEASURED 2026-12-25 (sw-bat, performance.md "Battery reading", gauge + psm read on the charger): FullCAP 4188 of DesignCap 4667 mAh = **89.65 %**, so the "battery may be worn" note above is answered: it is not; 14.3-15.5 Wh at 9-11 W gives ~78-103 min, not 30-35 (unexplained, see there; a higher draw is ruled out on its own: the fight draws < ~18 W, the measured 1.2 A charger input limit with no battery supplement, so >= ~48 min). Re-derived: 1428 / 460.8 / 1600 +7..+21 min, 1428 / 384 / 1600 +10..+33 min on that base; the draw itself stays unmeasured (on the charger the gauge reads ~0 mA net in the fight).
### 11.3 Order
1. #0 (1 day) and the env-only tests #7 / #8 in one console session: they need no build and give the first mW figures.
2. #1 governor (largest gain for normal play, no picture risk) and, if the user wants it, #2 as a menu / env.txt option.
3. #3 (GPU, the unit that limits first when clocks drop) in parallel with #4 + #5 (worker; one PGO GEN for both).
4. #6 only after its census; #9 inside the running eenat lots.
Expected after #3-#5 at ~52 fps: worker ~14.5-15.3, GPU ~14.1-14.9 at today's clocks, i.e. room for CPU ~1581 and GPU
~384 MHz (with #1 choosing them by load) - not the stock rates; stock rates stay the 30 fps profile (#2).

## 12. Plan to stock clocks (agent gfx-plan, 2026-12-24)
User target: fights at 50-60 fps at the stock clocks CPU 1020 / GPU 307.2 / EMC 1331. **Stage A**: GPU 307.2 / EMC 1331
with CPU 1785 (as GoW1 shipped); **stage B**: the CPU down in steps to 1020. Desk study + one local shader rebuild (no
runtime code, build of the game or default changed; no console). Sources: the sw-clk1 sweep runs available at writing
(`port/clk1/r01..r04`, update_comb10 = the default, handheld, `GOW_DK_GPU_TIME=1`, fight window 105-330 s; its full table
with the CPU steps goes into docs/performance.md "Clock sweep 2026-12-24" when it lands); the comb10 shader table rebuilt
with `tools/switch/dk_shaders.py ext/PS2Recomp-comb10 ext/PS2Recomp-comb10/switch/dk_variant_keys.txt` into a scratch
folder (WSL uam, 193 shaders, 0 failed) and counted with `dksh_rz.code_range` (instructions = 64-bit words minus the
scheduling words) and envydis `-m gm107` (WSL /root/envytools); the list is `port/gfxplan/stages_comb10.txt` (every mesh
vertex stage with family / native / store, every draw-variant fragment stage with its key flags); per-stage GPU time
`python -I port/gfxplan/vssum.py <run dir>`.

### 12.0 Stage A measured (sweep rows so far, per fight frame)
| run | clocks CPU / GPU / EMC | fps | GPU busy (draw / shuffle) | GSThread (GPU-fence wait) | worker | GameThread ee / iop |
|---|---|---|---|---|---|---|
| r01 a_max | 1785 / 460.8 / 1600 | 54.0 | 15.67 (13.10 / 2.02) | 15.54 (1.42) | 16.22 | 12.18 / 0.65 |
| r03 b1 | 1785 / 384 / 1600 | 49.5 | 18.37 (15.40 / 2.37) | 18.44 (4.58) | 16.31 | 11.97 / 0.66 |
| r04 b2 | 1785 / 307.2 / 1600 | 40.1 | 23.09 (19.44 / 2.94) | 24.76 (10.58) | 16.29 | 12.02 / 0.69 |
| **r02 e = stage A** | **1785 / 307.2 / 1331** | **43.7** | **21.92 (18.25 / 2.96)** | 22.59 (8.92) | 15.50 | 12.13 / 0.70 |
- GPU time follows the **GPU clock** (x1.17 for x1.20, x1.40-1.47 for x1.50; every stage key the same), and EMC 1331 vs 1600
  costs nothing visible (r02 vs r04 differ by the route's noise, the wrong way round): the GPU is core-bound, not DRAM-bound.
- At stage A only the GPU limits: the GS thread's extra time is its fence waits (CPU part ~13.7 ms/f), worker / EE as at max.
- **Need**: GPU busy <= ~17.0 ms/f for 50 fps (r01 runs 54 fps at 85 % GPU busy), <= ~14.2 for 60: from 21.9-23.1 that is
  **-5..-6 ms/f (-25 %) for 50, -8..-9 (-38 %) for 60** at 307.2 MHz.

### 12.1 The vertex stages' VU rounding: already native; what (a) and (b) are still worth
The premise "the vertex shaders emulate the VU's rounding with ~15-20 instructions per operation" is **no longer true for
the default**: native RZ (candidate 2, section 6) is on by default on deko3d since update_comb9 (`meshNatRzOn()`; the
r02 log prints `[gs-natrz] native RZ mesh stages on`). Instruction counts of the comb10 stages (store forms, the ones the
fights draw; emulated = the `GOW_GPU_MESH_NATRZ=0` twin):
| vertex stage (fight key, r02 ms/f) | native (now) | emulated | float ops set .RZ |
|---|---|---|---|
| family 8 store (f4f8c0f6, 3.25) | 516 | ~1150 | 56 |
| family 0 Skin / Lit store (79502dfe, 1.27) | 636 | ~2200 | 160 |
| family 12 store (8ebd988b, 1.41) | 540 | ~1300 | 65 |
| family 17 store (4e1d8b28, 0.28) | 612 | ~2800 | 149 |
| family 11 (76afb2cc, 0.11) | 1284 | ~3500 | 186 |
| replay / all-kinds (b277d635, 3.09) | ~100 (no VU arithmetic) | - | - |
| **family 16 particles (f41ff93c, 0.55)** | **still emulated: ~5000, 682 SYNC / 418 BRA (divergent)** | | - |
| families 22 / 255 (not in the top-10 spans) | still emulated: 211 / 452 KB | | - |
Calibration: gow2-rz's pairs at GPU 307.2 MHz gained ~2.2 ms/frame (37.9 -> 41.3 fps) for ~600-1600 instructions less per
vertex; with ~140-170 K vertex invocations per fight frame (gpu-mesh.md s. 22) and 256 FP32 lanes at 307.2 MHz that is the
ALU model's 2-3 ms, so the native stages' whole ALU cost is now ~1 ms/f at 307.2 MHz.
- **(a) native RZ / FTZ, exact.** Maxwell (SM 5.3, GM20B) has no shader-wide float mode a deko3d program can set: the
  rounding is per instruction (FADD / FMUL / FFMA: RN / RM / RP / RZ field), flush-to-zero is the per-instruction `.FTZ`
  bit (uam / nouveau sets it on every fp32 operation, MUFU flushes always), the 32-bit-immediate forms (FADD32I / FMUL32I /
  FFMA32I) have no rounding field. GLSL has no rounding qualifier and uam has no option, so the only route is the DKSH
  post-pass (`tools/switch/dksh_rz.py`), built and console-checked exact (section 6). What is left: **family 16**
  (gow2-part's particles), 22 and 255 still run the emulated text. Family 16 at 307.2: 0.47-0.55 ms/f for 0.17-0.18 M
  fragments, i.e. ~0.1-0.15 ms above the plain draws' cost per fragment: native RZ (+ branch-free helpers) there is worth
  **~-0.1 ms/f**; 22 / 255 less. Do it only together with the particle work, not as a stage-A item.
- **(b) plain IEEE floats, not bit-identical (experiment only).** Against today's native stages it would remove only the
  13 tag products `rnT` (FMUL by uRnOne), the RZ reciprocal's neighbour test (~12 instructions per rcpZ) and the
  nearest-mode select of x / y (~4): **~30 of 470-1300 instructions per vertex (3-6 %), ~-0.05..-0.07 ms/f at 307.2**.
  Where it would show: positions / STQ / lit colours rounded to nearest instead of toward zero = 1-ulp differences before
  the 12.4 fixed-point and Z conversions: occasional 1/16-px vertex moves, Z one ulp off against passes of the same
  geometry drawn by the CPU path (speckled z-fighting on decals / multi-pass surfaces), lit colours +-1 at rounding
  boundaries; every PC tee / VCHK would fail. **Not built, not run**: on the PC it needs no build at all
  (`GOW_GPU_MESH_NATRZ=1` on GL *is* the plain-float form), but for <= 0.07 ms/f the picture check is not worth a PC
  queue slot. Verdict: drop (b); (a) is done except the particle families.

### 12.2 Where the GPU time goes at 307.2 MHz (r02 / r04, ms per fight frame; draw time by vertex stage, top-10 lists)
| stage key | what | ms/f | M fragments / f | ns / fragment |
|---|---|---|---|---|
| 3b5a0c37 | plain GS draws (CPU-converted / raw / pulled, incl. the ~340-410 barrier runs) | 6.2 | 2.75 | 2.25 |
| f4f8c0f6 | mesh family 8 | 3.3-3.7 | 0.71-0.74 | 4.6-5.0 |
| b277d635 | mesh replay (stored vertices: fail pass / FREUSE) | 3.1-3.4 | 0.76-0.78 | 4.0-4.4 |
| d09ee034 | shuffles | 2.95 | 1.16 | 2.55 |
| 8ebd988b / 79502dfe | mesh family 12 / Skin-Lit | 1.4-1.6 / 1.3 | 0.25 / 0.09 | 6 / 14.6 |
| f41ff93c, 3ea47acd, rest | particles, other | ~1.5 | | |
| 00000001 | presentation scaler (1280 x 720) | 0.4 | 0.81-0.92 | 0.47 |
- **Fragment stages.** The 79 draw variants (key flags already constant-folded, `drawVariantFor`) compile to 156-372
  instructions when textured (nearest 156-276, bilinear / reinterpreting 276-372), 36 untextured, the uber fallback 1020;
  envydis shows mostly integer work (shift / mask / i2f / f2f / xmad: the GS's 8-bit colour, texel address and format
  decode). A plain draw costs ~2.25 ns per fragment = ~177 lane-cycles of the 256 lanes at 307.2 MHz, i.e. about one
  instruction per lane per cycle of a ~180-200-instruction variant: the plain and the mesh draws look **fragment-ALU-bound**
  (~5 M draw fragments x ~200 instructions ~ 13 ms/f at 307.2 MHz). Not measured directly: see A0.
- **Vertex side.** The mesh keys cost 2-4 ns per fragment more than the plain draws (Skin 12 more): ~4-6 ms/f above the
  plain fragment cost, far more than the ~1 ms ALU estimate of 12.1, so the mesh stages' remaining vertex cost is mostly
  their storage loads (slot rows / pool vertex: 27 128-bit loads per vertex, gpu-mesh.md s. 13) or the mesh fragment
  variants being heavier than the plain mix. Not separated yet: A0.
- Shuffles: 84-instruction fragment stage at the same ~2.5 ns per fragment: not ALU-bound (texel fetch of the own target
  after a barrier, full-frame strips).

### 12.3 Stage A plan (CPU 1785, GPU 307.2, EMC 1331): from ~22 to <= 17 ms/f of GPU
| # | item | GPU ms/f at 307.2 | exactness / check | effort |
|---|---|---|---|---|
| A0 | **Measure the split first** (ext branch, env flags off by default, one console session): (i) `[gs-dk-gpu-fs]` = the same top-10 table by *fragment* stage key (the data is in `progs` already, gs_dk.cpp ~1340); (ii) diagnostic `GOW_DK_FSDIAG=1` (inexact): every textured draw variant's fragment stage replaced by the 36-instruction untextured one, state / blending unchanged = the fragment-ALU upper bound; (iii) diagnostic `GOW_DK_VSDIAG=1`: mesh draws repeated with rasterizer discard = their vertex-only time ; (i) + (iii) **built** as update_stg1 (`GOW_DK_GPU_FS=1`, `GOW_DK_VSDIAG=1`/`2`, port/stg1/README.md), not run yet | 0 (decides A1 vs A5) | diagnostics only | S (1-2) + 1 session |
| A1 | **Fragment diet of the hot variants** (exact): fold the remaining per-draw uniforms the hot variants branch / compute on (texture format / CLUT / TA0-TA1 / AEM, wrap-clamp mode, alpha test, TFX / TCC, fog) into the key; do the 8-bit colour arithmetic as float FFMA on integer values (exact below 2^24, the >> 7 as a power-of-two scale + floor) instead of i2f / f2f / shift / mask chains; extend dk_variant_keys.txt from a fight / level census so no hot key falls to the 1020-instruction uber stage | **-2.5..-5** if A0 shows ~13 ms of fragment ALU (-25..-40 % of it); ~0 if A0 says fragments are not ALU-bound | exact by construction and **PC-checkable** (the same GLSL runs on GL: tees 0 / 121, menu / level tees, VCHK, CHECK) - unlike RZ | M-H (5-8) |
| A2 | Own-pixel barrier runs with `DkBarrier_Tiles` (11.2 #3) | -1.0..-2.3 | medium (console compare mode only) | M |
| A3 | Shuffles over the consumer's read region only (11.2 #6), after its PC census | 0..-1.5 | medium | S census + M |
| A5 | Mesh vertex fetch: the slot rows a vertex reads (27 storage loads) from a per-batch constant block / `c[]` instead of storage (same values) - only if A0 (iii) shows the mesh vertex side is the ~4-6 ms 12.2 suggests | 0..-2 | exact (same words), console RZCHK-style check + PC tees | M |
| A4 | Families 16 / 22 native RZ + branch-free helpers (with the particle work) | ~-0.1 | console RZCHK with A/A control | S-M |
Sum of the credible ranges: **-3.5..-11 ms/f; the 50-fps need (-5..-6) is met only if A0 confirms the fragment ALU
(A1) or the vertex fetch (A5) as the bulk**; with A1 and A2 at mid-range the GPU lands at ~16.5-17.5 ms/f = ~50 fps.
**60 fps at GPU 307.2 MHz (-8..-9 ms, ~40 %) has no credible exact path** in this list; it would need all of A1-A5 at their
top ends. Order: A0, then A1 (largest, PC-checkable) with A2 in parallel, then A3 / A5 as A0 directs, A4 with gow2-part.

### 12.4 Stage B budget (CPU 1785 -> 1020, after stage A), per thread, ms per fight frame
CPU times from r01 scaled by 1785 / 1020 = 1.75 (an upper bound: memory-latency parts scale less; replace by the sweep's
c1 1581 / c2 1224 / c3 1020 rows when they land). Budgets: a thread needs ~1.5 ms/f of slack for the frame gap, so busy
<= ~18.5 ms for 50 fps and <= ~15.2 for 60.
| thread (core) | at 1785 | at 1020 (x1.75) | cut for 50 fps | cut for 60 fps |
|---|---|---|---|---|
| GS worker (2) | 16.2 | **28.4** | -9.9 (-35 %) | -13.2 (-46 %) |
| GS thread (0), CPU part | 14.1 (+1.4 fence wait) | **24.7** | -6.2 (-25 %) | -9.5 (-38 %) |
| GameThread (1): EE + inline IOP | 12.2 + 0.65 | **21.3 + 1.1** | -3.9 (-17 %) | -7.2 (-32 %) |
| GSStage (3) | 2.8 | 4.9 | fits (~13 ms/f of core 3 left) | fits |
| GPU | (stage A) | ~17 at best | no headroom for work moved off the CPU | |
Paths (figures at 1020 MHz; "known" = measured or estimated in sections 3-11):
- **GS worker: no credible path to 1020 with known items.** Known: W1 set-up into the vertex stage (11.2 #4) -1.75..-3.5
  (but +0.3..0.75 GPU, which stage A has no room for), VIF segment plan replay (#5) -0.9..-1.4, output by reference with
  the copies on core 3 (9a B) -0.7..-1.0, particles on the GPU (tpart 0.94 -> -1.6, GPU cost unknown), PGO where not yet
  in: together **-5..-7.5 -> ~21-23.5 ms/f**, short of 18.5. The profile is flat (largest symbol 4.5 %) and the trims of
  s. 10 showed nothing. The only path is structural: **fewer VU1 runs** (~1960 runs/f at ~10 us) - the native object
  renderer of native-render.md drawing the GPU-mesh families from EE-side data without the per-run VIF walk / UNPACK /
  kernel / key hash; weeks of work, own exactness checks. With the known items the worker fits 50 fps down to about
  **CPU 1224-1428** (x1.25 at 1428: 20.3 - 3..4.3 = 16-17.3; x1.46 at 1224: 23.7 - 3.6..5.1 = 18.6-20.1, borderline).
- **GS thread: 50 fps plausible, 60 not.** Texture store / CLUT bookkeeping on core 3 (#6) -1.75..-2.6, submitMesh slot /
  pool writes in place (#8) -0.9..-1.75, a draw-state / program-binding delta cache (Impl::draw / useDrawProgram /
  bindProgramResources ~2.2 at 1785 -> ~3.9) -1..-1.5, the PERF_DIAG clock reads (~0.9 at 1020) gone in shipped runs:
  **-4.5..-6.8 -> ~18-20 ms/f**. 60 fps needs moving the GL-to-deko3d state translation itself to core 3 (GSStage as the
  front half, the GS thread only recording / submitting): structural, M-H, no estimate yet.
- **GameThread: 50 fps borderline, 60 not.** IOP from inline to its own thread on core 3 (`[IOP:thread]` mode exists;
  audio watchdog / timing to recheck) -1.1; dispatch / scheduler (1.2 at 1785 -> 2.1) -0.5..-1 by resolving more direct
  calls at recompile time; the eenat hand rewrites of the hot EE functions (lots L02 / L03 / L09: 0x170DB8, 0x1759C0,
  0x173B28; so far ~5 % per rewritten function, een2's natives at parity) -1..-2: **-2.6..-4.1 -> ~18.3-19.8 ms/f**. 60
  fps (-7.2) has no credible path short of rewriting most of the game's per-frame code natively.
- **Free cores / GPU.** Core 3 can take ~13 ms/f at 1020 (IOP 1.1 + texture bookkeeping 2-2.6 + worker output copies ~1 +
  state translation): that is where stage B's CPU work should go. The GPU will have no headroom after stage A (~17 ms/f
  at best), so W1 / particles on the GPU are a trade, not a gain, at the stock GPU clock.

**Verdict.** Stage A (GPU / EMC stock, CPU 1785) at 50 fps is reachable only through the GPU fragment work (A0 -> A1, A2),
not through the vertex rounding, which is already native. Stage B to 1020 at 50 fps fails on the GS worker with every
known item (credible floor ~1224-1428 MHz); 1020 needs the native object renderer. 60 fps at stock clocks: no credible
path for any of GPU, worker, GS thread or GameThread with the work identified so far.

## 13. Native object renderer: study (agent nor-study, 2026-12-24)
Desk study, read-only: nothing built, run or changed. Question: s. 12.4 found no credible path for the GS worker at CPU 1020
(~28.4 ms/f) with the known items; is a native object renderer (fewer VU1 runs per frame) that path, what would it cost,
and how would we know early? Sources: s. 1, 9, 11, 12 above, [gs-worker-lots.md](gs-worker-lots.md) s. 0-4 (the kind view,
lot 5 "run skip by batch identity", closed as written), [native-render.md](native-render.md) s. 1-8 (gow2-gpu15's design:
run skip on the worker, keyed by in-place REF segment address) and s. 29-30 (per-run cost of the converted kinds),
[gpu-mesh.md](gpu-mesh.md) s. 11 (gpu13's console per-kind table), s. 26 (LAZY), [threads.md](threads.md) (the
in-place slot hazard); code in ext `PS2Recomp-comb10/ps2xRuntime` (3bffa1f): `include/runtime/gs/gs_mesh.h` (`gsmesh::Cmd`
~156), `src/lib/vu/ps2_vu1_pkt.inl` (vu1pktGameWalk), `ps2_vu1_pkt_mesh.inl` (KeyTab), `ps2_vu1_pkt_lazy.inl`,
`src/lib/gs/gpu/gs_hw_backend.cpp` (submitMesh ~5151), `include/ps2_runtime_macros.h` (`Ps2FastWrite*` ~500-602: every
guest store of the generated code), `src/lib/ee_watch.cpp` (PC write watch by VirtualProtect + vectored handler),
`src/lib/ps2_switch_runtime.cpp` (~50: `__libnx_exception_handler`, today a crash dump), `src/lib/ps2_memory.cpp` ~391
(EE RAM = `new uint8_t[32 MB]`, i.e. newlib heap). Figures are ms per fight frame; "at 1785" = r01 (s. 12.0), "at 1020" =
x1.75 (an upper bound, as s. 12.4).

### 13.0 What is different from what was already tried
Since gpu15's study every large kind already **draws** on the GPU mesh path (compact vertices in a GPU pool, per-tag
constant records, one `gsmesh::Cmd` at the run's XGKICK position, the family's vertex stage does skin / light / project
with RZ rounding, native RZ on deko3d). What is left on the worker is everything needed to *find out* that a run is the
same batch as before: the VIF walk, the UNPACKs of the static streams into VU memory, the content key (AES rounds over
the raw input + KeyTab), the per-run glue, the set-up and the CPU clip tests (s. 9, gs-worker-lots s. 2). Every cut of
that list so far was a trim (s. 9a / 10, lots 1-2: 0 .. -0.8 ms/f). The one structural item, gs-worker-lots lot 5 (skip
the run by batch identity), is closed for one reason: **identity by address is unsafe because EE stores into the REF
ranges are not tracked**, and identity by content is what costs. The object renderer below is lot 5 made safe by
tracking those stores, plus W1 (set-up on the GPU) and persistent GPU residency. Nothing in it needs a new GPU draw
path: it feeds the existing families' stages.

### 13.1 What it replaces, per converted batch (and what stays)
| step today (per VU1 run of a converted kind) | object renderer | stays because |
|---|---|---|
| EE: the game's draw methods build the VIF1 chain (header A+D, matrices, REF / CALL tags to the mesh lists) | **stays** (game code) | it carries GS state, layer passes and draw order; rewriting ~15 draw methods + helpers natively (native-render s. 1) would save only the builders' share of GameThread (~0.5-1 ms/f at 1785) |
| worker: VIF walk of every chain segment, per-code dispatch | walk of the **per-frame** segments only; a REF / CALL to a cached clean batch block is consumed as one step (its recorded effect: CYCLE / ROW / MASK it leaves, MSCAL address) | the header windows (ITOP + 0..85) are per frame and always unpacked |
| worker: UNPACK of the static streams (XYZW / UV / normal / RGBA / VertexMeta / Boundaries) into the input slot | **skipped**; materialised only when an emulated run may read the slot (13.2 c) | - |
| worker: VU1 microprogram run (runUnlit<K> bodies, typed kernels, mesh::tag / meshu::tag key loops, packing on a miss, finish) | **skipped**: no per-vertex and no per-tag work | - |
| worker: content key + KeyTab lookup | replaced by {REF address, qwc, page generation} -> batch record (one hash of 2 words) | content hash only on the first sighting and after a page went dirty |
| worker: set-up (pathA / pro / tagT: ERLENG, second matrix, light rows, sphere test) | stage 1: kept on the CPU (exact today); stage 2: matrix / light arithmetic in the vertex stage (W1, 11.2 #4); **the sphere test stays on the CPU** (it decides drawn / culled / clipped) | the cull decision and the integer header words (0.x, 69, 79-85) are read by later runs |
| worker: CPU clip tests (cull::run / classify for kCullClip 11, tclip strip test for 6 / 33) | 11: per-triangle reject (ADC 0x8001) in the vertex stage by vertex pulling (the same decision from the same bits, native-render s. 5); 6 / 33: batches the sphere test marks "maybe clipped" fall back whole | the polygon clipper kinds 3 / 31 are not exact on the GPU by construction (native-inventory #7): emulated |
| worker: GIF output (header A+D, kick header, Cmd + per-tag constants into the ring) | header A+D + one Cmd per batch, constants = the per-frame rows only | GS state goes through the GS as now |
| GSStage: GIF packet decode | the header A+D packets only (as today since the mesh path) | core 3 has ~13 ms/f free |
| GS thread: submitMesh (slot records per tag, ring / pool bookkeeping), setupRows, pool uploads on misses | slot records only for per-frame rows; vertices / index lists **resident** per batch for the level's life (no pool-half recycling); setupRows gone in stage 2 | Impl::draw / programs / textures / CLUT (per GS draw, unchanged) |
| GPU: family vertex stage + draw fragment stage | the same stages; + first-tag set-up (stage 2), + kind 11 triangle reject | - |
Not converted (emulated as today): particles 255 (per-frame records, tpart; its own GPU work in gow2-partgpu), wind
kinds 8 / 13 (per-frame V4-32 input), polygon clipper 3 / 31, kind 3's per-frame STROW batches, the generic kX loops,
anything a census does not show as static, every batch on a page that keeps going dirty.

### 13.2 How it works
a. **Batch identity without hashing: write tracking of EE RAM pages.** A batch = the REF blocks between two MSCALs
(native-render s. 2: 99.91 % of the vertex-stream bytes never change while a level is loaded; 60 % of the REF tags sit in
the per-frame chain, 40 % in CALLed lists). A batch record is valid while no byte of its source pages was written. Three
ways to know that, in order of preference:
   1. **Page trap** (no generated-code change). The host pages under every cached batch are made read-only; the first
      write faults, the handler bumps that page's generation, makes it writable again and returns; the next lookup sees
      the new generation, re-hashes the batch's content (today's key) and re-protects. PC: `ee_watch.cpp`'s
      VirtualProtect + vectored handler, extended from one page to a set. Switch: `svcSetMemoryPermission` (EE RAM is
      newlib heap = reprotectable memory) and `__libnx_exception_handler` returning instead of exiting. **Unverified on
      Horizon**: that an application thread resumes after a handled data abort, and the cost per fault (tens of us
      expected). Cost when nothing writes: zero. Every writer is caught: EE code, the native disc / SIF / IOP copies.
   2. **Dirty bitmap in the store path** (fallback): `Ps2FastWrite8..128` (ps2_runtime_macros.h) also store one byte into
      a page-dirty map, the native writers call the same mark. Exact by construction, no OS dependence; costs one extra
      store per guest store (estimate +2-5 % GameThread, ~0.3-0.6 ms/f at 1785) and a rebuild of all generated code on
      both platforms (the header is in its include chain).
   3. Sampled re-hash only (every Nth sighting): probabilistic, **not exact**: only with a user decision.
   Pages that fault more than a few times per second (dynamic data sharing a 4 KB page with a mesh list) are taken off
   the protected set; their batches use today's content key. The census (13.6 P0) says how many there are.
b. **The batch record** (built at the first clean sighting by the existing path, which runs unchanged): kind / family,
   the effect summary of its VIF codes, the compact vertices + index list already built by the family's tag code
   (uploaded once into a **resident** GPU region per level, released on a level change or when its pages go dirty), the
   static ADC strip bits, the tag shape (exit registers vi1 / vi2 / vi3 / vi5 as TAIL, gpu10), the bounding sphere.
c. **Coexistence with the emulated path.** The decision is per batch at the walk: converted kind + clean record + sphere
   test "drawn, not maybe-clipped" -> skip; anything else -> today's path (VIF / VU1 / mesh family or CPU), same order in
   the same GS stage queue (the Cmd sits where the XGKICK was). VU memory: a skipped batch leaves its input slot
   unfilled. The emulated runs that read slot data a previous run left (2.5-4.5 % of runs at object boundaries,
   threads.md) must see it, so before any emulated run the last skipped batch of each of the three input slots
   ([0,246), [341,587), [682,928)) is materialised (its UNPACKs replayed from the cached REF source: ~1 us per slot) - a
   coarse rule, cheap because emulated runs come in groups. Outputs of a skipped run are dead (OUTPOISON) except the
   particle quad (q565..571 / q795..801) and kind 3's q930: materialised from the record when a particle / kind 3 run
   follows (native-render s. 3 item 4). Header bookkeeping words: the CPU set-up writes them (stage 1); stage 2 needs a
   native store of exactly those words.
d. **Per frame, per skipped batch**: the worker reads the per-frame rows it needs (matrices / palette REF V4-32 blocks,
   camera / light rows), runs the sphere test, writes one Cmd (resident vertex base, index range, per-frame constants),
   kicks the header A+D. The GS thread binds and draws as now. Ideally the worker (which then has room) writes the ring
   record directly, as lot 1b did, so the GS thread only records the draw.

### 13.3 Estimated cost after conversion (kinds 5, 4, 2, 12, 28, strip families 13 / 14, 11), ms per fight frame
Worker, by the s. 9 groups (wprof, comb9 scale: 19.4 sampled; comb10 ~16.2 with PGO, so x~0.83; the new code has no
PGO profile until a GEN session):
| group (s. 9) | now | stage 1 (set-up on the CPU) | stage 2 (set-up on the GPU) |
|---|---|---|---|
| VIF walk / parse | 1.18 | 0.5 | 0.5 |
| per-run glue / classify | 1.21 | 0.6 | 0.6 |
| UNPACK | 1.88 | 0.5 (header windows, unconverted kinds, materialisation) | 0.5 |
| mesh key + KeyTab | 1.69 | 0.1 (misses only) | 0.1 |
| GPU-mesh tag side (constants, finish, stripPos, tagDefer) | 3.71 | 0.8 (one Cmd + per-frame rows) | 0.8 |
| set-up | 2.78 | 2.8 | 0.4 (sphere test, header words) |
| runUnlit bodies + CPU vertex kernels | 2.53 | 0.5 | 0.5 |
| clip tests | 1.79 | 0.6 (fallback batches, 3 / 31) | 0.6 |
| output copies | 1.40 | 0.6 | 0.6 |
| particles + other | 1.23 | 1.2 | 1.2 |
| **sum (wprof scale)** | **19.4** | **~8.2** | **~5.8** |
| **worker at 1785** (x0.83 .. x1.0: PGO or not) | **16.2** | **6.8-8.2** | **4.8-5.8** |
| **worker at 1020** (x1.75) | **28.4** | **11.9-14.4** | **8.4-10.2** |
Plus the identity cost: page trap ~0; bitmap +0.3-0.6 GameThread at 1785. The "now" column's cross-check: native-render
s. 7's per-kind model (kept ~1.2 us per skipped run + set-up) gives the same order: ~9.9 (stage 1) / 11.5 (stage 2) of
18.4 saved for the seven largest kinds. Uncertainty: +-30 % (no console per-kind split since gpu13; M0's
`GOW_VU1PKT_KINDTIME=1` run fixes the weights).

| unit | at comb10 clocks (1785 / 460.8 / 1600) now -> after | at 1020 / 307.2 / 1331 now -> after | needs at 1020 (50 / 60 fps) |
|---|---|---|---|
| GS worker | 16.2 -> 4.8-8.2 | 28.4 -> **8.4-14.4** | <= 18.5 / 15.2: **met in both stages** |
| GS thread (CPU part) | 14.1 -> ~11.6-12.6 (submitMesh 1.54 -> ~0.5, setupRows 0.96 -> 0 in stage 2, pool / slot memmove -0.5..-1.0) | 24.7 -> **~20.3-22**; with s. 12.4's GS-thread items (texture bookkeeping on core 3, draw-state delta cache, no PERF_DIAG timers: -4.5..-6.8) **~14-17.5** | 50 met with those items; 60 borderline |
| GSStage (core 3) | 2.8 -> ~2 (fewer kick bytes) | 4.9 -> ~3.5 | fits; room for the GS thread's moved work |
| GPU | 15.6 -> 15.8-16.3 | stage A 21.9 -> 22.2-23.2 (+0.2-0.5 stage-2 set-up, +0.2-0.6 kind 11 vertex pulling at 3 corner reads; resident buffers neutral) | <= 17 / 14.2: **not helped**: the s. 12.3 GPU plan (A0 -> A1, A2, A5) must carry it, and absorb +0.3..1.3 |
| GameThread | 12.8 unchanged (+0.3-0.6 with the bitmap) | 22.4 | needs its own items (s. 12.4: -2.6..-4.1 -> 18.3-19.8: borderline 50) |
So the object renderer **removes the worker as the limiter at 1020** (the only unit s. 12.4 found hopeless), with
margin in both stages; it does not make 1020 reachable alone: at stock clocks the frame is then capped by the GPU
(stage A plan), the GS thread and the GameThread, in that order. 60 fps at stock clocks still fails on the GPU.

### 13.4 Which kinds first (share of worker time)
Today's per-kind console split is not measured (gs-worker-lots s. 2); the ranking uses gpu13's console table (gpu-mesh
s. 11: share of the worker before the mesh path) and wprof's function attribution (s. 9) for what is left per kind:
| order | kind -> family | share (gpu13) | runs / f | left on the worker per run today | why this place |
|---|---|---|---|---|---|
| 1 | **5 Skin -> 0** | 23.6 % | ~330 | the heaviest per run: set-up (pathA / pro / tagT ~2.0 ms/f with Lit), mesh::tag<Skin>, finish, palette rows | largest share; mesh model, CHECK / VCHK / VSTATE / TAIL all exist |
| 2 | 4 Lit -> 0 | 15.0 % | ~390 | as Skin, no palette | same family and record as Skin: nearly free after 1 |
| 3 | 2 unlit (+ 10 / 15, 16 / 17, 12) -> 8 / 9 / 10 / 12 | 11.1 + 4.8 % | ~740 | key loops (meshu::tag 0.78), runUnlit bodies 1.06, packing, no set-up | many cheap runs: the per-run glue / walk saving is the gain; family 8 is the GPU's largest mesh key |
| 4 | 28, 6 / 33 strips -> 17 / 13 / 14 | 7.1 + 4.8 % | ~150 | stripPos, tagT<Skin28> / <Ad23>, strip test | needs the "maybe clipped" share from P0 |
| 5 | 11 kCullClip -> clip path | 9.6 % | ~220 | cull::run 0.56, classify 0.39, cullc::eval 0.29 | new GPU work (triangle reject by vertex pulling): last of the big ones |
| later | stage 2 set-up for 0 / 13 / 14 (W1) | | | | after the skip works; GPU cost at 307.2 to weigh against stage A |
| not | 255 particles, 3 / 31, wind 8 / 13, kX | 7.1 % + rest | | | per-frame data or not exact on the GPU |

### 13.5 Exactness: how to check, and what cannot be bit-exact
Checks (all exist except the two new ones; PC first, console last):
- **VSTATE-skip** (new, PC): in check mode every skipped batch is also run by the emulated path on a copy of VU memory;
  compared: VU data outside the dead regions, exit registers, header words, the GIF packets, and the Cmd (pool vertices +
  index list) against what the mesh path would have queued. Must be 0 except the known k4 / k5 qwords 931 / 933 / 934.
- **CACHECHK** (new, PC + console): every hit also re-hashes the batch's source bytes; a stale hit = a write the identity
  layer missed. Must be 0 over the PC suite (fight, levels PEGA50 / BOG80, menus, movies, level loads and reloads, a
  death / restart).
- Existing: CHECK / KEYCHK / VCHK=3 / 4 (vertex stage vs CPU bit for bit), SETCHK (stage 2 set-up), the chain-stream
  check, **the tee harness** (same-frame mesh renderer vs CPU shadow: fight tee RAWCPU 0 / 121 and without RAWCPU, menu
  tee 0 / 6, level tees 0), then the console: RZCHK-style check draws with A/A control for any new native RZ text (the PC
  GL build runs the emulated RZ text, so a PC pass does not cover the console's native RZ shaders), montages, KCHECK.
Exactness is by construction for: skip + resident vertices (the same compact vertices, index lists and constants as
today's hit path), materialisation (replayed UNPACKs), the kind 11 reject (same decision from the same bits), the
stage 2 set-up (if ERSQRT / ERLENG / DIV match under RZ, as gow2-gpu23 did for the later tags).
**Cannot be bit-exact (user decision needed if wanted)**:
1. identity by sampled re-hash instead of a write trap / bitmap (13.2 a.3): a missed EE write draws a stale mesh until
   the next sampled check;
2. doing the clipping of "maybe clipped" / polygon-clipper batches on the GPU (clip-space clipping instead of the VU
   clipper's guard band): different triangle splits and vertex rounding at the screen edge;
3. dropping the VU rounding for the moved set-up (plain IEEE: s. 12.1 b): 1-ulp vertex / Z / colour differences;
4. merging consecutive batches into fewer GPU draws only where the GS state is identical is exact; merging across a
   state change is not (not proposed).
Without a user decision the renderer stays exact: such batches take the emulated path.

### 13.6 Risk, effort, and the minimal prototype
Risks, largest first: (1) the identity layer: Horizon may not resume after a handled abort (then the bitmap: a full
regeneration of the game code, +0.3-0.6 GameThread); pages shared between mesh lists and per-frame data could keep
batches off the fast path; (2) the materialisation rule may be too coarse (if emulated runs interleave with skipped
ones run by run, it costs back part of the gain); (3) coverage: the share of runs that are skippable (clean, converted,
not maybe-clipped) is unmeasured; below ~70 % the estimate halves; (4) stage 2's GPU cost lands on the unit that is
already the stock-clock limiter; (5) PGO staleness (every change in the VU1 core TU needs a GEN session) and the usual
run-to-run fight noise (worker 15.9-17.6 ms/f in one hold) make small console A/Bs inconclusive: measure per run
(KINDTIME), not per frame.
Effort (agent weeks, one agent; checks and console sessions included): P0 census 0.5; identity layer 1-1.5; batch
cache + walk skip + materialisation + VSTATE-skip / CACHECHK 2; Skin stage 1 end to end 1-1.5; Lit + unlit families +
strips 3-4; kind 11 on the GPU 1.5-2; stage 2 set-up 1.5-2; resident pool + slim submitMesh 1; PGO GEN + console A/Bs ~1:
**~12-16 agent weeks**, ~7-9 calendar weeks with two agents on disjoint files (identity + walk / cache vs GS-thread
residency), not counting the GS-thread and GPU items 13.3 also needs for 1020.

**Minimal prototype: Skin (kind 5), stage 1, end to end.**
- **P0, census, PC only (2-3 days, no runtime behaviour change):** (a) a page-write census over every page holding a
  Skin batch's REF blocks for the whole PC suite (ee_watch extended to a page set, writes counted per page and per EE
  function, with and without level loads); (b) per Skin run: all static streams from REF blocks (no per-frame ROW /
  inline CNT data), sphere test result, repeat count of its {address, qwc}; (c) on the console, a 20-line test build
  (not the game) that protects one heap page, writes it, and resumes from `__libnx_exception_handler`, timing the fault.
  **Go** if >= 85 % of Skin runs are skippable, protected pages see < 1 write per second in fights after a load, and
  either the Horizon resume works or the bitmap's cost is accepted. **Stop** otherwise (and lot 5 stays closed with a
  reason that is measured, not assumed).
- **P1, PC (1-1.5 weeks):** the identity layer (trap on PC), batch records for kind 5, the walk skip, materialisation,
  set-up kept on the CPU, resident vertices for Skin batches; checks VSTATE-skip, CACHECHK, CHECK / KEYCHK / VCHK=4,
  fight / menu / level tees 0.
- **P2, console (1 session, ~1.5 h hold):** Switch build without PGO, against update_comb10a (no PGO) so no GEN is
  needed; one KINDTIME run per build + 2 ABBA pairs.
- **Success criterion:** console us per Skin run (KINDTIME) **<= 45 %** of comb10a's in the same hold, with >= 85 %
  of Skin runs skipped; projected worker saving (runs x saving per run) >= 1.2 ms/f at 1785 (>= 2.1 at 1020); CACHECHK /
  VSTATE-skip / tees 0; GameThread unchanged within 0.2 ms/f (trap) or the bitmap's measured cost <= 0.4. That extrapolates
  to 13.3's table; a smaller saving per skipped run means the kept per-batch cost is higher than modelled and the full
  renderer would not reach the 1020 budget.
- **Cost: ~2-2.5 agent weeks and one console hold.** Files: `vu/ps2_vu1_pkt.inl` (walk), `vu/ps2_vu1_pkt_mesh.inl`
  (record / Cmd), a new `vu/ps2_vu1_pkt_objcache.inl`, `ee_watch.cpp` / `ps2_switch_runtime.cpp` (trap), `gpu/gs_hw_backend.cpp`
  (resident range): the VU1 core TU (PGO) and the backend - not in parallel with lots 2 / 3 / W1 (same files).

**Verdict.** The native object renderer is the only item found that brings the GS worker under the 1020 budget
(28.4 -> ~8.4-14.4 ms/f); it is ~3-4 months of agent work at high risk, and at stock clocks the GPU (stage A), the GS
thread and the GameThread still need their own work for 50 fps; 60 fps at stock clocks stays out of reach on the GPU.
Its open question is not the drawing (the families exist) but the batch identity; the prototype's P0 (2-3 days) answers
that before anything is built.

### 13.7 Go/no-go thresholds (agent nor-gng, 2026-12-24, written BEFORE any measurement)
The user approved only the P0 check (13.6), not the Skin prototype. Fixed here before measuring, so the verdict in 13.8
cannot be fitted to the numbers. Worker ms per frame are scaled with the console clock sweep
([performance.md](performance.md) "Clock sweep 2026-12-24": worker 16.22 ms/f at 1785, 17.05 at 1581, 24.56 at 1020).
| # | quantity | GO if | measured where |
|---|---|---|---|
| T1 | Skin (kind 5) runs skippable: same run signature (kind + ordered list of its REF source blocks {address, qwc}) seen at its previous sighting <= 100 ms before, no write fault on any of its source pages since then, no per-frame (inline / non-REF) bytes in its vertex streams, no per-frame STROW | **>= 85 %** of Skin runs in fights after the level load (each fight item; the suite mean is reported but every fight must pass) | PC census (GOW_NORGNG) |
| T2 | projected worker saving of the Skin prototype = skippable Skin share x Skin share of the worker x worker ms x the per-run cost removed (13.3: ~55 %) | **>= 1.2 ms/f at 1785** (>= 2.1 at 1020) | PC census x console weights (estimate) |
| T3 | write-fault frequency on the protected (mesh source) pages, fights after the load | **<= 1 fault per frame** on average over all protected pages (~30-50 /s), and the "hot" pages (>= 1 fault/s each, taken off the protected set) hold **<= 10 %** of the Skin runs (they count as not skippable in T1 anyway) | PC census |
| T4 | write-fault cost on the console: protect -> store -> data abort -> handler unprotects -> resume, per fault | **resume works** (the store lands, the thread continues, >= 10 000 faults, 0 crashes) and **<= 50 us per fault** (median); with T3 that bounds the trap at <= 0.05 ms/f at 1785 | console test NRO |
| T5 | fault cost per frame = T3 rate x T4 cost (+ the re-protect calls per frame) | **<= 0.1 ms/f** at 1020 on the faulting threads (GameThread / IOP) | product (estimate) |
| T6 | if T4 fails: the exact fallback (page-dirty map in `Ps2FastWrite*` + the native writers) | GameThread cost **<= 0.4 ms/f** at 1785 (13.6), estimated from the store count per frame x the cost of one extra byte store | estimate (no build) |
Verdict rule: GO for the Skin prototype only if T1, T2, T3 pass and either T4 + T5 pass or T6 passes. Anything else is
NO-GO and lot 5 stays closed with the measured reason.

### 13.8 Go/no-go results (agent nor-gng, 2026-12-24)
Thresholds: 13.7 (fixed before measuring). MEASURED = counted in a run; ESTIMATE = derived with stated weights.
Tools: ext branch **gow2-norgng** (off gow2-comb10 3bffa1f; db90ecd / 5d75b85 / 701e81d): `GOW_NORGNG=1|2` together with
`GOW_MESH_CENSUS=1` (PC / Windows only, off by default; `ee_watch.cpp` + `gow_norgng.h` + `gow_mesh_census.h`). The EE
side write-protects (VirtualProtect) the host pages of the static VU1 source blocks of every chain it submits
(re-protecting a page that faulted = the trap design of 13.2 a.1), a vectored handler counts each write fault per page /
per writer (EE guest pc, or the host thread's name) and resumes the store; the worker (census path, no packet walker)
closes every MSCAL run with its signature (kind + ordered REF / CALLed source blocks) and classifies it. Mode A (`=1`):
every static block protected; **mode B (`=2`, the design)**: only blocks that fed a vertex-stream (non V4-32) UNPACK;
V4-32 rows (matrices, palettes, headers) are per-frame data the design reads anyway (13.2 d). Skippable = same signature
seen <= 100 ms before, no fault on its vertex pages since, no per-frame bytes in its vertex streams, no per-frame STROW.
Scripts / logs: `port/norgng/` (census.sh = fullcheck items through pc_lock, sum.py, agg.py, results.txt).

**MEASURED, PC (exe port/norgng/bin), fullcheck routes, window = gameplay + 15 s to the end (100-110 s; levels 20 s),
mode B. Skippable share of the runs, %:**
| kind | Rhodes | Theseus | Barbarian King | Kraken | Zeus | Cerberus | PEGA50 | ATLAS230 | fight mean |
|---|---|---|---|---|---|---|---|---|---|
| **5 Skin** | 89.1 | **84.1** | 87.2 | **83.3** | 90.4 | 86.0 | 87.2 | 87.2 | **86.7** |
| 4 Lit | 83.6 | 90.4 | 87.2 | 87.2 | 88.9 | 84.8 | 87.2 | 87.2 | 87.0 |
| 2 unlit | 64.8 | 69.9 | 48.9 | 62.9 | 33.9 | 73.2 | 82.7 | 80.1 | 58.9 |
| 11 kCullClip | 81.9 | 90.0 | 90.0 | 90.0 | 66.7 | 90.0 | 89.1 | 90.0 | 84.8 |
| 28 | 93.8 | 80.0 | - | - | 95.7 | - | - | - | 89.8 |
| 6 / 33 | 93.3 / 93.9 | - | - | - | - | - | - | - | 93.3 / 93.9 |
| 12 / 3 | 62.4 / 41.9 | 9.1 / 85.8 | - / 60.1 | 28.6 / 74.3 | 80.0 / 82.5 | - / 81.6 | 77.1 / 81.5 | 14.3 / 91.1 | 45.0 / 71.0 |
| 255 particles | 29.8 | - | - | - | - | - | - | - | 29.8 |
Why a Skin run is not skippable: almost only "dirty" (9.5-16.7 % of the runs: a vertex-source page of the run was
written since its last sighting); new signatures <= 0.8 %, sightings > 100 ms apart <= 1.2 %, per-frame vertex bytes
0 %, per-frame STROW <= 1.1 %. The dirty runs are **real per-frame vertex data, not page false sharing**: the
`dirtySameBytes` column (page written but every vertex block kept its bytes) is 0-0.3 % of the Skin runs; their pages
are the hot ones (written every frame). The same Skin / Lit counts in Barbarian King, PEGA50 and ATLAS230 (125.3 / 39.1
runs per frame, 87.2 %) suggest these are Kratos' own batches: ~16 of his ~125 Skin runs per frame read vertex blocks the
EE rewrites every frame.
**Write faults, MEASURED** (fights after the load): mode B 808-2313 faults/s = **13.5-41.8 per frame**, all on 26-109
hot pages (each written 1-3x per frame); faults on the other protected pages ("cold", < 1/s) ~0 (<= 1 per 10 s); mode A
(Rhodes) 6835/s = 116 per frame on ~290 hot pages (the V4-32 palettes / matrices are rewritten every frame). Every
fault came from the EE thread (0 from the IOP / SIF / disc / GS threads, 0 host I/O writes in the fights). Writers
(EE pc as the recompiled code last published it, i.e. the block after the named address): the block after the call at
0x14EF2C in sub_0014EE38 (its calls of sub_0014EDA0) in every level, 6.5-25 faults per frame; sub_00173B28 (+0x5e4),
sub_001759C0 (+0x90c / +0x9d0), sub_00153668 (+0x414, Rhodes), sub_00165188 / sub_00114034 / sub_001141DC (Zeus,
ATLAS230), sub_00169E88 (+0x16c). Pages: guest 0x507FC0 is written once per frame in every level; the range
0x4A5FC0-0x4B3FC0 (~15 pages, the same in every level) 2.5-3 times per frame.
Caveat (PC): the census path runs the chain copy and the classic VIF parser (no packet walker); run boundaries are the
same MSCALs. Counts are per run, not per us: a dirty run's cost is not weighted.

**ESTIMATE, worker ms** (per-kind console shares from gpu13b's table, gpu-mesh.md s. 11, Skin / Lit with the mesh
path's -30 %: Skin 18.5 %, Lit 10.8 %, unlit 2 12.5 %, 11 10.8 %, 28 8.0 %, 255 8.0 %, 12 5.4 %; x the clock sweep's
worker ms; x the fight-mean skip share). Gross = worker time of the skippable runs; a skip removes ~55 % of it (13.6):
| kind | skippable worker ms/f at 1785 / 1581 / 1020 (gross) | removed by a skip (x0.55) at 1785 / 1020 |
|---|---|---|
| 5 Skin | 2.60 / 2.73 / 3.94 | **1.43 / 2.17** |
| 4 Lit | 1.52 / 1.60 / 2.31 | 0.84 / 1.27 |
| 11 | 1.48 / 1.56 / 2.25 | 0.81 / 1.24 |
| 2 unlit | 1.19 / 1.26 / 1.81 | 0.65 / 1.00 |
| 28 | 1.17 / 1.23 / 1.77 | 0.64 / 0.97 |
| 6, 3, 12, 10, 13, 14, 255 | 2.77 / 2.92 / 4.22 | 1.52 / 2.32 |
| all | 10.75 / 11.30 / 16.28 | 5.9 / 9.0 |

**MEASURED, console fault-resume test** (2026-12-24 22:54-23:09, handheld, CPU 1020 MHz, hbmenu as an application,
`port/norgng/faulttest/`, results `result_v1.txt` / `result_v2.txt`; the installed game, saves and settings untouched,
test files and the two crash reports of the runs removed from the SD, update_comb10 md5 readback MATCH before and after).
A standalone NRO protects one heap page (svcSetMemoryPermission R), stores into it; its own strong
`__libnx_exception_entry` (assembly, entry.s: libnx's stock path calls a C handler and then svcBreak, so it cannot
resume) unprotects (svc 0x2) and resumes (svcReturnFromException(0), svc 0x28).
| step | result |
|---|---|
| protect (RW -> R) svc | median 7.03-7.50 us, p99 8.9-19 us |
| protect + unprotect pair, no fault | median 14.4-15.6 us |
| fault -> handler -> unprotect -> resume -> store done | **median 9.74 us** (v2; v1 10.31), p99 11.6 us, max 60 us; 20 000 / 20 000 faults, 0 wrong values |
| plain store, page RW | < 0.05 us |
| registers across one fault | v1: **x9-x17 lost** (Horizon zeroes x9-x17 on every svc return; svcReturnFromException restores only x0-x8, sp, lr, pc, pstate); v2 saves x9-x17 before svc 0x2 and restores them before svc 0x28: x9-x15, x19, x28, v0, v31, NZCV and the store value all intact |
Both runs wrote DONE; on the exit back to hbmenu the hbloader process then aborted with 2347-0003 (= nx-hbloader
`loadNro`: open() of the next NRO failed; after our NRO had returned, not in the fault path). Not investigated further.
So **resume works** (T4 PASS), with one design rule: the exception entry must save / restore x9-x17 around its svcs.
Per write cycle in the trap design (fault + resume 9.7 us, re-protect at the next chain 7.0 us): ~16.7 us at 1020 MHz.

**ESTIMATE, write-fault cost**: mode B rate 13.5-41.8 faults per frame x 16.7 us = **0.23-0.70 ms/f** on the GameThread at
1020 (~0.13-0.40 at 1785 if the svc cost scales with the clock). With hot pages left unprotected (a page that faults
>= 10x in 10 s stays RW and its runs count as never skippable, i.e. the measured "dirty" share): ~0 faults per frame,
~0 ms/f.

**Verdict against 13.7:**
| | threshold | result | |
|---|---|---|---|
| T1 | Skin skippable >= 85 % in every fight | 83.3 (Kraken), 84.1 (Theseus), 86.0-90.4 in the other 4; mean 86.7 | **FAIL** |
| T2 | saved >= 1.2 ms/f at 1785, >= 2.1 at 1020 | 1.43 / 2.17 at the fight mean (ESTIMATE); 1.37 / 2.08 at Kraken | PASS (barely at 1020) |
| T3 | <= 1 fault/f, hot pages <= 10 % of the Skin runs | 13.5-41.8 faults/f raw; ~0 with hot pages unprotected, but those hold 9.5-16.7 % of the Skin runs (> 10 % in 5 of 6 fights) | **FAIL** |
| T4 | resume, >= 10 000 faults, 0 crashes, <= 50 us median | 20 000 faults, 0 errors, 9.74 us (with the x9-x17 rule) | PASS |
| T5 | fault cost <= 0.1 ms/f at 1020 | 0.23-0.70 raw; ~0 with hot pages unprotected | PASS only with the exclusion |
| T6 | bitmap fallback <= 0.4 ms/f at 1785 | not measured (the study's estimate 0.3-0.6); every fault came from the EE thread, so a `Ps2FastWrite*` bitmap would see every write | open |
**NO-GO** by the rule (GO needs T1, T2 and T3). It is a near miss, with one cause: ~16 of Kratos' ~125 Skin runs per
frame (and the matching Lit runs) read vertex blocks that the EE really rewrites every frame (sub_0014EE38 -> sub_0014EDA0
and the 0x4A5FC0-0x4B3FC0 pages; byte changes, not page sharing). They cap Skin at 83-90 % skippable and put 10-17 % of
the Skin runs on hot pages. The other kinds are no better as a target (unlit 2: 59 %, 11: 85 %, 255: 30 %).
**Recommendation**: do not start the Skin prototype. The best case is ~1.4 ms/f at 1785 (about 9 % of the 16.2 ms
worker), for a page-trap layer on the GameThread plus a new exception entry. Reopen only if a cheap per-run content key
is found for the per-frame Kratos blocks (what sub_0014EDA0 writes), which would lift T1 / T3. Kept for reuse: ext
branch gow2-norgng (census + fault counter, off by default), `port/norgng/` (scripts, faulttest NRO source, results.txt).

## 14. 50 fps at 1020 / 307.2 / 1331.2: the picture (agent sw-clk2, 2026-12-25)
Question (coordinator): can the fight reach 50 fps at the stock clocks with the work still open in s.12 / s.13? The
native object renderer (s.13, NO-GO) and T6 are closed and left out. Base = the one measured stock run, sw-clk1 r08
(update_comb10, fight, ms per frame; performance.md "Clock sweep 2026-12-24"; a single run, the fight's run-to-run
spread is ~2 fps on the mean). Item ranges from s.11.2 / s.12.3 / s.12.4. s.12.4 scaled the CPU items x1.75 from
1785; the measured 1785 -> 1020 factor is **x1.52** for the worker (16.22 -> 24.60) and x1.51 for the GS thread's CPU
part, so the CPU ranges below are s.12.4's x0.87. MEASURED = counted on the console; ESTIMATED = derived. No
optimism: the sums use the **low end** of every ESTIMATED range (no item's top end is measured).

| unit | at 1020 / 307.2 / 1331.2 (r08) | cut to < 20 ms | cut to s.12.4's real budget |
|---|---|---|---|
| GS worker | **24.60** | -4.6 | -6.1 (18.5) |
| GS thread | **23.25** (of it GPU fence wait 1.90) | -3.25 | -4.75 (18.5) |
| GPU busy | **21.71** (stage A r02 / r11: 21.9 / 22.3) | -1.7 | -4.7 (17.0) |
| GameThread | 17.16 | fits | fits (18.5) |
"< 20 ms" is necessary, not sufficient: the console shows fps ~ 1000 / (slowest thread + ~1.5-2 ms) (r03 b1: slowest
18.4 -> 49.4 fps; fight A this session: 16.5-17 -> 52.6).

**GS worker** (needs -4.6):
| item | gain at 1020 | basis |
|---|---|---|
| W1 set-up into the mesh vertex stage (11.2 #4) | -1.5 .. -3.0 (and GPU +0.3 .. +0.75) | ESTIMATED |
| VIF segment plan replay (11.2 #5) | -0.8 .. -1.2 | ESTIMATED |
| output by reference, copies on core 3 (9a B) | -0.6 .. -0.9 | ESTIMATED |
| particles on the GPU (tpart) | 0 .. -1.4 (GPU cost unknown) | ESTIMATED (tpart::run 0.98 ms/f at 1785 MEASURED = its ceiling) |
| PGO where not yet in | unknown | - |
Low-end sum **-2.9 -> 21.7 ms: does not get under 20** (top ends -6.5 -> 18.1, none measured).

**GS thread** (needs -3.25):
| item | gain at 1020 | basis |
|---|---|---|
| texture store / CLUT bookkeeping on core 3 (11.2 #6 / 12.4) | -1.5 .. -2.3 | ESTIMATED |
| submitMesh slot / pool writes in place (12.4 #8) | -0.8 .. -1.5 | ESTIMATED |
| draw-state / program-binding delta cache | -0.9 .. -1.3 | ESTIMATED |
| PERF_DIAG clock reads (present in every measured run, absent in shipped runs) | ~-0.8 | ESTIMATED |
Low-end sum **-4.0 -> 19.3 ms: under 20, not under 18.5**; the 1.9 ms fence wait shrinks only if the GPU gets faster.

**GPU** (needs -1.7):
| item | gain at 307.2 | basis |
|---|---|---|
| A1 fragment diet | 0 .. -5 | ESTIMATED; A0 (performance.md "A0 at stage A clocks") puts fragment work at ~10-13 ms/f but does not show it ALU-bound, so the low end is 0 |
| A2 own-pixel barriers with DkBarrier_Tiles | -1.0 .. -2.3 | barrier cost 2.2-2.9 ms/f at 460.8 MEASURED (sh8 NOBARRIER); the share saved ESTIMATED |
| A5 mesh vertex fetch from a constant block | 0 .. -2 | ESTIMATED; A0 puts the mesh vertex side at ~5-7 ms/f, so this is a real candidate |
| A3 shuffles over the read region only | 0 .. -1.5 | ESTIMATED (census not done) |
| A4 families 16 / 22 native RZ | ~-0.1 | ESTIMATED |
| W1 (worker item above) | +0.3 .. +0.75 | ESTIMATED cost |
Low-end sum **-1.1, +0.75 with W1 -> 20.6-21.4 ms: does not get under 20** (top ends ~-11, none measured).

**Verdict: no.** With the low ends the worker (21.7) and the GPU (20.6-21.4) stay above 20 ms and the GS thread
(19.3) above its real budget; 50 fps at 1020 / 307.2 / 1331.2 needs the top end of most items at once, none of which
is measured. **Lowest realistic clocks for 50 fps** from the sweep data with the same low-end cuts:
- **Today, no new work: 1785 / 460.8 / 1600** (fight 52.6 mean / 45.3 min). CPU 1581 fails parity in the fight
  (-3.7 fps, performance.md "Parity check"), EMC 1331 costs -1.75 fps (sw-clk1 pairs), GPU 384 gave 49.4 (one run).
- **After the low-end items: CPU 1428 / GPU 460.8 / EMC 1600** (worker 18.76 -> ~16.6, GS thread 17.65 -> ~14.6,
  GPU 15.9), with **GPU 384** borderline (18.37 -> ~17.7-18.1 with the low-end GPU items and W1's cost). CPU 1224 stays borderline on
  the worker (21.8 -> ~19.2); EMC 1331 only if a pair shows the GS thread's +1.8 ms fits.
- Stock clocks remain the 30 fps profile (11.2 #2) unless A0's exact split (needs the build in the A0 section)
  shows A1 / A5 at their top ends.
- **Update 2026-12-25 (sw-clk3, 3 more stock runs, performance.md "All-stock repeats")**: the base was r08 alone; four stock runs average worker **25.9**, GS thread **24.6**, GPU **22.4** ms/f, 35.4 fps (33.3-37.8, bimodal by the fight's content). Gaps to < 20 ms: worker -5.9, GS thread -4.6, GPU -2.4; after the low-end items worker ~23.0, GS thread ~20.6, GPU ~21.3-22.1. Verdict unchanged (no), with a wider margin.

### 14.1 Ranking of the remaining worker / GS-thread items at CPU 1020 (agent cpu-cut1, 2026-12-25)
Desk ranking, then the top buildable item built (no console, no PC run). MEASURED = sampled time of the code the item
touches (its ceiling): the p1 sampler at 1785 (s.1a / 1b, update_comb3) and wprof (s.9, update_comb9), scaled by the
measured 1785 -> 1020 factors of s.14 (worker x1.52, GS thread x1.51). ESTIMATED = the cut, from s.11.2 / 12.4 / 14
unless marked new. Ordered by the low end of the estimate; "build" = can it be built with update_comb10's recipe
(same PGO profile: the worker's PGO covers `vu/ps2_vu1_core.cpp` + its .inl and `ps2_vif1_interpreter.cpp`, and any
change there makes the profile stale, so a worker item needs its own GEN session first).

| # | item | thread | MEASURED ceiling at 1785 -> 1020 | ESTIMATED gain at 1020 | build with comb10's profile | note |
|---|---|---|---|---|---|---|
| 1 | W1 set-up into the mesh vertex stage | worker | set-up 2.78 + CPU vertex kernels 0.81 = 3.6 -> 5.5 | -1.5 .. -3.0 (GPU +0.3 .. +0.75) | no (PGO TU, GEN session) | medium-high risk (RZ bit-exactness of ERSQRT / DIV on the GPU) |
| 2 | draw program / state delta (useDrawProgram 0.49, Impl::draw 0.73, bindProgramResources 0.25, meshWrapPlan 0.25, GSDrawState== 0.17, prepareDraw 0.11, flushPendingDraw 0.12) | GS thread | 2.12 -> 3.2 | -0.9 .. -1.3 whole group; **the useDrawProgram part built (update_cpu1): -0.3 .. -0.5** | **yes** | exact by construction (same GL calls); the Impl::draw part is one 1800-line function, no cheap delta found yet |
| 3 | VIF segment plan replay | worker | walk / parse 1.18 + glue 1.21 = 2.4 -> 3.6 | -0.8 .. -1.2 | no (PGO TUs) | medium risk (stale plan = wrong state) |
| 4 | output by reference | worker | memmove 0.93 (p1) -> 1.41 | -0.6 .. -0.9 | no (`vu/ps2_vu1_pkt.inl`) | the XGKICK copies cannot be by reference |
| 5 | texture / CLUT bookkeeping on core 3 | GS thread | 2.69 -> 4.06 | s.14: -1.5 .. -2.3; **low end 0**: lot 1a moved 1.85 ms/f of set-up to GSStage and the GS thread did not drop (+0.23 ms/f, 3 pairs, gs-worker-lots.md s.5) | yes | ordering hand-off (store state per draw in stream order), M-H; gs-texbk.md: the in-thread variants (TEXBK) a tie |
| 6 | CPU mesh model of the joined-CPU / seam / fallback batches (gsmesh::skin 0.67 + ExpandMesh 0.26) | GS thread | 0.93 -> 1.40 | 0 .. -0.7 (new) | yes | the joins exist for exactness (one batch's alpha passes, gow2-gpu9): a GPU form needs the same pass order |
| 7 | particles on the GPU (tpart) | worker | tpart::run 0.98 -> 1.49 | 0 .. -1.4 | no | GPU cost unknown, and the GPU has no headroom at 307.2 |
| 8 | deko3d submit / kernel (svcSendSyncRequest 0.37 + armDCacheFlush 0.18) | GS thread | 0.55 -> 0.83 | -0.1 .. -0.3 (new) | yes | fewer, larger submits; fence / ring rules |
| - | PERF_DIAG per-batch clock reads | GS thread | 0.54 -> 0.82 | 0 for the shipped game (absent without `GOW_PERF_DIAG`) | - | present in every measured run, both arms: a measuring cost, not a gain |
| - | submitMesh slot writes in place (lot 1b), setupRows on GSStage (lot 1a) | GS thread | - | measured 0 (lot 1 closed) | - | |

**Top item by expected gain: W1 (worker), but it cannot be built with update_comb10's PGO profile** (it changes the VU1
core TU: a GEN session first) and it costs GPU time the stock GPU clock does not have. **Top item buildable with the
same profile: #2**, the GS thread's draw program / state work. Its first, contained part is built as **update_cpu1**
(ext gow2-cpu1 9e64b57, `GOW_GS_DRAWCACHE`, off by default; exefs/main md5 2ef563c186d847669f59ce432e76a5d9): draw
uniforms sent to the same variant by dirty bits instead of the 57-entry compare loop, the variant lookup through a
direct-mapped node cache. Expected GS thread -0.2..-0.35 ms/f at 1785, -0.3..-0.5 at 1020 (ESTIMATED). Not run;
PC tee check pending (PC busy). Flag, runs, verdict rule and parity test: port/cpu1/README.md.
None of the items changes s.14's verdict: even at the top of #2 the GS thread at 1020 (23.25) needs #5 or #6 as well
to reach 20 ms, and the worker (24.6) needs #1 + #3 + #4 at their top ends.
**PGO session for items 1, 3, 4 (coordinator job, 2026-12-25):** prepared in port/cpu2 on ext `gow2-cpu2` (= gow2-irxfix
+ GOW_GS_DRAWCACHE). One GEN console session is enough: every route (two fights, Rhodes Load, BOG80 exploration) runs
with the flags on and off and the counters are merged, so the same USE package serves as item build (flags on) and
control (flags off). The items' code is not written yet (port/cpu2/README.md: status, handoff notes, scripts, build
estimates); the heavy builds and the session wait for the coordinator.
**Item 1, first slice W1a written (agent cpu-w1, 2026-12-25; ext gow2-cpu2 875dd7c, `GOW_W1_SETUP`, off by default; =2
check, =3 poison):** path A's four float groups (second matrix, light rows, scaled matrices) of Skin / Lit runs with a
later tag are deferred to the first tag's mesh record in gow2-gpu23's tagDefer format, so **gs_mesh.h, setupRows and the
shaders are unchanged** (no generated-code rebuild) and `vu/ps2_vu1_pkt.inl` is not touched. Exact by construction: the
same operations on the same inputs as the later tags' deferred groups (SETCHK-verified record), nothing in path A after
a group reads its outputs, a bound failing mid-way computes the skipped groups on the spot, and the stale registers are
either rewritten by the next tag's full set-up (same header flags) or finished (`tagFloat`) before any other reader.
Only `-fsyntax-only` of the VU1 core TU so far (aarch64, clean); not built, not run. ESTIMATED worker -0.5 .. -0.7 ms/f at
1020 (GPU +0.05 .. +0.15): a fraction of the -1.5 .. -3.0 ceiling, whose rest is the strip families' vertex kernels
(need GLSL + very likely gs_mesh.h) and the last tag (needs `vu/ps2_vu1_pkt.inl` and a setLast change). Design,
exactness argument, check modes and test plan: port/cpu2/README.md "W1a".
**Item 3, first slice VIF-a written (agent cpu-vif, 2026-12-25; ext gow2-cpu2, `GOW_VIF_PLAN`, off by default; =2
check):** span plans of the GS worker's VIF walk (`vu1pktGameWalk`, new `vu/ps2_vu1_pkt_plan.inl`; `ps2_vif1_interpreter.cpp`
and gs_mesh.h untouched): a span's first walk records its commands (VIFcode word, offset, UNPACK payload size) in a slot
keyed by its address + start CYCLE; a later walk there prefetches all recorded command words at once (the walk is a
dependent chain of loads), then applies each step only after its word compares equal and its bytes are complete, from the
recorded size (the rest of the decode live); the first difference hands the rest to the plain walk, which re-records.
Exact by construction (induction on the offsets: the same words from the same CYCLE give the same sizes; walk's state is
resumable at any command; the key is only a hint). Only `-fsyntax-only` of the VU1 core TU (aarch64, clean); not built,
not run. ESTIMATED worker -0.2 .. -0.5 ms/f at 1020 (the walk's own 0.54 ms/f at 1785 only); the classify memo (VIF-b,
must replay codeInfoFor / isProgram side effects) and the MSCAL glue (VIF-c, interpreter) are the rest of the -0.8 .. -1.2
and are not written. Design, exactness argument, check mode, test plan: port/cpu2/README.md "VIF-a".
**Item 4 written as OREF (agent cpu-oref, 2026-12-25; ext gow2-cpu2, `GOW_GSOUT_REF`, off by default; =2 check):** on the
GS worker a PATH2 packet (VIF1 DIRECT / DIRECTHL payload) of >= 128 bytes lying wholly in guest RAM (an in-place chain's
RAM segment) is queued to GSStage as (pointer, size) and read in place by the stage, in order with the copied packets;
the flush / wake / queue accounting counts it as the copy did. Only `gs/gs_stage.cpp`, `gs_stage.h` and one argument in
`ps2_runtime.cpp`: **no PGO TU, no gs_mesh.h, `vu/ps2_vu1_pkt.inl` untouched** (so it does not stale the profile). Exact
under GOW_CHAIN_INPLACE's own assumption (the game does not rewrite a chain's RAM blocks before they are read), extended
from the worker's read to the stage's; not exact by construction, so =2 (copy processed, bytes in place compared right
before the stage processes it, `[gs-out-ref] .. bad`) must show 0 on the routes before =1 is used. Only `-fsyntax-only`
(aarch64, both TUs clean); not built, not run. ESTIMATED worker -0.3 .. -0.5 ms/f at 1020 (PATH2 pushes ~25-31 % of the
memmove), below the row's -0.6 .. -0.9, which included copies that cannot go by reference (kick output, KeyTab::rehome).
Design, exactness argument, check mode, test plan: port/cpu2/README.md "OREF" (ext b749749).
**PC exactness gate of gow2-cpu2, all four flags PASS (agent cpu2-chk, 2026-12-25; PC exe of ext 1d6b2d0 = b749749 + a PC-only window change, GS worker on):** check modes on the fight route: `GOW_GS_DRAWCACHE=2` bad 0 / bad_lookup 0; `GOW_W1_SETUP=2` bad 0 (14.8 M checks) + SETCHK bad 0; `GOW_W1_SETUP=3` + VCHK 0 bad vertices of 13.4 M; `GOW_VIF_PLAN=2` bad 0 (45 M spans), plan off under `GOW_VU1_LAZY`; `GOW_GSOUT_REF=2` bad 0 (466 k packets by reference). The four =2 together on 13 more routes (levels RHOD10, ISLE20, BOG80, PEGA50, PAL17, SPIR40, ATLAS230, ZEUS10; fights Colossus of Rhodes, Kraken, Theseus, Zeus / Blade of Olympus; movie COLOSSUSEYE): every counter bad 0 (OREF 3.21 M packets compared). Tees: each flag =1 alone and all four together, with and without RAWCPU, plus the flags-off control: shots 121 nonzero 0 each. **OREF survives, verified only on those routes** (its guest-RAM assumption is not exact by construction). VIF-a's span plans hit only 12-29 % of spans: its gain will likely be at the low end. Tables: port/cpu2/README.md "PC gate". The GEN session may run with all four =1.
**Console A/B of update_cpu2 (agent sw-cpu2ab, 2026-12-25; docs/performance.md "cpu2 A/B 2026-12-25"):** fight at 1785,
4 pairs each. **All four flags on vs off: FAIL** on the worker: +0.96 ms/f per 1000 VU runs (raw +0.34), and the cost
per run is +2-4 % in the deterministic stretches too. GameThread -0.29, GS thread and GPU at parity, fps +0.3. As built,
the items cost the worker more than they save. VIF-a's low hit rate is the first suspect; the flags were not run one at
a time. **update_cpu2 flags off vs update_irxfix: PASS** (parity): the new PGO profile is neutral. The 1020 part is
deferred until after the fair; Rhodes at 1785 is still open.
**Restart 2026-12-26 (agent perf-cpu2s, port/cpu2/README.md "Restart 2026-12-26"):** VIF_PLAN dropped (its 1024-slot table thrashes: ~4500 spans per frame, 4 steps recorded per step replayed); console A/B of W1 + OREF + DRAWCACHE together vs flags off (group g17, decision rule fixed before the runs), then split or close; the worst scene (SPIR37 / SPIR38 crowd fights, worker 19.5-21.3 ms/f at 2200-2440 VU runs/f, 43 fps) gets its own package update_cpu2w (prepared, not built).
