# GS thread on the GPU (Switch): raw vertices, CLUT loads

Agent gow2-gpu11, 2026-11-16. Ext branch **gow2-gpu11** (worktree `ext/PS2Recomp-gpu11`, from gow2-switch c5e7783).
Scope: the GS thread (`GSThread`, core 0: the deko3d backend `gs_hw_backend.cpp` + `gs_dk.cpp`) that turns the GS
frontend's batches into deko3d draws. The VU1 / mesh side (GSWorker, `GOW_GPU_MESH`) is gow2-gpu10's.

## Where the GS thread's time goes (fight, before)
Console, handheld, default clocks, `[gs-gl]` / `[gs-hw-cpu]` counters (GOW_PERF_DIAG=1) of gow2-nat34's run p1/b1 and
gow2-ee3's run a1 (fight t = 105-330 s, `port/gpu11/gssum.py`): GSThread busy 15.9-17.2 ms/f at 39.5-43.9 fps,
~103 000 converted vertices per frame, ~180 batches (draws) per frame.

| part (per 5 s window, nat34 b1) | ms / 5 s | ms/f | what |
|---|---|---|---|
| vertex kicks (`?` = Op::Kicks) | 1210 | 6.0 | strips / fans: every vertex converted on the CPU (`addVertexC`: offset, double Z division, UV) + indices |
| CLUT loads (`clut`) | 1183 | 5.9 | mostly the pending batch's draw that a palette change flushes (draw_ms 1182) + the load itself (~1.2 ms/f) |
| of which draw() | 1182 | 5.9 | stream 1.5 (vertex upload), pre 1.0 (extent scan), state 0.5, tex 1.4 (texture cache), post 1.3, deko3d 0.7 |
| transfers (`begintx` + `upload` + `texflush`) | 564 | 2.8 | texture uploads into the record store (+ the batch they flush) |
| triangle runs (`vrun`) | 121 | 0.6 | |
| present | 95 | 0.5 | |

PC sampler (gow2-nat34 s1, symbols): submitKicks 3.72, addVertexC 2.77, memmove 2.78, draw 2.41, BeginTransfer 0.62,
CLUT (LoadClut x2 + ClutHash) 1.36 ms/f. Texture swizzle / unswizzle is not a cost here: textures are decoded once
and kept (the texture cache revalidates ~22 per frame, `tex_decodes` ~0); the per-vertex CPU work is.

## Raw-vertex batches (`GOW_GS_HW_RAWVTX`, default on)
A batch of a triangle state (triangles, strips, fans; every triangle path of the backend) keeps the GS vertices
(`GSVertex`, 40 bytes, as the GS stage wrote them) in `pendingRaw`, in exactly the order `addVertexC` would have
converted them, with the same indices. The upload is those bytes; the vertex stage `kVsRawSource` (draw family, variant
key bit 22, its own uber program for failed variants) computes what the CPU computed:
- position: `(x - XYOFFSET/16) + half host pixel` (`precise`, the same two IEEE float operations), then the unchanged
  `pos * uInvSize * 2 - 1`;
- Z: `float(min(double(z & mask) / zmax, 1))` with integer arithmetic. z is an integer 0..2^32-1 (the double's two
  words are decoded in the shader); for Z24 / Z16 `z / (2^n - 1)` is z repeated in n-bit blocks, so the float's 24
  significant bits and the round bit are read from a 64-bit window of that expansion (no tie is possible: the tail
  never ends); for Z32 the CPU's `zmax` is the float `4294967295.0f` = 2^32, so the result is z * 2^-32 rounded to
  nearest even. `port/gpu11/ztest/ztest.c` runs the shader's functions (same 32-bit operations) against the CPU
  formula for **every** z of Z16, Z24 (plus 5000 past the mask) and all 2^32 of Z32: **0 mismatches**;
- inverted depth (`zInverted` targets) as `1 - z` in the shader instead of a flipped CPU copy;
- FST texel coordinates `u / 16` (exact), colour / STQ passed through; the sprite clamp range constants.

