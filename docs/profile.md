# GoW II Switch profile (handheld, console default update_hw4b)

Agent gow2-prof1, 2026-11-13. Profiling only: no optimization code was changed. Session 1 on update_hw4b, session 2
(GPU at default clocks, KTIME, copy / allocation callers) on update_nat19b (gow2-switch 51cbd17, symbols
`port/prof1/syms_nat19b.txt.gz`, ELF WSL `/root/prof1_nat19b.elf`); fight fps of the two builds is in the same range. Purpose: the input for the
optimization phase (per-thread picture, critical path, EE hot list, VU1 / GPU / audio cost, ranked candidates).

## Method
- **Build**: the installed console default update_hw4b (gow2-switch 801a049, main md5 31d7ceb5...), unchanged. All
  instrumentation used is already in that build and switched by env.txt only, so no profiling build was needed:
  `GOW_PERF_DIAG=1` (per-5 s thread-time lines), `GOW_PC_SAMPLE=1000` + `GOW_PC_SAMPLE_THREADS` (wall-time PC sampler,
  up to 4 named threads, `ps2_switch_runtime.cpp`), `GOW_DK_GPU_TIME=1` (GPU timestamps per kind of work, `gs_dk.cpp`),
  `GOW_GSW_FINE=1`, `GOW_VU1PKT_STATS=1 GOW_VU1PKT_KTIME=1` (per-kernel VU1 time). ELF kept as WSL
  `/root/prof1_hw4b.elf` (not matched by prune_elf.sh), symbols `port/prof1/syms_hw4b.txt.gz` (nm -C -n).
- **Scenario** (`port/prof1/prof.sh`, the console_hw.sh "Pb" pad script): test user, New Game with the Skip
  Cutscenes pnach, guest pad script; **gameplay** = log t 35-60 s (the Rhodes deck, walking + combat tutorial
  prompts, before the debug save); debug save into a test card copy at 60 s; **fight** = t 105-330 s (~140 s of
  X / Y / square attacks against the tutorial soldiers). One run per env set; fps = `[gs-hw-present] full` / 5 s.
- **Clocks**: "default" = no GOW_*_MHZ: CPU 1785 MHz (the runtime always sets it), EMC 1331 MHz, GPU 307 MHz.
  "max" = `GOW_EMC_MHZ=max GOW_GPU_MHZ=max`: EMC 1600, GPU 460.8, CPU 1785 (same).
- **Times are wall time per frame** (ms/f = window ms / frames). The sampler stops each sampled thread ~10 us per
  sample (fps -1..-3 %), so fps comes from runs without it.

Rerun (from the GoW1 repo root, console lock + coordinator first):

    bash "<G2>/port/prof1/prof.sh" <out dir> "b1:d:" \
      "s1:d:GOW_PC_SAMPLE=1000;GOW_PC_SAMPLE_THREADS=GameThread,GSWorker,GSStage,GSThread" \
      "g1:d:GOW_DK_GPU_TIME=1;GOW_GSW_FINE=1" "t1:d:GOW_VU1PKT_STATS=1;GOW_VU1PKT_KTIME=1" "b2:m:"
    python -I tools/switch/profsum.py <run>/log.txt.gz                      # per-thread ms/f, GPU, KTIME by phase
    python -I tools/switch/eeprof.py <run>/pcs_GameThread.txt.gz port/prof1/syms_hw4b.txt.gz 105000 330000 --frames <N> --top 50 --csv ee.csv
    wsl python3 tools/switch/eeinline.py <run>/pcs_GameThread.txt.gz /root/prof1_hw4b.elf 105000 330000 50   # inlined helpers

`<name>:<d|m>:<env;env>` = run name, clocks, extra env lines. The script never installs anything: it checks that the
installed main is the CURRENT_DEFAULT, and on exit re-puts the default (md5 read-back) and deletes env.txt, the
pnach, the test card and its stores and the pcs files. Logs: `port/prof1/con1/` (not in git).

PC (oracle only): `tools/prof/linesamp.cpp` samples one named thread (GSWorker with `PS2X_GS_WORKER=1`) by file:line
with inline frames; usage and the A/B scripts in [native-render.md](native-render.md) section 29.
Leaf callers: on the console `GOW_PC_SAMPLE_LR=<lo>-<hi>[,...]` (up to 4 ELF offset ranges, e.g. memmove, memset,
`__aarch64_read_tp`) records the link register of samples in those ranges as `c 7f <lr> <ra>` lines (gpu-sh5: memmove's
callers in [gpu-mesh.md](gpu-mesh.md) section 16); linesamp also keeps the qword at RSP per sample (`<out>.ret`) and
lists the callers of `LINESAMP_LEAF` functions, but on PC memcpy lives in vcruntime (not symbolised) and MSVC inlines
most copies, so the console form is the one that answers.

## 1. Threads per frame (fight, default clocks, run b1: 36.8 fps, frame 27.2 ms)
| thread (core) | does | busy ms/f | wait / idle ms/f | notes |
|---|---|---|---|---|
| **GSWorker (2)** | VIF1 unpack + native VU1 packet path, hands GS packets to the stage | **26.1 (96 %)** = VU1 21.5 + VIF 4.6 | 1.1 | **critical path**; 2086 VU1 runs / frame, 12.5 us per run |
| GameThread (1) | recompiled EE + inline IOP (989snd, SMPD, sound engine) | 21.1 (78 %) = EE 17.3 + IOP 3.8 | 6.0 (guest_wait: sleeps to the next scheduler deadline) | second; would limit at ~47 fps |
| GSThread (0) | deko3d backend: vertex conversion, draws, CLUT / texture records, present | 19.5 (72 %) | 7.6 | third; limits at ~51 fps |
| GSStage (3) | GS frontend (GIF packets -> draw batches) | ~14.6 work (`gs_ms`) | the rest polls (100 us spin, by design) | sampler: 7 ms/f of the loop's own spin |
| GPU | deko3d command lists | 10.2 ms/f at 460 MHz (k2, 41 %) | | at the default 307 MHz: 15.2 ms/f in fights (50 %, session 2) |

Gameplay (t 35-60 s, b1, 46.6 fps, frame 21.4 ms): GSWorker 18.2 ms/f (85 %), GameThread 16.6 (EE 14.1 + IOP 2.5,
77 %), GSThread 13.9 (65 %), GSStage 11.3. All three CPU threads are within ~25 % of each other; the worker leads.

**Clocks**: max EMC + GPU clocks did **not** raise fps (fight b2 35.7 vs b1 36.8 fps; gameplay 47.8 vs 46.6; the
difference is scene noise: runs per frame 2052 vs 2086, worker us per run 13.1 vs 12.5). The game is CPU-bound on
the worker core; memory bandwidth and GPU clock are not the limit today.

