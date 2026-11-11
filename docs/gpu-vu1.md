# VU1 vertex work on the GPU (deko3d): feasibility (agent gow2-gpu, 2026-11-11)

Question: in Switch fights the VU1 worker (core 2) takes 28-30 ms per frame and sets the frame rate; 50 fps needs
~20 ms. The CPU levers are used up ([vu1.md](vu1.md) "Fight bodies 2", "Two VU1 workers"). Can the per-vertex VU1
work (transform, skinning, lighting, divide, clip) move into deko3d vertex / compute shaders, as native rendering?
Phase 1 (this file) checks the data flow, exactness, CPU-side dependencies and the expected gain. **No game code
changed; no prototype built** (reason at the end). GoW1 studied the same idea in 2026-10 (GoW1 repo `docs/vu1-gpu.md`
"GPU path (step 3): measured, dropped"): there the vertex kernels were only 6.7 % of the VU1 thread, so it was not
worth it. GoW II's families run whole MSCAL runs natively, so the per-vertex loops are a much larger share (below).

## What the families compute (fight, ee2 log `port/switch/logs/ee1/fps2`, one 5 s window, ~158 frames)
Input of every run: the VIF1-unpacked batch in VU memory (per vertex, as qwords: ST, normal, RGBA, XYZ with the strip
ADC / skin weight in w; 8 / 16-bit formats converted by `itof` in the loop), the per-batch constants the run's set-up
builds in vf12..vf31 (view-projection and model matrices, the light matrix vf24..26 and light colours, the screen
scale / offset, fog), and the batch header (itop + 69). Output: GIF PACKED packets written into the same buffer and
XGKICKed: per vertex RGBAQ (lit colour, Q = 1/w), ST (S*Q, T*Q) and XYZ2 (ftoi4 screen X Y, integer Z; ADC in bit 15
of the w word). Nothing goes back to the EE: XGKICK only feeds the GS (PATH1), and the EE never reads VU1 memory in
these runs.

| family / kind (loop) | runs / frame | us / run | ms / frame | what the loop does per vertex | culling / ADC |
|---|---|---|---|---|---|
| 39f38df4 (`skinLoopT`) | 292 | 14.4 | 4.2 | two matrices blended by the weight in XYZ.w: `M_B p + w (M_A p)`; normal lit with vf24..26 / vf16..18 blended the same way (the game takes the **next** vertex's weight there), colour * light + ambient, min 255; divide; ST * Q; ftoi4 | ADC from the strip flags in the input w |
| 6df5c750 (`skin28LoopT` + `unlit11Loop`) | 104 | 33.6 | 3.5 | as skinLoopT without the perspective stage (float XYZ to VU memory), then a second loop projects, divides, ftoi4 | input ADC |
| 93febeec (`litLoopT`) | 362 | 6.0 | 2.2 | one matrix, normal lighting, divide, ST * Q, ftoi4 | input ADC |
| misc kind11 (b45e3bab: `kCullClip` + `colDivLoop`) | 399 | 9.3 | 3.7 | clip pass: transform, CLIP against the guard planes, ADC 0x8001 for rejected triangles, "partial" marks (a partly-outside triangle goes to the VU clipper at 0x0940: declined to the native blocks); then divide, RGBA * vf30 + vf31 min 255 | **position-dependent** (clip codes) |
| misc kind12 (9ffe612e: `colDivLoop`) | 59 | 7.3 | 0.4 | divide, colour scale | input ADC |
| misc wind loops: kind28 (`loop0f46`), kinds 8 / 9 / 13 / 14 (`windLoop`) | ~112 | 19-41 | ~2.8 | transform, divide; ADC from the **triangle winding** of the screen positions (back-face test) | **position-dependent** (winding) |
| misc `part` (`npart`, particles) | 18 | 73 | 1.3 | sprites built from particle records | per particle |
| misc kind33 (not identified here) | 45 | 31.0 | 1.4 | | |
| 3d0d1206, 7ab32108, kind10 / 15-19 / 24 / 29-32 | ~650 | 2.4-68 | ~2.9 | smaller entries (unlit, AB loops, other wind loops) | |
VIF1 unpack: 4.2 ms per frame; per-run code (classification, state, packet walk, `run()`): ~2.8 ms.

Shares of the loops in the worker's console PC profile (fine1, [vu1.md](vu1.md) "Where the fight's VU1 thread goes",
before the chunk-check trims): skinLoopT 7.0 %, kCullClip 6.5, colDivLoop 5.9, litLoopT 6.2, skin28LoopT 3.7, wind
loops ~9, kUnlitSt 2.4, strip1728 2.3, npart 4.1: **~47 % of the worker** is per-vertex loop code (GoW1: 6.7 %).
The rest is runLit's set-up (12.5 %: matrices, sphere tests, GIF tags), VIF (~14 %) and per-run code (~10 %).