`draw()` reads converted vertices only in a few places. With a raw batch they are handled so that nothing changes:
the drawn extent (`usedW` / `usedH`) is the conversion of the largest raw x / y (the conversion is monotonic), the
alpha-test plan reads the vertex alpha of the raw vertices (template), the fail-split depth range converts Z on the
CPU, a split batch is regrouped as raw vertices. Batches that need the converted list are converted on the CPU first
(`rawNeedsCpu` -> `materializeRaw`, then the old path): COLCLAMP = 0 (shadow-volume wrap groups, barrier runs),
`isZInversion`'s state, the debug dumps / traces, `GOW_GS_HW_RAWCPU=1` (all). Counters: `[gs-hw-raw] gpu_batches
gpu_verts cpu_batches cpu_verts` every 5 s (GOW_PERF_DIAG).

**Direct batches** (`GOW_GS_HW_RAWDIRECT`, default on, deko3d only: `Api::BufferCpu`): a raw batch whose state needs
no CPU read of its vertices (`rawDirectOk`: no CPU path, no vertex-alpha test plan, no fail split, no check) is written
straight into the vertex stream as it arrives (`directReserve`; a full stream is orphaned and the batch's vertices
move along), one copy from the GS stage's chunk instead of two; `draw()` then streams nothing.
**Bulk runs** (`GOW_GS_HW_RAWBULK`, default on): after a strip / fan run's first triangle the rest of the run is
appended in one copy; the batch then holds vertices no triangle uses (never-drawn ADC kicks), is always drawn indexed,
its extent covers only the used vertices and the CPU path compacts it back in first-use order (= the old list).
**CPU-cached streams** (`GOW_DK_CACHED_STREAM`, default on): gs_dk allocates the backend's STREAM_DRAW vertex / index
buffers (>= 1 MiB) in CPU-cached memory and writes the cache lines back after every write (`BufferSubData`,
`Api::BufferFlush` for direct batches): writes into the uncached stream ran at ~2 GB/s (sampler: memmove 2.5 ms/f).
**Timing**: the per-batch clock reads of `[gs-hw-cpu]` (~10 per batch, ~0.5 ms/f) only with GOW_PERF_DIAG.

**Check mode** `GOW_GS_HW_RAWCHECK=<n>`: every n-th raw batch also goes through a compute replica of the raw stage
(`kRawCheckCsHead` + the shared `kRawConvGlsl` + `kRawCheckCsMain`, family `rawcheck`): position, Z (after the
inversion), UV, an STQ hash, colour; read back at once and compared bit for bit with the CPU conversion
(`[gs-hw-rawcheck] frames batches verts bad fields=...` every 5 s, the first 32 differing vertices as `diff` lines).
A first version wrote the results from the vertex stage itself (storage buffer 3); both versions faulted the GPU queue
(deko3d error at the next submit, Atmosphère reports `port/gpu11/crash/`). **Cause of the compute version's fault
(gow2-gpu14)**: gs_dk made its queue with `DkQueueFlags_Graphics` only (compute only with `GOW_DK_COMPUTE`), so the
check's `dkCmdBufDispatchCompute` ran on a queue without a compute engine; `Device::checkQueueErrors` aborted at the
readback's submit (symbolised stack: rawCheckDraw -> GetBufferSubData -> retire). gs_dk now adds `DkQueueFlags_Compute`
when `GOW_GS_HW_RAWCHECK` (or `GOW_DK_COMPUTE`) is set, `DispatchCompute` is a no-op on a queue without it, and
`MemBarrier` is `DkBarrier_Full` (Primitives does not wait for dispatches). Normal runs keep the graphics-only queue.

## CLUT loads
- `GSTextureStore::LoadClut`: the source words of the last loads read from the records are kept per (CBP, CPSM, CSM,
  width, entries, COU/COV) while the store is unchanged (`m_gen`, the same validity as the resolved-block cache); a
  hit skips the source reads (`GOW_GS_CLUT_WORDS=0`: off). Loads from a render target (`clutFromTarget`) are not cached.
- `ClutHash` (palette / texture cache key): four independent 64-bit lanes instead of one 512-step FNV chain.

## Shaders
`tools/switch/dk_shaders.py` compiles the raw stage (`kVsRawHead` + `kRawConvGlsl` + `kVsRawMain`) into the draw family
(draw family) and the check compute shader (family `rawcheck`); 93 shaders, 0 failed; regenerate the table after any change of the GLSL (docs/switch.md "Build").

## Console results (handheld, default clocks EMC 1331 / GPU 307, fight t = 105-330 s, `port/gpu11/gssum.py`)
| run | build | GSThread ms/f | fps | verts/f | notes |
|---|---|---|---|---|---|
| s1 Pb (sampler) | default update_ee2b | 18.11 | 42.6 | 105 700 | sampler: submitKicks 3.66, addVertexC 2.50, memmove 2.50, draw() 2.17 |
| s1 1y (sampler) | update_gpu11a (raw + bulk + CLUT) | 14.93 | 41.6 | 115 600 | memmove 4.65 (bulk copy 1.8 + stream 1.95), submitKicksBulk 1.19, draw() 1.54 |
| s2 1y (sampler) | update_gpu11b (+ direct) | 14.55 | 44.6 | 116 200 | memmove 3.97 (direct copy into the uncached stream 2.49) |
| s2 1b / 1b_2 | update_gpu11b | 12.23 / 14.57 | 45.8 / 39.8 | 92 300 / 125 200 | |
| s2 Pb / Pb_2 | default | 18.11 / 15.61 | 41.2 / 45.4 | 111 600 / 90 000 | |

| s5 1y (sampler) | update_gpu11d (+ cached streams, compute check, timing gated) | 14.19 | 43.8 | 113 600 | memmove 3.17 (the bulk copy from the stage chunk 1.88: the read of the other core's data is the limit), armDCacheFlush 0.66, draw() 1.49, submitKicksBulk 1.23 |
| s5 1b / 1b_2 | update_gpu11d | 12.53 / 13.93 | 47.0 / 40.4 | 99 100 / 116 500 | |
| s5 Pb / Pb_2 | default | 15.59 / 17.01 | 45.5 / 43.9 | 90 500 / 101 900 | |

| f1 1b / 1b_2 (max clocks) | update_gpu14a (= gpu11d + the compute-queue fix, on gow2-switch f0563e8, inputs-ee2) | 10.84 / 12.16 | 46.9 / 44.3 | 92 200 / 113 200 | full check, every phase ACCEPT ok |
| f1 Pb / Pb_2 (max clocks) | default update_ee3i | 17.35 / 13.69 | 42.4 / 44.1 | 118 400 / 84 800 | |
| f2 1b / 1b_2 (default clocks) | update_gpu14a | 12.82 / 13.08 | 42.4 / 44.2 | 108 900 / 116 700 | |
| f2 Pb / Pb_2 (default clocks) | default update_ee3i | 17.98 / 16.73 | 37.6 / 42.5 | 117 300 / 106 700 | |

gow2-gpu14 full check of update_gpu14a (main md5 3168d5ee029eb6d833e27297929895a0, gow2-gpu14 = gow2-gpu11 + merge of
gow2-switch f0563e8 + the compute-queue fix; logs port/gpu14/f1, f2, not in git): phases `M M 1 2 3 1b Pb Pb 1b` (max
clocks) and `1b Pb Pb 1b` (default clocks) all ACCEPT ok, screenshots right, default restored + md5 read back.
Fight GSThread **11.50 vs 15.52 ms/f (max), 12.95 vs 17.36 (default clocks, -25 %)**, gameplay 9.0 vs 11.9; fps
45.6 vs 43.3 (max), 43.3 vs 40.1 (default clocks): within the scene spread (GSWorker-bound).

Candidate **update_gpu14b** (main md5 6678f58048688014e554d44c5c4325b8, gow2-gpu14 25640a0 = the same GS code on
gow2-switch 07dfbc9, inputs-ee2; logs port/gpu14/g1, g2, not in git), paired against the default update_iopn40a:
`M M 1 2 3 1b Pb Pb 1b` (max) and `1b Pb Pb 1b` (default clocks) all ACCEPT ok, default restored + md5 read back, SD =
logs / users / lang. Fight GSThread **11.03 vs 15.51 ms/f (max, -29 %), 12.41 vs 15.43 (default clocks, -20 %)**,
gameplay 9.0-9.4 vs 12.0-12.9; fps 46.6 vs 44.6 (max), 44.5 vs 45.4 (default clocks): unchanged within the noise.

Paired A/B against the default (order 1b Pb Pb 1b, default clocks): update_gpu11b (s2) GSThread **13.40 vs 16.86
ms/f (-3.46)**, update_gpu11d (s5) **13.23 vs 16.30 ms/f (-3.07, -19 %)**, gameplay ~-1.7 ms/f; fps unchanged within
the scene noise (GSWorker 19-23 ms/f busy is the frame limit, docs/profile.md). The raw runs upload ~10 % more
vertices (unused bulk vertices are counted). Pictures: every raw run's screenshots (menus, intro, Rhodes deck, the
fight) look right. Default restored and md5 read back after every session; SD switch/gow2 = logs, users, lang.

## Exactness
- By construction: the raw stage computes the CPU's values with the same IEEE single operations (position, `precise`),
  exact integer arithmetic (Z; exhaustive CPU test of the shader's integer code: 0 mismatches over all Z16 / Z24 /
  Z32 values) and exact scalings (UV); colour / STQ are the same bytes; the CPU path is kept wherever draw() reads
  vertices. The variant program pairs the same fragment shader with the raw stage.
- **Verified on the GPU (gow2-gpu14, console c1, update_gpu14a, `GOW_GS_HW_RAWCHECK=4`, max clocks)**: movie phase M
  26 506 checked batches / 14.5 M vertices, fight 1b 177 733 batches / 103.6 M vertices: **bad = 0** in every field
  (position, Z after inversion, UV, STQ hash, colour), full = 0; both phases ACCEPT ok. The check mode is debug only
  (GOW_GS_HW_RAWCHECK unset in every normal run); the shipped path never runs it.

## GSWorker idle in fights (short analysis, gow2-gpu14)
Console d1 / d2 (update_gpu14a, fight, max clocks; logs port/gpu14/d1, d2, not in git), worker idle ~2.2-2.5 ms/f:
- `PS2X_GS_WORKER_DIAG=1`: after boot the EE **never waits for the worker** (no `[gs-worker:sync]` wait in the fight;
  `sceGsSyncPath` / CSR syncs only at boot). The kick path has no queue back-pressure (jobs are appended, the worker
  is woken).
- `GOW_EE_SAMPLE=1000` (`[ee-wait]`): the EE's ~9.6 ms/f of idle is all scheduler pacing sleeps (cause 7, ~600 / s):
  the game's own wait for its "DMA / GS done" flag, run on the 1/16-field pacing grid (1/64 since gpu-sh6, `GOW_EE_PACE_STEPS`, gpu-mesh.md section 17); the GS FINISH posts an
  ExternalWake, so the EE wakes as soon as the stage processed the FINISH.
- So the gap is the game's frame structure: it waits for frame N's display list to finish (FINISH) and then does its
  own work before kicking N+1's chain; the worker idles in between. No runtime queue / sync lever fills it (a deeper
  `PS2X_GS_SYNCPATH_DEPTH` acts on a call the fight does not make); it would need the game to kick earlier (a native
  frame loop change) — not pursued. `port/gpu14/trace_gaps.py` (gap histogram from `PS2X_GS_WORKER_TRACE=<s>`) is ready
  if the gap's EE side is ever needed in detail; not run (fewer console runs, user 2026-11-17).

## Pulled runs (`GOW_GS_HW_PULL`, default on; gow2-gpu20, ext branch gow2-gpu20)
Step 1 of the milestone below. A strip / fan run (`Op::Kicks`) is no longer walked by the GS thread:
- **GS stage**: while it appends a run's kicks (`m_kicks`, fast PACKED path and `vertexKick`), `GS::noteRunKick` keeps
  the run's drawn extent (largest x / y of the three vertices of every drawing triangle: strip `i-2, i-1, i`, fan
  `0, i-1, i`) and its drawing kicks in `GSKickRunInfo`; `GSRasterBackend::SubmitKicksRun` hands it over with the
  vertices (`Op::Kicks` = serial, info, vertices). Backends without their own version call `SubmitKicks`.
- **GS thread** (`GSHwBackend::Impl::submitKicksRun`): submit()'s state part once per run (shuffle flush, format /
  view checks, `beginPending`); when the batch is raw and `pullOk` (no CPU path, no vertex-alpha / fail-split plan, not
  ATST NEVER, CT32 / CT24 target) the whole run is appended as it came (direct batches: one copy into the stream) and
  recorded as a segment `PullSeg{idxPos, first, count, fan}`; extent and triangle count come from the info. No window
  walk, no indices, no extent loop. Strip runs that follow each other in the batch's vertices are one segment: every run
  starts with the two window vertices (kick 0), so the joining triangles do not draw. Everything else (state rejected,
  16-bit targets, CPU-path states) takes the old triangle path.
- **GPU**: `kVsPullHead` + `kRawWordsGlsl` + `kRawConvGlsl` + `kVsRawMain` (renamed `rawMain`) + `kVsPullMain`, variant
  key bit 23. One instance per triangle (`DrawArraysInstanced(3, count - 2)`), three per-instance attribute sets (raw
  words: uvec4 uvec4 uvec2) at vertex `first + m`, `+ 1`, `+ 2` (a fan's corner 0 at `first`, divisor 2^30); corner
  `gl_VertexID % 3` is decoded (`rawFromWords`) and converted by the unchanged raw stage; when corner 2's kick is 0 all
  three corners go to one point outside the clip volume (no fragments). Same triangles, same corner order (corner 2 =
  the provoking vertex) as the CPU's indices.
- `draw()`: the indexed triangles of the batch before each segment's `idxPos`, then the segment (`drawPulled`, program
  switch raw <-> pull). A pulled batch that needs a CPU path after all (`GOW_GS_HW_RAWCPU`, the GL timer) is expanded
  into the old index list (`expandPull`) first. deko3d (`gs_dk.cpp`): 12 vertex attributes (was 8), per-attribute
  divisors, a pointer past the first vertex moves the binding address (the attribute offset field has 14 bits),
  `dkDrawArraysInstanced`; GL: `glVertexAttribDivisor`, `glDrawArraysInstanced`.
- **Check** (`GOW_GS_HW_RAWCHECK=<n>`): the check compute shader decodes through the same `rawFromWords` and reports the
  kick flag as its 8th field (was the vertex number); for pulled batches the GS thread also keeps the GS's own
  triangles of every pulled run (`GSRasterBackend::ExpandKicks`) and compares them vertex by vertex with what the
  segments draw (`pullCheck`), and each run's stage extent / triangle count with those triangles.
  `[gs-hw-pull] runs verts tris segs batches fallback checked_tris bad_batches bad_info bad_range` (bad_* must be 0).
- **Verified**: PC GL (port/gpu20 p1, fight, `GOW_GS_HW_RAWCHECK=4`): pulled triangles compared 0 bad, extent / count
  0 bad, fallback 0 (the PC GPU's raw check shows 1-ulp Z24 differences in the conversion itself, unchanged code; the
  console, the target, has none). **Console c1** (update_gpu20a, main md5 4514d018bf0b79baeaa15851b3ae8dc1, max clocks,
  phases M + 1b): raw check 185 000 batches / 110 M vertices **bad = 0** in every field (incl. the shared word decode
  and the kick flag), pulled triangles **74.7 M compared, 0 different**, run extents / counts 0 bad, partial ranges 0,
  fallback 0; both phases ACCEPT ok, screenshots right. A fight batch averages ~5 segment draws (~16 runs, ~470
  triangles).

**Full check of update_gpu20a** (ext gow2-gpu20 17435db on gow2-switch 1645c95, inputs-ee2; logs
port/gpu20/f1, f2, not in git) against the default update_iopn42c: `M M 1 2 3 1b Pb Pb 1b` (max) and `1b Pb Pb 1b`
(default clocks) all ACCEPT ok, default restored + md5 read back, SD = logs / users / lang. `port/gpu11/gssum.py`:

| phase | GSThread ms/f fight (test vs default) | draw part | GSStage | fps fight | GSThread gameplay |
|---|---|---|---|---|---|
| max clocks 1b / 1b_2 vs Pb / Pb_2 | 10.86 / 11.01 vs 11.79 / 11.10 | 4.9-5.0 vs 4.0-4.3 | 13.6-13.8 vs 12.4-13.5 | 44.9 / 45.1 vs 43.4 / 45.9 | 8.4 vs 9.0-9.7 |
| default clocks 1b / 1b_2 vs Pb / Pb_2 | 11.55 / 12.33 vs 13.70 / 11.89 | 5.1-5.6 vs 4.4-5.2 | 14.0-15.5 vs 13.0-15.7 | 46.0 / 41.9 vs 39.1 / 44.8 | 10.5 vs 9.4-9.6 |

Fight GSThread **-0.5 ms/f (max), -0.9 ms/f (default clocks)** on average; the walk / index / extent work is gone but
`draw()` grew ~0.7-1 ms/f: per segment 18 attribute calls (9 pointers + 9 divisors), deko3d's vertex-state compare and
rebind, and two program switches per pass. Gameplay at default clocks slightly worse (10.5 vs 9.5). fps unchanged
(GSWorker-bound, 20-23 ms/f). Optimisation left (user order: move first, optimise after): fixed attribute pointers +
`firstInstance` as the segment base (one Draw per segment, no rebind; needs deko3d's base-instance fetch confirmed on
the console with the check), no switch back to the raw program at the end of a pass, merge fan runs.

### Base-instance segments (gow2-gpu25, ext branch gow2-gpu25)
- Four vertex arrays with **fixed** attribute pointers, made once: `vaoPull[ring * 2 + fan]`, corner c's three words at
  `c * 40 + k * 16`, divisor 1 (a fan's corner 0: 2^30, so every instance reads the segment's first vertex). A segment is
  one `DrawArraysInstancedBaseInstance(TRIANGLES, 0, 3, count - 2, base)` with base = the segment's first vertex (batch
  segments: + the batch's stream position). No attribute calls per segment, the vertex array is bound only when strip /
  fan / ring changes. GL 4.2 `glDrawArraysInstancedBaseInstance`; deko3d passes it as `dkCmdBufDraw`'s firstInstance
  (instanced attribute index = firstInstance + instance / divisor, as GL).
- `pullFirst`: a pulled batch whose first segment comes before any indexed triangle binds the pull program / vertex
  array directly; drawPulled no longer switches back to the raw stage at its end (draw() sets the stage up per batch).
- Check (`GOW_GS_HW_RAWCHECK=<n>`), new part `pullGpuCheck`: every segment of a checked batch is drawn once more with
  `kVsPullCheckMain` (same vertex arrays and base instance, nothing rasterised), which writes each (instance, corner)'s
  10 fetched words into storage buffer 2 (deko3d binds SSBO 2 for the vertex stage in that draw); the CPU compares them
  with the vertex the CPU indices name. `[gs-hw-pull] ... gpu_checked gpu_bad_batches gpu_full` (gpu_bad must be 0). This
  is what proves deko3d's base-instance fetch on the console.

### Run ring (step 2, gow2-gpu25, `GOW_GS_HW_RING`, default on where pulled runs are on)
- The hw backend owns a 2^19-vertex (20 MB) buffer `ringVbo`. deko3d: its CPU-cached storage itself is the ring
  (`ringCpu`); GL (PC oracle): a host array, each run uploaded into ringVbo with BufferSubData when the GS thread takes it.
- Producer (`GSThreadedBackend::SubmitKicksRun`, GS stage thread): asks the ring once (`KickRing`, on the worker), then
  writes each run into the ring (contiguous; a run that would cross the end starts at slot 0; runs > capacity / 8 use the
  old `Op::Kicks`) instead of into the queue chunk, and queues `Op::KicksRing` (serial, info, position, count). Positions
  count vertices and only grow; `retired` (atomic, written by the GS thread) is where writing may continue. Full ring:
  the producer queues `Op::RingIdle`, publishes and waits (yield) for `retired`.
- GS thread (`submitKicksRun(..., ringPos)`): reads the run in place (all CPU paths read the ring), flushes it out of the
  CPU cache (`BufferFlush`, DC CVAC by VA) and records a ring segment (`PullSeg::ring`, first = ring slot) instead of
  copying it into the batch's stream: the ~1.9 ms/f run copy is gone. `ringRetire` (after every batch): safe position =
  min(last run taken, the pending batch's first ring run); deko3d retires it once the GPU serial that was open at that
  time completed (`GpuSerialOpen` / `GpuSerialDone`, fences polled every 16th batch or when half the ring is in use);
  GL retires at once (an upload is ordered after the draws before it). `RingIdle`: flush the batch, `Finish`, retire all.
- Fallback (a pulled batch that needs a CPU path): the ring runs are appended to the batch's vertices and drawn as before.
- Checks: pullCheck / pullGpuCheck read ring segments from the ring; `[gs-hw-pull] ... ring_runs ring_verts ring_segs
  ring_idles ring_fallback ring_ahead`.

**Verified on PC GL** (port/gpu25/run.sh, 330 s, title -> fight, `GOW_GS_HW_RAWCHECK=4`; logs port/gpu25/runs/, not in
git): base instance alone (ext 33d0fd7): 58.2 M pulled triangles compared 0 bad, GPU fetch check 260 M (instance,
corner) fetches 0 bad, extent / count / range 0 bad, fallback 0. With the ring (ext 459bdee): 60.7 M triangles 0 bad, 269 M
fetches 0 bad, 9.5 M ring runs, ring_idles 0, fallback 0. (The raw compute check still shows only the known PC 1-ulp Z
differences, field 2; with the ring it covers only the batches' own vertices, the ring vertices' words are covered by
the fetch check.)

**Console check c2** (update_gpu25b, main md5 1d250fb67839c92d6cefd08ace993cad = ext e7b95ac, `GOW_GS_HW_RAWCHECK=4`,
phases M + 1b, max clocks; logs port/gpu25/c2, not in git): both ACCEPT ok; pulled triangles 83.7 M compared 0 bad,
**GPU fetch check 365.6 M (instance, corner) fetches 0 bad** (deko3d's base-instance fetch and the ring's cache flush
confirmed), 11.4 M ring runs in 1b, ring_idles 0, fallback 0, raw check 0 bad; default restored (md5 read back).
The fetch-check vertex shader needs its deko3d build: tools/switch/dk_shaders.py lists it in the draw family (the table
`gs_dk_shaders_gen.cpp` regenerated in the branch, 95 shaders).

**Timing t1** (update_gpu25b vs the default update_gpu20m, `1b Pb Pb 1b`, default clocks, handheld; logs
port/gpu25/t1, not in git; `port/gpu11/gssum.py`, `tools/switch/profsum.py`), fight t = 105-330 s, test 1b / 1b_2 vs
default Pb / Pb_2:

| | GSThread ms/f | draw part | GSStage gs_ms | GSWorker job ms/f | GameThread busy ms/f | fps |
|---|---|---|---|---|---|---|
| fight | **8.70 / 9.11 vs 10.95 / 11.80** | 3.9-4.1 vs 4.9-5.4 | 13.6 / 15.2 vs 13.8 / 15.7 | 19.7 / 22.9 vs 19.8 / 21.6 | 11.5 / 11.8 vs 11.6 / 12.1 | 45.8 / 40.0 vs 45.7 / 42.1 |
| gameplay | 6.67 / 6.62 vs 8.43 / 8.43 | 3.0 vs 3.9 | 11.0 / 11.3 vs 11.2 / 11.4 | 15.1 / 15.0 vs 14.9 / 14.8 | 9.9 vs 10.0 | 50.2 vs 50.7 |

GSThread **-2.5 ms/f in fights (-22 %)**, -1.8 ms/f in gameplay: the run copy and the per-segment attribute calls are
gone. GSWorker / GameThread / fps unchanged (the fight frame is GSWorker-bound). Both 1b ACCEPT ok; default restored
and md5 read back.

### Packed runs (step 3, gow2-gpu25, `GOW_GS_PACKRUN` / `GOW_GS_HW_PACK`, default on where the run ring is on)
The GS stage no longer decodes the PACKED loops of strip tags: it copies them into the run ring as they came and the
vertex stage decodes them. Shared definitions: `ps2xRuntime/include/runtime/gs/gs_packed_run.h`.
- **Layouts** (`GSPackedLayoutFrom`): one XYZ2 per loop and it is the last register; before it ST / RGBAQ / UV / NOP,
  each at most once; ST before RGBAQ when both are there (the vertex's Q is then that loop's ST Q, 0 -> 1). Measured on
  PC (`GOW_GS_PACKDIAG=1`, title -> fight, fast-path kicks): `ST NOP RGBAQ XYZ2` 46.6 %, `ST RGBAQ XYZ2` 41.5 %,
  `XYZ2` alone 10.0 %, `RGBAQ XYZ2` 0.7 %, `NOP RGBAQ XYZ2` 0.3 %, `ST XYZ2` 0.2 %: 99.2 % qualify. The rest (several
  XYZ2 per loop: `RGBAQ UV XYZ2 UV XYZ2 ...`, `RGBAQ ST XYZ2 ST XYZ2`) keep the decoded path. No XYZF2 in strip tags.
- **GS stage** (`processPackedUnitsFast` -> `GS::packedPart`): at a loop start of an eligible strip tag, either a
  strip that starts there (empty window: the part starts with this loop; the run state is taken as vertexKick takes it
  at a first drawing kick) or a strip going on (window full, the run open, two whole loops of this tag before it in the
  buffer: the part starts two loops back, those two were already kicked as decoded vertices). The rest of the tag's
  whole loops in the buffer (at least 4 after the window) become one part: the run so far is submitted, the part goes
  out (`SubmitPackedRun`) with the extent / drawing kicks computed from the XYZ2 words (noteRunKick's rule) and the
  constants (the registers the layout does not write); then the registers become the last loop's, the window its last
  two vertices (decoded), m_kicks a run holding only that window (`m_kicksPrologue`: dropped when nothing drew after it).
- **Ring** (`GSThreadedBackend::AppendPackedRingLocked`): a constant block (64 B: RGBAQ / ST / UV forms + fog, Q,
  qFromSt; padded to whole loops; the registers the layout writes are zero there) then the loops, copied as they came,
  at a multiple of the loop size in the ring buffer (the draw's base instance is the block's loop index); right after
  the previous part when that was the last ring write. The part's first two loops get ADC set in the copy, and every
  qword of the constant block has bit 15 of word 3 set: a triangle ending on them never draws, so parts back to back
  with equal constant blocks are one segment (merged by the GS thread, `pack_merged`). Op `PackedRing`.
- **GS thread** (`submitPackedRing`): the same checks as a pulled run (else the part is decoded on the CPU,
  `GSPackedDecode`, and goes the old way: `pack_fallback`), flush / upload of the part's bytes, a ring segment with
  `pack` = the layout's vertex array (`packVaoFor`: 13 attributes, stride = the loop size; per corner XYZ2 / ST / RGBAQ
  / UV qwords, the ones the layout does not write and the misc qword from the constant block with divisor 2^30).
  drawPulled switches the program with the segment kind (variant key bit 24, `kVsPackHead` + `kVsPackMain`: the loop's
  qwords -> the GSVertex words `GSPackedDecodeWords` builds -> the pulled stage's `rawFromWords` + `kVsRawMain`).
- **Checks**: `GOW_GS_PACKRUN=2` (stage): no parts; every fast-path kick a part would have held is compared with
  `GSPackedDecode` (`[gs-stage-run] pack_check / pack_diffs`). `GOW_GS_HW_RAWCHECK=<n>`: packed segments are drawn once
  more with `kVsPackCheckMain` (the decoded words per (instance, corner) into SSBO 2), compared with
  `GSPackedDecodeWords` (`[gs-hw-pull] pack_gpu_checked / pack_gpu_bad`); pullCheck / bad_info cover the triangles and
  the extent (reference: ExpandKicks over the CPU decode).
- deko3d: tools/switch/dk_shaders.py lists both vertex shaders in the draw family (table regenerated, 97 shaders);
  gs_dk's `kMaxAttribs` is 16 (the packed stage has 13 attributes).

**Verified on PC GL** (ext 00ccdc4, port/gpu25/run.sh 330 s, title -> fight; logs port/gpu25/runs/pk3, pk4, not in
git): `GOW_GS_PACKRUN=2` 661 M kicks compared, 0 diffs; `GOW_GS_HW_RAWCHECK=4` 93.3 M pulled triangles 0 bad,
bad_info / bad_range 0, GPU fetch check 436 M (instance, corner) 0 bad, of them 413 M decoded by the packed stage;
8.9 M parts / 606 M loops, 7.9 M of them merged into the segment before, 3.7 % of parts decoded on the CPU
(pack_fallback: the pulled-run conditions), fallback / ring_idles 0 (raw compute check: only the known PC 1-ulp Z
field). The first version (parts only for running strips, ext before 00ccdc4, run pk1) never merged: each tag's first
three loops stayed a decoded ring run between the parts (segments x17).

**Console check c3 + timing t2** (update_gpu25c, main md5 550eea576fcc17aeb2e74eacfd932edb = ext 00ccdc4, agent gpu-gs3,
2026-11-21, handheld, default clocks; logs port/gpu25/c3, t2, not in git; `port/gpu11/gssum.py`, `tools/switch/profsum.py`):
c3 (`M 1b`, `GOW_GS_HW_RAWCHECK=4`): both sessions ACCEPT ok, 72.6 M checked triangles, 335 M GPU fetches (319 M by the
packed stage) 0 bad (pack_gpu_bad / gpu_bad_batches / bad_batches 0). t2 (`1b Pb Pb 1b`, test 1b / 1b_2 vs the default
update_gpu25b Pb / Pb_2):

| | GSThread ms/f | GSStage gs_ms | GSWorker job ms/f | GameThread busy ms/f | fps |
|---|---|---|---|---|---|
| fight | 10.1 / 10.4 vs 9.0 / 8.8 | 8.9 / 9.2 vs 14.6 / 14.1 | 19.3 / 19.4 vs 21.4 / 21.7 | 11.3 / 11.4 vs 11.7 / 11.6 | 45.3 / 45.2 vs 42.5 / 42.1 |
| gameplay | 9.8 / 10.3 vs 6.6 / 6.6 | 8.0 / 8.1 vs 10.9 / 11.0 | 15.1 / 15.4 vs 14.8 / 14.9 | 9.7 / 9.8 vs 9.8 / 9.9 | 44.7 / 44.3 vs 49.5 / 50.8 |

Step 3 moves work from the GS stage to the GS thread: fights gain ~3 fps (their runs per frame also differed between the
sessions), gameplay loses ~6 fps (GSThread-bound). **Decision (coordinator, 2026-11-21): step 3 stays out of the default**;
no GSThread investigation for now (the GPU mesh path removes most of the PACKED vertices; candidates if it comes back:
the 64 B per packed vertex upload with the NOP padding, the per-part draw set-up).

## Next milestone (design): strip / fan runs decoded and assembled on the GPU (step 1 built: "Pulled runs")
What is still CPU per-vertex graphics work in a fight (f1 1b, per frame): GSStage ~12 ms/f, of it the PACKED decode of
~108 000 vertex kicks (93 % already in `processPackedUnitsFast`: one `GSVertex` of 40 B per XYZ2 / XYZF2, built from the
current RGBAQ / ST / UV / Q) and the append into `m_kicks` + the Kicks op (`AppendKicksLocked`, a second copy);
GSThread: the copy of each run into the vertex stream (~1.9 ms/f) and `submitKicksBulk`'s window walk / index /
extent loop (~1.2 ms/f); ~2 500 runs / frame, ~43 vertices per run.
Plan, in exact steps (each with the check mode, `GOW_GS_HW_RAWCHECK`-style, before the next):
1. **Vertex pulling for runs**: draw a run's triangles without CPU indices: a non-indexed draw of 3 x (n - 2) vertices;
   the vertex stage reads raw vertex `j` from a storage / vertex buffer (strip: tri + {0,1,2}; fan: {0, tri+1, tri+2})
   and emits a degenerate (all three corners at one point: no fragments) when `kick` of the triangle's last vertex is
   0. Same triangles, same corner order (= the provoking vertex of the CPU indices), so the same pixels. The extent
   (`usedW` / `usedH`) must stay the used vertices' maximum: computed by the stage while it builds the run (it holds
   every x / y) and carried in the Kicks op. Removes the window walk / index generation; a batch becomes a list of
   (first vertex, count, fan) records, one multi-draw per batch.
2. **Runs written once**: the stage writes a run's vertices straight into a GPU-visible ring (CPU-cached deko3d
   memblock owned by gs_dk, handed to the stage through the backend at start) instead of `m_kicks` + the Kicks
   op; the op carries the ring offset. The GS thread flushes the range (DC CVAC by VA works from its core) and records
   the draw: no copy. Ring space is reused after the fence of the submit that drew it (GS thread publishes a
   retire position, the stage blocks only on a full ring). Batches that need the CPU path read the ring (cached).
3. **PACKED decode on the GPU** (optional after 1-2): for regular vertex tags (REGS from {ST, RGBAQ, UV, XYZ2,
   XYZF2, NOP}, one XYZ per loop) the stage copies the tag's qwords and the carry-in registers (R G B A Q S T U V fog,
   the latched ST Q) instead of decoding; the vertex stage decodes vertex `i` from qword `i * nreg + k` with the
   same operations as `processPackedUnitsFast` (`x = u16 / 16`, Z24 + fog from XYZF2, Q latch / 0 -> 1 rule).
   Changes the stage's per-vertex cost from decode + 40 B store to a 16 B x nreg copy.

## Open / next
- The remaining copy: the GS stage's chunk -> stream copy (~1.9 ms/f) is bound by reading the stage thread's data;
  letting the stage write kicks straight into GPU memory would remove it (frontend change).
- Smaller GSThread items left: draw() 1.5, submitKicksBulk 1.2 (window walk + kick flags), BeginTransfer 0.6, CLUT
  loads ~1.2 (GSHwBackend::LoadClut's array copies, the store's reads), texture record hashing ~0.6 ms/f.
- Builds: update_gpu11z (= the default rebuilt, md5 fc12db4c, symbols), a, b, c, d (port/switch/out/, symbols
  port/gpu11/syms_*.txt.gz; ELFs WSL /root/elf_update_gpu11{b,c,d}.elf; private build copies /root/src-gpu11,
  /root/gpu11-switch-build).

## What still reaches the GS thread as CPU vertices (census, agent gpu-spr, 2026-11-27, PC)
`GOW_GS_HW_PRIMCEN=1` (ext gow2-sh e44d76c and later; off by default, the tee's shadow renderer not counted): every 10 s a
`[gs-hw-cen]` line per backend entry and primitive kind (calls, items = vertices or primitives, wall time of the calls
on the GS thread, flushes they trigger included), and the frontend's sprite runs by state (`run sprite state <bits>`:
1 TME, 2 FST, 4 linear filter, 8 the texture is a render target, 16 ABE, 32 alpha test). Entries: `run` = the GS
frontend's assembled primitives (SubmitRun: sprites / lines / triangle lists, every corner converted on the CPU by
spriteVerts / lineVerts / addVertex), `pulled` / `kicktri` = a strip / fan run drawn pulled (GPU) or through the
triangle path, `mesh` / `meshcpu` = a GPU mesh command drawn on the GPU or expanded on the CPU.

PC fight (run port/gen/runs/spr_f1, Switch default mesh mask 0x3FFF35, gow2-sh with the part2 sprites / lines merged,
60 fps, per 10 s, t = 175-330 s):

| entry | calls | items | GS thread ms | note |
|---|---|---|---|---|
| mesh strip / fan | 1.09 M / 5.6 k | 94.8 M / 2.8 M vertices | 952 / 14 | GPU (VU1 kinds on the mesh path) |
| mesh sprite / line | 52 / 103 | 15 k / 4.7 k | 0.2 | GPU (part2 forms 4 / 5) |
| **run sprite** | **33.6 k runs** | **278 k sprites** | **253** | **CPU: the frontend's sprites (HUD, text, full-screen passes)** |
| **meshcpu strip** | **30.3 k** | **1.76 M vertices** | **90** | **CPU: mesh batches joined to pending CPU kicks (`joined cpu`, gpu-mesh.md section 11 "batch split")** |
| pulled strip / fan | 5.8 k / 4.0 k | 331 k / 14 k vertices | 56 | GPU |
| kicktri strip | 0-600 | 38 k vertices | 1 | CPU triangle path (runs pulled cannot take) |

Frontend sprites by state (sprites per 10 s): 0b (TME FST target, point-sampled: **centreToHost**) 96 k, 3f (TME FST
linear target ABE ATST) 77 k, 14 (untextured, ABE, linear flag) 58 k, 10 (untextured ABE) 38 k, 1b (as 0b + ABE) 9.6 k.
Menu (port/sh9/menu.sh route, run port/pcsx2cmp/runs/spr_m1, ~150 s): mesh 991 M vertices on the GPU, meshcpu 35 M
(joined cpu ~160 batches per frame), run sprite 3.84 M sprites, pulled 4.7 M vertices.

**Next (biggest first), design notes for the next agent:**
1. *Frontend sprites on the GPU ("pulled sprites")*: a raw sprite batch keeps the two GS vertices per sprite (80 B
   instead of six converted vertices) and a vertex stage expands them as spriteVerts does: one instance per sprite,
   six corners, the sampled-texel clamp / coverNative / STQ = texel / size / UV in the batch's rounding with the sf
   integer arithmetic of gs_mesh_kinds.cpp (`// sf-begin` .. `// sf-end`, meshPartSprC is the model; sftest.sh checks it).
   The CPU keeps what decides batch state: openSharedSide's result per sprite (it is the reference itself; store the
   bits in the sprite's spare GSVertex word, the stage opens the clamp sides from them) and centreToHost /
   pendingHostSub (state 0b / 1b = 38 % of the sprites: either compute centreToHost on the CPU per sprite and pass
   the shift, or leave that class on the CPU first). Check mode = VCHK's pattern (transform feedback of the corners
   against spriteVerts), tee, sftest; deko3d: add the stage to tools/switch/dk_shaders.py's draw family.
