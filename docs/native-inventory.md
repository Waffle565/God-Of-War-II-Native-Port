# What is still not native in the Switch build (inventory, ranked)

Agent gow2-inv, 2026-12-22. Read-only survey: no code, build, PC run or console run. Code read: ext branch
**gow2-comb4 e0079f4** (worktree `ext/PS2Recomp-gen`, the sources of the candidate default update_comb7). Numbers:
console profile p1 / p2 of update_comb3 ([optimize-plan.md](optimize-plan.md) s. 1-2, `port/opt/p1_*.txt`, fight,
handheld, EMC 1600 / GPU 460.8 = the rates update_comb7 ships) and the console log `port/comb4/c17/run1b/log.txt`
(update_comb7, no clock lines). "ms/f" = per fight frame on the named thread / the GPU. Who limits at 50 fps: the
worker (core 2, ~18 ms/f busy); at 60 fps worker, GS thread and GPU are all over budget (optimize-plan.md s. 1).

"Not native" here: an emulated hardware model, an interpreter or run-time translation, IRX code reachable at run time,
a CPU fallback of a GPU path, a guest-memory image used as the working format, or anything that runs guest-style
instead of as direct Switch code. The recompiled EE game code itself stays (user rule); hand-written EE functions are
[ee-native.md](ee-native.md)'s work, not listed here.

## 0. Already native (do not redo) and already ruled out
| Area | State (where documented) |
|---|---|
| Pad, memory card | native: scePad2 / libmc2 overrides, the host save store `play.saves/`; DBCMAN / MC2_D answered by C++; SIO2 / pad / card IRX not loaded ([iop-native.md](iop-native.md), [saves.md](saves.md)) |
| LIBSD | typed C++ library (989snd / SMPD imports call C++) |
| IOP CPU | no R3000 interpreter, no compiled IRX module in the Switch build (`PS2X_IOP_IRX=OFF`, `iop_native_none.cpp`); IRX images loaded as data only |
| EE hardware registers | DMA / VIF / GIF / INTC / SIF / IPU / SIO register paths: 0 accesses; the generic register path unreached; scratchpad / boot DMA / movie DMA as direct calls ([native-audit.md](native-audit.md)) |
| GS memory image | gone since gow2-gstex (upload records, `gs_texture_store.cpp`); `GOW_GS_MEMIMAGE=1/2` is the PC oracle ([gs.md](gs.md)) |
| Movies / IPU | libmpeg2 decoder behind the `sceMpeg*` stubs (`Kernel/Stubs/MPEG.cpp`); the IPU is never used |
| VU0 | macro mode compiled inline by the recompiler (`ctx->vu0_vf`); micro mode (VCALLMS) never generated for GoW II (0 call sites in `src/runner`) |
| VU1 programs | all GoW II programs typed native (packet path, `ps2_vu1_pkt*.inl`), most families drawn by the GPU mesh path; no VU1 interpreter in the shipped path ([vu1.md](vu1.md), [native-render.md](native-render.md), [gpu-mesh.md](gpu-mesh.md)) |
| GS privileged registers / PCRTC | native display service (`gs_display.cpp`) |

