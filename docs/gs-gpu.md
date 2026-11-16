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

**Check mode** `GOW_GS_HW_RAWCHECK=<n>`: every n-th raw batch is also drawn as points by the check variant of the raw
stage (`GS_RAWCHECK`: position, Z, UV, STQ, colour and gl_VertexID go to storage buffer 3, the points land outside
the clip volume); at each present the frame's results are read back and compared bit for bit with the CPU conversion
of the same vertices: `[gs-hw-rawcheck] frames batches verts bad fields=...` every 5 s, the first 32 differing
vertices as `diff` lines. (`GOW_GS_HW_RAWCHECK_NOFIRST=1` if a driver's gl_VertexID omitted the draw's first vertex.)
gs_dk binds storage buffer 3 to the vertex stage (the gpu3 / gpu7 hunk).

## CLUT loads
- `GSTextureStore::LoadClut`: the source words of the last loads read from the records are kept per (CBP, CPSM, CSM,
  width, entries, COU/COV) while the store is unchanged (`m_gen`, the same validity as the resolved-block cache); a
  hit skips the source reads (`GOW_GS_CLUT_WORDS=0`: off). Loads from a render target (`clutFromTarget`) are not cached.
- `ClutHash` (palette / texture cache key): four independent 64-bit lanes instead of one 512-step FNV chain.

## Shaders
`tools/switch/dk_shaders.py` compiles `kVsRawSource` and its check variant (`raw_check_source`) into the draw family
(93 shaders, 0 failed); regenerate the table after any change of the GLSL (docs/switch.md "Build").

## Results
(console A/B: see the end of this file)