2. *joined-cpu mesh batches*: draw the mesh batch as its own draw after the pending CPU kicks where the grouping
   cannot change the pixels (no barrier / self-read / two-pass / alpha-plan state), else keep the CPU join.

**gpu-spr2 (2026-11-27): `GOW_GS_HW_SPRRUN=1` (ext gow2-spr2, off by default).** In a frontend sprite / line run, the
primitives after the first accepted one skip submit()'s per-primitive state decisions, as triangle runs already did
(CT32 / CT24 only, same serial; `addSprite` = submitPlain's sprite branch). Exact: fight tees 0 / 121 with and without
RAWCPU. **It saves nothing**: PC census (runs port/gen/runs/s2cen0 / s2cen1, last 140 s) run sprite + line 3554 vs
3635 ms. The cost is the conversion itself (spriteVerts / convertVertex, six vertices per sprite), not the state checks.
So item 1 above (expanding raw sprite pairs in a vertex stage) is the way to get a gain; SPRRUN's run-level
acceptance is the place where a GPU path would hand over the raw pairs.

## Pulled sprites (`GOW_GS_HW_SPRPULL=1`, gpu-spr3, ext gow2-spr3; off by default)
Item 1 above. A frontend sprite batch whose state allows it becomes a raw batch of **sprite pairs**: `addSprite` keeps
the two GS vertices as they came (80 B per sprite instead of six converted 52-byte vertices, no spriteVerts /
convertVertex on the GS thread) and the vertex stage `kVsSprHead` + `kRawWordsGlsl` + `kRawConvGlsl` + the sf text of
gs_mesh_kinds.cpp (`// sf-begin` .. `// sf-end`, cut by `sprSfText()` and by tools/switch/dk_shaders.py `sf_text`) +
`kSprGlsl` + the raw main renamed + `kVsSprMain` expands them: one instance per sprite (`DrawArraysInstancedBaseInstance(6,
n, first)`, the batch streamed with stride 80, two per-instance attribute sets of raw words), six corners in the CPU's
order, every rounded operation of spriteVerts (sampled clamp, centreToHost, coverNative, FST u / 16 or s / q * size,
STQ = texel / size) in sf integer arithmetic in the GS thread's rounding; the corner (c's colour / Z, the corner's x / y)
then goes through the unchanged raw stage. Variant key bit 24 (non-mesh keys), uber `kUberSprVariant`.
- **CPU side** (`addSpriteRaw`): what decides batch state or links sprites stays on the CPU: the seam with the previous
  sprite (`sharedSide`, the opened clamp sides of both sprites as bits 0-3 of byte 39 = the first vertex's padding),
  centreToHost's per-axis result (`pendingHostSub`; bit 4 = the stage applies it), coverNative (bit 5), the rounding
  (bit 6), the extent (`rawMaxX` / `rawMaxY` = the largest corner after coverNative).
- **Which batches** (`sprWhy`, `[gs-hw-spr]` every 10 s with the reasons): CT32 / CT24 frames, COLCLAMP 1, not the
  Z-inversion state, alpha test only with texture alpha (no vertex-alpha plan / fail split / NEVER), not mipmapped, not
  the tee's shadow renderer, no debug dumps; at draw() also no GL timer and no read of its own target. A batch that
  fails at draw() is converted then (`sprMaterialize` = spriteVerts in order, each linked to the one before: the CPU
  path's corners) and drawn as before; CPU corners pushed into a pair batch (`pushVerts` / `addVertexC`) convert it
  first (`sprToCpu`, never seen). `GOW_GS_HW_RAWCPU=1` does not switch it off (the tees with RAWCPU check it too).
- PC fight (port/gen/runs/s3cen1, 45 fps, per 10 s): 2.97 k batches / 76 k sprites on the GPU, 1.78 k batches / 28 k
  sprites at draw() to the CPU (all: the batch reads its own target), not taken at begin: 11.3 k batches alpha test with
  vertex alpha (bit 8), 1.2 k the Z-inversion state (bit 4). Next for more coverage: the vertex-alpha Split plan per
  sprite (every corner has c's alpha, so each sprite passes or fails whole), own-target reads (barrier runs per sprite).
- Console (c2, handheld, scale 1.00): fight 46.2 fps with it vs 48.2 off vs 50.1 the default (means of three), GSThread
  not lower (16.4 vs 17.2 / 16.4 ms/f), gameplay GSThread 12.2 vs 11.5: no gain, so off by default. The stage's sf
  arithmetic is heavy (124 KB, 41 GPRs); at scale 1 a plain-float variant (no centreToHost / coverNative) would be
  the next thing to try.