## Can the GPU produce the output with the GS command stream kept?
**Design (a), "vertex block by reference"** (the only practical one): the run keeps its control flow on the CPU (set-up,
sphere-test culling of the whole batch, GIF tags, PRIM, A+D state, XGKICK), but the loop does not compute vertices.
Instead it copies the batch's input qwords and its constant block (vf12..31, I, Q) into a GPU-visible ring and leaves
a marker in the packet; the GS stage passes the marker through; the backend draws the block with a family vertex
shader that rebuilds the backend's vertex (aPos, aZ, aCol, aSTQ) from the raw input, the same pass structure as the
CPU loop. Strips: non-indexed draws of `3 (n - 2)` invocations, each reading its three strip vertices (gl_VertexID),
the ADC of the closing vertex killing the triangle (NaN / zero-area position).
**Design (b), compute shaders writing vertex output**: same inputs, a compute pass per frame writes HwVertex into the
stream buffer and the existing draw programs read it. Same CPU side as (a), plus a dispatch and a barrier per frame;
no gain over (a) except reuse of the existing vertex shaders. (a) is simpler on deko3d (new vertex stages bind with
the existing 79 fragment variants: vertex and fragment stages are separate in deko3d).

Per family:
- **39f38df4, 93febeec, 6df5c750, kind12, kUnlitSt / strip1728 batches: yes.** ADC comes from the input (strip
  restarts), not from positions; the GPU needs only the input block and constants. The next-vertex-weight quirk is a
  read of vertex i+1.
- **kind11 (kCullClip + colDivLoop): yes, by letting the GPU clip.** The clip pass only drops triangles outside the
  guard band (rejected: invisible on the GPU too, clipped by the viewport) and sends partly-outside ones to the VU
  clipper, which emits clipped polygons. A clip-space `gl_Position` (screen NDC times w) gets the same geometry from
  the hardware clipper, perspective-correct. Visually identical; not bit-exact at the clipped edges. The CPU would no
  longer run kCullClip at all (today 6.5 % of the worker).
- **Wind loops: yes, with care.** ADC from the winding = back-face culling per strip triangle (parity alternating);
  the shader recomputes the 2D cross product from the three projected positions it has anyway. Disagreement only for
  near-zero-area triangles.
- **npart (particles): not in the first step** (record layout and sprite expansion differ; 1.3 ms per frame).