**What 50 fps (20 ms/f) needs in fights**: GSWorker 26 -> < 19 ms (-27 %), GameThread 21 -> < 19 (-10 %),
GSThread 19.5 -> < 19 (-5 %), and the GPU at the default 307 MHz below 20 ms (~15 now, OK). The worker must move
first: nothing else changes fight fps until it does (as every earlier EE / IOP change showed: docs/switch.md "EE time
in fights", "IOP thread on core 3").

## 2. EE thread (GameThread) in fights (run s1, sampler 1000 Hz, 211 621 samples, 8235 frames, 27.3 ms/f)
| group | ms/f | share |
|---|---|---|
| **recompiled EE code (sub_*), incl. what is inlined into it** | **11.5** | 42 % |
| waiting (svc: condvar in processDueDeadlines = guest_wait 5.2; malloc / free lock 1.0) | 6.7 | 24 % |
| inline IOP (SoundEngine::step 0.41, Engine::r8 0.33, runInline, audioGrant, imports) | 2.0 | 7 % |
| dispatch / scheduler (dispatchGuestBranch 1.14, EeScheduler) | 1.6 | 6 % |
| memmove (VIF1 chain copy) | 1.6 | 6 % |
| malloc / free / unordered_map (newlib allocator, std containers) | 1.2 | 4 % |
| VIF / DMA chain (appendGuestBytes 0.58, sendDmaChain 0.32) | 0.9 | 3 % |
| other runtime (steady_clock::now 0.15, overrides, misc) | 0.9 | 3 % |
| locks (mutexLock / mutexUnlock without a wait) | 0.8 | 3 % |
| EE syscalls / kernel HLE | 0.16 | 0.6 % |

**Game code is flat**: the hottest function is 0.65 ms/f (5.7 % of EE code), the top 10 = 2.6 ms/f, the top 50 =
5.9 ms/f (52 % of EE code, 22 % of the thread). Full list with ms/f: `port/prof1/con1/s1/GameThread_fight.csv`.

Inside the hot functions (`eeinline.py`, top 50, innermost inline frame): 30 % of their samples are on the runtime's
guest memory access (`ps2_runtime_macros.h:482` Ps2FastRead32's load alone 12 %, :472 4 %; i.e. guest-RAM loads,
cache misses rather than wrapper overhead), 12 % NEON 128-bit register / MMI operations (arm_neon.h), 2.3 % sse2neon
(VU0 macro / MMI), 2.6 % the EE checkpoint clock (`advanceQuiet`), 1.9 % atomics; the generated bodies themselves
~50 %. A hand rewrite gains mostly by keeping guest values in host registers / native structs (fewer guest loads and
stores, no 128-bit GPR merges), not by removing call overhead.

### EE top 50 (fight; self time, % of the whole thread / ms per frame; size from port/functions.csv)
| # | function | % thread | ms/f | size (B) | note |
|---|---|---|---|---|---|
| 1 | sub_00170DB8 | 2.39 | 0.653 | 9560 | 25 % NEON, 23 % memory macros |
| 2 | sub_001759C0 | 1.33 | 0.362 | 2936 | 40 % memory macros |
| 3 | sub_00112380 | 1.10 | 0.301 | 17616 | |
| 4 | sub_0027CB48 | 0.97 | 0.266 | 184 | small leaf, called very often |
| 5 | sub_00143F28 | 0.90 | 0.247 | 624 | 20 % sse2neon (VU0 macro) |
| 6 | sub_001034C8 | 0.68 | 0.186 | 1184 | |
| 7 | sub_00166D50 | 0.68 | 0.185 | 760 | |
| 8 | sub_00173B28 | 0.65 | 0.178 | 1928 | |
| 9 | sub_0027CC00 | 0.57 | 0.156 | 208 | 55 % memory macros |
| 10 | sub_00179E08 | 0.55 | 0.151 | 1184 | |
| 11 | sub_00179C50 | 0.53 | 0.146 | 440 | |
| 12 | sub_0018ADD0 | 0.52 | 0.143 | 88 | **a spin**: polls the GS FINISH flag 0x2D8104 (61 % checkpoint clock, 30 % atomics) |
| 13 | sub_00228F90 | 0.48 | 0.132 | 11040 | |
| 14 | sub_00140FF8 | 0.44 | 0.119 | 552 | 77 % memory macros |
| 15 | sub_00165960 | 0.43 | 0.118 | 1856 | |
| 16 | sub_00118070 | 0.42 | 0.116 | 1520 | |
| 17 | sub_001549A0 | 0.42 | 0.115 | 1872 | |
| 18 | sub_0027D6B0 | 0.40 | 0.109 | 216 | |
| 19 | sub_00145458 | 0.40 | 0.108 | 600 | |
| 20 | sub_00146818 | 0.39 | 0.106 | 2448 | |
| 21-30 | sub_00135E48, sub_00104580, sub_0024AE28, sub_0016A578, sub_0010D2E8, sub_001660A0, sub_00103C30, sub_00183330, sub_00167960, sub_0016B1D8 | 0.36-0.26 | 0.097-0.071 | | |
| 31-40 | sub_00144E48, sub_0015F178, sub_00147708, sub_0018B010, sub_0013C010, sub_0016C3E8, sub_0027D788, sub_001810F8, sub_00247BD8, sub_0011F608 | 0.26-0.22 | 0.071-0.060 | | |
| 41-50 | sub_0015B138, sub_0024CB78, sub_001543E0, sub_00181190, sub_00160088, sub_0013C408, sub_0013BEF8, sub_00144858, sub_0027EFD0, sub_00174BF0 | 0.22-0.18 | 0.060-0.049 | | |

Gameplay (t 35-60 s) has the same leaders plus sub_00192D20 (0.24 ms/f), sub_002A7990 (0.20) and sub_00190A08 (0.12);
EE code 7.7 ms/f there (`port/prof1/con1/s1/GameThread_game.txt`).

## 3. VU1 / GSWorker (run s1 sampler, fight, ms/f)
Skin typed tag 2.18, cull strip 1.72, d3::verticesColDiv 1.70, tset::tagT 1.52, Lit typed tag 1.35, tpart::run 1.30,
memmove 1.28, processVIF1Data 1.08, tset::pathA 0.88, d3::vertices 0.84, Ad23T tag 0.63, tset::pro 0.57, unpackFastT
<1,1> 0.56 / <3,2> 0.55 / <3,1> 0.44 / <2,2> 0.34, tclip::strip 0.47, Skin28 0.46, windTag 0.42 + 0.41,
vu1pktGameRun 0.37, OnA<Skin>::setup 0.31, verticesUnlitAb 0.26; waiting 1.5 (condvar in gsWorkerLoop).
Groups: VU1 packet path 22.2 ms/f, memmove 1.35, VIF 1.12, wait 1.5.

**KTIME no longer covers the main path** (session 2, update_nat19b, `GOW_VU1PKT_STATS=1 GOW_VU1PKT_KTIME=1`): 99.2 % of runs
are typed run-a runs (8 779 709 of 8 848 323), which do not go through `checked()`, the only place KTIME times; the
line names only unlit11 (72 calls / frame x 4.8 us) and o2250 (35 x 4.9 us), 0.5 ms/f. The sampler list above is
therefore the per-kernel profile; per-call ns needs KTIME timers moved into the run-a loops (an instrumentation change
for the optimization phase). Older per-call numbers: vu1.md "Console cost per kernel".

## 4. GPU
| | clocks | gameplay | fight |
|---|---|---|---|
| GPU busy (k2) | max (460.8 MHz) | 9.3 ms/f (44 %) | 10.2 ms/f (41 %): draw 7.4, shuffle 1.9, scale 0.3, present 0.3 |
| GPU busy (k1 / g1) | default (307 MHz) | 13.6 ms/f (63 %) | **15.2 ms/f (50 %)** (g1, update_nat19b, 32.8 fps with GSW_FINE + GPU timestamps): draw 11.1, shuffle 2.9, scale 0.5, present 0.4 |
The GPU is never the limit now. At 50 fps (20 ms) it has room; at 60 fps (16.7 ms) 15.2 ms at 307 MHz is the edge,
so 60 fps fights would need the GPU at 384-460 MHz or less GPU work (draw is ~73 % of it).

## 5. IOP / audio
IOP runs inline on GameThread: `iop_ms` 3.8 ms/f in fights (14 % of core 1), 2.5 in gameplay; in the sampler 2.0 ms/f
is IOP code proper (SoundEngine::step, the IOP engine's r8, runInline, audioGrant), the rest is the native IRX chunks'
share of dispatch / memory. The SDL audio callback thread is unnamed (not sampled); `[audio-stats]` missing=0 in all
windows. The GoW II IopRun thread exists but idles (`GOW_IOP_THREAD=0`).
Since update_iopn34a / 35b (gow2-iopn34 / 35, [iop-native.md](iop-native.md) "The IOP's cost on the EE thread",
"Mixer lanes"): the EE thread no longer mixes or waits for the mixer; IOP per 5 s in fights `[IOP:native]` total ~160 ms
(was ~430), `iop_ms` 218-234 (was ~590). The SoundMix worker (core 0, default priority, behind GSThread) mixes all
samples: 281-381 ms wall per 5 s in fights.

## 6. Optimization candidates, ranked (fight, default clocks)
Gains are per frame on the named thread; fps only moves when the critical thread (GSWorker) moves.
| # | candidate | thread | estimated gain | basis |
|---|---|---|---|---|
| 1 | VU1 kernels: Skin / Lit / Skin28 typed tags, cull strip, verticesColDiv / vertices, tset (tagT / pathA / pro), tpart::run - NEON / data-layout rewrites of the top 10 | GSWorker | 3-5 ms (of 15.4 in these) | section 3; worker must reach < 19 ms for 50 fps |
| 2 | VIF1 path on the worker: memmove 1.3 + processVIF1Data 1.1 + unpackFastT 1.9 (by-reference unpack into the kernels) | GSWorker | 1.5-2.5 ms | section 3 |
| 3 | split the worker: a second VU1 core (runs depend on earlier runs' VU memory, vu1.md "Two VU1 workers") or VU1 vertex work on the GPU (history/gpu-vu1.md Step 1: up to ~8.8 ms/f) | GSWorker | 5-9 ms | earlier measurements |
| 4 | **EE hand rewrites, top 10 functions** (sub_00170DB8, 001759C0, 00112380, 0027CB48, 00143F28, 001034C8, 00166D50, 00173B28, 0027CC00, 00179E08) at ~2x | GameThread | ~1.3 ms (top 50 at 2x: ~3 ms) | section 2 |
| 5 | newlib malloc / free: one global lock shared by GameThread and GSThread (ArbitrateLock waits 1.0 ms/f on each) + allocator code 1.2 (EE) / 0.6 (GS); per-thread pools / no allocation in per-packet paths | GameThread, GSThread | ~1.5 + ~1 ms | svc callers `rmutexLock <- _malloc_r / _free_r / _memalign_r` |
| 6 | VIF1 chain copy on the EE (memmove 1.6 + appendGuestBytes 0.6 + sendDmaChain 0.3): by-reference chains | GameThread | 1.5-2 ms | section 2 |
| 7 | GSStage spins ~7 ms/f on core 3 (`GOW_GS_STAGE_SPIN_US=100`): with a shorter spin the IOP thread could live on core 3 (`GOW_IOP_THREAD=1 GOW_CORE_IopRun=3` lost on lead waits because core 3 was busy) | GameThread | up to ~2.4 ms (IOP off core 1) | switch.md "IOP thread on core 3" |
| 8 | dispatchGuestBranch + scheduler (1.6 ms): direct calls for known targets, smaller dispatch history | GameThread | ~0.8 ms | section 2 |
| 9 | GSThread vertex path: submitKicks 3.5, addVertexC 2.3, memmove 2.3, draw 1.9 | GSThread | 2-3 ms | needed before ~51 fps |
| 10 | sub_0018ADD0 FINISH-flag spin: countdown skip like gow2VidWaitDmaComplete (ee2) | GameThread | 0.14 ms (moves to sleep) | section 2 |
| - | raising EMC / GPU clocks | - | none now | b2 vs b1 |

Status (gow2-nat25, vu1.md "Optimization 2"): #2 done as the VIF walker + CL > WL = 1 unpack + direct MSCAL (console VIF 2.40 -> 1.74 us per run); #3 a second worker / split not viable (same section); #6 deferred until GameThread limits.

## 7. Who copies and who allocates (session 2, update_nat19b, run l1: 38.4 fps)
Sampler with `GOW_PC_SAMPLE_LR=5d02dc0-5d03000` (memmove = memcpy in this build: samples there record the link register
and the next return address) and `GOW_PC_SAMPLE_SKIP=2` (system-call samples record the 3rd / 4th caller, past libc).
Shares are of all samples of the thread (1 % = ~0.26 ms/f); files `port/prof1/con2/l1/*_fight.txt` (not in git).
| thread | memmove callers | lock waits (svc ArbitrateLock) |
|---|---|---|
| GameThread | **5.6 %: appendGuestBytes <- sendDmaChain** (the VIF1 chain copy, ~1.45 ms/f: all of the EE's memmove) | operator new -> _malloc_r / _memalign_r ~1.3 %; a mutex-guarded std::unordered_map 0.9 %; EeScheduler::accountCycles 0.5 % |
| GSThread | GSHwBackend::Impl::draw (vertex data) 3.4 %, GSTextureStore::UploadAligned <- BeginTransfer 1.4 % | operator new in GSTextureStore::completeRecord 1.7 %, _malloc_r 1.4 % |
| GSWorker | ps2_gs_stage::push <- GifArbiter::submitAndDrain 1.4 %, std::vector appends in vu1pkt::runUnlit<N> ~1.6 % | vu1pktGameRun 0.35 % |
| GSStage | std::vector appends in GSThreadedBackend::SubmitKicks 2.9 % / Enqueue 1.7 % | - |
So candidate 6 (by-reference VIF1 chains) removes the EE's whole memmove; candidate 5 is C++ `new` in the GS texture
store and the EE runtime (pools / reuse), plus the shared unordered_map and accountCycles mutexes on the EE.

## 8. Re-profile on update_nat25d (agent gow2-nat26, 2026-11-13)
Default clocks (CPU 1785, EMC 1331, GPU 307 MHz), the installed default, env.txt switches only (`port/nat26/prof.sh` = prof1's
session with the card copy `port/hw/con1/hw_test.mcd`; `port/nat26/runprof.sh` redacts the output). Runs b1 (plain), s1
(sampler 1000 Hz on GameThread / GSWorker / GSStage / GSThread), g1 (GPU timestamps + GSW_FINE). Logs `port/nat26/p1/` (not
in git), symbols `port/nat26/syms_nat25d.txt.gz`, ELF WSL `/root/prof26_nat25d.elf`.

**Content-normalised numbers** (profsum.py now prints them): every thread's busy time divided by the VU1 runs of the same
windows (`per VU1 run (us)`). The fight's content varies (1900-2200 runs per frame), so builds compare by these (and by
gpvu.sh's gameplay segment), not by fight fps.

| thread (core) | fight b1: 38.9 fps, frame 25.7 ms, 2006 runs/f | per run | gameplay b1: 48.7 fps, frame 20.5 ms, 1516 runs/f |
|---|---|---|---|
| **GSWorker (2)** | **24.5 ms/f (95 %)** = vu 21.2 + vif 3.3; idle 1.3 | 12.19 us (vu 10.56, vif 1.63) | 17.0 (83 %), idle 3.6 |
| GameThread (1) | 21.2 (83 %) = ee 17.4 + iop 3.8; guest_wait 4.5 | 10.56 | 16.5 (80 %), guest_wait 4.0 |
| GSThread (0) | 18.7 (73 %) | 9.32 | 13.9 (68 %) |
| GSStage (3) | queue 2.5; sampler: processGIFPacket 8.7, vertexKick 1.3, memmove 1.3, its poll loop 5.4 | 1.25 | 1.7 |
| GPU | 15.1 ms/f (g1, 62 %): draw 11.4, shuffle 3.0 | | 13.9 (67 %) |

**The limiter in fights is still GSWorker** (95 % busy; nothing else is above 84 %). nat24 / nat25 took ~5-8 % off the worker
per run, which is within the fight's content spread (that is why fight fps "did not move"). 50 fps (20 ms) needs the worker
at <= ~9.7 us per run (-20 %); GameThread (21.2 ms) is next and limits at ~47 fps. **Gameplay** has no saturated thread
(worker 83 %, GameThread 80 % + 4 ms guest_wait): there the frame is a dependency chain (the EE waits for the worker's DMA /
the next deadline), not one thread's throughput.

GSWorker in fights (s1, ms/f): kernels Skin tagT 2.24, cull strip 1.69, Lit tagT 1.34, tpart::run 1.25, verticesColDiv
1.16, d3::vertices 0.88, wind 0.89, Ad23T 0.69, tclip::strip 0.35, Skin28 0.34, verticesUnlitAb 0.25; **set-up** tset::tagT
1.52, pathA 0.90, pro 0.53, proA 0.13, OnA<K>::setup 0.42 (~3.5); glue vu1pktGameRun 0.45, runUnlit<K> ~0.7, runKind 0.22;
VIF walk 0.54, unpackFastT ~1.5, unpackInto 0.25, processVIF1Data 0.21; memmove 1.39; condvar wait 1.37. Inside
tset::tagT (`port/nat26/symlines.py`, source lines of the samples): the three set-up groups `scaleRows4V` (lines of the
scaled rows, ~30 %), `lightRows3V` (~27 %) and `secondMatrixV` (~15 %) take ~70 % (NEON and / compare / max of the fast
forms' tracking); the same groups are ~45 % of pathA. A memo of them was exact but slower on the A57 (vu1.md
"Optimization 3").

GameThread in fights (s1): EE code 11.75 ms/f, waits 4.6 (condvar 3.7, mutex 0.8), IOP 1.9, memmove 1.6 (VIF1 chain copy),
dispatch 1.5, malloc / free 1.0, VIF / DMA chain 0.9. GSThread: submitKicks 3.3, addVertexC 2.4, memmove 2.4, draw 2.1,
BeginTransfer 0.6, CLUT 1.4 (LoadClut x2 + ClutHash), steady_clock::now 0.37; waits 7.0.
Tools: `port/nat26/symlines.py` / `sl.sh` (one function's samples by source line, addr2line -i), `tools/switch/profsum.py`
per-run line.

## 9. Re-profile on update_nat27c (agent gow2-nat28, 2026-11-13)
Same session as section 8 (`port/nat28/prof.sh` / `runprof.sh`, default clocks, handheld, installed default, card copy);
logs `port/nat28/p1/` (b1 plain, s1 sampler on GameThread / GSWorker / GSStage / GSThread; not in git), symbols
`port/nat28/syms_nat27c.txt.gz`, ELF WSL `/root/elf_update_nat27c.elf`.

| thread (core) | fight b1: 42.6 fps, frame 23.45 ms, 1932 runs/f | per run | gameplay b1: 48.2 fps, frame 20.75 ms, 1555 runs/f |
|---|---|---|---|
| **GSWorker (2)** | **21.9 ms/f (94 %)** = vu 18.6 + vif 3.3; idle 1.55 | 11.36 us (vu 9.65, vif 1.71) | 16.5 (80 %), idle 4.2 |
| **GameThread (1)** | **21.0 (90 %)** = ee 17.5 + iop 3.5; guest_wait 2.4 | 10.89 | 17.2 (83 %), guest_wait 3.6 |
| GSThread (0) | 18.0 (77 %) | 9.34 | 14.6 (70 %) |
| GSStage (3) | queue 2.4 | 1.23 | 1.8 |

s1 (sampler on, 39.9 fps, 2087 runs/f), ms/f: **GSWorker** kernels Skin tagT 2.14, clipTagsT 1.65, Lit tagT 1.36, tpart::run
1.28, tset::tagT 1.17, verticesColDiv 0.86, pathA 0.85, d3::vertices 0.70, Ad23T 0.60, pro 0.60, wind 1.01; walk / run glue
vu1pktGameWalk 0.54, vu1pktGameRun 0.52; unpackFastT ~1.6; **memmove 1.53**; condvar wait 1.45 (the worker waits for the EE
even in fights). **GameThread** EE code 12.3, IOP 1.9, memmove 1.64 + appendGuestBytes 0.63 + sendDmaChain 0.35 (the VIF1
chain copy), dispatchGuestBranch 1.11, malloc / free 0.96 + lock waits 0.82 (`rmutexLock <- _free_r / _malloc_r /
_memalign_r`), mutexLock / Unlock 0.55, condvar (processDueDeadlines) 2.9. **GSThread** submitKicks 3.72 + addVertexC 2.71
(vertex conversion), memmove 2.77, draw 2.34, BeginTransfer 0.61, CLUT ~1.4, lock waits 0.78. GSStage processGIFPacket
9.8, its poll loop 4.0, wait 3.9.
So in fights the worker and GameThread are both at the limit (a 50 fps frame needs both near 18-19 ms busy), GSThread next.

**Who copies / allocates / locks** (session p2: `GOW_PC_SAMPLE_LR` = memmove, malloc..free, mutexLock..Unlock ranges in turn,
`GOW_PC_SAMPLE_SKIP=3`; ms/f in the fight): GameThread memmove = `appendGuestBytes <- sendDmaChain` 1.55 (all of it);
GSWorker memmove = the XGKICK copy into the stage buffer (`_M_range_insert` from runUnlit<N>, ~0.6) + `ps2_gs_stage::push <-
GifArbiter::submitAndDrain` 0.4 (DIRECT / non-direct PATH1); GSThread memmove = draw's vertex upload 1.1-1.4, UploadAligned
0.39. In this newlib `malloc` is a tail call to `_memalign_r` (the "_memalign_r" samples are plain mallocs). Lock waits
(ArbitrateLock, callers 4-5): GameThread the IOP's per-call `std::unordered_map<uint32_t, uint8_t>` (iopSnd989Tick /
Setters / SmpdStreamParams, ~0.25 + its own malloc / hash time), EeScheduler::processPendingEvents' `std::deque` (built per
call: libstdc++ allocates a map and a node at construction); GSThread GSTextureStore newRecord (from BeginTransfer) 0.43 and
completeRecord 0.43. Fixed in gow2-nat28 (status.md): the deque only when events are queued, the store's scratch lists and
kept buffers (best fit, 16 MB cap), sendDmaChain's per-tag calls inline for physical RAM. Console A/B (update_nat28a vs
update_iopn28, two alternated pairs): GameThread 10.09 -> 8.87 and 10.26 -> 9.21 us per run (-10..12 %), GSThread 8.94 ->
8.30, 9.15 -> 8.41 (-7..8 %), worker unchanged; the fights are now GSWorker-bound alone (95-96 %, GameThread 76-80 %).
Left on GameThread: the chain copy itself (1.55: needs by-reference chains, i.e. DMA completion tied to the worker), dispatch
1.1 (needs direct calls in the generated code: a full rebuild), the IOP maps (gow2-iop's files).
Not the default yet: with these changes the intro movie's audio buffer level dips lower (minimum ~960-2000 against
4000+, small gaps in 2 of 4 movie runs; status.md gow2-nat28), so update_nat28b was taken back as the default. Cause and fix (gow2-nat29): SD stream reads under the EE's IOP lock, now read ahead on a host thread (iop-native.md "Disc read-ahead"); the changes are in the default since update_nat29i.

## 10. Re-profile on update_nat29i, the worker's kernels on their instructions (agent gow2-nat30, 2026-11-14)
Same session as sections 8 / 9 (`port/nat30/prof.sh` / `runprof.sh`, default clocks, handheld, installed default, card
copy); run s1 (sampler on GameThread / GSWorker / GSStage / GSThread), logs `port/nat30/p1/` (not in git), symbols
`port/nat30/syms_nat29i.txt.gz`, ELF WSL `/root/elf_update_nat29i.elf`. Fight (t = 105-330 s) 43.5 fps, 1854 runs per
frame: GSWorker job 20.97 ms/f (91 %; vu 17.81 + vif 3.16; 11.31 us per run), GameThread 18.55 (81 %), GSThread 16.86.
GSWorker ms/f: Skin tagT 1.90, clipTagsT 1.61, memmove 1.35, condvar wait 1.34, tpart::run 1.20, tset::tagT 1.11, Lit
tagT 1.05, pathA 0.73, verticesColDiv 0.71, d3::vertices 0.56, Ad23T<true> 0.54, pro 0.51, walk 0.48, Skin28 0.41, run
0.41, tclip::strip 0.41, wind 0.77, unpackFastT ~1.4.
- **On the instructions** (`port/nat30/annot.py`: the samples per instruction of one function's disassembly): Skin's
  BoundOps loop was 133 instructions per vertex (the A57's reorder buffer holds 128) with ~22 reloads of spilled set-up
  rows; 8 % of the kernel's samples sat on the `fcmpe` behind Q's scalar FDIV, i.e. the loop ran one vertex's FMAC chain
  at a time. rcpv was 11.6 % of Skin, 17 % of Lit; Skin's prime pass (FastOps, one b() per tag) 11.6 %, its
  FastOpsF / FastOps tags (bounded() or facOk false) 11 %. The cull strip spent ~20 instructions per vertex on
  `macValRt(depth, 8) & 16` (the whole MAC value for one sign bit) and ~15 on nrm / clampv of values that are already
  normal. The particle program's age test did the same (fadd<8> + macVal for one bit). -> vu1.md "Optimization 5".
- `port/nat30/symlines.py`: OUTER=<file:line> (only the samples of one call site), MIDFILE / MIDMIN (the innermost frame
  in one file from a line on: a kernel's call sites instead of its helpers).

## 11. The buffered kernels in SoA form, per kernel (agent gow2-nat31, 2026-11-14)
Same session type (`port/nat31/console_hw.sh` phases 1b / 1x = one test binary with `GOW_VU1_SOA31` on / off, sampler
on GSWorker; `port/nat31/cmpprof.py`, gameplay segment, ns per VU1 run; logs port/nat31/a2, a3, not in git). tagT<Skin>
1013 / 960 (a2), 1070 / 982 and 1059 / 987 (a3); tagT<Lit> 446 / 508, 478 / 477, 466 / 482; tagT<Ad23<true>> 202 / 206,
220 / 205; everything else within +-5 %. On the instructions (`port/nat31/annot.py`, update_nat31c): Skin's full-group
SoA loop 39 % of its samples, the padded tail group 19 %, the set-up / prime part 18 % (95 FCMEQs: the FastOps prime's
tiny tests), the AoS paths for tags without bounded() ~10 %. Conclusion and details: vu1.md "Optimization 6".

## 12. The worker's time by kind of work and the structural levers (agent gow2-nat32, 2026-11-14)
Breakdown from the console sampler run of section 10 (`port/nat30/p1/s1`: fight t = 105-330 s, 43.5 fps, 1854 runs per
frame, `[gsw-split]` + GSWorker / GSStage samples; `tools/switch/eeprof.py`, `profsum.py`). The worker code of the
current default (update_iopn33b = gow2-switch 59304cf) is that build's + gow2-nat30's -2 % (cull strip lean pass, unpacks);
nothing structural changed since, so the shares hold. GSWorker job 20.97 ms/f (91 %), idle 2.04:

| work | ms/f | share of job | per run (us) |
|---|---|---|---|
| per-vertex kernels (Skin 1.90, clipTagsT 1.61, tpart 1.20, Lit 1.05, wind 0.77, ColDiv 0.71, d3::vertices 0.56, Ad23 0.65, Skin28 0.41, tclip 0.41, unlitAb / unlit11 / L66bf / outTag ~0.7) | ~10.0 | 48 % | 5.4 |
| per-run / per-tag set-up (tset::tagT 1.11, pathA 0.73, pro 0.51, proA / proChecked 0.18, OnA setup 0.18) | ~2.7 | 13 % | 1.5 |
| run glue (vu1pktGameRun 0.41, runKind 0.20, runUnlit<N> ~0.7, VtxView::bind 0.12) | ~1.4 | 7 % | 0.8 |
| VIF walk + UNPACKs (walk 0.48, unpackFastT ~1.4, unpackInto 0.21, processVIF1Data 0.20) | ~2.3 | 11 % | 1.2 |
| memmove: the kick copy into the stage buffer (~0.6), DIRECT / PATH1 pushes (~0.4), rest | 1.35 | 6 % | 0.7 |
| GS hand-off (flushStaged lock / notify) | ~0.2 | 1 % | 0.1 |
| other (guest memory helpers, containers, gs frontend glue) | ~0.6 | 3 % | 0.3 |
| (outside the job) condvar wait for the next EE job | 1.33 | | |

Core loads in the same fight (ms/f of a 22.97 ms frame): core 0 GSThread 16.86 (73 %); core 1 GameThread 18.55 (81 %) +
guest_wait 4.43; core 2 GSWorker 20.97 + idle 2.04; **core 3 GSStage ~12.5 of work** (processGIFPacket 8.0, vertexKick
1.2, memmove 1.2, the rest ~2), its poll loop 4.4 + steady_clock 0.6, condvar wait 3.5: ~35 % of core 3 is free (at
20 ms frames ~25 %).

**Structural levers, measured on the VIF recordings** (vif_f1 fight, vif_g1 / g2 gameplay, 6000 runs each;
`tools/vu1/pkt/partest.cpp`, `parsim.py`, details in [vu1.md](vu1.md) "Optimization 7"):
- *Memo of whole runs*: **0 hits** with byte-identical inputs (pc / TOP / ITOP + the run's input region and header
  buffer; also with only the batch's qwords + header, slot-independent). 15 % (fight) / 0 % / 32 % of the runs with
  > 256 B of packets do repeat an earlier run's packets, all of them one frame back (a still camera), but their inputs
  differ in header rows the batch does not use, in the header's bookkeeping words and in lanes the kernels do not
  read. An exact memo needs per-kind read sets (not built; upper bound ~ -8 % in the fight, gameplay more).
- *A second executor* (a helper on core 3 in GSStage's idle time): every run's footprint (its input region + header
  buffer; the scratch is per executor) is proven on 17 786 of 18 000 runs (poison outside it: same packets, no write
  outside). But 80 % of consecutive runs share the header buffer (one object, several batches) and read / write its
  bookkeeping words (0.x, 69, 79-85), and the input slots repeat every 3 runs, so at most ~2 runs can be in flight. Schedule
  simulation (P = 0.18 x a run for the VIF part, helper cost x 1.0-1.3): implementable (footprint) hazards **-3 .. -8 %**
  at core 3's ~35 % (-20 .. -24 % only with a whole free core and no cross-core cost); an oracle with exact per-word hazards -14 .. -18 %. Before the
  hand-off / latency costs. Not built.
- *VIF / unpack on another core*: the worker would read the expanded data across cores; the VIF pre-decoder measured
  that (vu1.md "Fight levers": VIF 2.0 -> 5.6 us per run). The cross-core reads cost about what the 1.2 us of VIF saves.
- *The kick copy*: the in-place outputs are carried (V3 UNPACKs keep their W lanes, the st-3 kinds read them), so the
  kernels must store them anyway; writing the packet straight to the stage buffer saves at most the copy's loads (<= 3 %).
- *Redundant work inside a run*: 8-15 % of the output vertex records repeat within the run, but from different inputs
  (another tag's matrix); not skippable without a compare per vertex.

**Choice: none.** No lever with >= 15 % of the worker exists in these directions on this core budget; the worker's time
is ~60 % per-vertex / per-tag kernel work spread over ten kernels at their instruction floor (sections 10 / 11), and the
cross-run parallelism is capped by the triple-buffered slots + shared header. No runtime change from gow2-nat32 (the
console default stays). What is left, in order of expected gain: (1) an exact frame-coherence memo with per-kind read
sets (fight upper bound ~15 % of the larger runs, gameplay ~30 %; needs a read-set proof per kind like the footprint
check and a two-frame store policy), (2) a GS frontend fast path for the packet path's own packet shapes (GSStage's
8 ms/f of processGIFPacket; frees core 3 for a helper, which then still pays the cross-core reads), (3) per-object
reuse of the set-up (pathA / tagT outputs under a header-buffer generation; <= 13 % of the worker, ~5 % expected).

## 13. tagT on its instructions, the set-up memo (agent gow2-nat33, 2026-11-15)
Sampler A/B on one binary (update_nat33c = gow2-switch 982d175 + gow2-nat33, `GOW_VU1_MEMO33` 0 / 1; port/nat33/a3,
not in git; GSWorker only), ns per VU run: fight `tset::tagT` 532 -> 472, gameplay 499 -> 444 (-11 %); GSWorker busy
10 884 / 10 888 (fight), 10 484 / 10 463 (gameplay): ~-0.5 % at best, within the spread. tagT is ~4.9 % of the worker's
busy time in fights (~1070 calls per frame, ~0.5 per run, ~900 ns per call). On its instructions (annot.py, fight,
memo off): 43 % stores (stack spills of the inlined set-up groups, a 768-byte frame, and the SetA outputs), 11 % the
bound tests' umaxv, FP products 2 %, the two hottest instructions after ERLENG's square root / divide (5 % each). The
memo (72 % hits) removes the products and the sqrt / divide on hits but adds cold loads of its entries. Next lever
there: tagT with fewer spills (the outputs by group in registers), not reuse. Details: vu1.md "Optimization 8".
Also measured (gpvu gameplay VU per run, port/nat33/a2): the run memo (`GOW_VU1_MEMO33` 3 vs 1) +10 %: its stores (a
16 KB copy + word-wise poison / diff per second sighting) outnumber its hits.

## 14. Re-profile on update_iopn35b, after the mixer lanes (agent gow2-nat34, 2026-11-15)
Same session type as sections 8-10 (`port/nat34/prof.sh` / `runprof.sh` = nat33's, console tools through
port/hw/redact_run.py; default clocks, handheld, the installed default, card copy); runs b1 (plain) and s1 (sampler on
GameThread / GSWorker / GSStage / GSThread), logs `port/nat34/p1/` (not in git), symbols
`port/nat34/syms_update_iopn35b.txt.gz` (`mksyms.sh`, now `nm -C --defined-only -n`: eeprof.py needs the sorted, defined
list), per-symbol tables `port/nat34/symprof.py`, guard loads `port/nat34/ldar.sh`.

| thread (core) | fight b1: 39.5 fps, 25.33 ms, 2033 runs/f | fight s1 (sampler): 42.5 fps, 23.52 ms, 2031 runs/f | gameplay b1: 50.2 fps |
|---|---|---|---|
| **GSWorker (2)** | **24.28 ms/f (96 %)**, 11.94 us/run (vu 10.39, vif 1.56), idle 1.10 | 21.82 (93 %), 10.75 us/run, idle 1.73 | 15.72 (79 %) |
| GameThread (1) | 16.72 (66 %) = ee 15.60 + iop 1.12; guest_wait 8.62 | 17.03 (72 %); guest_wait 6.50 | 13.92 (70 %) |
| GSThread (0) | 17.22 (68 %) | 19.01 (81 %) | 13.04 (65 %) |
| GSStage (3) | (no sampler) | ~15 ms/f work: processGIFPacket 9.59, vertexKick 1.28, memmove 1.43; poll loop 3.74, condvar 3.10 | |

**The fights are GSWorker-bound alone** (96 % in b1; the same build's fight per run varies 10.75-11.94 us with the
content). iopn35's mixer lanes took the IOP off the frame: GameThread's IOP time 1.12 ms/f (section 9: 3.5), its
guest_wait 6.5-8.6 ms/f is the VBlank pacing wait in `EeScheduler::processDueDeadlines` (svc 0x1c from there: 5.92 ms/f
in s1), i.e. GameThread has ~30 % spare in fights; IOP per 5 s in fights: `[IOP:native]` total 158-164 ms, SoundMix
worker 172-280 ms, mixer waits 0. GSThread is next (17-19 ms/f), GSStage has ~30 % of core 3 free. In s1 the worker also
waited for a full GS stage (`[gs-stage] full_ms` 62 ms per 5 s, none in b1: the sampler's own cost on core 3).

GSWorker (s1, fight, ms/f): tagT<Skin> 2.09, memmove 1.49, tagT<Lit> 1.35, clipTagsT 1.23, tpart::run 1.22, tset::tagT
1.19, verticesColDiv 0.87, pathA 0.86, d3::vertices 0.73, Ad23T 0.60, walk 0.58, pro 0.57, vu1pktGameRun 0.52, windTag
1.02 (both), unpackFastT ~1.4, condvar 1.27. **Guarded statics on the run path**: 2.0 % of the worker's samples sit on
LDAR (the acquire load of a function-local static's guard: vu1pktGameRun's typedOn / statsOn / n30, tagCheckedA /
proChecked / pathAChecked's tvOn / kcheckOn, carryPoisonOn, tv2Mask, game(), the stage's stage()), and the out-of-line
accessors themselves (tvOn, tv2Mask, svStatsOn, stats(), gifDirectBuffer, ps2_gs_stage::running / directBuffer / stage)
are another 0.41 ms/f, before the spills they cause in their callers. -> gow2-nat34 change 1 (status.md).
GameThread (s1): EE code 11.73 ms/f, memmove 1.71 (the VIF1 chain copy), dispatchGuestBranch 1.07, sendDmaChain 0.91,
IOP 0.86 (SoundEngine::controlVoice 0.25, Engine::r8 0.18), condvar 5.92. GSThread: submitKicks 3.72, addVertexC 2.77,
memmove 2.78, draw 2.41, BeginTransfer 0.62, CLUT ~1.4. GSStage: vertexKick's guards 1.6 % of core 3 (not limiting).

After gow2-nat34's changes 1-3 (update_nat34c, console c1 run 1y: sampler on GSWorker, fight t = 105-330 s, 44.4 fps
content, port/nat34/c1/run1y): tagT<Skin> 1.65 ms/f (+ its cold lambda 0.19), tagT<Lit> 1.36, memmove 1.36 (kick copy
~38 %, GS stage pushes of DIRECT / PATH2 packets ~25 %), clipTagsT 1.25, condvar 1.22, tpart::run 1.20, tset::tagT 1.08
(its hottest instructions now follow ERLENG's square root / divide, ~11 %), Skin28 0.79, verticesColDiv 0.78, pathA 0.75,
tclip::strip 0.70, d3::vertices 0.59, pro 0.54, walk 0.51; vu1pktGameRun 0.52 -> 0.29.

## 15. GameThread on update_lang3b: what the EE time is made of (agent gow2-ee1, 2026-11-15)
Session as section 14 (`port/ee1/prof.sh` / `runprof.sh` = nat34's), installed default update_lang3b, handheld,
default clocks, card copy; runs b1 (plain) and s1 (sampler on GameThread only, 1000 Hz, 218 136 samples in the fight
window), logs `port/ee1/p1/` (not in git), symbols `port/ee1/syms_update_lang3b.txt.gz`, tables
`port/ee1/p1/s1/ee_fight.{txt,csv}` (eeprof.py), `eeinline_fight.txt` (eeinline.py), host-instruction classes
`port/ee1/insclass.py`.

| | fight b1 (47.2 fps, 21.19 ms) | fight s1 (44.1 fps, 22.67 ms) | gameplay b1 (51.8 fps) |
|---|---|---|---|
| GameThread busy (ee + iop) | **15.90 ms/f** (75 %) = 15.13 + 0.77 | 17.06 = 16.28 + 0.78 | 13.59 = 12.96 + 0.63 |
| guest_wait (VBlank pacing) | 5.30 | 5.61 | 5.72 |
| GSWorker job | 19.96 (94 %, still the limit) | 21.22 | 14.97 |

GameThread split (s1 fight, ms per frame of the 22.67 ms frame):

| part | ms/f | what |
|---|---|---|
| recompiled EE game functions (sub_*, incl. inlined runtime macros) | **11.69** | flat: top 10 = 3.1, top 40 = 5.6 (47.6 % of EE code) |
| wait (svc 0x1c condvar in EeScheduler::processDueDeadlines) | 5.40 | the VBlank pacing wait, spare time |
| memmove (the VIF1 chain copy) | 1.74 | runtime |
| dispatch / scheduler (dispatchGuestBranch 1.06, EeScheduler) | 1.31 | runtime, ~every guest JAL / JALR |
| VIF / DMA chain (sendDmaChain 0.90) | 0.90 | runtime |
| IOP (native IRX, sound engine, Engine::r8 0.15) | 0.64 | |
| other runtime / locks / malloc / syscalls / guest memory helpers | 0.88 | |

Gameplay (t 35-60 s): EE code 9.02, wait 5.93, memmove 1.30, dispatch 1.16, IOP 0.65, VIF/DMA 0.63 ms/f.

### Top EE functions, fight (self ms/f; guest size, calls = JAL/JALR sites, vu0 = COP2 macro instructions)
| # | function | ms/f | guest instr | calls | vu0 | fpu | note |
|---|---|---|---|---|---|---|---|
| 1 | sub_00170DB8 | 0.777 | 2386 | 25 | 652 | 43 | 26 % NEON, 23 % memory macros |
| 2 | sub_001759C0 | 0.368 | 732 | 10 | 18 | 1 | 43 % memory macros |
| 3 | sub_0027CB48 | 0.284 | 46 | 1 JALR | 0 | 0 | listener-list walk calling each handler; **native in gow2-ee1** |
| 4 | sub_00112380 | 0.274 | 4372 | 12 | 0 | 566 | FPU heavy |
| 5 | sub_00143F28 | 0.252 | 156 | 1 | 112 | 0 | VU0 macro |
| 6 | sub_00166D50 | 0.198 | 189 | 3 | 3 | 1 | |
| 7 | sub_001034C8 | 0.174 | 291 | 0 (leaf) | 123 | 32 | |
| 8 | sub_00173B28 | 0.171 | 480 | 11 | 0 | 0 | |
| 9 | sub_0027CC00 | 0.159 | 52 | 1 | 0 | 0 | 50 % memory macros |
| 10 | sub_00179E08 | 0.151 | 294 | 3 | 0 | 21 | |
| 11 | sub_00165960 | 0.148 | 464 | 11 | 121 | 6 | |
| 12 | sub_00228F90 | 0.137 | 2727 | 136 | 424 | 79 | |
| 13 | sub_00179C50 | 0.133 | 106 | 0 (leaf) | 61 | 2 | segment vs triangle test (collision) |
| 14 | sub_0018ADD0 | 0.129 | 20 | 0 | 0 | 0 | **a spin** on the GS FINISH word 0x2D8104 (58 % checkpoint clock, 32 % atomics); **countdown skip in gow2-ee1** |
| 15 | sub_00140FF8 | 0.118 | 138 | 1 | 0 | 0 | 76 % memory macros |
| 16-20 | sub_00146818 0.117, sub_0027D6B0 0.115, sub_001549A0 0.114, sub_00118070 0.112, sub_00145458 0.102 | | | | | | |
| 21-25 | sub_0016A578 0.099, sub_00104580 0.096 (leaf, 1256 instr, 438 vu0), sub_0010D2E8 0.091, sub_00135E48 0.087, sub_001660A0 0.087 | | | | | | |

Gameplay has the same leaders (0x170DB8 0.44, 0x1759C0 0.30, 0x112380 0.22, 0x27CB48 0.20, 0x1034C8 0.19, 0x143F28 0.19,
0x18ADD0 0.13 ms/f).

### Generic cost inside the generated code (insclass.py, the top 60 functions = 55 % of EE code samples)
| host instruction under the sample | share |
|---|---|
| guest RAM load (`ldr [rdram, w, uxtw]`) | 34.6 % |
| **context load** (`ldr [ctx, #off]`: a guest register read back from R5900Context) | **22.2 %** |
| **context store** (every guest register write is a store) | **13.6 %** |
| ALU / moves | 13.2 % |
| NEON / FP (VU0 macro, COP1, MMI) | 10.2 % |
| host stack | 3.2 % |
| branches / calls | 2.3 % |
| guest RAM store | 0.8 % |

(A sample lands on the instruction after a stall, so a load that misses shows on its consumer; the classes are
indicative.) About a third of the generated code's time is the guest register file living in memory: every guest
instruction is `ldr` operands from ctx, op, `str` result, and the next instruction reloads what was just stored. Why the
compiler cannot keep them in host registers (devkitA64 -O2 experiments on sub_0027CB48 / sub_001759C0,
`port/ee1/` notes in docs/ee-native.md):
- every guest load / store has an out-of-line slow path (special address -> `runtime->LoadN/StoreN`); that call may
  write any escaped memory, so at the join after it every guest register is reloaded from ctx. `__restrict` on the
  `rdram` parameter, typed (non-char) guest stores, or scalar GPR reads change nothing measurable for that reason;
  declaring the read slow path `pure` removed ~11 % of the instructions of sub_0027CB48 (static) but is not safe for
  I/O reads in general;
- a 32-bit result is written as a 64-bit memcpy into the 128-bit register and read back as a lane of the 128-bit
  value, which the compiler does not forward even inside one block.
The memory access check itself is already one compare (sw-dips work); FPU / VU0 clamping is ~5 % of NEON time.
**The generic lever is a recompiler change: guest registers as function locals** (load the used GPRs at entry and at
every resume label, write the dirty ones back before a dispatch, a checkpoint, a slow path and the return). That
removes most of the 36 % context traffic in every function at once (est. 2.5-4 ms/f of the 11.7) and is a
native-path change, not emulation. Smaller generic items: dispatchGuestBranch (1.06 ms/f self: ring buffer, perf
hook, current-function word, table lookup, checkpoint per call) -> an inline direct-call fast path for JAL to a known
generated function (~0.5 ms/f); the VIF1 chain memmove 1.74 + sendDmaChain 0.90 ms/f (gpu-mesh.md phase 4: skip the copy
of cached REF blocks).

Hand rewrites of single functions: each of the top functions is 0.1-0.8 ms/f, so -3 ms needs ~15-25 of them; the
first ones are in docs/ee-native.md.

## 16. GSWorker by stage, fights (agent gow2-gpu12, 2026-11-16)
Console session `port/gpu12/c1` (not in git): update_gpu12c (gow2-switch 7bda31f = ee3 merged + gow2-gpu12, inputs-ee2),
handheld, the console_hw.sh fight (`1b` pad script, t = 105-330 s, max clocks = the script's default env), sampler on
GSWorker (`GOW_PC_SAMPLE=1000`, memmove callers by `GOW_PC_SAMPLE_LR`), phases `1y 1b 1x 1x 1b`: 1x = `GOW_GPU12=0`
(the code before gow2-gpu12), 1b = its changes on, 1y = the exactness run. `port/gpu12/stages.py <pcs> <syms> 105000
330000 <frames>` groups the samples by stage (regexes on the function name; inlined code counts where it was inlined).
Old code (1x, mean of 2 runs: 43.0 / 42.3 fps, 1829 / 1956 runs per frame, GSWorker job 20.97 / 21.33 ms/f = 90 %):

| stage | ms/f | % of busy | us / run | main symbols |
|---|---|---|---|---|
| per-vertex kernels | 11.21 | 53.5 | 5.93 | tagT<Skin> 1.6-1.8, clipTagsT 1.2, tagT<Lit> 1.2, tpart::run 1.2, verticesColDiv 0.7, Skin28 0.4-0.8, tclip::strip 0.4-0.7, d3::vertices 0.5, Ad23 0.5, windTag 0.8 |
| per-run / per-tag set-up | 2.70 | 12.9 | 1.42 | tset::tagT 1.12, pathA 0.74, pro 0.49, OnA<Skin>::setup 0.18 |
| output (kick copy, GS stage push) | 1.81 | 8.6 | 0.95 | memmove 1.19 (31 % from ps2_gs_stage::push of DIRECT / PATH2 packets, ~45 % the batch kick's vector insert in runUnlit<K>), kickHeader, stage push / flush / commit |
| unpack | 1.66 | 7.9 | 0.87 | unpackFastT V2-16 0.38, V3-8 0.26, V4-8u 0.26, V4-16 0.23, V4-32 0.19, unpackInto 0.18 (dispatch) |
| runUnlit<K> bodies (inlined loops / kick) | 1.35 | 6.5 | 0.72 | runUnlit<5> / <2> / <11> / <4> |
| classify / per-run glue | 1.06 | 5.1 | 0.56 | vu1pktGameRun 0.36, runKind 0.17, VtxView::bind 0.09, codeInfoFor / canonicalGen / isProgram 0.07 each, tpart's undo log 0.09 |
| VIF walk / parse | 1.05 | 5.0 | 0.55 | vu1pktGameWalk 0.57, processVIF1Data 0.35, runVif1Segments 0.09 |
| other | 0.12 | 0.6 | 0.07 | memcmp |
| (idle: condvar wait for EE jobs 91 % of the system-call samples, stage mutex 7 %) | 2.48 | | | |

**The PC's "vertex loops ~21 %" (gpu-mesh.md section 10) is not the console's split**: it counts only runUnlit's
vertex-loop phases on the PC; on the console the kernels (all kinds, incl. Skin28, tpart, the clip path) are 54 % of
the worker's busy time and the non-vertex rest (46 %) is spread over seven groups of 5-13 % each, none with a single
dominant item. The worker is also idle ~2.5 ms/f (10 %) in this fight (no EE job queued), i.e. at max clocks the
frame is not purely GSWorker-bound (GameThread 51 % busy, guest_wait 11 ms/f).

gow2-gpu12's changes, same session (1b vs 1x, paired, order 1b 1x 1x 1b): DC ZVA before the batch / header kick appends
(memmove 1.19 -> 0.91 ms/f but `ps2_zva::prepareAppend` +0.53, output + other +0.17 us per run; the kernels' time per run
-0.34 us in both pairs, likely fewer store-miss stalls landing in them), SetA copies of path A removed (pathAChecked's
memmove share 5.8 % -> 0), masked-unpack fast path (never reached: 0 masked CL >= WL unpacks in boot / gameplay /
fight, 1y with `GOW_GPU12_MASK=2`). Net: busy per run 11.07 -> 10.98 us (-0.8 %), fps 42.65 -> 43.45 mean (content
spread 35-47 per window): **within the noise, not a default candidate**.

## 17. GPU time by kind of work on the console; fight-route noise (agent gpu-sh7, 2026-11-23)
- `GOW_GS_GPU_TIME=2` (deko3d): per 5 s `[gs-gpu]` the backend's spans by kind (shader-path letters, `M` = GPU mesh draw)
  with time, box area, fragment and vertex shader invocations; `port/sh7/gsgpu.py <log> [w0 w1]` sums fight windows per
  frame (ns per vertex). It costs ~10 % fps (one timestamp pair per draw batch): compare kinds, not fps, in such phases.
  `GOW_DK_DIAG_NOFILL=1` (wrong picture) leaves the mesh draws' vertex stages alone. `GOW_DK_GPU_TIME=1` stays the cheap
  per-vertex-stage view (`port/sh7/gputime.py`, `port/sh/sum.py`). Results: gpu-mesh.md section 18.
- **Fight-route noise.** The pad script runs on the wall clock and the game's clock follows the wall clock
  (gow2CountdownSkip, catch-up), so enemy AI and hits differ run to run and a fight phase's fps spreads by +-3 fps (paired
  phases 44.0 / 45.4 for the same build in m2). A frame-locked script would not remove it (the game's time per frame still
  follows the host's speed). What is repeatable: the GPU's per-frame cost of the passes that do not depend on the route
  (plain GS draws 4.5-4.6 ms, shuffles 2.0-2.1 ms, scale / present 0.6 ms are flat within +-0.1 ms in every fight window)
  and the per-family ms per vertex; judge GPU-side changes by `GOW_DK_GPU_TIME` per frame, CPU-side ones by GSThread /
  GSWorker ms per frame, and fps only over two paired phases each (`M 1b Pb Pb 1b ...`). A paused-fight window
  (console_hw.sh `PAD_PAUSE_AT` / `PAD_PAUSE_SECS`) was tried in m1: no static stretch showed in the logs and no screenshot
  covers it, so it is unverified and not used.

## 18. Thread loads in fights on update_sh19: GSStage and GameThread (agent gpu-sh11, 2026-11-24)
- Console c1 1b (port/sh11/c1/run1b, `GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSStage,GameThread`, fight t = 105-330 s,
  46.3 fps, `port/gpu12/stages.py`): **GSStage (core 3) busy 3.7 ms/f, waiting 17.9 ms/f (83 %)** (its poll loop 1.1,
  processGIFPacket 0.47, SubmitMesh 0.28, writeRegister / drawState ~0.3); **GameThread (core 1) busy 12.6 ms/f, waiting
  8.6 ms/f** (condvar: the FINISH of the worker's frame); GSWorker 19.8 ms/f (94 % of the frame), GSThread 16.2 ms/f.
  The GPU mesh path moved the GS frontend's work off core 3 (s. 12 had GSStage at ~12.5 ms/f); the fight frame is the
  worker's. Details and the second-executor bound: gpu-mesh.md s. 22.
  The bound on the live run stream with the mesh store's run order (gpu-sh12, `GOW_VU1_PAR2SIM=1`): gpu-mesh.md s. 23
  (footprint rule ~0 % at M 1.3, header speculation -8 .. -9 % at M 1.3 before hand-off costs; not built).

## Not measured
- SD free space: sys-ftpd answered no recursive listing (timeout / 451) and no free-space command was reached
  (`port/prof1/sdspace.py`); the SD was left with only users/ and lang/ in switch/gow2.
- Per-call ns of the typed run-a kernels (section 3).
- The SDL audio thread (unnamed, not samplable by name).