**Ruled out (measured, not to be re-proposed):** particle key evaluation on the GPU (step C, slower:
native-render.md s. 31), GPU sprite expansion (SPRPULL / gpu-spr, not faster), MESHGRP (two-pass alpha join on the GPU:
exact, no gain; gpu-mesh.md s. 28), set-up on core 3 (#4a / #4b: a tie; optimize-plan.md s. 5), plus
optimize-plan.md's "not recommended" list: a second VU1 executor / core-3 prefetch / VIF pre-decode, GOW_VU1_LAZY and
any static-stream key by address, clip cull on the GPU, whole-draw caching across frames, fragment / barrier
reduction, SEGSUBMIT, set-up memos. **Running now, not duplicated here:** gow2-rz (native RZ in the GPU mesh vertex
stages: `gs_dk_shaders_gen.cpp`, `gs_hw_backend.cpp`, `gs_mesh_kinds.cpp`), gow2-pgo (PGO + particle key-list CPU
tweaks: `CMakeLists.txt`, `ps2_switch_runtime.cpp`, `switch/build.sh`, the particle files).

## 1. Ranked inventory
Effort: S <= 1 agent-day, M 2-4, H a week or more. Rank = correctness / hang risk first, then ms/f.

| # | item | kind | frame / correctness | effort | exactness risk |
|---|---|---|---|---|---|
| 1 | 989snd / SMPD decline paths that still lead to IRX code | IRX code reachable | **hang** (the sound RPC never returns) | M-H | low-medium |
| 2 | No fail-soft when IRX code is reached on the Switch | IRX code reachable | **hang** instead of a lost sound | S-M | medium (only on paths that hang today) |
| 3 | VU1 runs declined by the packet path are dropped silently, and never counted on the console | CPU path gap | **missing geometry**, invisible | S (+ M per cause found) | none (visibility) |
| 4 | Oracle emulators still linked into the Switch binary (VU1 interpreter, PCSX2 VU, EE interpreter, VU0 micro, generic I/O register map) | linked, env-reachable | zero-emulation guarantee; none per frame | S-M | none |
| 5 | GS texture / CLUT store decoded and bookkept on the CPU | CPU fallback of a GPU path | GS thread **2.7 ms/f** | H | medium |
| 6 | GS memory reinterpretation passes (shuffles, depth-as-colour) emulated per GS page on the GPU | guest-style on the GPU | GPU **2.1 ms/f** (3.2 at 307 MHz) | H | medium-high |
| 7 | VU1 runs that need the polygon clipper (kinds 3 / 31, kind 18's clip path) on the CPU | CPU fallback of a GPU path | worker ~0.3-0.5 ms/f + CPU vertices on the GS side | H | high |
| 8 | VIF1 walk + UNPACKs into the VU1 data-memory layout | guest-format input stage | worker **3.6 ms/f** (vif) | H | medium |
| 9 | GS frontend as a GS register model (GIF A+D -> draw state) | guest-style | GSStage 3.9 ms/f (core 3, off the critical path) | H | medium |
| 10 | EE kernel time model: guest-cycle checkpoint clock, timers from guest cycles, guest threads on one host thread | guest-style | GameThread dispatch / scheduler 1.2 ms/f (off the critical path today) | H | high (game timing) |
| 11 | IOP side as guest-shaped state: IOP RAM image, IRX data images, store log, per-instruction cycle counts, IOP kernel HLE, SIF RPC through IOP RAM | guest-memory image | GameThread ~0.5-0.6 ms/f (iop_ms) | very H | medium |
| 12 | SPU2 as a register-level model (`SoundEngine`) behind the native LIBSD | emulated model | ~0 (SoundMix thread; front lane 10-18 ms per 5 s) | H | medium (sound) |
| 13 | IOP-side CDVD: cdvdman HLE, LSN addressing, SMPD's CD thread polling | emulated model | ~0; part of #1's hang paths (missing file / read error) | M-H | low |

### 1. 989snd / SMPD decline paths that still reach IRX code (hang)
- **Status (gow2-iopnat, ext gow2-iopnat 66f3eef, [iop-native.md](iop-native.md) "IOP hang closure")**: census done
  (`tools/iop/banks_census.py`: 172 banks + the EE's SMPD calls); 6 reachable non-native paths, 4 made native (grains
  6 / 10, SMPD fn 16 / 12; grains 12-19 too, not in the data). Left: SMPD fn 18 (needs 989snd #27 / #28 for block
  sounds), fn 1b (preloaded streams), grain 7 fn 00 / 20 outside the tick, the CD error paths (#13). PC shadow /
  fullcheck queued (port/iopnat/pcq.sh).
  Second batch (ext dd78ee5, update_iopnat2): SMPD fn 18 (989snd #27, #28's block path, the slot-2 methods), fn 1b
  (0x65f8 / 0x6530: preloaded streams), grain 7 fn 00 / 20 outside the tick, the stream missing-file tails (0x64e0 /
  0x1710, 0x6c3c "STREAMER ERROR MISSING FILE"), the CD recovery 0x230 without the sanity flag. Left as IRX code: 0x230
  with [0xa1bc] & 0x40000000 (the SANITY.TXT disc check; needs a CD error 0x31 / busy status the HLE never returns)
  and 989snd's loader RPC server 0x1964 (never called by GoW II). PC checks queued (pcq.sh step 5).
- **What**: the native 989snd Engine and SMPD services hand a call or a whole batch to the IRX code whenever they meet a
  path they do not serve (`failAt`, `kDecline*`). On the PC the compiled IRX code runs it silently; on the Switch there
  is none, so the RPC never returns and the game hangs. Three were found in one day by the new IRXCODE judge (SMPD
  0x7958 on a Load, grain 37 at PEGA10, grain 40 at the Colossus: [runtime-ram.md](runtime-ram.md),
  [iop-native.md](iop-native.md) "SMPD 0x7958 and 989snd grain 37"). Every other build shipped with them.
- **Where**: `ps2xIOP/src/native/iop_native_snd989_set.cpp` (~180 `failAt` sites: 73 without a comment, the rest error
  reports, `break 7` divides, table bounds, "not transcribed" record types such as the volume ramps 0x32a0 / 0x35cc /
  0x3e08); `Engine::grain` (line ~8436): **grain types 6 and 10-19 not transcribed** (`L1000tt`), grain 7 with a plugin
  function other than the served SMPD ones (`L100007`); `Engine::smpdFn` (line 5669, 18 SMPD offsets served: every
  other entry of SMPD's plugin table declines); `iop_native_smpd.cpp` (`kDeclineHandle` / `Method` / `Setters` /
  `Snd25`, 71 decline mentions), `iop_native_smpd_boot.cpp` (6 `failAt`), `iop_native_snd989_boot.cpp` (18),
  `_fillthread` / `_request` / `_stream` (IRX hand-overs kept for the oracle: 8 / 9 / 7 call sites). Unconverted on
  purpose so far: 989snd's loader RPC server 0x1964, SMPD's CD recovery 0x230 (drive error), "STREAMER ERROR MISSING
  FILE" (x2): on the Switch a missing overlay file or an SD read error takes these.
- **Cost**: none per frame; c17 (update_comb7) shows `[snd989-declines]` with no `L` line and `IRX 0` in its windows.
- **Method**: dynamic coverage cannot reach every sound, so close it statically: (a) a bank census script
  (`tools/iop/` new): every sound bank in `disc/` (and `disc_eu/` for the dubbed overlay) parsed for its templates'
  grain types, grain-7 plugin ids / functions and record types; every SMPD fn id the EE sends (the call sites in
  `port/output`); 989snd's grain jump table and SMPD's plugin table read from the IRX images. (b) For every grain type /
  SMPD fn / record type that occurs: transcribe (as grains 23-44 were). For those that do not occur: document "not in
  the data". (c) Error-report paths whose IRX behaviour is "printf + return an error code": transcribe the return (S each),
  so no error path declines. (d) Missing file / read error: return the IRX's own error result natively.
- **Verify**: the IRX=ON PC oracle with the shadows (`GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1`, `GOW_SMPD_SHADOW=1`,
  0 mismatches); fullcheck **full** suite (not just QUICK) with the IRXCODE judge (every item `IRX 0`, no `stops:`
  line); the census script's report (every occurring type served); console `LOADCHK ok` + `irx_reached 0` on one run.
- **Dependencies**: none. Shares files with #2 and #13 only.

### 2. No fail-soft on the Switch when IRX code is reached
- **Status (gow2-iopnat)**: done in `iop_emulator.cpp` (NO_IRX only, `GOW_IRX_FAILSOFT=0` off): the frame returns 0,
  `[IOP] IRX FAILSOFT` once per site, `failsoft=` in the `[IOP:native]` line; IRXCODE judge unchanged.
- **What**: `iop_emulator.cpp irxReachedAt` (line ~628) counts, prints `[IOP] IRX code reached`, stops the frame;
  the RPC / batch that handed over waits for good. A Switch-only fail-soft would finish the call with the result the
  IRX path would give on its error exit (or a neutral one: the batch's remaining commands dropped, the RPC replied, the
  status block untouched), log `[IOP] IRX FAILSOFT ...` once per site, and keep running: a lost sound instead of a hang.
- **Where**: `ps2xIOP/src/emulator/iop_emulator.cpp` (`irxReachedAt`, `step`), the batch hand-over in
  `iop_native_snd989.cpp` (`snd989Batch`, the synthetic resume 0x1d35c), the RPC reply path in
  `emulator/services/iop_rpc.cpp`.
- **Verify**: PC NO_IRX build with a forced decline (`GOW_NATIVE_SMPD_7958=0` on the RHOD50 card: today a hang,
  then Load reaches 9 -> 11 with one FAILSOFT line); the IRX=ON oracle unchanged (fail-soft compiled only in NO_IRX).
- **Dependencies**: do with #1 (same files). It is a safety net, not a replacement for #1.

### 3. Declined VU1 runs: dropped silently, not visible on the console
- **What**: `ps2_runtime.cpp runVu1Native` (line ~950): a run the packet path declines is **skipped** (only
  `GOW_VU1PKT_FALLBACK=1` runs it on the VU1 interpreter). The decline counters exist (`vu1pkt::stats().declined`,
  `typedDecl`) but `vu1pktPrintStats()` (`ps2_vu1_pkt.inl:3101`) has **no caller**, so neither console logs nor
  fullcheck can see a dropped object. Also `[vu1pkt] FATAL: undo log overflow` / `forced decline` paths
  (`ps2_vu1_pkt.inl:2684, 3514`, `ps2_vu1_nat.inl:1614`). Same blind spot class as the IRX code before the IRXCODE judge.
- **Where**: `ps2xRuntime/src/lib/vu/ps2_vu1_pkt.inl` (stats), `ps2_runtime.cpp` (the periodic `[gsw-split]` line is the
  natural place to add `decl=`), `port/fullcheck/fullcheck.py` (`parse_log` / `judge`: a `VU1DECL` verdict).
- **Then**: run the full fullcheck; every reason that appears is a native gap to close (M each, typed decoder / family).
- **Verify**: the counter is 0 in the c17-like console run and over the fullcheck suite, or each non-zero reason has an
  item; PC CHECK / VSTATE unchanged (print only).
- **Dependencies**: none; touches no file of gow2-rz / gow2-pgo (keep out of the particle files).

### 4. Oracle emulators still linked into the Switch binary
- **What**: the Switch build links, behind env switches or dead code: `VU1Interpreter` (`m_vu1.execute/resume`,
  reached with `GOW_VU1PKT_FALLBACK=1`), PCSX2's VU1 interpreter (`vu_pcsx2/*`, `GOW_VU1_PCSX2=1`), `m_vu0.execute`
  (`executeVU0Microprogram`, VCALLMS: never generated), PCSX2's EE interpreter (`ee_ref/*`, `PS2X_EE_DIFF`), the VU1
  replay / check machinery, `PS2Memory::readIORegister` / `writeIORegister` (generic register map, VIF1 register file,
  GIF_STAT, fixed SIF answers: 0 accesses, native-audit.md), the GS memory image (`GOW_GS_MEMIMAGE`). None runs in the
  shipped path, but a typo in env.txt or a new decline can reach some of them.
- **Do**: one CMake switch like `PS2X_IOP_IRX`: `PS2X_ORACLES=OFF` on the Switch: the sources not built, the call sites
  `#if`-ed out (a decline then reports and skips; an unexpected register access aborts with its pc on PC builds only).
- **Where**: `ps2xRuntime/CMakeLists.txt` (source list lines ~477-495), `ps2_runtime.cpp`, `ps2_memory.cpp`,
  `gs_texture_store.cpp` (MEMIMAGE path).
- **Verify**: the Switch build links without them; console ACCEPT ok + one fight montage; PC (oracles ON) unchanged.
- **Dependencies**: `CMakeLists.txt` is also changed by gow2-pgo: start after gow2-pgo merges or put the list in a new
  `cmake/oracles.cmake` with a one-line include. Benefit: the zero-emulation rule enforced by the build; smaller binary.

### 5. GS texture / CLUT store on the CPU
- **What**: the upload records replaced the GS memory image, but every texture / CLUT is still decoded, swizzle-
  translated, hashed and bookkept on the GS thread: p1 GS thread "textures / CLUT" **2.69 ms/f** (BeginTransfer 0.47,
  LoadClut 0.82, recordHash 0.25, newRecord 0.21, BlockHash 0.18, readRect 0.10, ...); c17 fight `[gs-hw-cpu]` clut_ms
  ~200 / 5 s (49 k CLUT loads), tex_ms ~240 / 5 s. At 60 fps the GS thread must lose ~1.5 ms/f.
- **Native form**: upload records copied raw into a GPU buffer; block resolve / swizzle / CLUT expansion in a compute or
  fragment stage keyed by the record fingerprints (the CPU keeps only the record lists); CLUTs as a GPU table indexed
  in the draw's fragment stage instead of an expanded RGBA texture per CLUT load. Optimize-plan #6 (the same work moved
  to GSStage, core 3) is the cheaper fallback if the GPU form does not pay.
- **Where**: `gs/gpu/gs_texture_store.cpp/.h`, the texture / CLUT parts of `gs/gpu/gs_hw_backend.cpp` (`BeginTransfer`,
  `LoadClut`, `DecodeTextureRgba`), `gs/gpu/gs_dk.cpp` + shader table.
- **Verify**: `GOW_GS_MEMIMAGE=2`-style check mode (GPU-decoded texels vs the CPU store, `[gs-store-check]` 0),
  `tools/gs/storecheck.sh`, fight tees 0 / 121 (RAWCPU and not), menu tee, PEGA50 / BOG80 level tees; console paired
  A/B at the shipped rates (GS thread ms/f).
- **Dependencies**: `gs_hw_backend.cpp` and the deko3d shader table are also gow2-rz's: start in
  `gs_texture_store.*` + a new file, merge onto gow2-rz before touching `gs_hw_backend.cpp`.

### 6. GS memory reinterpretation passes on the GPU
- **What**: GoW II's frame reads render targets in other formats (depth as colour, channel shuffles for fog / bloom /
  shadow, [gs.md](gs.md) "gameplay frame"); the renderer reproduces them GS-page by GS-page (`shuffle` 2.12 ms/f of the
  GPU's 17.97 at 460.8 MHz, 3.18 of 28.4 at 307.2). Native form: recognise each effect's pass sequence and run it as one
  native post pass with the same arithmetic (8-bit channel moves are exact integer ops).
- **Where**: the shuffle / reinterpreting-fetch code in `gs_hw_backend.cpp`, shaders in the deko3d table.
- **Verify**: fight / menu / level tees 0 differing; GPU spans (`GOW_DK_GPU_TIME=1`) on the console.
- **Dependencies**: same files as gow2-rz: after it merges. Value rises if the GPU stays the limit after #2 RZ.
- **State (gow2-shuf, 2026-12-23): done as far as it pays; no GPU gain possible, flag off.** Ext branch gow2-shuf (from
  gow2-comb9 6dde917, last 1b28e63) has the native form behind `GOW_GS_SHUFNAT=1` (off by default, not in any package):
  shuffle passes are queued into chains and composed on the CPU into one byte source per destination channel and 8x8
  block, drawn as one pass per region ([gs.md](gs.md) "Native shuffle chains"). It covers 100 % of GoW II's shuffle passes
  (18 distinct chains in a fight, none falls back). But the PC census shows that composing saves **nothing**: every chain's
  passes write disjoint target / channel / pixel sets (A <- Z[15:8] full frame, A <- G in place full frame, and the
  shadow pass's 8 column steps G -> temp.A, A -> G, temp.A -> A), and the only multi-pass effect (the shadow columns) has a
  real draw between its steps (a blended sprite writing G, which needs the moved alpha), so it cannot be one pass. Native
  = page path: 1.15 M owner-pixel fragments and the same number of draws per frame. The page path's cost is the
  fragments themselves (one read + one masked write per pixel at the output scale), not the pass structure. Exactness: the
  `GOW_GS_SHUFNAT=1` tee (with `GOW_GS_SHUFNAT_TEE=1`) 121 shots 0 differing (that route reached one chain shape only); the
  check mode's first fight BAD lines were the harness's own fault (incomplete snapshot textures, CopyImageSubData
  refused them, fixed in 1b28e63), and the debug line showed the native composition reads the right pre-chain byte; a
  fight check run with the fixed harness was not done (coordinator: no gain, stop). No console session, no package.
  Ways that could still reduce the 2.1 ms (not started): fold a shuffle into the draw that consumes it (sample Z / G
  directly where the next draw reads destination alpha), or run the full-frame passes only over the region a consumer
  reads; both change the draw pipeline, not the shuffle code.

### 7. VU1 runs that need the polygon clipper, on the CPU
- **What**: runs whose triangles cross the guard band run the VU1 clipper natively on the CPU and send CPU vertices to the
  GS side: kind 3 (~43 k runs / 10 s in the fight, 2.9 us each), kind 31 (2.4 k, 6.7 us), kind 18's clip path (c17:
  `k18 ... not: undo(clip) ~4.7 k` per window). Native form = the GPU's own clipping, but the VU clipper's new vertices
  are what the GS rasterises: not bit-exact by construction. Rank low; listed for completeness.
- **Where**: `ps2_vu1_pkt_clip.inl`, `ps2_vu1_nat_clip.inl`, the k18 eligibility in `ps2_vu1_pkt_mesh.inl`.

### 8. VIF1 walk + UNPACKs into the VU1 memory layout
- **What**: the worker still consumes the game's VIF1 packet stream: `vu1pktGameWalk` 0.66 + `processVIF1Data` 0.49 +
  UNPACKs 2.04 + dispatch, `[gsw-split]` vif ~3.6 ms/f, ~8 MB of qwords per frame, ~3/4 static REF data. The typed
  decoders read the slots in the VU1 data-memory layout. Every structural variant measured so far lost (LAZY, address
  keys, pre-decoder, core-3 prefetch, second executor). No package proposed until a new idea beats LAZY's bookkeeping;
  candidates are per-kind source-byte keys that skip the UNPACK only where the kind's footprint is proven static.
- **Where**: `ps2_vif1_interpreter.cpp`, `vu/ps2_vu1_pkt_stream.inl`, `ps2_vu1_pkt_lazy.inl`.
- **Gate measured, dropped (gow2-vifnat, 2026-12-23; no runtime code)**: `tools/vu1/pkt/vifnatcost.cpp` (build / run:
  `port/vifnat/hbuild.sh`, results `port/vifnat/cost_{f1,g1,g2}.txt`) replays the recorded VIF1 streams (`port/vu1rec/vif_*.vifr`,
  6000 runs each) with the runtime's own `vu1pktGameUnpack` and models the most favourable skip scheme: per input slot an
  ordered list of pending UNPACK records (exact by replay in order; a later record that rewrites every qword / lane of an
  older one with the same stride pattern drops it), every GPU-mesh kind run assumed a key hit that reads nothing, its
  records hashed (CRC32C over the source bytes = the source-byte key), any other typed run replaying its own slot, kinds 3 /
  31 / 254 / 255 everything. Fight f1 (x86, min of 15): 220 qw / 5.9 UNPACKs per run, 69 % recordable, **47 % of the
  qwords never read**, but those are the cheap ones: skipping them with **zero** bookkeeping saves only **18.7-24.6 % of the
  UNPACK time** (gameplay g1 / g2: 16 / 34 %); the source-byte key alone costs **2x that ceiling** (80 vs ~39 ns per run);
  the cheapest bookkeeping tried (a per-slot table "newest record starting at this qword", dead flags, no scans) is already
  **13-30 % slower than expanding everything, before the key** (replays re-read the sources later; per-record cost ~ the
  UNPACK's own). On the console that ceiling is <= ~0.4-0.5 ms/f (2.04 ms/f x 1/4 x the ~3/4 REF share). The only lever
  left is the mesh key itself (hits hash compacted expanded vertices in `meshu::tag` / `mesh::tag`); a source key there needs
  this same bookkeeping, so it can win only if the console's compact + hash share of those tag functions alone is well above
  ~1.5 ms/f: split it with the sampler before anyone builds it (it is LAZY's `lazyTag` lever, which measured no gain).
  **Measured (gow2-wprof, optimize-plan.md section 9, console update_comb9 fights)**: the tag functions' key loops cost
  1.27-1.32 ms/f (0.15 of it the per-vertex particle-quad test, not hashing), the miss compaction `packAll` 0.16, the
  `KeyTab` lookups ~0.5 more: hash + compact ~1.3 ms/f, not well above 1.5, so this lever stays closed too.

### 9. GS frontend as a GS register model
- **What**: GSStage parses the worker's GIF packets (A+D register writes, PRIM / RGBAQ / XYZ kicks) into draw state
  (`gs_frontend.cpp`, `gs_stage.cpp`: processGIFPacket 0.46, writeRegister 0.18 ...), 3.9 ms/f busy on core 3 with
  18 ms/f idle. Off the critical path; replacing it means the worker emitting draw records instead of GIF, i.e. the
  same boundary as #8. Low.

### 10. EE kernel time model
- **What**: the generated EE code calls `eeCheckpointDue(n)` on loop back edges (guest-cycle estimates); `EeScheduler`
  turns them into a guest clock (`accountCycles`, `advanceEeTimers`), which drives the EE timers (T0 / T1 counts are a
  function of guest cycles, `ps2_memory.cpp:231`), the IOP's EE grants at boot, time slices of the guest threads (all on
  GameThread) and interrupt delivery (VBlank / DMA-end causes queued by the services). p1: dispatch / scheduler
  1.20 ms/f of GameThread's 12.5 (EeScheduler 0.35). Off the critical path today (GameThread has 7-10 ms/f slack);
  becomes relevant in the CPU clock sweep. Changing the clock base changes game timing: high risk, low value now.
- **Where**: `Kernel/EeScheduler.cpp`, `Kernel/Syscalls/Thread.cpp` / `Sync.cpp` / `Interrupt.cpp`, `ps2_memory.cpp`
  (EE timers).

### 11. IOP side as guest-shaped state
- **What**: no IOP CPU is left, but the native IOP keeps the IOP's shape: the 2 MB IOP RAM image with 989NOMID / SMPD
  loaded as data (tables and state at base + offset), the Engine's store log (`IopNativeWrites`, applied word by word;
  SMPD fn 0b ~29.5 us per call), cycle counts per transcribed instruction (`c += n`: the IOP clock / thread order),
  the IOP kernel HLE (threads as native state machines, semaphores, sifcmd, timrman), SIF RPC through IOP RAM
  (`Kernel/Stubs/SIF.cpp`, `iop_rpc.cpp`). Cost on GameThread: iop_ms 117 / 5 s in the c17 fight (~0.5 ms/f;
  p1 0.57). The EE reads status blocks out of IOP RAM via SIF, so the guest-visible bytes must stay identical.
  Very large, little frame value: last, after #1 / #2.

### 12. SPU2 as a register-level model
- **What**: `ps2xIOP/src/emulator/core/sound_engine.cpp` (`SoundEngine`): SPU2 voices, ADPCM, ADSR, SPU RAM and the
  `sceSdSetParam / SetSwitch / SetAddr` register vocabulary, advanced on the IOP clock; the mixer runs on SoundMix
  (core 0), the front lane's control steps on the EE thread (10-18 ms per 5 s). A native mixer would take voice
  start / stop / pitch / envelope events from the native LIBSD and decode VAG once per bank. No frame value, no hang.
  Keep unless the sound work is reopened.
- **Measured (gow2-snd, 2026-12-23, existing logs of update_comb8 c5, 6 fights x 65 windows)**: the SoundMix worker
  mixes 137-138 ms per 5 s on average (max 249) = ~2.8 % of core 0, ~0.55 ms per 50 fps frame, beside GSThread (the
  60 fps limiter on core 0); the front lane on the EE thread is `sound=1-2 ms` per 5 s. `SoundEngine` already has no
  SPU2 registers / IOP DMA (typed voice state driven by the native LIBSD). What a native mixer would still change:
  (a) ADPCM decode at play time per 28 samples -> a decoded-PCM cache keyed by (block address, hist1, hist2),
  invalidated by sample-RAM writes (exact by construction, saves only the decode share of the 0.55 ms); (b) the two
  lanes (front control lane + back mix lane, sound_engine.h "Mixer lanes") -> one native voice list with events;
  (c) SDL2 output -> libnx audren / audout directly. Exactness check: the mixed sample buffers of a recorded LIBSD
  call stream (both engines from the same commands, compared sample by sample). Not started: the gain is < 0.55 ms/f
  on core 0 and only (a) is low risk.

### 13. IOP-side CDVD
- **What**: the EE's `sceCd*` already read the extracted files (`Kernel/Stubs/CD.cpp`), but SMPD's / 989snd's streams
  read through the cdvdman HLE by LSN (`ps2xIOP/src/emulator/imports/iop_cdvd.cpp`, `disc_source.cpp`), with SMPD's CD
  thread polling `sceCdStatus` / `DelayThread` (c17: 8000 calls, 4000 blocked per window) and the 0x230 recovery /
  missing-file declines of #1. Native form: a stream reader on host files with the same completion order. Last in
  GoW1's order; its error paths belong to #1.
- **State (gow2-snd, 2026-12-23, ext gow2-snd)**: measured, no drive model was left: the reads were already host file
  reads (`ExtractedDisc` on romfs + read-ahead), the status answers constants, the polling / LSNs / directory walk are
  SMPD's own transcribed logic (#11). Made native: `GOW_CD_NATIVE=1` reads the host files straight into IOP RAM (no
  bounce buffer / copy), `=2` checks every read against the old path, `[cd-native]` measures the reads' cost on the
  calling thread (host_ms, max_ms, slow8 = reads >= 8 ms). Host test exact (tools/iop/cdnative_test.sh). Package
  update_snd1 (flag off by default). Details and evidence: [iop-native.md](iop-native.md) "IOP-side CDVD as native
  file reads". Left: the first read of a stream under the IOP lock (measure with `[cd-native]` max_ms on the console
  first; an asynchronous read would change the IOP's completion timing).
  **gow2-comb10 (2026-12-23)**: merged into ext gow2-comb10 with `GOW_CD_NATIVE` defaulting to 1 on the Switch (`=0` the
  old path; PC default still 0); checks: comb10 pcq step 5 with `=2`, console session 2 c1 with `=2` (docs/history/status-2026-11.md).

## 2. GoW1's planned order, checked for GoW II
pad / MC **done**; VIF / GIF / DMA register models **done** (the data path is native; what remains is the VIF1 stream
as the VU1 input format, #8, and GIF as the GS frontend's format, #9); SPU2 **C++ model left** (#12); SIF **done**
as registers / DMA (RPC through IOP RAM left, #11); GS memory image **done** (CPU decode left, #5); CDVD **EE side done,
IOP side left** (#13).

## 3. Work packages for three parallel agents (disjoint files)
| package | items | files (only these) | first steps | checks |
|---|---|---|---|---|
| **A: IOP hang closure** | #1, #2 (+ #13's error paths) | `ps2xIOP/src/native/*`, `ps2xIOP/src/emulator/iop_emulator.cpp`, `ps2xIOP/src/emulator/services/iop_rpc.cpp`, new `tools/iop/banks_census.py`, docs/iop-native.md | bank / plugin-table census -> missing grain types (6, 10-19), SMPD fns, record types; transcribe the occurring ones; error-return paths; Switch fail-soft | shadows 0 mismatches, fullcheck full suite IRXCODE 0, NO_IRX forced-decline test, console LOADCHK ok |
| **B: silent drops + oracle compile-out** | #3, then #4 | `ps2xRuntime/src/lib/vu/ps2_vu1_pkt.inl` (stats only), `ps2_runtime.cpp`, `ps2_memory.cpp`, `port/fullcheck/fullcheck.py`, later `CMakeLists.txt` (after gow2-pgo merges, or a new `cmake/oracles.cmake`) | `decl=` in the periodic worker line, `VU1DECL` judge, full fullcheck; then `PS2X_ORACLES=OFF` | fullcheck full suite, console ACCEPT ok + montage, PC oracle build unchanged |
| **C: GS texture / CLUT store on the GPU** | #5 | `gs/gpu/gs_texture_store.*`, a new `gs/gpu/gs_tex_gpu.cpp`, later the texture / CLUT functions of `gs_hw_backend.cpp` and `gs_dk.cpp` | design + check mode in the store first; rebase on gow2-rz before editing `gs_hw_backend.cpp` / the shader table | store check mode 0, storecheck.sh, tees 0 / 121, console paired A/B |

A and B share no file with each other, with gow2-rz or with gow2-pgo (B's CMake step waits for gow2-pgo). C shares
`gs_hw_backend.cpp` / the deko3d table with gow2-rz: its first phase stays in its own files. #6 needs the same files
as gow2-rz and C: after both. #7-#13 are parked (low value or high exactness risk), listed so that nothing is unknown.

## 4. Package B state (agent gow2-vu1vis, ext branch gow2-vu1vis from gow2-comb4 e0079f4)
### Item 3: VU1 declines visible
- **Runtime** (`ps2_vu1_pkt.inl`, `vu1pktGameRun`): `[vu1-decl] runs <n> declined <d> window <w> | k<kind>.r<reason>:<runs>`
  every ~5 s (checked every 4096 runs, printed with 0 too, so a log shows the count was reported). The first 32 declines
  and the first of every kind.reason print `[vu1pkt] run declined #<n>: kind .. reason .. pc .. top .. itop .. dpc ..
  entry .. h216 .. h288 ..`: dpc = the native code's decline pc (`g_famDeclPc`, set by `runFamilyRegs` /
  `runPartTyped`), entry = the header's entry (69.y of the ITOP buffer), h216 / h288 = FNV-1a 64 of the code at the entry
  (the classifier's prefix hashes). `GOW_VU1PKT_DECLDUMP=1`: the whole 16 KB micro program as `[vu1pkt-code]` hex lines
  at the first decline of every (kind, reason, entry), at most 4 programs. Reasons: `Decline` enum + 30 family
  declined (`kFamilyDecl`), 31 undo log overflow (aborts), 32 MSCNT (kind -1). Kind 1 = an entry no known program
  matches (`nrun::kindOf`: "none"; runNativeBody declines with dpc = the entry). `GOW_VU1PKT_DECLDUMP=<n>` (1 = 4, at
  most 16) adds the 16 KB data memory as the run found it (`[vu1pkt-data]`; the family's undo log restored it) and pc /
  top / itop on the begin line: `port/vu1vis/decl2rec.py` turns a log into replay records for tools/vu1/harness (the
  family path starts from zeroed registers, so code + data + those fields are the whole input).
- `vu1pktPrintStats()` stays tool-only: it prints `vu1pkt::stats()`, the counters of `vu1pktRun` (the replay tools),
  not the game path's (`vu1pkt::Game`).
- **fullcheck** VU1DECL judge ([fullcheck.md](fullcheck.md) "VU1 decline check").
- **Found**: the 190-item PC suite of 2026-11-28 declined in two items only: level:ATLAS235 (kind 1 reason 30, 32+ runs
  right after the load) and level:PEGA35 (log gone). Console 2026-12-22 (update_vis1, handheld, runtime clocks,
  `port/vu1vis/c1/`): ATLAS235 load (card `port/fullcheck/cards/st_ATLAS235.ps2`, 150 s) **~60 declined runs/s, all
  k1.r30** (11 835 of 11.5 M runs by the end), from state 9 -> 11 on; the Rhodes load (card `port/pcsx2cmp/cards/rhodes.ps2`)
  and the pad-script fight: **0**. `GOW_WARP` is a PC override (`port/overrides/gow2_overrides.cpp`; the Switch builds
  take gow2_overrides.cpp from the 2026-11-16 runner snapshot, which predates it: test package update_irxwarp1 adds it,
  docs/fullcheck.md "Warp on the Switch"), so PEGA35 stays on the PC queue below.
- **Cause**: one module the native code did not know, entry hash 679e9ed6 (216 bytes, prime count 2), loaded at 7
  addresses (0x28c0 .. 0x3ca0, every 0x350) for top 0 / 341 / 683, ITOP 246. Its loop is two passes deep: pass A at
  entry + 0x18 and pass B at entry + 0x80 are the same code with vf2 / vf3 and vf7 / vf8 swapped, each with its own exit
  (`jalr vi15, vi14`: vi15 = the other pass, B's exit returning to a `b` back to A). Unlit, no divide: position =
  vf20-23 * p + (vf15 + vf12-14 * p) * w (2565a5fa without the divide), w = itof4(2 * the input w word) through ilw /
  mfir, colour itof0(rgba) stored one pass later.
- **Fix** (ext c212cd6): `nwind::loop679e` (ps2_vu1_nat_wind.inl), entry `{0x679e9ed60480b91d, 216, 2}` in
  `nmisc::kEntries` (nrun kind 36: no typed decoder, the family path runs it), loop kinds 34 (pass A, 224-byte hash),
  35 (pass B, 120 bytes), 36 (the `b`, recognised by B's hash 0x68 bytes before it) in `nmisc::loopKind` / `loop`. Not a
  lit-pattern store block (stores b + vi4 - 1 and b + vi4 but not listed in `litPatternKind`: the undo log snapshots).
- **Exactness**: no recording holds 679e, so `port/vu1vis/synth679e.py` (ANY=1) copies its module (from the console
  dump) over the module the first batch of every record of rec_live / rec_g2 names: 7906 records, x86 replay harness
  (`port/vu1vis/hbuild.sh`, `GOW_VU1N_REPLAY_FAMS=3f`): family (misc) 7906 runs, 0 declined, 166 differ, and the same
  166 records differ identically with the known 7137d413 module copied in instead (`ctl7137_any.rec`: synthetic headers
  that end at the fixed code's 0x1340 E bit), so 0 differences that come from 679e; the same on the aarch64 harness (Switch flags, sse2neon, qemu: `HN=vis_a ARCH=arm`). A check on ATLAS235's own data is
  queued for the PC (`GOW_VU1N_RECORD` of the level, then the harness; below).
- **Console check** (update_vis2 = ext c212cd6, NSO md5 5e500f9d, 2026-12-22 22:14, `port/vu1vis/c2/`): the same ATLAS235
  load, 150 s: **0 declined** of 11.4 M runs, ACCEPT / LOADCHK ok, the level draws as before (montage
  `port/vu1vis/c2_run3_montage.jpg`); no `[vu0]` / `[io-generic]` / `[ee-diff]` line in any of the three runs.

### Item 4: oracle emulators compiled out (`PS2X_ORACLES`)
- `ps2xRuntime/cmake/Oracles.cmake` (one `include()` line in ps2xRuntime/CMakeLists.txt after `add_library(ps2_runtime)`),
  default OFF on the Switch, ON on the PC. OFF: `PS2X_ORACLES=0` (PRIVATE to ps2_runtime), PCSX2's EE interpreter
  (`ee_ref/*`) and VU0 / VU1 interpreter (`vu_pcsx2/*`) not built (`ee_diff_none.cpp` answers `ps2InstallEeDiff` /
  `EeWatch` / `EePageWatch`, reporting the env switch), `PS2X_VU1_ORACLE` forced OFF (no `vu1_generado` /
  `vu1n_generado` sources: the recompiled VU1), `ps2_runtime.cpp`: no `m_vu1.execute / resume` (a declined run is
  skipped and counted), no `pcsx2vu1::run` (`GOW_VU1_PCSX2` gone), `executeVU0Microprogram` reports `[vu0] VCALLMS ..
  not run` and seeds the idle result (GoW II has no VCALLMS); `ps2_vu1_pkt.inl`: `GOW_VU1PKT=0` / `GOW_VU1PKT_FALLBACK=1`
  ignored (packet path always); `ps2_memory.cpp`: `readIORegister` / `writeIORegister` keep the EE timers, the DMA
  service and the GS privileged registers (native services) and report + drop everything else (`[io-generic]`, a load
  reads 0) instead of the generic register model.
- **Result** (update_vis1 vs update_comb7, same tree otherwise): ELF text 99.0 -> 68.4 MB, NSO `main` 55 081 792 ->
  39 040 200 bytes (-29 %). Left of `VU1Interpreter`: the constructor / reset / scheduler reset (the register file object
  the stop bits use); `vu1c_gen::*` 9958 -> 0 symbols, `VU1Interpreter::*` 11391 -> 6, `pcsx2vu*` / `eeref::*` -> 0
  (`port/vu1vis/syms_update_vis1.txt.gz` vs `port/mile/syms_update_comb7.txt.gz`).
- Not in this switch (other files / owners): the GS memory image (`GOW_GS_MEMIMAGE`, `gs_texture_store.cpp`), the VIF1
  recorder (`GOW_VIF1_REC`, a recorder, no emulator).

### PC checks queued (PC game runs paused by the user 2026-12-22; run only after the go)
1. PC build of gow2-vu1vis (oracles ON, the PC default): `bash port/vu1vis/pcbuild.sh` (copy of comb4's; needs a seeded
   `ext/PS2Recomp-vu1vis/out/build`, e.g. a copy of `ext/PS2Recomp-gen/out/build`), exe -> `port/vu1vis/bin`.
2. `bash port/vu1vis/pcchecks.sh` (one stage at a time, comb4's gapseq / checks): fight tees RAWCPU=1 / 0 (s3 / s6),
   VCHK=3 + SETCHK (s2), VCHK=4 (s5), menu tee (m), all with `GOW_GPU_MESH=0x3FFF35` and comb4's C flags
   (`GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64`); level tees PEGA50 / BOG80; then
   `fullcheck.py run --quick --redo` and `--only '(level:ATLAS235|level:PEGA35|level:RHOD50|boss:Zeus_Blade_of_Olympus)$'
   --redo` on `port/fullcheck/bin_vu1vis` (state.json backed up / restored, results `port/vu1vis/quick_*`). Expected:
   as comb4 (tees 0 differing, bad 0); VU1DECL on no item (ATLAS235 now native; PEGA35: if it still declines, its
   `[vu1pkt] run declined` line names the entry, then `GOW_VU1PKT_DECLDUMP=8` + `decl2rec.py` for the records).
3. ATLAS235 exactness on its own data: a recording of the level (docs/vu1.md "Exactness check": `GOW_VU1N_RECORD=<file>
   GOW_VU1N_RECORD_EXACT=1`, as rec_live was made) replayed by `/root/vu1h/vis_x` with `GOW_VU1N_REPLAY_FAMS=3f`.
4. The full suite later (`fullcheck.py run`), for VU1DECL on every item.

### Handoff (gow2-vu1vis, 2026-12-22)
- ext gow2-vu1vis (from gow2-comb4 e0079f4): d0bf81a, 2b2b2a2, 58c43a6 (item 3 lines, `PS2X_ORACLES`), c212cd6 (679e9ed6
  native, data dump). Switch builds: update_vis1 (58c43a6), update_vis2 (c212cd6, NSO 39.04 MB) in port/switch/out; not the
  default. Merge candidates for the next combined build: all four commits (`cmake/Oracles.cmake` needs its one
  `include()` line in ps2xRuntime/CMakeLists.txt).
- Merged into the comb8 candidate (ext gow2-comb8 fb1ab6b, update_comb8, 2026-12-23): console ATLAS235 Load 0 declined
  (48 windows, 11.46 M runs), three fights / three more Loads 0 declined; pcchecks.sh is now part of port/comb8/pcq.sh.
- Open: the PC checks above; PEGA35's declines (PC only: no console card for it); a typed (packet-path) form of 679e
  (nrun kind 36 runs on the family path now: native, not the fastest form) if it shows in a profile.