**Run-to-run dependencies** (the blocker for two workers, [vu1.md](vu1.md) "Two VU1 workers"): do later runs read
the vertex data that earlier runs kicked? Replay test `GOW_VU1N_REPLAY_PAR_KICKPOISON=1` (ext `ps2_vu1_native.inl`,
replay only; `g_vuVerifyKicks` records each captured packet's source address): on the 6000 consecutive fight runs
(`port/vu1rec/par_f1.*`), every qword that an earlier run sent as PACKED vertex payload (XYZ2 / XYZF2 / XYZ3 / RGBAQ /
ST / UV / FOG; not A+D, not tags) and that no VIF write or later store replaced is XORed before the run, and its packets
are compared with the serial run's. 5879 of 6000 runs start with such qwords live (avg 419 qw), but **only 12 runs'
packets change** (9 by XYZ, 3 by colour / ST; entries 0x00: 9, 0x18: 3, 0x30: 0; one of them re-kicks 30 qw of an
earlier run's vertices unchanged). So the 90 % dependency of "Two VU1 workers" is set-up / template data, not vertex
output: skipping the vertex stores is safe for 99.8 % of runs. The 12 need a look before a GPU path is enabled (they
read data that would then not exist; a GPU-path run could still store the qwords those consumers read, once known).

**Read-back**: none. XGKICK goes to the GS only, the VU1 runs do not return data to the EE.

**Exactness**: the families are bit-exact with the exact engine; their fast path is plain float with round toward
zero and flush-to-zero (FastOps), with an exact redo when a check sees overflow, underflow or cancellation. GLSL on
deko3d (uam) has round-to-nearest and may fuse a multiply-add.
- Plain float shaders: results differ by 1-2 ulp; XYZ in 1/16 GS pixel (ftoi4 truncates) moves by 1/16 px for a
  fraction of a percent of the vertices, Z by 1 LSB, colours by 1/255. Not visible by itself.
- **Visual risks**: (1) cracks along the shared edge of two batches of one mesh when one batch takes the CPU path (a
  declined or excluded run) and the other the GPU path; at the 1080p output (2.4x) 1/16 GS px is ~0.15 output px:
  occasional single-pixel holes at seams. (2) Multi-pass geometry drawn with an equal / GEQUAL depth test where the
  passes come from different paths (GPU first pass, CPU second): missing pixels of the second pass. Both are avoided
  if every run of a mesh takes the same path, which per-family routing gives.
- Closer match possible: emulate round-toward-zero with error-free transforms (`p = a * b`, `e = fma(a, b, -p)`, step
  toward zero if the rounding went away from zero; `TwoSum` for adds), `precise` against fusing: ~8 GPU ops per VU op.
  Then the GPU equals the CPU fast path in every vertex the fast path would keep (not the rare redo cases).

**CPU-side positions the backend uses today** (GoW1 docs/vu1-gpu.md "GPU path"; same `gs_hw_backend.cpp` here):
`rt.usedW / usedH` (drawn extent: decides texture reinterpretation spans), `isZInversion` (full-screen bbox), the
shadow-volume wrap groups and texture barriers (per-triangle boxes), `flippedZ`, the soft-blend flat-colour check.
For GPU-path draws: the extent from the batch's sphere test (or the scissor), no barrier unless the draw samples its
own target (character draws do not), shadow volumes and sprites stay on the CPU path.

**GS thread (deko3d, ~18-20 ms per frame, at its limit)**: the by-reference path removes per-vertex work there (the
frontend's PACKED decode and HwVertex conversion for ~75 % of the ~100 k vertices per frame: part of `draw_ms` 5.4 +
`stream_ms` 1.3 ms per frame) and adds one bind and constant-block offset per batch run. Batches must stay merged
(~200 draw calls per frame today against ~2100 VU1 runs): one draw per run would add ~1900 draws per frame on that
thread, so the per-run constants go into a storage buffer indexed by a run id stored with the copied input, and
consecutive runs with equal GS state stay one draw.

## Expected savings
Worker per frame in fights now: ~30.5 ms (VU 26.4 + VIF 4.2) at ~2100 runs. Removable = the loop code minus the
copy that replaces it (input qwords + constants to the GPU ring, ~5 MB per frame, ~1 ms of memcpy-like stores, about
the size of the packet stores the loops do today):

| | ms / frame now (loop part) | after (copy) | saved |
|---|---|---|---|
| skinLoopT (39f38df4) | ~2.0 | ~0.3 | ~1.7 |
| litLoopT (93febeec) | ~1.5 | ~0.3 | ~1.2 |
| skin28LoopT + unlit11Loop (6df5c750) | ~1.3 | ~0.2 | ~1.1 |
| kCullClip + colDivLoop (kind11 / 12) | ~3.0 | ~0.4 | ~2.6 |
| wind loops | ~2.2 | ~0.3 | ~1.9 |
| kUnlitSt / strip1728 batches | ~1.1 | ~0.2 | ~0.9 |
| **total** | ~11.1 | ~1.7 | **~9.4 (~31 %)** |

(Loop parts = profile share x family time, after the chunk-check trims; +-30 %.) Worker ~30.5 -> ~21 ms per frame:
~47 fps from the worker alone at today's runs per frame; 50 fps needs ~1 ms more
(e.g. runLit's per-run matrix products moved into the shader as well, or particles). The EE (~16 ms) and the GS
thread (~18-20, minus the frontend's per-vertex share) then sit near the same 20 ms line.

GPU cost (Tegra X1 at 460.8 MHz: 256 lanes, ~118 G lane-ops/s): ~100 k vertices per frame, non-indexed strips ~300 k
invocations x ~150-250 ops (skin 2 matrices + 3 lights + divide; x ~3 with the round-toward-zero emulation on the
hot ops) = 0.4-1.3 ms per frame; vertex fetch ~5 MB per frame (~0.2 ms of 25.6 GB/s). GPU busy in fights today
(console, handheld, max clocks, update_ee2 + `GOW_DK_GPU_TIME=1`, `port/switch/logs/gpu1/t1/`, 63 fight windows at
35.0 fps): **1832 ms per 5 s = ~10.5 ms per frame** (draws 7.9, shuffles 1.8, present scale 0.35). At 50 fps that is
~52 % busy; at the default 307 MHz GPU clock ~15.7 ms per frame. **The GPU has room for the vertex work** (unlike
GoW1, whose fights needed ~18.8 ms per frame at 460 MHz).

## Decision
**Feasible, and the only lever left that is big enough, but no prototype in this step.** Positive: no read-back, the
GPU has room, 99.8 % of runs do not read earlier vertex output, and ~9.4 ms per frame (~31 %) of the worker is
per-vertex loop code a GPU path can take. Not clear enough for a prototype now because:
- the prototype of even one family needs the whole by-reference path (family -> GS stage ring -> frontend ->
  backend draw with a new deko3d vertex stage, regenerated shader table, conservative extents, run-id constant
  buffer); for 39f38df4 alone it would save ~1.7 ms per frame (~6 %), inside the fight-to-fight spread unless A/B'd
  in one run;
- the estimate is +-30 % (profile shares from before the chunk-check trims) and lands at ~47 fps, not 50;
- open: the 12 dependent runs, and the seams / equal-depth multi-pass risk if a mesh's runs are split between paths.

**Plan for the next agent (in order, each measured on the console with `GOW_BODY_AB`-style in-run A/B).** Steps 1 and
2 are done; see "Step 1" and "Step 2" below. Step 1 measured -8.8 ms per frame; the 12 runs are particle runs.
1. **Worker-gain check without the GPU** (cheap, one Switch build): env switch where skinLoopT, litLoopT and
   colDivLoop / kCullClip only copy their input qwords + constants into a ring and emit nothing (characters vanish:
   test only). Gives the real worker ms per frame saved before any GPU work; if < ~5 ms, stop here.
2. The 12 dependent runs: which qwords they read (bisect the poisoned set by slot range) and which family wrote them.
3. By-reference path for 93febeec + 39f38df4 (shared lit structure), plain-float shader first, then the
   round-toward-zero emulation if seams show; screenshots against the CPU path (`GOW_GPU_VU1=0/1`).
4. kind11 (GPU clipping instead of kCullClip), the wind loops (winding in the shader), then 6df5c750.

## Step 1: worker gain measured without the GPU (agent gow2-gpu2, 2026-11-11): ~8.8 ms per frame, passes
Test-only cost model in the runtime (ext gow2-switch 3a88cdc, `vu1hle::g_vskip` / `vu1hle::vskip` in
`ps2_vu1_hle.inl`): while it is set, the loops litLoopT, skinLoopT, skin28LoopT, unlit11Loop, colDivLoop, kCullClip,
windLoop and loop0f46 compute nothing. Per pass they copy the pass's `vi4` input qwords into a 4 MB ring, as the
by-reference path would. Once per call they also copy vf12..vf31 plus I and Q. They store zeros into the pass's output
slots, so every triangle is degenerate and nothing is drawn. windLoop instead writes an ADC "skip" word. They advance
vi1 / vi2 / vi3 / vi5 as the loop does. kCullClip only walks the vertices, so no triangle is marked for the VU clipper.
The output is garbage by design: characters and most of the scene vanish. The control flow, the set-up, the GIF tags,
VIF and XGKICK all stay.
env.txt `GOW_VSKIP=1` turns it on for good; `GOW_VSKIP=a` alternates it per `[vu1nat-run]` window and logs
`[vskip-ab] ab=<1 if that window skipped>`. Summary: `python -I tools/switch/absum.py --tag=vskip-ab <log>`.

Console run (handheld, max clocks, update_vskip1 = ext 3a88cdc, main md5 19c0d4b1..., ELF `/root/elf_g2vskip1.elf`;
`g2run.sh ... 75 300`, Skip Cutscenes pnach; log `port/switch/logs/gpu2/ab1/`, not in git): 36 normal and 34 skip
fight windows.
- **All VU1 time per native run** (native + recompiled + other entries + decline): **10.57 -> 6.67 us (-3.90 us)**. At
  the fight's 2246 runs per frame that is **~8.8 ms per frame** off the worker (27.5 ms per frame in this run, so
  -32 %). This matches the feasibility estimate (9.4).
- Per family, us per run normal -> skip, and ms per frame saved: 39f38df4 14.76 -> 10.13 (**1.44**), 93febeec 6.17 ->
  4.04 (**0.93**), 6df5c750 34.3 -> 17.0 (0.90), 7ab32108 6.25 -> 3.63 (0.41), misc 15.17 -> 7.99 (5.28 in all:
  kind11 11.10 -> 3.83 = 1.66, kind12 0.68, kind13 / kind14 (windLoop) 0.54 / 0.55, kind28 0.43). Families that were
  not touched did not move (3d0d1206 +0.7 %, particles +5 %), so the A/B is fair.
- What remains in a lit / skin run is set-up: runLit's matrices, the sphere tests and the GIF tags, about 4 / 10 us per
  run. A GPU path keeps all of it.
- In the skip windows the frame rate rose (470 k runs per 5 s against 300-380 k). Fight fps with a real GPU path also
  depends on the GS thread and the GPU drawing the geometry, which these windows did not draw.

**Verdict: above the 5 ms stop rule; the GPU path is worth building.** The order by gain is kind11 (1.7), 39f38df4 (1.4),
93febeec (0.9), 6df5c750 (0.9), then the wind kinds (1.1 together).

## Step 2: the 12 dependent runs (agent gow2-gpu2): all are particle runs
The replay now bisects every run whose packets change (`[vu1n-kpq]`, ext gow2-switch 70aee2a). For each run it poisons
one qword at a time and prints which qwords matter, the run that kicked them (distance, pc, nrun kind) and the reader's
own kind. Recording `port/vu1rec/par_f1`, same 6000 runs:
- All 12 readers are **the particle program** (nrun kind 255, `npart`). They come as 3 identical groups of 4 runs, one
  group per frame (runs 301 / 302 / 306 / 382, 2355.., 4409..).
- The same 8 qwords are involved every time: **q565..q571 and q795..q801** (stride 2: two 4-vertex quads, in the
  second and third triple-buffer slots).
- 9 of the 12 read what the **previous particle run** kicked. The particle program re-sends or patches its own quads.
  The GPU path does not touch that.
- **One run per frame** (301 / 2355 / 4409, the frame's first particle run) reads 4 XYZ qwords (q567 / q571 / q797 /
  q801) that a **93febeec (lit, kind 4)** run kicked 2-3 runs earlier. It patches them and kicks them again.

**Consequence for the GPU path:** only 93febeec is affected, for one quad per frame. Either the GPU-path lit runs still
store their XYZ2 output into VU memory, or only the stores to those slots are kept. Otherwise the frame's first particle
quad gets stale positions. The other families never feed a later run.

## Step 3: the by-reference path (agent gow2-gpu3, 2026-11-11)
Built for 93febeec (lit) and 39f38df4 (skin) behind `GOW_GPU_VU1` (default off); ext gow2-switch 66553b5 .. a0f3b88.
Result: bit-exact, but **slower** on the worker (verdict below), so it stays off: gow2-switch reverts it (1655058,
same tree as 70aee2a); the code lives on ext branch **gow2-gpu3** (a0f3b88) for Step 4. **Design change from
the handoff**: positions and STQ stay on the CPU, only the per-vertex lighting moves to the GPU.
- Why: the lit runs must keep storing their XYZ anyway (Step 2: the frame's first particle run reads four of them), and
  the backend's per-draw logic reads vertex positions (first-triangle `submit()`, extents, z inversion, shadow-volume
  boxes). With CPU-exact XYZ every one of those keeps working unchanged, and a mesh can never get a seam or an
  equal-depth miss between paths: only colours can differ, and they are checked bit for bit (below).
- **VU1 side** (`ps2_vu1_nat_lit.inl` litLoopT, Pair form): the prime pass runs exactly as before (it writes the scratch
  qwords at 930+, which later runs read). In the main call every pass keeps the XYZ / ST chain (exact FastOps with the
  exact redo) and drops the lighting. The output is in place (the pass that outputs vertex k stores into vertex k's
  own input slots; checked: one prime pass and `vi3b == vi2`), so before the store the raw normal (XYZ - 2) and RGBA
  (XYZ - 1) qwords are copied into the ring and the RGBAQ slot gets the marker. The last pass runs whole, so the
  registers the loop exits with are the CPU path's. Calls that do not fit (no prime pass, other layout) take the CPU
  path.
- **Ring** (`include/runtime/gs/gs_vu1ref.h`): 2^19 records of 32 bytes (16 MB, allocated only when `GOW_GPU_VU1` is
  set). Per call a constant block (n11 n16 n17 n18 n27 n28 n29 a31, 4 records), then one record per vertex (raw normal
  with w = the block's index, raw RGBA). Record 0 is never handed out (check counters).
- **Marker**: RGBAQ = {index, ~index, 0x7FC0FFEE, 0x7FBADC0D} (a NaN alpha no VU1 colour or EE packet carries). The GS
  frontend (`setPackedRgbaq`) sets `GSVertex::ref = 1` (padding byte) with the index in r, g, b, a. Nothing else in
  the frontend or the GS stage changes: the vertex is decoded as before.
- **Backend** (`gs_hw_backend.cpp`): `HwVertex::ref` (new float attribute 6, -1 = none) holds the ring position; a
  batch with such vertices notes the record range, and before its draw `uploadRefs()` copies those records into a GPU
  mirror of the ring (SSBO binding 3, same positions; on deko3d a plain write into the buffer's memory). The draw takes
  the variant with key bit 22: the same fragment variant with `kVsRefSource` as vertex stage, which rebuilds the colour
  for vertices with aRef >= 0 and passes aCol through for the others, so batches stay merged (no extra draws).
  `gs_dk.cpp` binds SSBO 3 to the vertex stage. The shader table gets one new vertex shader (`dk_shaders.py` adds
  kVsRefSource to the draw family; same uniforms).
- **Rounding**: the shader's mul / add round toward zero like the VU (round-to-nearest result stepped one ulp toward
  zero when the exact error, from `fma` or TwoSum under `precise`, points away from zero). MAX / MIN and the ITOF of
  16-bit normals / byte colours are exact.
- **Switches**: `GOW_GPU_VU1=<mask>` (bit 1: 93febeec, bit 2: 39f38df4), `GOW_GPU_VU1_AB=1` (alternate per `[vu1nat-run]` window,
  `[gpuvu1-ab] ab=`; `absum.py --tag=gpuvu1-ab`), `GOW_GPU_VU1_CHECK=1` (test: the CPU lighting runs too, its colour
  goes into the record and the vertex stage compares; a mismatch is drawn magenta and counted,
  `[gpuvu1-check] mismatching N of M vertex invocations` every 5 s). Logs: `[gpuvu1] lit calls N` per window,
  `[gpuvu1-gs] draws / verts / ring KB` every 5 s.
- Needs the specialised draw variants (default; with `GOW_GS_HW_UBER` the ref draws would take the plain stage).
- **Families**: bit 1 = 93febeec (litLoopT), bit 2 = 39f38df4 (skinLoopT: kept are both matrices, the weight blend and
  the divide; the vertex record's aux is the raw weight word, the shader adds the second normal transform times the
  weight). Runs with the strip clip pass (header bit 13) stay on the CPU (their colours go through the 0x2320 output
  loop's ftoi0). Constant blocks are reused while equal (consecutive calls / runs share them); the backend copies only
  the records above the highest one already in the mirror.
- Ring volume in fights (lit + skin): before the block reuse ~25 MB/s were copied (2500 small calls per frame, each
  with a 160-192 byte block).

### Exactness on the console (check mode)
Handheld, max clocks, combat tutorial fight with the bot (`g2run.sh`-style, logs `port/switch/logs/gpu3/`, not in git):
- chk1 (update_gpu3a = ext 66553b5, lit only): **0 mismatching of 26.4 M** checked vertex invocations (40 reports).
- chk2 (update_gpu3b = ext 9bb4bbb, lit + skin): **0 mismatching of 16.1 M**.
The GPU colour bytes equal the CPU path's bit for bit; the screenshots show the fight normally (no magenta).

### Speed on the console (A/B in one run)
`GOW_GPU_VU1=3 GOW_GPU_VU1_AB=1`, 75 s + 300 s fight, summaries `absum.py --tag=gpuvu1-ab` (us per run per family) and
`tools/switch/gpuabsum.py` (fps, GPU busy per frame by window side).
- ab1 (update_gpu3c = ext bc3886b, per-pass FastOps in the reduced passes, no ZVA): **slower per run**: 93febeec
  5.98 -> 7.26 us (+21 %), 39f38df4 14.67 -> 17.02 us (+16 %); untouched families within +-3 %. Fight fps 32.5 (CPU
  windows) vs 34.6 (GPU windows) and GPU busy 10.85 vs 10.80 ms per frame: scene spread, not the path. Cause: the
  reduced passes ran FastOps (per-FMAC tiny tests, one check per pass) instead of the CPU path's chunked FastOpsF, and the
  ring stores (~1 MB per frame, ~45 records per run) into lines that are not cached (each line read before written).

- ab2 (update_gpu3d = ext a0f3b88: FastOpsF in the reduced passes, DC ZVA on the ring lines): still slower:
  93febeec 6.38 -> 7.26 us (+14 %), 39f38df4 14.71 -> 16.86 us (+15 %); others +-3 %. fps 31.2 / 32.9, GPU busy
  10.88 / 10.71 ms per frame (again scene spread: per-run time is the clean measure).
- Ring traffic: ~170 MB per 5 s window copied to the mirror on the GS thread (~1 MB per frame).

### Verdict: lighting-only by reference is not faster; GOW_GPU_VU1 stays off (default)
Visually identical (bit-exact colours, 0 of 42 M checked), but the worker gets slower by ~0.9 us per lit run and ~2.2
us per skin run (~0.3 + 0.6 ms per frame at 362 / 292 runs per frame). The loops are bound by the position chain
(three dependent FMACs, the FDIV, MUL, FTOI per vertex); the lighting FMACs run in its shadow on the A57, so dropping
them saves little, while each vertex now also costs two ring stores, the marker and a per-pass check outside the CPU
path's 32-pass chunks. Step 1's 2.1 / 4.6 us per run came from dropping the whole chain, the divide included.
So the GPU path only pays when **positions** move too, which the hybrid avoided on purpose (particle dependency,
backend per-draw logic). Nothing is enabled by default; the code stays in the branch behind `GOW_GPU_VU1` (test only).

## Step 4 (handoff): what a faster GPU path needs
1. Positions on the GPU: the vertex stage computes clip-space positions from the raw XYZ (and the matrices in the
   constant block) with the VU rounding (same TwoSum / fma emulation; the divide as a correctly rounded-toward-zero
   reciprocal: q = 1 / w, then one Newton step and the residual test with fma), and ftoi4 truncation; the CPU loop then
   keeps only the integer work (vi registers, ADC from the input) and the stores the packet needs.
2. The backend must then draw a batch without CPU positions: the extent (`rt.usedW/H`) from the sphere test or the
   scissor, no `submit()`-time decisions from the first triangle (or the first triangle computed on the CPU only),
   z inversion / shadow-volume / texture-barrier boxes skipped for these draws (character draws do not need them).
3. The frame's first particle run reads four lit XYZ (q567 / q571 / q797 / q801, Step 2): compute XYZ on the CPU only for
   vertices whose output slot falls in q560..q575 / q790..q805 (and their 230-qword siblings), not for all.
4. The ring cost: keep the copy out of the worker. The raw qwords are already in the kicked packet (normal in the NOP
   slot, RGBA in place); the GS frontend can copy them into the mirror itself, the worker then writes only the marker.
5. Measure each step with `GOW_GPU_VU1_AB=1` + `absum.py --tag=gpuvu1-ab` (us per run) before anything else.
kind11 / the wind kinds are position work (clip codes, winding) and 6df5c750's colours go through the 0x2320 output
loop (ftoi0): all three need items 1-2 first.

## Tools
- `GOW_GPU_VU1=<mask>`, `GOW_GPU_VU1_AB=1`, `GOW_GPU_VU1_CHECK=1` (Step 3); `tools/switch/gpuabsum.py <log>` (fps / GPU
  busy by A/B side), `absum.py --tag=gpuvu1-ab` (us per run per family).
- `GOW_VSKIP=1|a` (env.txt, test only): the Step 1 cost model; `absum.py --tag=vskip-ab`.
- `[vu1n-kpq]` lines of the KICKPOISON replay: the qwords that matter per differing run.
- `GOW_VU1N_REPLAY_PAR_KICKPOISON=1` (ext gow2-switch 0ed3ab2) with `GOW_VU1N_REPLAY_PAR=1 GOW_VU1N_REPLAY_PAR_MASK=<prefix>.mask` (replay
  harness, `tools/vu1/harness/build.sh x86 <name> ...`; `rm obj_<name>/ps2_vu1_core.o` after an .inl change):
  `[vu1n-kp]` lines, per entry pc and the first failing runs (with how many kicked qwords they did not write).
- GPU time on the console: env.txt `GOW_PERF_DIAG=1 GOW_DK_GPU_TIME=1` -> `[gs-dk-gpu]` / `[gs-dk-gpu-prog]` every 5 s.
