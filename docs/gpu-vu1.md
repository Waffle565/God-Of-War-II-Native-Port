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

**Plan for the next agent (in order, each measured on the console with `GOW_BODY_AB`-style in-run A/B):**
1. **Worker-gain check without the GPU** (cheap, one Switch build): env switch where skinLoopT, litLoopT and
   colDivLoop / kCullClip only copy their input qwords + constants into a ring and emit nothing (characters vanish:
   test only). Gives the real worker ms per frame saved before any GPU work; if < ~5 ms, stop here.
2. The 12 dependent runs: which qwords they read (bisect the poisoned set by slot range) and which family wrote them.
3. By-reference path for 93febeec + 39f38df4 (shared lit structure), plain-float shader first, then the
   round-toward-zero emulation if seams show; screenshots against the CPU path (`GOW_GPU_VU1=0/1`).
4. kind11 (GPU clipping instead of kCullClip), the wind loops (winding in the shader), then 6df5c750.

## Tools
- `GOW_VU1N_REPLAY_PAR_KICKPOISON=1` (ext gow2-switch 0ed3ab2) with `GOW_VU1N_REPLAY_PAR=1 GOW_VU1N_REPLAY_PAR_MASK=<prefix>.mask` (replay
  harness, `tools/vu1/harness/build.sh x86 <name> ...`; `rm obj_<name>/ps2_vu1_core.o` after an .inl change):
  `[vu1n-kp]` lines, per entry pc and the first failing runs (with how many kicked qwords they did not write).
- GPU time on the console: env.txt `GOW_PERF_DIAG=1 GOW_DK_GPU_TIME=1` -> `[gs-dk-gpu]` / `[gs-dk-gpu-prog]` every 5 s.
