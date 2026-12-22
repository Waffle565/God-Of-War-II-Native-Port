# Native object renderer: VU1 runs replaced by GPU draws (feasibility, agent gow2-gpu15, 2026-11-16)

Question (user standing order "everything native, VU1 -> native rendering"): the fight limiter is GSWorker (~20 ms/f
on core 2, fights ~42-45 fps). Every GPU attempt so far kept the VU1 packet granularity and therefore most of the
per-run CPU cost (Skin + Lit on the GPU mesh path: -3.5 % per run, [gpu-mesh.md](gpu-mesh.md) section 11). Can whole
objects skip the VIF / VU1 execution, with cached vertex data on the GPU and only per-object constants per frame?

**Verdict: GO, at the worker, not at the EE.** The decisive saving is that a skipped run does no per-vertex, no
per-tag and no unpack work at all; the place to decide that is the worker's VIF walk (which already sees every REF
block's guest address since in-place chains, [ee-native.md](ee-native.md)), not the EE's chain builders (they are many
per-class virtual draw methods, below; skipping them would also force rebuilding the GS state / draw order the chain
carries). Estimated GSWorker saving for the seven largest kinds: **~10 ms/f of ~18.4** (set-up kept exact on the CPU)
to **~11.5** (set-up on the GPU too); Skin alone **~3.4 ms/f** (gpu13's mesh path: 0.5-0.9). Conditions (section 6):
the open tee difference of the existing mesh path (fbp 120 depth-as-colour pass) must be fixed first, because the
object path draws through the same GPU mesh command; then one kind at a time, each with the exactness checks.

## 1. Where the EE builds the VIF1 chains
**Packet buffer API** (generated code `port/output/`, read from the disassembly comments):
| function | what |
|---|---|
| 0x14CF60 (tag word in a0) | pad the write pointer to a qword, open a DMA tag there (word 0 = a0, word 1 = 0), remember it in 0x363FD8 |
| 0x14D000 | pad to a qword, close the open tag: OR the qword count since it into its QWC; returns the offset in the buffer |
| 0x14D440 / 0x14D468 | open a VIF `DIRECT` (0x50000000) at the write pointer (remembered in 0x363FF4) / patch its size (GIF data via PATH2: the header A+D packets) |
| 0x14D068 | close with an END tag (0x70000000) |
| 0x14D2E8 | select a packet buffer (chain base -> 0x363FDC, write pointer -> 0x3636E8: double-buffered) |
| 0x14D150 | kick: `sceDmaSend` (0x2B6300, sdk_map.csv) of the chain at 0x363FDC on the channel handle 0x363FE0 or 0x363FE4 |
The write pointer is the global word **0x3636E8**: the chain builders store VIF codes, matrices and REF / CNT tags
through it directly (no other API).

**Chain builders**: ~50 functions call 0x14D000. The large ones have no JAL caller: they are virtual `draw` methods,
found as the second word of 8-byte vtable entries (CodeWarrior layout: {offset, function}) in the ELF data:
| vtable entry | draw method (instr) | other methods of the class | notes |
|---|---|---|---|
| 0x2F44FC / 0x2F4514 / 0x2F4534 | 0x173B28 (458), 0x1742F0 (176), **0x1759C0** (686) | 0x173B20, 0x173A98, 0x1742B0, 0x175798, 0x1757A0, 0x176538, 0x176578 | one class family; 0x1759C0 = profile.md section 15 #2 EE function (0.37 ms/f), REF tags built per frame, calls 0x1789A8 / 0x175828 / 0x174E38 |
| 0x2F315C ... 0x2F2F6C (stride 0x28) | 0x123C60 (1213), 0x125610, 0x126EB0 (-> 0x126148, 815), 0x12C7D0, 0x12D5E0, 0x1312A0, 0x131988, 0x1320F8, 0x137450 | 0x1238C0, 0x125208, 0x125C20, 0x128C48, 0x12CD78, 0x131228, 0x131910, 0x131FE8, 0x136D50 | ten render classes with the same vtable shape; helpers 0x122498 / 0x1226D8 / 0x122A78 / 0x122DC8 (from 0x123C60), 0x12CE00 / 0x12D178 / 0x12F108 / 0x12EE70 / 0x12F3A0 / 0x12F638-0x12F848 |
| 0x2F0E54 | 0x1A41B8 (991) | 0x1A4048, 0x1A3A48 | |
| 0x2F36A4 | 0x16F9A0 -> 0x16EDB8 (504) -> 0x16C3E8 (1097, the only builder with an MSCAL constant) / 0x153668 (684) / 0x16E720 -> 0x1392A8 / 0x176998 | | |
| 0x2F25DC | 0x170DB8 (2253; no 0x14D000 call) | | profile.md #1 EE function (0.78 ms/f, 652 VU0 ops): per-object maths feeding the builders (to confirm) |
| (direct calls) | 0x25F140 -> 0x25F288, 0x15D458 -> 0x15AD80 (kicks itself, waits on 0x18ADD0), 0x14E380 / 0x14E4F8 / 0x14E670 -> 0x14D150 | | full-screen / post passes, HUD |
Which builder produces which VU1 kind is **not mapped yet** (the kind is decided by the mesh data's MSCAL entry and the
header, not by a constant in the builder). Cheap to measure when needed: a native wrapper (GOW_EE_NATIVE mechanism) of
each draw method that records [0x3636E8 at entry, at exit) as the builder's byte range, and the worker books every run
to the builder whose range holds its header CNT block. Not needed for the worker-side design.

**Why not skip at the EE**: the GSWorker saving is the same either way except the VIF walk (~5 % of the worker); an
EE-side skip would have to rebuild the header GIF state (TEX0 / ALPHA / TEST / FBA ... per object and texture layer),
the DIRECT / PATH2 interleave and the draw order natively, per class (~15 draw methods + helpers), and the per-frame
constants (bone palettes: V4-32 blocks the EE rewrites every frame and sends by REF) would still be built by the game.
GameThread is not the limiter (busy ~12.5 ms/f since in-place chains). The EE side stays the game's.

## 2. What changes per frame, what is static (gpu-mesh.md section 6, census over 610 s)
- **Static** (99.91 % of the vertex-stream bytes, no vertex-carrying REF block changed while loaded): the mesh REF
  blocks: UNPACKs of XYZW (V4-16: position, 15-bit weight, ADC bit 15), UV, normal (V3-8), RGBA (V4-8), the batch tag
  (VertexMeta, V4-32 at the slot base: joint indices) and the bounding sphere (Boundaries, V4-32), STCYCL / STROW / MSCAL.
- **Per frame**: the header buffer at ITOP (rows 0..15 the header GIF packet = A+D state; 16 + tag.w the per-tag /
  bone matrices, the whole palette for kinds 5 / 6 / 28 / 33; 64..78 camera / projection / fog / light rows; 69 flags;
  79-85 bookkeeping), the bone-palette V4-32 REF blocks (6 % of Skin's bytes), per-frame STROW (0.01-0.08 % of Skin /
  Lit / Skin28 bytes, 5 % of kind 3's), the particle records (kind 255, 32 % changed), the winding kinds 8 / 13's V4-32
  input (rewritten every frame).
- **60 % of the REF tags sit in the per-frame chain itself**, 40 % in CALLed mesh tag lists: the unit is the batch (the
  REF blocks up to an MSCAL) keyed by REF guest address + qwc + content hash, grouped into objects only where a CALL
  makes that explicit.

## 3. The design: run skip on the worker
Per MSCAL whose batch is fully known (every vertex-stream UNPACK since the previous MSCAL came from a cached REF block,
no per-frame ROW read, the kind is converted):
1. **VIF walk, cheaper**: an in-place `ChainSeg` whose {guest address, qwc} is a cached batch block is not parsed: the
   cache entry holds its effect summary (the UNPACKs into header windows to replay, the CYCLE / ROW / MASK it leaves,
   the MSCAL address). Header-window UNPACKs (itop + 0..85 of every itop in use) always run, whatever their source
   (gpu6 correction 2: q587 row 0 is read across objects).
2. **No unpack of the static streams, no kernel, no per-tag model, no key hash**: the batch's compact vertices and
   index list (from the static ADC bits) live in the GPU pool, built once at the first sighting (content hash, sampled
   re-check, invalidation on native disc reads into the range).
3. **Set-up** (tset::tagT / pathA / pro: ERLENG of the first row, second matrix, light rows, scaled rows, sphere test):
   stage 1 keeps it on the CPU (exact today, ~1.4 us per run of 13 %), writing the per-tag constant record straight into
   the ring (as gpu10's mesh path does); stage 2 moves the matrix / light arithmetic into the vertex stage (per-vertex
   recomputation is cheap on the GPU; needs the VU's ERSQRT / ERLENG / DIV bit-exact under RZ, as gpu13 did for the
   vertex math). The **sphere test stays on the CPU** in both stages: it decides culled / drawn / clipped per batch.
4. **Carried VU state**: the run's exit registers (gpu10 proved for Skin with TAIL: vi1 / vi2 / vi3 / vi5 from the tag
   shape, vf registers dead) and the header bookkeeping words it writes (0.x, 69, 79-85: the set-up writes them, it
   keeps running in stage 1; stage 2 needs a native store of exactly those words, read sets from vu1.md "Optimization
   8" / gow2-nat33's memos). In-place outputs and stream slots are dead for every other run (OUTPOISON) except the
   particle quad (q565..571 / q795..801: materialised on the CPU from the cache when a particle run follows) and kind
   3's q930 (one stored word, kept on the CPU).
5. **Kick**: the header GIF packet (A+D) is kicked as today, then one mesh command (PRE / PRIM of the batch's GIF tag +
   the A+D word kReg -> ring offset), exactly where the run's XGKICK of the vertices was.
Kept per skipped run: VIF walk of the per-frame part ~0.35-0.55 us, lookup / glue ~0.3, header unpack + kick + command
~0.5 (+ set-up ~1.4 in stage 1): ~1.2 us + set-up.

## 4. GS state, order, passes, Z
- **Draw order / state**: unchanged by construction: the mesh command sits at the XGKICK position in the GS stage
  queue, the header A+D state goes through the GS as now, the frontend applies the current state (gs_mesh.h, gpu7).
- **Texture layers / alpha passes / fail passes**: all layers of a batch take the same path (routing by kind, whole);
  the shader is invariant and rounds every operation toward zero (gpu13: `GOW_GPU_MESH_VCHK` 0 of 6.8 M vertices), so
  LEQUAL / GEQUAL layer passes see identical depth. Alpha-tested batches (gpu9's fail-pass bug: shader precision,
  ftoi4 saturation, batch split) go through `GOW_GPU_MESH_AFAIL`'s GPU route only once the tee is 0 for them.
- **Z**: the batch carries the GS thread's rounding mode at submit (slot word 87, gpu13 f50ad50); depth written by the
  same conversion as addVertexC.
- **Mixed paths** (CPU-path draws against GPU-path depth: shadow volume, fog sheet, decals): equal depth bits, so no
  new hazard once VCHK is 0.

## 5. Clipping and culling per kind
- **Skin (5) / Lit (4)**: the strip ADC comes from the static XYZ.w; per-batch sphere test on the CPU (set-up). Done in
  the model (gpu13), nothing new.
- **kCullClip (11, clipTagsT)**: per-triangle reject (ADC 0x8001) from clip codes against the guard band. On the GPU:
  vertex pulling, one invocation per triangle corner reads its triangle's three positions (computed bit-exactly) and
  emits a degenerate position when the VU would reject: the same decision from the same bits. Triangles the VU sends
  to the polygon clipper (kinds 3 / 31, their own runs from their own input) stay on the CPU path: the batch's sphere
  test (CPU) says whether a batch can need the clipper; such batches fall back whole.
- **Skin28 (6) / kind 28 / 33** (float XYZ to VU memory, then project / divide / ftoi; clip test): the same per-batch
  fallback rule; the per-vertex pass is one shader. Needs a CPU position-only pass only if the clip decision is per
  vertex inside a batch that the sphere test does not settle (to measure: share of batches with "maybe clipped").
- GPU clip-space clipping is not used: positions go out in GS screen space as the CPU path's do (same rasteriser input).

## 6. Exactness and the remaining tee differences
- Proven so far for the vertex math (Skin, Lit): `GOW_GPU_MESH_CHECK` (model vs exact kernel, 0 of 14 M), VCHK
  (shader readback vs CPU, 0 of 6.8 M), KEYCHK, VSTATE (exit registers, packets, carried words: 0 diffs with TAIL).
- **Open (blocks the "tee 0" criterion of any GPU route)**: gpu13's same-frame tee (mesh renderer vs CPU shadow) differs
  from present ~8000 on; at 8300 all 49 draws equal until draw 50, a sprite into **fbp 120 = the Z buffer memory as a
  colour target** whose content carries over from earlier frames. Next step there: trace the earliest differing
  present, find the first differing draw (likely a pass that reads the Z memory image, or destination alpha / RGB_ONLY
  fail draws left by the Skin batches). Step 1 of the prototype.
- New for run skip: VSTATE extended to "skip the whole run" (the run is executed after the skip on a copy and compared:
  VU data outside dead regions, exit registers, header words, GIF packets), and a cache check mode (every Nth sighting
  of a cached block re-hashed).

## 7. Expected GSWorker saving per kind (console, fight, max clocks, gpu13 session s1 `kindsum.py`, ~42 fps = 420 frames / 10 s)
Saved = runs x (us per run - kept); kept = 1.2 us + set-up (13 % of the kind's run time) in stage 1, 1.2 us in stage 2;
particles: kept ~3 us (records still parsed; instanced quads from the per-frame records).
| kind | share (gpu13) | runs / f | us / run now | ms/f now | saved stage 1 | saved stage 2 |
|---|---|---|---|---|---|---|
| 5 Skin | 23.6 % | 329 | 13.24 | 4.35 | **3.39** | 3.96 |
| 4 Lit | 15.0 % | 386 | 6.56 | 2.53 | 1.74 | 2.07 |
| 2 unlit | 11.1 % | 555 | 2.87 | 1.59 | 0.72 | 0.93 |
| 11 kCullClip | 9.6 % | 224 | 7.60 | 1.70 | 1.21 | 1.43 |
| 255 particles | 7.1 % | 21 | 67.1 | 1.44 | 1.37 | 1.37 |
| 28 | 7.1 % | 88 | 14.9 | 1.31 | 1.04 | 1.21 |
| 12 | 4.8 % | 188 | 4.10 | 0.77 | 0.45 | 0.55 |
| **total** | 78 % | | | 13.7 of 18.4 | **9.9** | **11.5** |
(The kept cost is an estimate from the console stage table, profile.md section 16: VIF walk 0.55, glue 0.56, set-up
1.42, unpack 0.87, output 0.95, bodies 0.72, kernels 5.93 us per average run.) GSWorker 18.4 -> ~7-8.5 ms/f; GSStage /
GSThread lose the vertex expansion of those kinds (gpu13: kick bytes of kinds 4 / 5 1 GB -> 18 MB per 10 s). The frame
then sits at GSThread (~14-16 ms/f now, less after), the GPU (~15 ms/f at default clocks, +0.5-1 ms for the vertex
stage) and GameThread (busy ~12.5): **fights ~55-60 fps** (+-20 %), not GSWorker-bound. Per kind each step is a separate
console A/B; Skin alone ~-3.4 ms/f of the worker (~+8-10 fps while GSWorker-bound).

## 8. Plan
1. Tee: find and fix the fbp-120 divergence of the existing mesh path (Skin only), tee 0 over the fight window.
2. Prototype, Skin (kind 5), stage 1: batch cache keyed by in-place segment address, skip of the static-stream UNPACKs
   and of the per-tag model / key, set-up kept, exit registers as TAIL. Checks: CHECK / VCHK / KEYCHK / VSTATE-skip, tee
   0. PC timing per run, then console A/B (paired, order-alternated, handheld, fight).
3. Lit (4) on the same machinery (its model exists), then kCullClip (11, triangle reject in the shader), unlit (2),
   28, 12; particles as instanced quads; set-up on the GPU (stage 2) last.

## 9. First measurements (gow2-gpu15, 2026-11-17, PC only)
Ext branch **gow2-gpu15** (worktree `ext/PS2Recomp-gpu7`, from gow2-gpu13 d4fb0fb), scripts `port/gpu15/` (`run.sh`,
`pcbuild.sh`, `tracecmp.py`).

**Tee (step 1), not solved.** Same-frame tee runs, Skin only (`GOW_GPU_MESH=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_TEE=1`):
- Without `GOW_GPU_MESH_AFAIL=1` every Skin batch expands on the CPU (all are alpha-tested with AFAIL != KEEP: in the
  fight test = 0x5360b = ATE, GEQUAL 0x60, AFAIL RGB_ONLY, **DATE**, ZTST GEQUAL), so the tee is trivially 0 (e1: 0 GPU
  batches). The GPU mesh path only draws with AFAIL=1.
- AFAIL=1 (e0): presents 6000-8300 0 px, 8400 / 8500 / 8600 differ (85 / 66 / 3 %). With `GOW_GPU_MESH_EXTENT=1` (the
  model's extent instead of the scissor, e2) still differs (7800 6 %, 7900 56 %, 8000 0, 8100 46 % ...): the extent is
  not the cause (gpu9 found the same). Frames go back to 0 between differing ones, so not only carried state.
- Candidate (not tested): these batches use **DATE**, which the backend implements by reading the target itself in the
  fragment stage after one texture barrier (`uDate`, gs_hw_backend.cpp): within one draw, fragments that read alpha
  another triangle of the same draw wrote are undefined in GL, so any difference in how the two renderers group /
  order the triangles of one GS batch (mesh indexed draw vs CPU strip) can change the result. Test next:
  `GOW_GPU_MESH_CPUIF` with a DATE bit, or the mesh batch drawn per triangle group with barriers.
- Trace tool: the backend's Present count drifts from the tee's present count, so `GOW_GPU_MESH_TEE_TRACE=<p>` of late
  presents never fired (r1). Fixed in f7887b1: a tee shot resyncs the count; `GOW_GPU_MESH_TEE_TRACE_TO=<p>` traces a
  range (`port/gpu15/tracecmp.py` per present). In the fight window (r3, 7700-7900) only one batch draw per present goes
  through `flushPending` (the trace point), so the trace does not see most draws there: the trace has to move into
  draw() / the raw-vertex path before it can find the first differing draw.

**Real per-run cost of a Skin mesh run (p1, PC, fight, `GOW_VU1PKT_KINDTIME=1 GOW_GPU_MESH_TIME=1`, mesh 1 + TAIL + AFAIL)**:
kind 5 = 3.96 + 0.34 (VIF) us per run; phases: run set-up 0.39, tag loop (`tset::loopA`) 2.61, kick 0.43, rest ~0.5.
In the tag loop: `mesh::tag` 188-192 ns x ~7.9 tags = ~1.5 us (kSetup + constants into the ring + key hash + exit
registers), the per-tag set-up (tset) ~1.1 us. What a run skip with the set-up kept on the CPU (stage 1) removes: the
vertex-stream UNPACKs (part of the 0.34 us VIF) and the key hash (~0.5 us): **~0.6-0.8 us of ~4.3 us per Skin run
(~15-19 %)**, on the console ~0.5-0.7 ms/f on top of gpu13's ~1.3 ms/f, i.e. **Skin ~1.9 ms/f in total instead of the
estimated 3.4**. The rest of the estimate needs stage 2 (set-up + kSetup in the vertex stage: the tag loop and most of
`mesh::tag` gone; PC per run ~4.3 -> ~1.4 us), which requires the set-up's arithmetic bit-exact on the GPU (RZ, ERLENG /
DIV) and the header bookkeeping words written natively. Reported to the user before extending (brief rule).

## 10. Tee cause, framework for the other kinds (gow2-gpu16, 2026-11-17, PC)
Ext branch **gow2-gpu16** (worktree `ext/PS2Recomp-gpu7`, from gow2-gpu15 f7887b1), scripts `port/gpu16/` (`run.sh`,
`pcbuild.sh`, `tracecmp.py` with vertex / palette hashes, `tee_ab.sh`).

**Tee cause.** gpu15's DATE suspect was a misread: TEST 0x5360b is ATE GEQUAL 0x60, AFAIL RGB_ONLY, ZTE GEQUAL, **DATE
off** (bit 14 = 0). The trace (`[tee-trace]` now also hashes each CPU batch's vertices + indices and the palette of
indexed draws, `vtx=`) found the first differing draw in every fight window (t1 8043, t2 8214, t6 9699) at the same
place: draw 6 of the frame, a 2679-triangle environment pass (ALPHA 0x01 = (Cd - Cs) * As + Cs, PSMT4 texture, CPU
vertices in **both** renderers), with equal state, vertices, palette and input target, different output. That blend
form was not in the fixed-function list, so it ran as **shader blending**: the fragment stage reads its own target
after one barrier at the start of the draw, undefined in GL where triangles of the same draw overlap (and the fail draw
of its two alpha-test passes read the pass draw's writes without any barrier). Two identical renderers fed the same
stream agree (control t7: `GOW_GPU_MESH=0` + tee, 81 shots 6000-14000, all 0 px); with the mesh path on, the extra
GPU work in one renderer changes the timing of the undefined reads and the pass differs, then propagates into later
frames (the "fbp 120" sprite gpu13 saw reads that frame's results).
- Fix: ALPHA A = Cd, B = Cs, D = Cs is drawn fixed-function as Cs * (1 - C) + Cd * C (the mirror of the common
  Cs * C + Cd * (1 - C) form, same factor range), no destination read (`GOW_GS_HW_BLEND10=0`: the shader blend as
  before). Also: a fail draw that reads the target (DATE, shader blend, Z alias) gets a barrier after the pass draw.
- Side finding: the mesh ring (8 MB) has no back-pressure; a GS thread lagging by more than the ring would read another
  run's constants (`seq` is now cleared when a command slot is reused, so the existing stale check sees it). PC tee runs
  use `GOW_GPU_MESH_RING_MB` (default 64 on PC; the console keeps 8 MB). Not the tee cause (t4 differed with 64 MB).
- **Result: not yet tee 0.** t8 (fix built in, 81 shots 6000-14000): still differs from 10100 on (t4 before the fix:
  from 9800; run-to-run timing moves the window). t9 trace (9000-10600): the environment pass is no longer the first
  difference; the first one is now **draw ~48 of each frame, the fbp 120 sprite pass** (32 triangles, TEX0 tbp 0x100
  CT16 = the frame fbp 8 read as 16 bit, ALPHA 0x80000000a4 = (Cs - Cd) * FIX with FIX 0x80, target fbp 120 = the Z
  buffer's memory used as a colour target), equal state / vertices / input frame / depth, different result. That ALPHA
  form (A = Cs, B = Cd, C = FIX, D = 0) is also not in the fixed-function list, i.e. shader blending that reads fbp 120,
  and fbp 120's colour content before the draw is not covered by the trace (only the draw's own target after the
  draw is hashed; it may already differ: t9's first traced present differed at draw 0). Next: (1) trace the target's
  content before each draw too (or hash every target at the trace point); (2) start the trace earlier (from 7000) to
  find the very first differing draw; (3) candidate fix in the same class: (Cs - Cd) * F as fixed-function
  (sf = df = CONSTANT, FUNC_SUBTRACT; exact for FIX <= 128); (4) list every remaining shader-blend / DATE / Z-alias
  batch of the fight (`GOW_GS_HW_STATS` unsupportedBlend) and make each either fixed-function or barrier-run (draw()'s
  per-triangle barrier runs, today only for COLCLAMP = 0), so no draw reads a target it writes without a barrier.

**Framework hooks for the other kinds (owner of the kinds: gow2-gpu17).** Stable interface:
- Families: `gsmesh::kSkin` 0, `kSkin28` 1, (Lit = 2 inside the Skin path), **8 and up = other kinds**
  (`kFirstKind`, `kUnlit2` = 8). `gsmesh::vertex()` sends family >= 8 to `gsmesh::kindVertex()` (CPU model), defined in
  `ps2xRuntime/src/lib/gs/gs_mesh_kinds.cpp` (gpu17's file; stub returns a zero vertex).
- Compact vertex: 8 words; w1 bit 31 = ADC, w5 low half = nz (Skin / Lit), **w5 bits 16-31 = family marker**
  (0 = Skin / Lit main path), w7 = the vertex's tag index. Constants: 20 rows per tag (`kConstQw`), slot words 80-87 are
  the backend's (k0 / zmask / zinv / 1/zmax / rounding) and stay untouched.
- Vertex stage = `kVsMeshHead` + `kVsMeshKindsSource` (gs_mesh_kinds.cpp) + `kVsMeshMain`, compiled as one text
  (`meshVsSource()`; `tools/switch/dk_shaders.py` reads both files and compiles the same concatenation for deko3d).
  The head has the buffers, `C(cb, row)`, the rounding helpers (rz / mz / az / rcpZ / itofZ / ftoi4) and
  `meshOut(ivec3 ip, vec4 col, vec3 stq, uint cb)` (the GS conversion: x / y / Z exactly as addVertexC, then the
  varyings). `main()` reads the marker first: `fam != 0` -> `meshKind(fam, vb, cb)` (vb = the vertex's first pool word,
  cb = its slot's first word), which ends with `meshOut`.

## 11. The other kinds on the mesh path (gow2-gpu17, 2026-11-17, PC)
Owner of every VU1 kind except Skin 5 / Lit 4 / Skin28 6 / 28 / the clip kinds 11 / 12 (gow2-gpu16 / gpu18). Ext branch
**gow2-gpu17** (worktree `ext/PS2Recomp-gpu17`, on the framework branch gow2-gpu16), scripts `port/gpu17/` (`pcbuild.sh`,
`run.sh`, `seed.sh` = how the worktree's build folder was seeded from ext/PS2Recomp-gpu7). Files: worker side
`ps2xRuntime/src/lib/vu/ps2_vu1_pkt_mesh_unlit.inl` (`tv::meshu`), models `include/runtime/gs/gs_mesh_kinds.h`
(`gsmesh::kinds`, not included by gs_mesh.h), `src/lib/gs/gs_mesh_kinds.cpp` (`kindVertex`, `kVsMeshKindsSource`).

**Kind 2 (unlit 3d0d1206, family 8 = `GOW_GPU_MESH` bit 8, 0x100): done on PC.** Its loop (`d3::vertices`) touches no
VU register: per vertex pos = vf23 + vf20 x + vf21 y + vf22 z (itof4), Q = DIV 1 / pos.w (w = 0: +-FLT_MAX), XYZ =
ftoi4(pos * Q), STQ = (itof12 S, itof12 T, 1) * Q, in place; RGBA and the w lanes as received. So the run (`runUnlit<2>`,
eligible: the Div loop, no clip path / strip clip test / continuation / 0x15d0 copy) does not run the loop at all:
- per tag (`meshu::tag`, instead of `d3::vertices`): the four set-up rows into the command's constants, each vertex packed
  (narrow: XYZ in int16 as Skin's layout; **wide**: XYZ int32 in words 0 / 4 / 1, ADC in word 5 bit 1, 12 % of the
  vertices), word 5 = 8 << 16 (the family marker), the raw input qwords into the run's key;
- the in-place outputs that a later run reads (the particle quad q565-571 / q795-801, 54 % of the tags touch it): the
  exact loop on just those vertices (one vertex = one function of its own inputs);
- at the kick (`meshu::finish`): GIF tag check (PACKED ST RGBAQ XYZ2, or ST NOP RGBAQ XYZ2; PRE, triangle strip, FST 0, no
  fog; vertices from the slot's first vertex in order), key -> pool entry (the shared `tv::mesh::tab()` / pool / index
  halves), the mesh command into the ring, the 2-qword packet. Anything else: the exact loop on every recorded tag with
  the rows it had (`flush`), the normal kick; either way exact. No exit registers or header words to carry (the loop
  writes none).
- GPU: `meshUnlit2` in kVsMeshKindsSource, every operation rounded toward zero (the head's helpers) but zero results keep
  their IEEE sign (`mzk` / `azk`: the head's `rz` turns an exact -0 into +0, which would flip an STQ sign bit or DIV's
  +-FLT_MAX), DIV as `rcpw` (w = 0 -> +-FLT_MAX, |w| > 2^126 -> +-0 under FTZ), FTOI4 saturating at 2^31 as `ftoiv<4>`
  (the head's `ftoi4` saturates from 2147483520). CPU model `gsmesh::kinds::unlit` = the kernel's own SSE operations.

Checks (PC, fight runs, 300 s, `GOW_GPU_MESH=0x100`): `GOW_GPU_MESH_CHECK=1` model vs the exact loop **0 of 15.5 M
vertices**; `GOW_GPU_MESH_VSTATE=1` **223,637 meshed runs, 0 data / 0 packet-prefix / 0 carry differences**;
`GOW_GPU_MESH_KEYCHK=1` 2.9 M hits, 0 differing (key misses: 628 of 223,637); `GOW_GPU_MESH_VCHK=1` (shader readback vs
ExpandMesh + addVertexC) **0 of 87.5 M vertices, 0 triangle lists** (1.25 M batches).

**Tee (kind 2 only, `GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1`, shots every 100 presents 6000-14000): not 0.** t2: 0 up to
present 9700, then 8-100 % (first: Kratos' glow / shield highlight and a horizontal edge). The null tee t3, same
commands drawn by the CPU path (`GOW_GPU_MESH_CPU=1`), is 0 in all 81 shots: the kind's vertices are exact (VCHK), the
difference is in the backend's GPU draw of these batches (open; next: the tee trace at the first differing present).

**Families 9 / 10 (gow2-gpu19): kinds 10 / 15 (`d3::verticesUnlitAb`, `GOW_GPU_MESH` bit 9, 0x200) and 16 / 17
(`d3::verticesPosAb`, bit 10, 0x400).** Same machinery as kind 2 (`tv::meshu`, now one Run with a family; `meshu::tag(fam,
...)` replaces the loop call in runUnlit for any kind whose loop is Div (K = 2) / UnlitAb / PosAb; `exact()` = the family's
loop). Their loops use the nlit::x operations (normalised operands, `maddc`, clamps, `rcpv`); the models / shader reuse kind
2's plain arithmetic, which is the same bits **when every lane of rows 0-3 is 0 or in [2^-60, 2^60]**
(`gsmesh::kinds::rowsPlain`: with itof4 inputs no product underflows or overflows and every non-zero exact sum is a
multiple of 2^-87, so maddc's exact path never changes a value and rcpv is the plain quotient or +-FLT_MAX); a tag outside
that range runs the exact loop (`range` in the stats). UnlitAb: ST = (itof12 S, itof12 T) + 0 not divided, Q = row 6 / 7 .z
(= x::add(vf9 / vf8, 0), precomputed per tag; rows 4 / 5 the raw registers for the fallback), the vertex's block in word 5
bit 2 ((blk + j + 1) & 1, blk = the run's loop blocks before the tag). PosAb: STQ = the ST qword's bits (words 2-4; a wide
vertex has no word for Q -> exact loop, `wideQ`). Shader: `posDivK` (shared position), `meshUnlitAb`, `meshPosAb`.
**Status (gow2-gpu22): kinds 15 and 16 convert, exact on PC.** Kinds 10 / 17 run on the clip path (undo; the clipper
reads their loop outputs): they go with GPU clipping. Kind 15's batches are PACKED ST XYZ2 only (GIF hi 0x52, prim 0x5c,
S = 2): colour and Q come from the GS RGBAQ register at the draw (framework item 1). Kind 16's tags: S = 1 (XYZ2 only)
and S = 2 (census over a fight run: ~1 : 4 to 1 : 19), the vertex's other registers from the draw-time state; a tag with
S = 1 has no ST / RGBA qword (`tag` takes the XYZ qword for both: before the fix it indexed at[-1] and crashed). Wide
kind-16 vertices still run the exact loop (`wideQ`, ~5 % of its vertices in one window). Kind 3's callback form (cbLoop
= kind 2's Div loop) runs as family 8 (`meshU` / `meshu::tag` on `loopSel == kLoopDiv`). Checks (0x700, fight, 300 s):
CHECK 0 bad (kind 2 24.7 M, family 10 0.47 M vertices; the family 9 numbers before 978b23b were the check comparing an
RGBA qword the S = 2 input does not have), VSTATE 0 data / prefix / carry diffs, KEYCHK 0; VCHK alone 0 of 65.3 M vertices,
0 triangle lists. **Tee 0** (0x730, with gpu21's eab1205: 78 of 78 shots 0 px; without it, after framework change 2 alone,
still 45 of 81 differing from present 9600: change 2 did not shrink it, the shared backend state was the cause).
`GOW_VU1PKT_PARTCENSUS=1` (ps2_vu1_pkt_part.inl, `[vu1pkt-part-census]`): particle elements per routine, drawn / culled,
time in the key / track part vs the routine.

**Framework items (gow2-gpu19, agreed with gpu18 / main, 2026-11-17)**: (2) the frontend state after a mesh draw: `Cmd`
carries the batch's last vertex (`lastS / lastT / lastQ` bits, `lastRgba`, `gsmesh::setLast` from the model on the pool
vertex, both workers), `GS::meshDraw` applies the tag's ST / RGBAQ writes as the CPU batch leaves them (m_curS / T,
m_packedStQ (0 -> 1), m_curR-A, m_curQ); before, a later packet drawing without its own RGBAQ / ST (kind 15's ST XYZ2
batches) used stale values on the mesh path (invisible to the tee: both renderers share the frontend). (1) slot 88 -> 96
words with the draw-time RGBAQ for families without RGBAQ in their tag. (3) wind kinds 13 / 14 / 8 / 9: ADC = the
screen-space winding of (v-2, v-1, v) against the vertex's flags (`tv::wind::pass`), unknown to the worker without
projecting: the pool holds the strip (first nVerts: ExpandMesh / the model, which reads v-1 / v-2 through the pointer) plus
three corner records per strip triangle after it (inside the half's `vUsed`, so the back-pressure covers them); the index
list references the corner records, `meshKind` for a corner computes its triangle's winding and emits a degenerate
position when culled; VCHK's triangle-list comparison has to understand that. The pipeline's exit registers / the prime
pass's scratch stores depend only on the tag's last / first few vertices (exact kernel on those).

**Particles (kind 255), census for the GPU form (gow2-gpu22, PC fight run p1, 300 s, `GOW_VU1PKT_PARTCENSUS=1`)**: 169 k
runs, 7.36 M elements (~44 per run), none skipped by age; by routine drawn / culled: strip1 (0x1db0) 3.44 M / 140, sprite
(0x1488, rotated) 2.91 M / 33.6 k, axes (0x1a68) 0.94 M / 0, point 27 k, streak 8 k, facing / dot / strip2 0. Time
(census timer included): key lists + age + tracks 837 ms, routines 791 ms (sprite 411, strip1 267, axes 112). So three
routines cover 99.5 % of the drawn elements and the routine part is about half of the program's time; culling is rare
(0.5 %). Each drawn element is its own GIF packet and kick (`body`: tag c16 + corners, EOP, kick, buffer swap 563 <-> 793).
GPU form to build: the key / track part stays on the worker (data-dependent snippets); per element the routine's inputs
(qw 546 colour, 547 position / size, 548 / 549 axes, the age, the run's matrix / projection / size / c14-c18 as the
command's constants) become a record; a shader per routine builds the corners with the VU operations (clamps, RZ, DIV)
and emits a degenerate primitive where the clip test culls; all of a run's elements become one mesh command (c16 is per
run, so one GIF layout). The double buffer is carried state: the exact routine still has to write the last element of
each buffer (what the next run's 0x18 entry and VSTATE see).
Packet layouts (`[vu1pkt-part-pkt]`, the census dumps the first 3 packets per routine; runs p2 / p3):
- **sprite 0x1488**: one GIF tag, PACKED, NLOOP 1, PRE, PRIM 0x154 (triangle strip, TME, ABE, **FST 1 = UV**), NREG 9,
  regs RGBAQ, then 4 x (UV, XYZ2): one flat colour, a 4-vertex strip (2 triangles), ADC on the first two XYZ2. UV takes
  only the x / y lanes, so the stale z / w lanes of the buffer do not reach the GS.
- **strip1 0x1db0**: two tags. c15: PACKED, NLOOP 1, PRE, PRIM 0x14d (**triangle fan**, Gouraud, no texture, ABE, FST 1),
  NREG 3 = RGBAQ (centre colour), XYZ2 (centre), RGBAQ (rim colour); then c16: PACKED, NLOOP segs + 1 (9 in the dumps),
  NREG 1 = XYZ2: the rim (first point repeated at the end), no ADC. Gouraud: the centre vertex has colour A, the rim B.
- axes (0x1a68) was not dumped in 300 s (rarer than in p1; it shares `quadFrom` / `quadCorners` with facing).
- XYZ2 x / y are written as float bits (the 0x3c80xxxx values: the low 16 bits are the 12.4 coordinate, made by the
  routine's float adds), z a 24-bit integer; on the GPU the corner math has to produce the same bits.
Framework needs before particles can go on the mesh path (to agree with the framework owner): FST 1 (UV) vertices in
`meshOut` / the mesh draw; triangle fans; one mesh command standing for many small GIF packets of one run (each element
is its own packet and kick, NLOOP 1 / segs + 1), with RGBAQ written between XYZ2s (fan centre / rim colours).

**Family 11: the wind kinds 13 / 14 (8 / 9's callback form) (gow2-gpu24, `GOW_GPU_MESH` bit 11, 0x800).** Worker
`ps2xRuntime/src/lib/vu/ps2_vu1_pkt_mesh_wind.inl` (`tv::meshw`), model `gsmesh::kinds::wind` (gs_mesh_kinds.h), shader
`meshWind` (gs_mesh_kinds.cpp). The design of item (3) as built:
- **Worker**: the run's one tag (wind runs are single-tag) with rows 0-3 = the kernel's `wind::Setup` (vf20-22 normalised,
  vf23 + 0) inside `rowsPlain` (else exact). `windTag(..., tail)` runs the prime call as always (its stores into 930 + are the
  entry state's) and only the main call's **last 6 passes, without the in-place stores**: a pass's values depend only on the
  vertices of the 5 passes before it and on lanes no pass writes (the main call's entry values), so the exit registers, the
  MAC flags and the scratch stores are the full loop's (CHECK compares them: `exit` / `mem`). The vertices' XYZ qwords stay
  inputs (VSTATE `allow`, as kind 2). Not converted (the loop as before): wide XYZ (int32), the particle quad, rows out of
  range, more than 256 vertices, S > 4, KCHECK on. At the kick a GIF tag that does not fit (layouts as meshu's) runs the
  full loop from the saved entry state on a copy (`redo`: the in-place outputs; the run's registers are already the same).
- **Pool**: the strip (n compact strip records: x | y, z | flags, the ST qword's S / T / Q bits, RGBA bytes, word 5 bit 4 =
  a triangle closes here, bit 5 = Swap), then **3 corner records per strip triangle** (`Cmd::extra` = 3 (n - 2); word 0 =
  records back to the triangle's last strip vertex, word 1 = the corner, word 5 bit 3). The index list = every triangle's
  three corner records, culled or not (the worker does not know the winding).
- **GPU** (`meshWind`): a strip record outputs its vertex (VCHK, nothing else draws them); a corner record computes the
  screen positions of its triangle's three strip vertices (clip = the rows by itof4 XYZ, Q = rcpwk(w), screen = (x Q, y Q,
  2^20 - z Q), all rounded toward zero as the head's helpers), the winding E = s2.xy - (s1.xy + 0), F = (s1.xy - (s0.xy +
  0)) + 0, (wa, wb) = Swap ? (F, E) : (E, F), MSUB wa.x wb.y - wb.x wa.y's lane-x MAC flags (`msubFlagsK`: the rounded
  product / difference where maddc's fast path holds, else maddExact's lane: rf's sign, or the exact value's class Z / U / O
  in double, TwoSum pairs; only that rare path uses fp64, which uam compiles), drawn when flags == (vertex flags + 127) &
  0x8080; a culled triangle's corners all get one position outside the view. The CPU path (ExpandMesh) draws the strip
  with the model's ADC, which reads the two strip records before it.
- **Model** (`gsmesh::kinds::wind`): the kernel's SSE operations; the winding's MSUB is `vu1n::maddc<true>` on lane x with
  the other lanes 0. Not modelled (documented residual): the kernel's MSUB is a 4-lane op whose y / z / w lanes (B's
  partial transform of the next vertex, the entry's edge z / w) can send lane x through maddExact although lane x itself is
  on the fast path; that changes lane x's flags only when |the product| < 2^-102 or |the difference| is within 2^105 of
  FLT_MAX (screen edges of ~2^-51 or ~2^64 pixels).
- **Framework (in this branch, for the owner)**: `Cmd::pad` -> `Cmd::extra` (uploaded with the strip: `poolBase + nVerts +
  extra`); VCHK draws the corner records too and checks each triangle (culled as the CPU strip's kick, else bit-equal to
  the strip vertices' outputs; index list = the corners); `windMark` is the shader's hook for that (word 10).

**Still to do (order of section 11)**: 13 / 14 (item 3: family 11 above), 255 particles (above), 3's own NoDiv form (+ clipper), 33 and
the generic entries (kinds 22 / 31-33 use lit-family loops: tv::F46 / tv::Ee4T through `tagT`, i.e. tv::mesh's Lit
machinery, not tv::meshu).

**PC timing** (fight, `GOW_VU1PKT_KINDTIME=1`, k0 off / k1 `GOW_GPU_MESH=0x100 GOW_GPU_MESH_AFAIL=1`, `kindsum.py`): kind 2
**1.91 -> 1.24 us per run (-35 %)**, the worker's kind-2 share 13.9 -> 9.8 %, its kick bytes **762 -> 16 MB per 10 s**
(GSStage / GSThread relief). Console not measured yet (one check per milestone).

## 12. Tee: target reads, the tee's own races, mesh back-pressure (gow2-gpu18, 2026-11-17, PC)
Ext branch **gow2-gpu16** (worktree `ext/PS2Recomp-gpu7`, gpu18's commits on top of d49a459), scripts `port/gpu18/`
(`run.sh`, `pcbuild.sh`, `tee_ab.sh` = shots every 50 presents 6000-12000 with `GOW_GPU_MESH=1 TAIL=1 AFAIL=1 TEE=1`,
`tracecmp.py`).
- **Target-reading draws made defined** (backend only): ALPHA 0xa4 with FIX 128 (= Cs - Cd, clamped at 0; the fbp 120
  sprite pass) is drawn fixed-function (FUNC_SUBTRACT, ONE / ONE; 32-bit targets; `GOW_GS_HW_BLEND10=0` old). Every CPU
  batch that still reads its own target in the fragment stage (shader blend, DATE, Z alias: `readsOwnTarget`) or samples
  it (colour / reinterpreted / its own depth buffer: `texSelf`) is drawn as **barrier runs**, pass and fail draw
  (`drawRuns`: a barrier only before a triangle whose bounding box meets one of the current run; the COLCLAMP 0 shadow
  volume form generalised; indexed batches are expanded first). `GOW_GS_HW_SELFRUN=0`: one draw after one barrier, as
  before. A draw sampling its own depth buffer now gets a barrier (it had none). GPU mesh batches that read their target
  are counted (`[gs-hw-mesh] ... selfread`; 0 in the fight) and can be sent to the CPU (`GOW_GPU_MESH_SELFCPU=1`).
- **The tee's own race**: both tee renderers shared one GS memory image while each runs on its own GS thread; the one
  ahead wrote later frames' uploads (UploadImage / WriteVram) into memory the other still decoded textures / palettes
  from. The shadow now keeps its own copy (`GOW_GPU_MESH_TEE_SHAREVRAM=1`: shared).
- **Trace**: `[tee-trace]` also carries `pre=` (the draw's target hashed before the draw, part of the compared state) and
  `afail=`. t5 (trace 8800-10200): the first difference was a **GPU mesh batch that drew nothing** in the mesh renderer
  (draw 47 of present 9535, 1984 triangles, colour and depth unchanged), the CPU renderer drew it.
- **Mesh back-pressure** (`gs_mesh.h`, framework change): the GS threads read a command's ring bytes and its pool /
  index range when they consume it, possibly frames later; nothing stopped the worker from reusing a pool half (two
  generations later, ~2 fight frames of vertices) or the ring (8 MB on the console = ~1.3 fight frames) under commands
  still queued. Now each GS thread publishes the last `Cmd::seq` it consumed (`gsmesh::consumed`, registered on its first
  mesh command, at most 2: the tee), and the worker waits (`gsmesh::waitConsumed`, yield, at most 200 ms then on, counted)
  before it reuses a pool half (until the other half's last generation is consumed) or enters a ring quarter (until the
  last command that started there one lap ago is consumed). `[gpu-mesh] ... waits n (ms, timeouts n)` on the worker,
  `[gs-hw-mesh] ... overrun n` on the GS side (batches consumed after their half was reused: should stay 0).
- Shader head `rz()`: an exact or flushed zero keeps its sign (it returned +0 for -0; the CPU keeps -0; gpu17's
  finding); deko3d table regenerated.
- **Result: tee not yet 0.** Runs t1-t7 (each fix built in) still differ from ~8400-9200 on (before: 0 px). t7 (all of
  the above): from 9200; `[gpu-mesh] waits 0`, `[gs-hw-mesh] overrun 0 / selfread 0` over the whole run, so neither the
  pool / ring reuse nor target reads by mesh batches explain the rest (the back-pressure stays as a safety net; t6's
  waits with 200 ms timeouts were a bug of the first ring-quarter test, fixed: the quarter of the reservation's end only).
  Open leads for the next agent: (a) the t5 trace's first difference, a GPU mesh batch (test 0x5360b, AFAIL RGB_ONLY,
  1984 triangles) that changed nothing in the mesh renderer: trace it again (`GOW_GPU_MESH_TEE_TRACE`) and check
  its slot constants / pool range / alpha plan at the draw (pending batches joined over many submits: slot ring 8192,
  pool half re-upload while pending); (b) gpu19's finding: `meshDraw` does not leave the frontend state the CPU path's
  last vertex leaves (RGBA / Q / ST), so a later batch without RGBAQ / ST writes draws with stale values (fix planned by
  gpu19 in the framework: last-vertex state in `Cmd`); (c) gpu17: with the same commands drawn on the CPU
  (`GOW_GPU_MESH_CPU=1`) the tee is 0, so the difference is in the GPU draw path.

## 13. Tee cause found: shared mesh state between the tee's renderers (gow2-gpu21, 2026-11-17, PC)
Ext branch **gow2-gpu16** (worktree `ext/PS2Recomp-gpu7`), scripts `port/gpu21/` (copies of gpu18's: `pcbuild.sh`,
`run.sh`, `tee_ab.sh`, `tracecmp.py`).
- **Cause of every remaining tee difference since gpu8**: the GPU mesh path's backend state in `gs_hw_backend.cpp`
  (`meshBuf`, `meshVsId`, `pendingMesh`, `meshDrawing`, `meshSlot`, `meshUploaded` / `meshGenOf`, `meshSlotStage`,
  `pendingCmds`, `meshDiag`, `meshExtX/Y`) was declared at namespace scope (anonymous namespace before
  `struct GSHwBackend::Impl`), so the two `GSHwBackend` instances of `GOW_GPU_MESH_TEE` (each on its own GS thread)
  shared it. Seen with a `SAMPLES_PASSED` query per traced mesh draw (`[tee-mesh] r=m|s ... samples= ... probe samples=`,
  only inside the `GOW_GPU_MESH_TEE_TRACE` window): the shadow renderer, which never receives mesh commands, drew CPU
  batches with the mesh vertex stage (its `meshDrawing` set by the other thread: CPU indices 0, 1, 2 read as pool
  indices, 0 samples), and the mesh renderer lost / mixed its pending mesh state (gpu18's t5 "mesh batch that drew
  nothing"). It also explains gpu17's kind-2 result (tee differs, `GOW_GPU_MESH_CPU=1` null tee 0: with no GPU mesh
  batch the shared state is never set). The state is now a member of `Impl` (commit eab1205). The console runs one
  renderer, so console pictures were not affected; only the tee was.
- **Result**: t1 (`tee_ab.sh`, shots every 50 presents 6000-12000, `GOW_GPU_MESH=1 TAIL=1 AFAIL=1 TEE=1`, gpu19's
  framework items (last-vertex state 9acc7e9, draw-time ST / RGBAQ slot words 4cb0035) in): **120 of 121 shots 0 px**,
  one shot (11700) 0.0009 % (a few pixels); `waits 0`, `overrun 0`, `selfread 0`, stale 0. Before: from ~9000 on,
  1-97 % per shot. The few-pixel residual is open (one shot; not traced yet).
- Not the cause (excluded on the way): Z-inverted mesh batches (`GOW_GPU_MESH_CPUIF=1`: same differences);
  pool / slot / index upload (`VCHK`); `GOW_GPU_MESH_VCHK=2` (late check) stopped the PC run after ~30 s (not
  investigated; use `VCHK=1`).
- deko3d table regenerated for the framework items (ed3eea7).

**Stage 2 (Skin 5 / Lit 4 set-up on the GPU): not started; notes for the next agent.** Set-up per tag runs before the
loop callback (`tv::tset` path A: `tagCheckedA` -> `tagT`, ps2_vu1_pkt_setup.inl ~1202 / 1539; `loopA` ~1556 is only
the loop; the mesh hook `tv::mesh::tag<K>` (ps2_vu1_pkt_mesh.inl ~178) reads the finished set-up through
`kSetup<K>` = `OnA<K>::setup` (setup.inl ~1599 Lit / ~1632 Skin) into the 20 rows). The float work of `tagT` is
`scaleRows4V` / `secondMatrixV` / `lightRows3V` (ps2_vu1_nat_lit.inl ~1400-1640) plus ERLENG, `aFin` rows and the
texGen branch. Their hot path is `x::BoundOps` = plain RZ MUL / ADD / SUB on inputs inside `bigWithin<kBoundF>` (no
product under- / overflows), `fo.ok()` only adds tiny-result / overflow tests; out of bounds -> `...VFull` (FastOps /
exact maddc). So a GPU pre-pass can use the shader head's `mz` / `az` (RZ via error terms) for the bounded case if
the CPU keeps the cheap input bound test per tag (out of bounds: CPU tagT for that tag), or implement the VU adder
exactly in GLSL for all cases. Open before coding: which set-up results the CPU still needs after the run (the run's
exit registers / MAC state, the next tag's carried lr / lr2 / m2 / lc: VSTATE must stay 0); the compute dispatch exists
on both backends (`Api::DispatchCompute`, gs_dk.cpp ~1525).

## 14. Tee 0, stage 2: the later tags' set-up on the GPU (gow2-gpu23, 2026-11-17, PC)
Ext branch **gow2-gpu16** (worktree `ext/PS2Recomp-gpu7`), scripts `port/gpu23/` (copies of gpu21's).

**Tee.** gpu21's one-shot residual (present 11700, 0.0009 %) did not come back in a rerun (t1: every compared shot 0 px)
but two presents had no shadow shot ("no tee shot": the shadow took the unchanged-picture shortcut of `Present`). Fixes:
both vertex stages (`kVsSource`, `kVsMeshHead`) declare `precise gl_Position` (the clip transform `p * uInvSize * 2 - 1`
may otherwise be contracted to an fma differently in the two programs: equal PS2 positions, 1-ulp different clip
positions, a few edge pixels), and a tee shot never takes the shortcut. t2 (`tee_ab.sh`, shots every 50 presents
6000-12000, `GOW_GPU_MESH=1 TAIL=1 AFAIL=1 TEE=1`): **121 of 121 shots 0 px**, stale 0. gow2-gpu22 saw 78 / 78 with
its kinds (0x730). `GOW_GPU_MESH_VCHK=2` (late check) ran 200 s without stopping (gpu21's stop not reproduced; 0 bad).

**Where the Skin worker time was** (PC fight, `GOW_VU1PKT_KINDTIME=1`, `[vu1-phase]` now splits out the later tags'
set-up): Skin (K5) 2.24 us per run = set-up 0.29 + vertices 1.63 (of which **later tags' set-up 0.52 us, 5.8 tags per
run, all full set-ups**) + kick 0.32; Lit (K4) 0.43 later tags per run, 0.03 us. So the later tags' `tagT` was ~23 % of
a meshed Skin run.

**Stage 2 design.** The branch words of the later tags' set-up (i3 / i6 / i1, from i10) are constant over a run, so each
later tag recomputes the same groups (second matrix, light rows, scaled matrices) from its own inputs; nothing carries
from one later tag to the next except through path A (the first tag, CPU). The registers the groups leave are read only
by the tag's own loop (skipped on the mesh path with `GOW_GPU_MESH_TAIL >= 1`) and by a fallback. So:
- worker (`tv::tset::tagDefer`, ps2_vu1_pkt_setup.inl): tagT without its float groups (ERLENG, `secondMatrixV`,
  `lightRows3V` x2, `scaleRows4V` x2) when every input lane is 0 or in [2^-32, 2^28] (`x::bigWithin<kBoundF>` on the
  matrix rows, the loaded second-matrix rows, l456, l362: the groups' BoundOps form, plain operations rounded toward
  zero with no under- / overflow, so the bounded form's results are the kernel's); texGen (i1 < 0) and 0x11d0 tags run
  tagT. Conditions (`tv::mesh::deferOk`): mesh run active and not mixed, TAIL >= 1, no CHECK / KCHECK, typed loops on,
  `GOW_GPU_MESH_SET` not 0. The integer part, the cheap lane moves and the record of inputs stay on the worker.
  `tagFloat` finishes the groups exactly as tagT (its order; ACC / MAC state of the last group) when the worker needs
  them after all: a fallback in `tv::mesh::tag` (why / fit / tail decline: `undone`) or a loop call that did not take
  the tag (`tv::mesh::undefer` after `loopVertices`).
- record: the ring's per-tag record is now **24 qwords** (`gsmesh::kConstQw`; `kRows` = 20 set-up rows + rows 20-22 =
  l362, word 92 = flags `kSetDefer | kSetM2 | kSetLr | kSetLit`); a deferred tag's inputs sit in the rows they become
  (15-18 the matrix rows as loaded, 11-14 the loaded second-matrix rows, 1-3 l456). GPU slot **28 qwords** (112 words,
  `kSlotQw`): rows 0-79, the backend's 80-95 (unchanged), the stage-2 record 96-111. Other families keep rows 20-23 zero.
- GPU: `meshSetup` in `kVsMeshMain` (the rows loaded into `R[20]`, the groups computed from the inputs with the head's
  RZ helpers when slot word 108 has bit 0); CPU: `gsmesh::setupRows` (gs_mesh.h, the same operations under the caller's
  RZ / FTZ, `volatile` so no fma contraction on aarch64) for every CPU use of a record (ExpandMesh, setLast, the worker's
  quad outputs and fillOutputs).
- Placement: in the vertex stage, per vertex, not a compute pre-pass: no dispatch, barrier or extra buffer per batch;
  the extra arithmetic is ~200 RZ operations per Skin vertex (~0.4 M Skin vertices / s in the fight), well under 1 % of
  the Switch GPU. A compute pre-pass per tag (60x less arithmetic) remains an option if the vertex stage becomes the
  limit.

Checks (PC, fight, `GOW_GPU_MESH=5` = Skin + Lit, TAIL=1 AFAIL=1): **`GOW_GPU_MESH_SETCHK=1`** (per deferred tag: exact
tagT on a copy of the state vs setupRows on the record, all 20 rows bit for bit) **8.43 M deferred tags, 0 different**;
8163 finished on the worker (fallbacks).
`GOW_GPU_MESH_VCHK=1` (shader readback vs setupRows + ExpandMesh + addVertexC) **87.5 M vertices, 1.6 M batches, 0 bad,
0 triangle lists**. `GOW_GPU_MESH_VSTATE=1`: packets 0, carried words 0, data diffs only qwords 931 / 933 / 934 (the
prime pass's scratch stores of TAIL=1, written before read; identical with `GOW_GPU_MESH_SET=0`, gpu-mesh.md). Tee with
stage 2 on: not run yet.

PC timing (fight, `GOW_GPU_MESH=5 TAIL=1 AFAIL=1 GOW_VU1PKT_KINDTIME=1`, us per Skin run; k3 SET=0 / k2 SET=1): later
tags' set-up **0.61 -> 0.33** (6.5 tags), vertices phase 1.77 -> ~1.60, but kick 0.32 -> ~0.44: `gsmesh::setLast` (the
batch's last vertex for the frontend state) computes the last tag's rows again on the worker (setupRows). Net Skin run
about equal (~2.37 us). Next: do not defer the last tag (`t + 1 < nTags` in the later-tag loop of ps2_vu1_pkt.inl; tried,
not built), then re-time.

## 15. Wind batches on the GPU, kinds merged onto the framework (gow2-gpu-kinds, 2026-11-21, PC)
Ext branch **gow2-gpuk** (worktree `ext/PS2Recomp-gpu17`: gow2-gpu17 + the family-11 fix, then gow2-gpu16 merged in),
scripts `port/gpu17/` (`pcbuild.sh`, `run.sh` with `G0=` for the start inputs, `tee.sh <name> <GOW_GPU_MESH> [ENV=V]`
with `SHOTS=` / `SECS=`).

**Family 11 never reached the GPU** (gpu24's open item): every wind batch is the shadow-volume counting pass (ALPHA
0x80_00000068 = Cs * FIX + Cd with FIX 128, untextured, FRAME mask ffff00ff = G only, COLCLAMP 0) and `submitMesh` sent
every COLCLAMP-0 batch to the CPU (`[gs-hw-mesh] ... gate 40`; the gate bits: 1 GOW_GPU_MESH_CPU, 2 uber, 4 not a strip,
8 FST, 16 FGE, 32 frame format, 64 COLCLAMP, 128 Z alias, 256 fail split, 512 no indices, 1024 mesh program failed).
Now:
- COLCLAMP 0 is allowed where it changes nothing (no blend, or A = B) and for the counting state (`meshWrapState`).
- `flushPending` runs `meshWrapPlan` on a pending counting batch: the CPU path draws such a batch as one constant
  fixed-function draw (one flat colour) or as wrap groups (amounts of at most 1, the adds first); the plan gets each
  triangle's colour from the pool (the draw-time RGBAQ `Cmd::gsRgba` for a tag without RGBAQ, which is every fight wind
  tag (S 1), else the three strip vertices' RGBA word, all equal), allows one colour (any amount) or two colours as at
  most one adding and one subtracting group (inside a group every fragment does the same saturating add, so the order
  does not matter; both paths draw the adds first), and writes the index list in group order (`meshWrapIdx`). The CPU
  path decides over its drawn triangles, the mesh path over all of them (culled ones are degenerate): within these
  bounds the pixels are the same; anything else (alpha test on, other families in the batch, a triangle not flat, a
  third colour, GOW_GS_HW_STENCILVOL) goes back with `meshToCpu`. `draw()` takes the plan (`drawWrapGroupsR`: the
  groups as indexed draws). Counters: `[gs-hw-mesh] ... wrap gpu N cpu M`.
- Checks (PC fight): VCHK alone (`GOW_GPU_MESH=0x800 AFAIL=1 VCHK=1`, g4) ~3.5 M wind vertices, **0 bad, 0 bad
  triangle lists**; tee `0xF30` (t7, `G0=15:x,22:x,30:x` so the intro movie plays and the run reaches the wind scene,
  shots every 100 presents 3000-15000): **117 of 117 shots 0 px** (4 presents without a shadow shot: gpu23's shortcut
  fix was not in that exe), 299 counting flushes on the GPU. A tee run with the default start inputs (t6, 121 / 121
  shots 0 px) has no wind kinds at all: the movie is skipped and the scene differs.
- Most wind batches still end on the CPU: they share their state with the clip-path wind runs (kinds 8 / 9,
  `ineligible undo`) drawn by the CPU in the same batch, so the join rule (gpu9: one batch, one set of passes) sends the
  mesh part to the CPU too (`joined cpu` / `to cpu`). They go to the GPU with the clip kinds (GPU clipping).

**Merge (gow2-gpuk d9da993)**: gpu16's framework (stage 2, precise gl_Position, KINDTIME split, slot 112 words) into
the kinds; conflicts took gpu16's layout (`kRows` 20, `kConstQw` 24, `kSlotQw` 28, `setupRows` in ExpandMesh /
setLast) and the 112-word stride in VCHK's `rep` strings (gpu17's `* 96u`); deko3d table regenerated (bc4e2db). Stage 2
no longer defers the run's last tag (`t + 1u < nTags`: `gsmesh::setLast` reads its rows at the kick).

Checks on the merged tree (PC fight, `GOW_GPU_MESH=0xF35 TAIL=1 AFAIL=1`): VCHK + SETCHK (m2) **20.5 M vertices / 356 k
batches 0 bad, 0 bad triangle lists; 421 k deferred tags 0 bad** (160 undone); tee t8 (default start inputs, shots every
50 presents 6000-12000) **121 / 121 shots 0 px**. PC timing of the last-tag change (k1, `GOW_GPU_MESH=5 KINDTIME=1`,
`port/gpu17/k5.sh`, us per Skin run): set-up 0.357, vertices 1.931, kick 0.456, later tags 0.444 (6.0 tags) against
gpu23's k2 0.296 / 1.572 / 0.437 / 0.323: everything ~20 % slower in this run (machine load), so not conclusive; scaled,
the kick fell ~15 % and the later tags rose ~10 %. Needs a quiet A/B (or the console milestone run).

**Next (kinds, in order)**: Skin28 (kind 6: `tv::Skin28`, ps2_vu1_pkt_vtx.inl, loop call ps2_vu1_pkt.inl ~1831-1899;
its outputs are the undivided float XYZ, the strip clip test / clipper read them, so it goes with GPU clipping) and kind
28; clip kinds 10 / 11 / 12 / 17 and wind 8 / 9 (section 5: per-triangle reject on the GPU from the same bits, clipper
batches whole on the CPU); then the particle framework (section 11: FST 1, fans, one command for many packets) and
particles (sprite, strip1 first); then 22 / 31-33.

## 16. Clip path on the mesh path, kind 12 (agent gpu-clip, 2026-11-21, PC)
Ext branch **gow2-gpuk** (worktree `ext/PS2Recomp-gpu17`), commits 2870c56 (code) + 894809e (deko3d table) + a445388 (row 7), scripts
`port/gpu17/`. Census before (c0, t7 inputs, 300 s, `GOW_GPU_MESH=0xF35`): the families' only ineligibility was the clip
path (`why undo`: kind 11 via family 8 ~20 k runs / 10 s, kinds 10 / 17 via families 9 / 10 ~9.5 k / ~1.7 k, wind 8 / 9 ~7.5 k);
no strip-clip, continuation or 0x15d0 runs reach these families.

**The clip path without the clipper is now eligible** (`tv::meshu::clipEligible`, used by meshu and meshw; `GOW_GPU_MESH_NOCLIP=1`
= ineligible as before). Why it is exact: on the clip path (header bit 13) `clipTagsT` (vu1hle::kCullClip as typed code) runs
*before* the vertex loop and writes the ADC word (0x8001) into the XYZ.w of the vertices that close a rejected triangle;
the loop then runs on those inputs, and the mesh families pack the input XYZ.w (kind 2's ADC bit, the wind kinds' flags),
so the GPU sees the same ADC / flags. Nothing after the loop reads its in-place outputs unless a triangle is partly
outside (929.z bit 1: the copy 0x0940 + polygon clipper), and that run is a strip-clip run (`stripClip`, still ineligible).
The `why undo` counter now counts the clip-path runs seen (converted), `ineligible` only the refused ones.
- The per-triangle cull test itself stays on the worker: its result decides synchronously whether the run needs the
  polygon clipper (CPU) or not, so the codes have to be computed there anyway (the reject writes are a few stores per
  rejected triangle). This is the same split as the sphere test (section 5).
- Effect: the wind runs 8 / 9 on the clip path go to the GPU, so the family-11 batches no longer get pulled back by the
  join rule (`joined cpu`).

**Kind 12 (verticesColDiv) = family 12** (`GOW_GPU_MESH` bit 12, 0x1000): kind 2's position / Q (posDiv), STQ = (itof12 S,
itof12 T, vf8.z) * Q, colour = min(vf31 + 0 + N(vf30) * itof0(RGBA), I = 0x4b0000ff) per lane (PACKED RGBAQ takes its low
byte). The loop uses the nlit::x operations; the worker converts only tags whose rows 0-3 and the colour rows (row 4 =
N(vf30), 5 = vf31 + 0, 6 = N(vf8)) are `rowsPlain` and whose RGBA words are all 0..255 (the ITOF0 operands; else `range`,
the exact loop), S >= 3, and the GIF tag must write ST and RGBAQ (kind 2's two layouts: the colour is an output). VSTATE's
allow list covers the RGBA qword too. Model `gsmesh::kinds::colDiv`, shader `meshColDiv` (azk / mzk as the head's RZ
helpers). Row 7 is zeroed (rowsPlain checks rows 4-7; a stale ring row 7 refused ~60 % of the tags as `range`
before a445388). Converted after the fix (c6): ~100 k runs / ~7.2 M vertices per 10 s; `range` only for RGBA words that are
not bytes (seen: 1.0 as float bits, text = an unused slot), a few per 10 s. Refused tags are printed under
`GOW_GPU_MESH_CHECK=1`.

Checks (PC, t7 inputs `G0=15:x,22:x,30:x`, 300 s each):
- c1 (`0xF35 CHECK KEYCHK VSTATE`): CHECK 0 bad (unlit ~9 M, ab ~0.66 M, pos ~0.13 M, wind ~3.2 M vertices per 10 s incl. exit
  / mem), KEYCHK 0 differing; VSTATE packet-prefix 0, carry 0. VSTATE data diffs at qwords 931 / 933 / 934 (the prime
  pass scratch after 930) are **the same with `GOW_GPU_MESH_NOCLIP=1`** (c2: same qwords, same first values): pre-existing
  with TAIL=1, not from this change (open: which family leaves them; CHECK / tees say nothing reads them).
- c3 / c6 (`0x1F35 CHECK KEYCHK`, c6 after the row-7 fix): family 12 **0 bad of ~7.2 M vertices per 10 s**; all other
  families 0 bad.
- c4 / c7 (`0x1F35 VCHK SETCHK`; c7 after the row-7 fix): **VCHK 27.0 M vertices / 439 k batches 0 bad, 0 bad triangle
  lists; SETCHK 367 k 0 bad** (c4: 25.5 M / 422 k, 0 bad).
- t9 / t10 tees (`0x1F35`, shots every 100 presents 3000-15000; t10 after the row-7 fix): **both 121 / 121 shots 0 px** (no shot missing, stale 0). Per 10 s there: counting flushes on the GPU `wrap gpu` ~385 (c0 before: 3-6), `joined cpu` ~10.5 k batches (c0: 24-36 k).

**Still on the CPU (next, in order)**: (1) strip-clip runs (header bits 13 + 14, the lit / generic entries: Skin28 kind 6,
Lit / Skin with the strip test, kind 28 / 33, the clipper's copy): the vertex loop writes undivided positions, the strip
test 0x1728 (`tclip::strip`) reads them per vertex (ADC / polygon clipper), then an output pass divides and kicks
(`unlit11Loop` 0x2320, `nwind::loop2438 / 21f8 / 2250` 0x2438 / 0x21f8 / 0x2250, set up by `stripOutSet`). GPU form: the
worker keeps a position-only pass (the strip test needs the positions; a run whose test calls the clipper falls back
whole), the GPU does the full vertex (Skin28's lighting / ST / colour: family `kSkin28` = 1 is reserved in gs_mesh.h) and
the output pass's divide / ftoi, one family per output loop (0x2438 / 0x21f8 / 0x2250 are winding outputs: corner records
as family 11). (2) The clipper runs (3, 31): stay on the CPU (the polygon clipper creates vertices). (3) Particles, then
22 / 31-33 (sections 11 / 15).

## 17. Strip-clip runs on the mesh path: kind 6 = family 13 (agent gpu-strip, 2026-11-21, PC)
Ext branch **gow2-gpuk** (worktree `ext/PS2Recomp-gpu17`), commits 72645ae (code) + adad623 (deko3d table), scripts `port/gpu17/`.
Use `GOW_GPU_MESH=0x3F35` from now on (family 13 = bit 0x2000).

**Census** (s0, t7 inputs, 300 s, `GOW_VU1PKT_KINDTIME=1`: new `[vu1-strip]` line per 10 s: per kind the runs that reach the
strip test, their vertices, by output loop, with the clipper, declined, via the clip path): every strip-clip run of the
recording is kind 6 (Skin28, ~80 k runs / ~4.5 M vertices per 10 s in movie and fight, the largest worker kind: k6 ~660 ms /
10 s), kind 7 (movie only, ~80 k runs / 4.8 M vertices) or kind 33 (fight, ~48 k runs / 2.7 M vertices); kind 6 always outputs
through 0x2320 (`unlit11Loop`), kinds 7 / 33 through 0x2250; the polygon clipper ~24 runs per 10 s (kind 6) and every kind 31
run (that one via the clip path's copy). 0x2438 / 0x21f8 do not occur.

**Family 13** (`gsmesh::kinds::kStrip28`, worker `ps2_vu1_pkt_mesh_strip.inl` = `tv::meshs`, on `tv::mesh::Run` and
`tv::mesh::finish`). Eligible: kind 6 on the strip test (header bits 13 + 14) without the clip path, named, the typed strip
flow (TV bit 34) and Skin28 loop on, at most 32 tags, not the 0x15d0 copy / a continuation, no KCHECK.
- Per tag (`meshs::tag` in place of `tagT<Skin28>`): the fit test (XYZ / normal int16, RGBA bytes) and every vertex packed
  (Skin's compact vertex, word 5 bits 16-31 = 13), the set-up rows (Skin's rows 0-19 from `Skin28::Setup`); the exact kernel on
  the tag's last vertex alone (the exit registers: the next tag's prime pass and the strip test read them; only vf2.w differs,
  and only the dead output-pass exit registers take it); for vertices 0 .. n - 2 only Skin28's position
  (`kinds::strip28Pos`, the kernel's operations) into XYZ.xyz, all the strip test reads. A refusal on the first tag turns the
  mesh path off for the run (the exact loop); on a later tag the run declines before the strip test. 0x13f8 tags (two tags
  interleaved, stride 8) are taken.
- The strip test runs exactly (its ADC stores into XYZ.w). A triangle that needs the polygon clipper declines the run
  (`kMeshStrip`: the undo log restores the batch, the family path draws it).
- The output pass (`meshs::outPass`, in place of `unlit11Tag`; n >= 2, stride 4): its rows into every tag's record (rows
  20-22 = vf20 / vf21 / vf23 normalised, row 23 = (0, 0, vf22.w + 0, vf8.z): `Unlit11::Setup`), vi1 / 2 / 3 / 5 as the loop leaves
  them. Its exit registers are dead: after it the run only kicks and stores 0(vi12), and registers do not reach the next run.
- At the kick (`meshs::finish`): each vertex's ADC bit from XYZ.w into the compact vertex (word 1 bit 31; the weight is bits
  16-30) and into the key (the index list depends on it), then `tv::mesh::finish` (Skin's GIF tag test, pool, index list, command).
  The particle quad's in-place outputs (q565 .. 571 / q795 .. 801) are written from the model (`kinds::strip28Out`: exact, the
  kernels' operations). `[gpu-mesh-s28]` every 10 s: runs, vertices, begun, off, declined (tag / clipper / out / finish), quad,
  the tag refusals by reason, CHECK.
- Model `kinds::strip28` (Skin28 then `Unlit11::a / b` in ExactOps form: maddc, clampv, rcpv, ftoiv), shader `meshStrip28`
  (gs_mesh_kinds.cpp, the kinds' azk / mzk / rcpwk / ftoik helpers). The VU data left behind differs from the exact path only in
  the batch's ST / RGBA / XYZ qwords (inputs or Skin28's values instead of the output pass's), which nothing reads; VSTATE's
  allow list covers them (not the quad's).
- GOW_GPU_MESH_CHECK=1: per run the exact path on a copy (`tagT<Skin28>` per tag, `unlit11Tag`), its final qwords against
  `strip28Out` per vertex.

Checks (PC, t7 inputs `G0=15:x,22:x,30:x`, 300 s each):
- c11 (`0x3F35 CHECK KEYCHK VSTATE TAIL AFAIL`): family 13 **0 bad of every converted run's vertices** (~1.6 M vertices per
  10 s in the fight, ~5.7 M in the movie), every other family 0 bad, KEYCHK 0 differing; VSTATE data diffs only at the
  scratch qwords 931 / 933 / 934 (pre-existing, section 16), packet-prefix 0, carry 0. Declines then: ~220 runs per 10 s with
  more than 32 tags (now not eligible), clipper ~24.
- c12 (`0x3F35 VCHK SETCHK TAIL AFAIL`): **VCHK 31.8 M vertices / 770 k batches 0 bad, 0 bad triangle lists** (family 13: 20.0 M
  vertices / 360 k runs converted in the run), SETCHK 0 bad. c13 (`VCHK=2`, the check right before the pending draw): 23.7 M
  vertices 0 bad.
- **Tee t11 (`0x3F35`, shots every 100 presents 3000-15000): shots 3000-8600 0 px (the movie, family 13 ~130 k runs per 10 s),
  every shot from 8700 on differs (~96 % of the pixels; 64 of 121)**: in the GPU image the environment is smeared teal streaks,
  Kratos and the rest are right; the tee's CPU image is right. Vertices and triangle lists are the CPU path's in every check
  above (also at the draw), so the cause is outside the vertex stage. **Baseline t13 (`0x1F35`, family 13 off, same exe):
  also 74 of 121 shots differ from 7700 on**; the first differing shot moves between runs (8700 / 9500 / 7700): not family
  13, a tee race or a change since a445388 (t10 0 px): open (see the handoff). Fix tried in the same commit:
  the GL backend drew pending mesh batches only at `flushPending` while their tag slots / pool half were already rewritten at
  submit when the slots wrapped (8192) or a pool half got a new generation; it now draws the pending batches first
  (`[gs-hw-mesh] ... slot / half flushes`).

Tee investigation (agent gpu-tee, 2026-11-21, PC; tee.sh defaults: 430 s, shots every 50 presents 6000-12000; runs t14-t28):
- **Not GPU contention**: t14 (4e8da71, `0x3F35`) fails on an idle machine (no other runner): 71 / 121 shots from 8500.
- **A regression since a445388**: that exe (sources of a445388 rebuilt in the same tree, `port/gpu17/bin/ps2EntryRunner_a445388.exe`)
  with the same arguments: t15 **121 / 121 0 px**.
- **Not the worker side**: t16 (family 13's `meshs::begin` skipped when family 13 is off, so `g_run` is never touched by kind 6)
  `0x1F35` still fails (61 / 121 from 9000).
- **The trigger is meshStrip28's body in the GL mesh vertex stage text** (`gs_mesh_kinds.cpp`), although no vertex runs it
  with `0x1F35`: t17 = the a445388 `gs_mesh_kinds.cpp` (no meshStrip28) on that build: 0 large diffs (3 shots max 3, a few
  pixels); t24 = HEAD with meshStrip28's body reduced to one `meshOut` (dispatch kept), `0x3F35`: 1 shot max 3. Full body: every run
  fails (t14 / t16 / t19-t23 / t25-t28).
- The onset is the first COLCLAMP-0 counting batch on the GPU mesh path (wind shadow volumes, `meshWrapPlan`, untextured
  flat: draw variant `40000000`; alpha `8000000068` Cs * FIX + Cd, FBMSK `ffff00ff` = G only, logged by a debug
  `GOW_GS_HW_VARDRAWS`): a count left in the target's G channel stays there (the game relies on balanced counts), so one bad
  frame leaves every later frame teal. The batches in that variant had no pending mesh command list (cmds=0 at the program
  bind: the wrap-group draws).
- Ruled out as fixes (each still fails): `invariant gl_Position` (t21), every varying kept live in the mesh variants (t20),
  that variant drawn by the mesh uber program (t23), `#pragma optionNV(fastmath off / fastprecision off)` (t25), `ftoi0k` folded
  into the identical `ftoik` (t26), holding consumption (`gsmesh::consumed`) until the backend's pending mesh commands are drawn
  (`meshWrapPlan` / `meshToCpu` read ring + pool at flush, after the GS thread published them consumed at submit; with a worker
  `wantSeq` release; t27 / t28, patch kept as `port/gpu17/hold_experiment.patch`; it added 200 ms back-pressure timeouts).
- `GOW_GS_HW_UBER=1` is no oracle for this: it disables the GPU mesh path (`gpu = ... && specializeDraws`).
- VCHK=2 over the same tee inputs (v5, 430 s): 0 bad vertices / triangle lists (the debug vertex-only program from the same
  text is exact, incl. the wind cull flag), so the difference is in the draw programs or in the counting draw path, not in
  the model.

Tee investigation, part 2 (agent gpu-tee2, 2026-11-21, PC; ext gow2-gpuk a653fa4..; runs port/gpu17/runs/w1-w18):
- Debug switches added (all off by default, PC tee only): `GOW_GPU_MESH_TEE_WRAPTRACE=<n>` (the first n COLCLAMP-0 counting
  batches traced in both renderers, `[tee-wrap]` = their groups), `_WRAPTRACE_ALL=<k>` (full trace from the first one),
  `_RING=<n>` (the last n batch states before it, `[tee-ring]`), **`GOW_GPU_MESH_TEE_LOADTRACE=<p>`** (from present p on, every
  draw of each scene start: after 10 presents with at most 10 batch draws, up to 2 presents after the last quiet one; the
  same trigger in both renderers), `GOW_GPU_MESH_TEE_PIXCMP=1` (traced draws compared pixel by pixel in the process,
  `[tee-pix]`); with any trace: `[tee-tex]` (texture memory / palette hashes), `[tee-samp]` (a CPU batch's samples, box, first
  vertices), and for a traced GPU mesh draw `[tee-meshv]` (pool / slot words the GPU reads + the model on them), `[tee-vid]`
  (the gl_VertexID values delivered vs the index list), `[tee-vsp]` (the mesh vertex text with an appended x / y record,
  drawn as points over the draw's index range, vs the model), `[tee-unif]` (key / program / uInvSize of the draw).
  `port/gpu17/wrapcmp.py` / `texcmp.py` compare the logs (tracecmp.py compares `vtx`, which always differs for mesh draws).
- **The counting batches are not where it starts**: the first wind counting batch already finds the two targets different
  (pre / depth hashes) or matches and a later draw diverges. With LOADTRACE the first different draw is, in every run
  (w7-w18), at the scene start (the first busy present after a load / fade, 7365-9443): the second pass of a 605-triangle
  family 8 object (kind 2), alpha `2000000001` ((Cd - Cs) As + Cs), T4 texture 37a0, AFAIL RGB_ONLY, drawn on the GPU mesh
  path (its first pass, alpha 44, tex 3618, goes to the CPU in both renderers). Target and depth are all zero before it. The
  shadow's draw changes nothing (0 samples); the mesh renderer's writes ~47 k pixels (x 0-398, y 0-447 PS2), 15.9 k
  samples passing the alpha test, 83.8 k rasterised.
- Same inputs on both sides: texture memory and palette hashes equal; the pool / slot words the GPU holds give the
  shadow's vertices through the model (first vertex x 830 / y 91: outside the 512-wide target); the delivered
  gl_VertexID set equals the index list; the vertex text with an appended record over the same indices gives the model's
  x / y for all 837 invocations; uInvSize of the bound program = 1 / 512; the program is the mesh variant `40207425`
  (meshDrawing 1). `GOW_GPU_MESH_SELFCPU=1` and `GOW_GS_HW_ASEL=0` (two passes instead of Select) still fail.
- The triangle sets (position triples, 1/16 px) of the two renderers' draws are equal (`[tee-tri]`: none differ), GL
  viewport / scissor / uInvSize equal; yet the CPU draws of this object (both passes, both renderers) rasterise 0 samples
  even with the depth / alpha test off, the GPU mesh draw 83.8 k. The mesh renderer's shot is the broken one (teal), the
  shadow's is right.
- **w23: `GOW_GPU_MESH_CPUIF=2` (alpha-tested mesh batches on the CPU) -> 121 / 121 shots 0 px** (430 s, 0x3F35).
- w24: z equal too (z NDC 0.0019-0.0029 on both sides, no NaN). So the CPU draw gets the same triangles / positions / z
  / GL viewport / scissor / uInvSize and still rasterises nothing, while the GPU draw covers 83.8 k samples. Not yet
  checked: what GL really holds at the CPU draw (its VBO range at `first` and IBO at `firstIndex`, read back and compared
  with `pending` / `pendingIdx`) and the GPU draw's IBO triples in order (`[tee-vid]` compared sets only); why a445388
  does not show it (whether this pass was a mesh batch there).
Tee investigation, part 3: root cause and fix (agent gpu-tee3, 2026-11-21, PC; ext gow2-gpuk cd61778 / 830d454; runs
port/gpu17/runs/x1-x10):
- **Which side is right: the CPU.** `[tee-glbuf]` (a traced CPU draw: the bound VAO / VBO / IBO, the VBO range at `first`
  and the IBO range at `firstIndex` read back) gives 0 differing vertices / indices in every traced draw, and the
  triangles' coverage counted on the CPU (host pixel centres in the scissor) matches the probe's samples (e.g. 1 146 880 /
  1 147 007). For the 605-triangle family 8 object the CPU coverage is **0**: its triangles cover no pixel of the 512 x 448
  view. The GPU draw's 83.8 k samples are wrong. The mesh draw's IBO read back equals `idx` too.
- **The GPU positions are wrong, only gl_Position.x.** `[tee-tfb]`: the draw program re-linked as drawn (meshVsId + the
  key's fragment stage) with gl_Position captured by transform feedback over the draw's triangles: every family 8
  vertex's x differs from the model (30-700 px, e.g. 862.5 for 830.0, 601.5 for -112.3), y / z / w are right; 50 of 51
  traced family 8 draws. meshVsId linked alone (no fragment stage) gives the same wrong x. The probes of part 2 missed it
  because each of them is another compile: `[tee-vsp]` / VCHK's debug program are the text with a record appended (their
  x / y and even their recorded gl_Position are right), meshVsId with a plain fragment stage (`[tee-fsn]`, no varyings
  live) rasterises the CPU's 0 samples.
- **Source variants** (the vertex text compiled with one change, transform feedback over the same draws, x7 / x8):
  meshStrip28's body reduced to one meshOut: right (as gpu-tee's t24); no `precise gl_Position`, the clip transform through
  a precise temporary, family 8 dispatched first, meshStrip28's colour 0, meshStrip28's XYZ in posDivK's form, msubFlagsK's
  double path removed, meshOut's x0 / y0 through int: all still wrong; **one meshOut call site** (the families store their
  lanes, meshKind calls meshOut once after the dispatch): right in all 51.
- **Root cause**: the NVIDIA GL compiler (RTX 3080 Ti, driver 616.56) miscompiles the mesh vertex stage when every
  family's function ends in its own (inlined) meshOut call and meshStrip28's body is in the text: family 8's (kind 2)
  gl_Position.x comes out wrong. No undefined behaviour in the text was found (meshStrip28 does not run for those
  vertices). Alpha-tested environment objects (family 8, both passes on the GPU) then cover pixels the GS does not draw;
  their colour / G channel feeds the wind shadow-volume counts, which leave the teal frames. `GOW_GPU_MESH_CPUIF=2` hid it
  by sending exactly those batches to the CPU. a445388 had no meshStrip28 (and gpu-tee's t24 had its body out).
- **Fix (ext 830d454, gs_mesh_kinds.cpp)**: each family hands its lanes to `kindOut(ip, col, stq)` (globals kIp / kCol /
  kStq); a wind corner that culls its triangle sets `kCull`; meshKind calls `meshOut(kIp, kCol, kStq, cb)` once after the
  dispatch and then applies the cull position. Same arithmetic, only the call structure.
- **New check `GOW_GPU_MESH_VCHK=3`**: as 1, plus every batch's strip records through meshVsId itself (transform feedback,
  uInvSize 0.5 so gl_Position.xy = x - 1, y - 1 exactly) compared bit for bit with the CPU path's x / y / Z (`[gs-hw-vchk] gl
  (real compile) verts / bad` every 10 s). It checks the compile every mesh draw program links, not a debug copy.
  VCHK=3 also captures vCol / vSTQ (all ten lanes) and restores the bound VAO afterwards (VCHK's debug program draws with
  it; with VAO 0 bound its records went stale).
- Checks after the fix (PC, t7 inputs, 300 s): **VCHK=3 v8: 45.7 M vertices / 713 k batches, debug program 0 bad, real
  compile 0 bad (x / y / Z / RGBA / STQ), 0 bad triangle lists**. Tee (0x3F35, 430 s, shots 6000-12000): x9 120 / 121
  shots 0 px (6050: max 2 on 0.17 % of the pixels), x10 119 / 121 (9650 max 2 on 0.15 %, 11350 max 1 on 0.04 %); before
  the fix 50-60 of 121 shots were teal from the fight on. The remaining max-2 shots move between runs.
  Tee 0x1F35 (family 13 off, x12): 2 such shots too (9350 max 3, 10150 max 1, a few pixels); mesh off (x11): 121 / 121
  0 px. So the residue is older than family 13 (gpu-tee's t17 had 3 such shots); open.
- To carry to gow2-gen (ext/PS2Recomp-gen): the kindOut / kCull / single meshOut structure of meshKind in
  gs_mesh_kinds.cpp (any family added there must call kindOut, never meshOut), GOW_GPU_MESH_VCHK=3 in gs_hw_backend.cpp
  (meshVchkGl, gs_gl.h / gs_gl.cpp: optional TransformFeedbackVaryings / Begin / EndTransformFeedback), and the deko3d
  table regenerated after the text change.

## 18. Particle framework: the particle program's packets as one mesh command per run (agent gpu-gs3, 2026-11-21, PC)
Ext branch **gow2-part** (worktree `ext/PS2Recomp-part`, off gow2-gpuk 4e8da71), scripts `port/part/` (`seed.sh` = how the
worktree and its build folder were seeded from ext/PS2Recomp-gpu17, `pcbuild.sh`, `run.sh`, `tee.sh`). **Family 16 =
`GOW_GPU_MESH` bit 16 (0x10000)**, `gsmesh::kinds::kPart`; use `0x13F35` for the families so far plus this one.

Step A (this section): the framework items of section 11 ("Framework needs before particles can go on the mesh path"), with
the particle program's own packets as the first user. The VU program (tv::tpart) runs exactly as before (VU memory, Carry
unchanged); only what reaches the GS changes:
- **Worker** (`ps2_vu1_pkt_mesh_part.inl`, `tv::meshp`; hooks in ps2_vu1_pkt_part.inl's `TRun::body` and runPartTyped):
  `begin` at the run's start (on only in the shipped run: `g_allow`, set by runPartTyped, so KSELF and the KCHECK copies
  keep their packets; not under KCHECK); each drawn element's GIF packet, instead of its kick, goes through `add`, which reads
  it from VU memory as the GS frontend takes PACKED data (RGBAQ: colour + the latched Q; ST: Q 0 -> 1; UV & 0x3FFF; every
  XYZ2 a vertex: X / Y low 16 bits, Z 32 bits, ADC bit 111; a tag with PRE restarts the strip / fan, as the PRIM write does)
  into records (form 0, below) and the triangles the GS would draw into the command's index list (strip: v-2, v-1, v; fan:
  the start, v-1, v; none where ADC). `flush` at the run's end puts one mesh command (1 tag, zero constants, PRE + the
  elements' PRIM) for all of them into the packets, where the element packets would have been (nothing else is kicked in
  between). Refused (the command so far flushed, the packet kicked as before, the register state forgotten): REGLIST /
  IMAGE tags, no PRE on the first tag, a primitive other than strip / fan, another PRIM than the command's, a register
  other than RGBAQ / ST / UV / XYZ2 / NOP (ST under FST 1, UV under FST 0), a vertex whose colour / UV / ST+Q the
  command's packets did not write themselves, more than 4096 vertices. `[gpu-mesh-part]` every 10 s: runs, elements,
  taken, vertices, triangles, commands, refusals by reason.
- **Records** (gs_mesh_kinds.h `kinds::part`): word 5 = 16 << 16 | bit 0 restart | bit 1 ADC | bit 2 UV | bits 8-15 form.
  Form 0 (`kPartPkt`): w0 = X | Y << 16, w1 = Z, w2 / w3 = S / T bits or U / V, w4 = Q bits, w6 = RGBA.
- **Framework changes (shared files)**: `gsmesh::VOut` has `u / v` (UV) and `restart`; `GSVertex::restart` (in the padding)
  makes `GSRasterBackend::ExpandKicks` and the GL backend's `submitKicks` start a new window, and `ExpandMesh` counts the
  kick rule per strip / fan; the GL backend's mesh gate takes TRIFAN and FST 1 for family 16 (it draws from the index
  list either way; the fragment stage samples `vUV` under FST, which `meshPart` sets); `GS::meshDraw` applies a UV register
  in the command's tag (U / V from `lastS / lastT`); VCHK's triangle-list check knows restarts and fans.
- The command's tag: RGBAQ, UV, XYZ2 (FST 1) or ST, RGBAQ, XYZ2 (FST 0: ST first, so RGBAQ takes the latched Q; an
  element whose last RGBAQ took another Q than the last ST's is refused). A UV command lacks ST (tagLacks bit 1): its
  records' S / T are the draw-time ST, which nothing reads under FST 1.

Checks (PC, ext 22e589d, port/part/run.sh / tee.sh, t7 inputs; logs port/part/runs, not in git):
- r3 (`0x13F35 VCHK TAIL AFAIL`, 300 s): 968 k of 975 k elements taken (the rest: other primitives, `type`), 6.3 M vertices /
  4.3 M triangles in 24 k commands (one per run, a few runs split at a refusal), every command drawn on the GPU (`[gs-hw-mesh]
  ... part gpu N cpu 0`); **VCHK 106 M vertices 0 bad, 0 bad triangle lists** (all families).
- tee t1 (`0x10000`, family 16 alone, sprites only: before ext 22e589d the fans were refused): 61 shots 6000-12000, 0 px.
  **tee t2 (`0x10000`, ext 22e589d, with the fans): 61 shots 6000-12000, 0 px** (10.8 M elements / 72 M vertices converted in the
  run). Not teed together with the other families: gow2-gpuk's open tee difference (section 17) would hide a result.
- What this does not prove by itself: that `add` reads a packet as the frontend does (both renderers of the tee and VCHK get
  the same command). The decoder follows GS::processPacked's rules (RGBAQ / ST / UV / XYZ2 as read there, PRIM resets the
  vertex queue: writeRegister).

**Step B: the sprite (0x1488) and strip1 (0x1db0) corners on the GPU (ext gow2-part 7f4a431, shader table 0320f3b).**
In a run whose element routine is one of the two (and whose elements lie below the packet buffers), the worker runs each
element's routine only **up to its cull test** (`TRun::sprite<true>` / `strip1<true>`: the same code; the sprite's
`sqw(c16)` before the test stays live, as does its EOP) and then writes one record per output vertex instead of the
packet (`meshp::gpuSprite` / `gpuStrip1`, forms 1 / 2 of `gsmesh::kinds::part`):
- records: w0-w3 = the routine's divided centre f5 (computed before the cull test anyway), w6 = the RGBAQ bytes (ftoi0 of
  546; strip1: the centre's 546, the rim's 547), w7 = 0. Sprite: w4 = 548.w normalised (the angle), w5 bits 3-4 = the corner
  (a, b ADC; triangles a b c / b c d). Strip1: w4 = the fan vertex (0 the centre, ADC = f5.w bit 15; 1 .. 2 segs + 1 the rim).
- the run's constants as the command's rows: 0 = (c15.xy, scale.xy), 1 = (c17.xy, c18.xy) normalised, 2 / 3 = the sprite
  corners' UV (a c17.xy, b (c18.x, c17.y), c (maxSelf(c17).x, maxSelf(c18).y), d c18.xy, & 0x3FFF), 4.x = segs.
- vertex stage `meshPartSprite` (the sin / cos polynomial on two lanes, then the corner) / `meshPartStrip1` (rim point j:
  f5 + f1_j, f5 + f2_(j - segs) or f5 + f1_0 with the c17 / c18 recurrence repeated j times); model
  `partSpriteXY` / `partStrip1XYZ` (gs_mesh_kinds.h) = the routine's own vu1n operations in the same order. Outputs = what
  form 0's decode of the exact packet gives (XYZ2 low 16 bits / Z bits, RGBA, UV, Q 0, the register state after).
- **VU memory exact**: per buffer (563 / 793) the worker keeps the inputs (qw 546-548) of its last converted element and at
  the run's end (`TRun::replay`) runs the exact routine again for it (546-548 put back for the call, then the run's
  values; the sprite's qw 0 kept as the run left it, strip1's EOP set as body does). An element of another routine in such
  a run (not seen) replays first and then runs as in step A.
- The layout the packets must have, else the run stays on step A (`other layout` in the log): sprite one tag PACKED,
  NLOOP 1, no EOP, PRE, strip, FST 1, NREG 9 = RGBAQ + 4 x (UV, XYZ2); strip1 c15 PACKED, NLOOP 1, PRE, fan, TME 0, NREG 3 =
  RGBAQ, XYZ2, RGBAQ and c16 NLOOP 2 segs + 1, NREG 1 = XYZ2, no PRE / EOP.
- `GOW_GPU_MESH_PARTB=0`: step B off. `GOW_GPU_MESH_CHECK=1`: every converted element also runs the exact routine into
  its buffer, the packet is decoded as step A and compared with the model on its records (every VOut field, the index
  list, the register state; the buffer is rewritten by the replay). `GOW_GPU_MESH_VSTATE=1` now also covers the particle
  runs (`partVstate`: the run on the mesh path from a snapshot of VU memory and the Carry, then exact, all 1024 qwords and
  the Carry compared, `[gpu-mesh-part-vstate]`; the exact run's packets are kept, so VCHK needs a run without VSTATE).
- Log: `[gpu-mesh-part] step B: runs, elements, other layout, replays (failed), check (bad)` every 10 s.

Checks (PC, port/part, t7 inputs):
- b1 (`0x13F35 CHECK KEYCHK SETCHK VSTATE VCHK AFAIL`, 330 s): 1.71 M elements converted, **CHECK 1.71 M 0 bad**, 79 k
  replays 0 failed, **VSTATE 43.2 k particle runs (39.9 k with converted elements) 0 data / 0 Carry diffs** (other
  families' VSTATE 159 k runs 0 diffs, KEYCHK 0).
- b2 (`0x13F35 CHECK KEYCHK SETCHK VCHK AFAIL`, 330 s, the GPU drawing the commands: `part gpu N cpu 0`): 1.09 M
  elements, CHECK 0 bad, **VCHK 119 k batches / 8.18 M vertices 0 bad, 0 bad triangle lists**.
- **tee t3 (`0x10000`, family 16 alone, 10.8 M elements converted in the run): 121 shots 6000-12000, 0 px.**
- Worker time (PC, `GOW_VU1PKT_KINDTIME=1`, 240 s, `0x13F35`, k1 step B / k0 `GOW_GPU_MESH_PARTB=0`): kind 255 **9.67 vs
  14.13 us per run (-32 %)**, with the packet commit 10.91 vs 15.25 us (79 k / 81 k runs).
Exactness note: the polynomial's FMACs could meet a denormal product (|f7| near 2^-16 .. 2^-26) where maddc's exact path
keeps it and the GPU's mzk flushes it; not seen (VCHK 0 in 8.2 M vertices; angle 0 gives f7 about 2^-26, whose products
underflow below 2^-149 or stay normal). VCHK stays the measure.
**Other routines stay on the CPU (step A packets): axes 0x1a68 (12-18 % of the drawn elements in the t7 fight window,
census c1), point / streak (< 0.5 %), facing / dot / strip2 not seen.** Axes' packet has the sprite's layout (one tag,
RGBAQ + 4 x (UV, XYZ2), PRIM 0x154), but what follows its cull test is only the four corners' DIV + projection, and their Z
lies at the bottom of the normal range (XYZ2 z bits 0x0081xxxx: projOff.z about FLT_MIN, the depth in the low mantissa bits),
where the projection's products are denormal and maddc's exact path keeps them; the GPU would need exact denormal FMACs.
Keeping Z on the worker keeps the DIV there too (nothing saved). Point / streak / dot project before their cull test (only
the stores follow it). Census c1 (`GOW_VU1PKT_PARTCENSUS=1`, family 16 on, per 10 s): ~515 k elements, key / age / track
part ~60 ms, routines (step B on: up to the cull test + the records) sprite ~12 ms, strip1 ~19 ms, axes ~8-13 ms: the key part is now the particle program's main cost.

## 19. Worker census after gow2-gpuk + gow2-part (agent gpu-gen, 2026-11-21, PC)
Ext branch **gow2-gen** (worktree `ext/PS2Recomp-gen`, off gow2-part 0320f3b, which already contains gow2-gpuk 4e8da71: no
merge conflicts, the deko3d table of 0320f3b is current), scripts `port/gen/` (`seed.sh` / `seed.py`: worktree + build folder
seeded from ext/PS2Recomp-part; `pcbuild.sh`, `run.sh`, `tee.sh`; `gensum.py`). New in ext 8b59769: `GOW_VU1PKT_KINDTIME=1`
also prints `[vu1-gen]` every 10 s: per run kind K and nmisc loop kind (`nmisc::loopKind`) the generic loop calls (tags),
their vertices, those on the clip path (undo) and those of strip-clip runs (`port/gen/gensum.py <log> [first last]`).

Run c1 (`GOW_GPU_MESH=0x13F35 GOW_VU1PKT_KINDTIME=1`, `run.sh` default inputs = intro movie, then the arena fight, 330 s;
movie = `[vu1-kind]` lines 0-3, fight = lines 19-31; PC worker ms per 10 s, `port/gpu13/kindsum.py`):

| kind | movie runs / 10 s | us / run | ms / 10 s | fight runs / 10 s | us / run | ms / 10 s | note |
|---|---|---|---|---|---|---|---|
| 6 Skin28 | 102 k | 5.85 | 597 | 105 k | 6.66 | 700 | fight: 59 k strip-clip runs converted (family 13); ~46 k plain Skin28 runs (family 1, never ported): kick 168 MB / 10 s |
| 7 (strip clip, loop 24) | 233 k | 2.40 | 559 | - | - | - | gpu-tee2 |
| 3 | 311 k | 1.72 | 535 | 43 k | 2.94 | 127 | clipper / NoDiv form on the CPU |
| 2 unlit | 1 k | 6.5 | 8 | 231 k | 1.58 | 366 | on the GPU (family 8): what is left is per-run set-up / walk / pack |
| 11 kCullClip | 20 k | 2.71 | 55 | 170 k | 2.20 | 374 | on the GPU (family 11) |
| 4 Lit | 0.6 k | 2.2 | 1 | 190 k | 1.72 | 327 | on the GPU (family 2) |
| 33 (strip clip, loop 31 = ad23) | - | - | - | 46 k | 6.75 | 311 | gpu-tee2 |
| 5 Skin | 10 k | 3.24 | 33 | 60 k | 3.97 | 238 | on the GPU (family 0); later tags' set-up 0.67 us / run |
| 255 particles | 2.5 k | 13.3 | 33 | 10.8 k | 18.1 | 195 | family 16 step B (key / track part, axes / point / streak on the CPU) |
| 18 | 8 k | 4.77 | 40 | 41 k | 1.93 | 79 | |
| 13 / 14 wind | - | - | - | 11 k each | 4.77 | 52 each | family 11 |
| 10 / 12 / 17 / 8 / 9 | | | | 10 k / 20 k / 4 k / 4 k / 4 k | 4.5 / 2.0 / 8.1 / 6.6 / 6.5 | 44 / 42 / 30 / 26 / 26 | |
| 31 (loop 17, clip path + clipper) | - | - | - | 2.4 k | 6.74 | 16 | stays on the CPU (clipper) |
| 35 (loop 32 = 3ee4 Div, clip path) | - | - | - | 2.3 k | 6.71 | 16 | generic, this branch |
| 29 (loop 27) / 19 (loop 11) | | | | 5.2 k / 0.9 k | 2.2 / 6.9 | 11 / 7 | other generic loops (kX) |
| 28 (loop 22 = f46) / 34 (loop 32) | | | | 0.4 k / 0.02 k | 4.8 / 5.2 | 2 / 0.1 | generic, this branch |
| total | | | 1908 + 167 VIF | | | 3054 + 234 VIF | |

`[vu1-gen]` (fight, per 10 s): K33:31 (ad23) 378 k tags / 2.62 M vertices, all strip-clip; K31:17 4.2 k tags (3.8 k on the
clip path); K35:32 (3ee4 Div) 3.8 k tags / 146 k vertices, all on the clip path without the strip test; K29:27 1.6 k; K19:11
0.9 k; K28:22 (f46) 3.3 k tags / 23 k vertices (6.9 per tag); K34:32 33 tags. Movie: K7:24 68 k tags / 4.1 M vertices
(strip clip), K7:1 (texDiv) 33 k tags / 2.0 M vertices. **The run kinds 22 and 32 do not occur in these inputs** (K32: 45
runs on loop 27); the loops named 22 / 31 / 32 in the plan (f46 / ad23 / 3ee4 Div) are nmisc loop kinds: f46 runs in K28,
ad23 only in K33 (gpu-tee2), 3ee4 Div in K35 / K34. Together (K28 + K34 + K35) ~18 ms / 10 s = 0.6 % of the fight worker.

Where the fight worker time is: Skin28 (k6) 23 %, the converted kinds' per-run remainder (k2 / 11 / 4 / 5: set-up, VIF walk,
key hash, pack; ~1.3-1.9 us / run) ~42 %, k33 10 %, particles 6 %, k3 4 %. Largest open items: the ~46 k plain Skin28 runs
per 10 s (family 1), k33 / k7 (gpu-tee2), the per-run worker cost of the converted kinds.

**The "plain Skin28" kind 6 runs (follow-up, runs c7 / c8, ext 79fb64a / fbb858d: `[vu1-gen]` now also prints K6 runs / kick bytes by
end, K6 declines by reason, the runFamily runs by kind)**: every kind 6 run that reaches runUnlit<6>'s mesh begin is a
strip-clip run (family 13). The rest, **~46 k runs per 10 s in the fight (none in the movie but 0.8 k), decline in
runUnlit<6> with reason 6 = `kClipPath`**: header bit 13 (the clip path) without bit 14, and the module's callback loop is not
one the typed decoder knows (`cbLoop`, a per-kind constant in runUnlit, has no entry for kinds 4 / 5 / 6: "if (cbLoop ==
kLoopNone) return reason = kClipPath");
the game path then runs them through `runFamily` (the family code on the carried state, exact, CPU) and kicks the whole
batch (~3.6 KB per run: the 168 MB / 10 s of k6). Before they can go on the GPU they need the typed clip path for kind 6
(the cull_clip loop writing the ADC words, then the callbacks' loop of 6df5c750's module as a typed kernel); then a family
as 12 / 17 on the clip path. **Corrected in section 21**: they are strip-clip runs that a miscompiled header bit 14 test
sent down the clip-path branch; fixed, they are on family 13. Per-run worker cost of the converted kinds (set-up, VIF walk, key hash, pack) is the next
optimisation target after the port (coordinator 2026-11-21: document only).

## 20. Generic divide loops on the mesh path: families 17 (f46) / 18 (3ee4 Div) (agent gpu-gen, 2026-11-21, PC)
Ext branch **gow2-gen** (`ext/PS2Recomp-gen`), commits 76ad9a7 (worker, models, shaders), cc209b3 (V 3 batches, VSTATE), e1c808e (deko3d table).
**`GOW_GPU_MESH` bit 17 (0x20000) = family 17 `gsmesh::kinds::kGenF46`, bit 18 (0x40000) = family 18 `kGenEe4`**; use
`0x73F35` for every family so far. Bits 14 / 15 are left free (gpu-tee2's strip-clip kinds 33 / 7 may take them).

- **Which runs**: the plan's "kinds 22 / 31 / 32" are nmisc loop kinds (section 19): loop 22 = `nwind::loop0f46` (tv::F46 =
  Ad23T<true>) runs in run kind 28; loop 32 = `nwind::loop3ee4<true>` (3ee45362, tv::Ee4T<true>) in run kinds 34 / 35 (35 on
  the clip path without the strip test); loop 31 (ad23) only in kind 33 (strip clip, gpu-tee2). Kind 31 (loop 17, clip path +
  clipper) stays on the CPU.
- **Eligible** (`tv::meshg::begin` in runUnlit<28 / 34 / 35>): the generic loop selection, named values, no strip clip test,
  no continuation, not the 0x15d0 copy, at most 32 tags, no KCHECK. The clip path (undo) is eligible: the clip tags wrote
  their ADC words into the inputs before the loops and nothing after the loops reads the outputs (as family 12);
  `GOW_GPU_MESH_GENNOCLIP=1` excludes it. Family 17 takes V 4 batches (ST NOP RGBAQ XYZ2), family 18 V 3 batches (NOP RGBAQ
  XYZ2: no ST qword, S / T / Q are the draw-time registers; `tv::mesh::Run::stride / gifNreg / gifRegs` tell
  `tv::mesh::finish` the stride and the PACKED registers), no 0x13f8 doubled tags.
- **Worker** (`ps2_vu1_pkt_mesh_gen.inl`, on `tv::mesh::Run` + `tv::mesh::finish`, the generic branch's `typedK` calls
  `meshg::tag<F46 / Ee4T<true>>` in place of `tagT`): per tag the fit test (XYZ / normal int16, family 18's RGBA bytes), the
  inputs packed (Skin's compact vertex words: x | y, z | XYZ.w, 0, 0, nx | ny, nz | family, family 18's RGBA bytes, the tag;
  the key from the packed words), the rows from the kernel's Setup, the exact kernel on the tag's last vertex only (the exit
  registers). At the kick `meshg::finish`: the mesh command, or (a tag not converted / unexpected GIF tag / layout) every
  converted vertex's in-place outputs written from the model and the batch kicked as it is; the particle quad's vertices
  are written from the model either way.
- **Model** (`gs_mesh_kinds.h` `f46Out` / `ee4Out`): the kernels' a() / b() as ExactOps operations (`s28::smadd / smul /
  sadd`, `vu1n::rcpv`, `ftoiv<4>`), so bit for bit. f46: rows 0-18 = vf11, vf12-14, vf15 + 0, vf16-18, vf19 + 0, vf20-22, vf23 + 0,
  vf24-26, vf27, vf28, vf29 + 0; row 19 = (0, 0, vf8.z, min(vf7.w, I)): the loop's carry vf7 reaches only RGBA.w, constant over
  a tag (the prime pass sets it). Outputs ST.xy = the transformed normal (z = vf8.z), RGBA, XYZ = ftoi4(p / p.w). 3ee4 Div:
  rows 0-20 = vf9, vf11, vf12-13, vf14, vf16-18, vf20-22, vf24-26, vf27, vf28, vf29, vf30, vf23 + 0, vf31 + 0, vf15 + 0 (row 20 =
  slot qword 24). Shaders `meshF46` / `meshEe4` (gs_mesh_kinds.cpp: the same operations through mzk / azk / rcpwk / ftoik).
- `GOW_GPU_MESH_CHECK=1`: per run the exact loops on a copy (tagT per tag), every converted vertex's ST / RGBA / XYZ words
  compared bit for bit (`[gpu-mesh-gen] ... check`); `[gpu-mesh-gen]` every 10 s per family: runs, vertices, begun, off,
  mixed, finish failed, quad, the tag refusals by reason. VSTATE covers kinds 28 / 34 / 35.

Checks (PC, `run.sh` default inputs, 330 s each):
- c4 (`0x73F35 CHECK KEYCHK VSTATE TAIL AFAIL`): **family 17 2.33 M vertices / 40.9 k runs, family 18 1.26 M / 20.2 k runs,
  CHECK 0 bad**; VSTATE k28 0 / 40964, k34 0 / 2090, k35 0 / 18605 runs with data diffs (all kinds: only the old 931 / 933 /
  934), packet-prefix 0, carry 0; KEYCHK 2.56 M hits 0 differing; every other family's CHECK 0 bad.
- c5 (`0x73F35 VCHK SETCHK TAIL AFAIL`): **VCHK 82.4 M vertices / 1.25 M batches 0 bad, 0 bad triangle lists**; SETCHK 0 bad.
- Family 17 runs mostly between the movie and the fight (up to ~28 k runs / 1.6 M vertices per 10 s), family 18 in the fight
  (~1.4 k runs / 89 k vertices per 10 s).
- **Tee t1 (`0x60000`, families 17 / 18 alone; shots every 100 presents 3000-15000, 430 s; 112 k / 6.4 M and 62 k / 3.9 M
  runs / vertices converted): 121 / 121 shots 0 px**, stale 0.

## 21. The "plain" kind 6 runs were strip-clip runs: header bit 14 test fixed (agent gpu-skin, 2026-11-21, PC)
Ext branch **gow2-gen** (`ext/PS2Recomp-gen`), commits 9f21c68 (fix + `GOW_VU1PKT_FAMCHK`), 5ea1ae1 (`GOW_VU1PKT_BIT14=0` A/B).
No new family bit: the runs section 19 counted as "plain kind 6 on the clip path" are kind 6 strip-clip runs and now go to
family 13 (`GOW_GPU_MESH` 0x2000, section 17). Use `0x73F35` as before.

- **What was wrong**: runUnlit tests header bit 14 (0x0358 `iadd vi1, vi10, vi10; ibltz vi1`) as
  `static_cast<int16_t>(vi10() + vi10()) < 0`. In the PC build (MSVC, RelWithDebInfo) that test was false for the fight's
  kind 6 header flags 0x7d00 (bits 13 + 14), although the same expression on a copy of the value, printed in the same
  place, was true. So every such run took the clip-path branch (bit 13 without 14), declined with `kClipPath` (no callback
  loop for the lit kinds) and ran on runFamily, which reads the same flags as a strip-clip run (`ibltz`), the strip test
  and output pass 0x2320, and kicked the whole batch: the ~46 k runs / 168 MB per 10 s of section 19. Now the bit is tested
  directly (`(vi10() & 0x4000) != 0`, equal for 16-bit values); `GOW_VU1PKT_BIT14=0` restores the old expression. Whether the
  Switch build (clang) had the same fault is not known: the milestone console run (gow2-gpuk) measures the fight's k6 time
  and kick bytes to tell (the explicit test is right on both).
- How it was found: a typed clip path for the lit kinds was tried first (cull_clip + the module callbacks, then the loop
  they name). The callbacks of 6df5c750's module (`jr vi14; isubiu vi15, vi15, 38` at entry - 0x10, then the 39f38df4 entry's
  `jalr vi15, vi14; iaddiu vi8, vi0, 1` at entry - 0x128) lead to 39f38df4's skin loop (entry - 0x118), and every converted run
  differed from runFamily; a pc trace of runFamily showed it never runs the clip path for them (vi10 = 0x7d00, `ibltz` taken).
  That attempt is not kept: no run of the recording takes the lit entries' clip path without bit 14.
- **The same pattern elsewhere** (ext daea32c): `static_cast<int16_t>(x + x) < 0` occurs nowhere else, but the typed
  decoders and families shift header bits into register signs through the 16-bit sign extensions (`s16(i[10] + i[10])`, then
  `i[6] < 0`, ... in the set-up / later-tag code; `seti(6, vi(10) + vi(10))` in the families), the same cast + sign test once
  inlined. All of those helpers (`vu1n::sx16`, `vu1hle::sx`, vu1pkt `s16`, the nrun / npart `seti`) now sign-extend in
  arithmetic (`((v & 0xFFFF) ^ 0x8000) - 0x8000`) instead of an int16 cast: the same values, no narrowing cast for the
  optimiser to fold. Checks after it (c30-c33): FAMCHK=6 1.85 M runs 0 diffs; CHECK family 13 1.24 M runs / 69.6 M vertices
  0 bad, all families 0 bad, KEYCHK 0, VSTATE k6 0, packet-prefix / carry 0; VCHK 96.7 M vertices / 1.49 M batches 0 bad, 0
  bad triangle lists; SETCHK 0. Worker cost unchanged (k6 5.73 us / run, all kinds 2930 ms / 10 s).
- **`GOW_VU1PKT_FAMCHK=<kind>`** (new check): every run of that kind through the typed decoder on a copy and through runFamily
  (the oracle, kept); the carried qwords (0-927, 930.w, 967.w) and the packets compared; `[vu1-famchk]` every 10 s. Run with
  `GOW_GPU_MESH=0`.

Checks (PC, `port/gen/run.sh` default inputs, 330 s each; runs c20-c29):
- c20 (`GOW_GPU_MESH=0 GOW_VU1PKT_FAMCHK=6`): **1.64 M kind 6 runs, all typed, 0 data / 0 packet differences** against runFamily;
  no kind 6 decline left (`K6 declines by reason` empty; before: r6 / r20 ~46 k per 10 s).
- c22 (`0x73F35 CHECK KEYCHK VSTATE TAIL AFAIL`): **family 13 CHECK 1.21 M runs / 68.2 M vertices 0 bad**; every other family's
  CHECK 0 bad; KEYCHK 0 differing; VSTATE k6 0 diffs (58.6 k meshed runs in the last 10 s line), packet-prefix 0, carry 0
  (data diffs only the old scratch qwords 931 / 933 / 934 of kinds 4 / 5, section 16). c27 (`0x2000 VSTATE TAIL AFAIL`,
  family 13 alone): 0 data / packet / carry diffs over the whole run. Note: with VSTATE the boot takes ~85 s (the game time
  in the log lags the wall clock), a 120 s run ends before the menu.
- c29 (`0x73F35 VCHK SETCHK TAIL AFAIL`): **VCHK 74.3 M vertices / 1.15 M batches 0 bad, 0 bad triangle lists**; SETCHK 0 bad.
- **Tee t2 (`0x2000`, family 13 alone; `port/gen/tee.sh`: 430 s, shots every 50 presents 6000-12000; 2.8 M runs / 159 M
  vertices converted): 121 / 121 shots 0 px**, stale 0. (The combined fight tee's open regression, section 17, is gpu-tee2's.)
- Family 13 per 10 s in the fight: ~59 k runs / 3.4 M vertices before, ~100 k runs / 5.5-6.1 M vertices now; begun = runs,
  declines 0 (clipper ~24 per 10 s in some windows).

**Worker time** (`GOW_VU1PKT_KINDTIME=1`, `0x73F35`, fight windows, `port/gpu13/kindsum.py`; before = c10 lines 18-24, the
same exe without the fix; after = c21 lines 18-32):

| | k6 runs / 10 s | k6 ms / 10 s | us / run | k6 kick / 10 s | worker run ms / 10 s (all kinds) |
|---|---|---|---|---|---|
| before | 98.8 k | 789 | 7.99 | 158.5 MB | 3173 |
| after | 98.1 k | 561 | 5.72 | 6.5 MB | 2951 |

k6 is still the largest worker kind (18 % of the fight worker): what is left per run is the typed strip test on the
worker (positions for every vertex, the strip test, the ADC bits) plus set-up / key / pack (section 17).

## 22. gow2-gpuk's tee fix merged into gow2-gen (agent gpu-int, 2026-11-21, PC)

Ext branch **gow2-gen** (`ext/PS2Recomp-gen`): b0cd625 merges gow2-gpuk e9a0974 (section 17 part 3: the kindOut / kCull /
one meshOut call site structure of `gs_mesh_kinds.cpp`, `GOW_GPU_MESH_VCHK=3`, the tee debug switches a653fa4..d499901 and
traces cd61778); f4dd2e5 is the regenerated deko3d table (92 shaders, 0 failed). gow2-gpuk's later commits (agent gpu-k33,
kinds 33 / 7) are not in yet.

- **Every family goes through kindOut now**, the ones added on gow2-part / gow2-gen too: family 16 (meshPartSprite /
  meshPartStrip1 / meshPart's pass-through form), 17 (meshF46), 18 (meshEe4). `meshOut` has one call site, in meshKind
  after the dispatch (the NVIDIA GL miscompile of section 17 part 3 needs a meshOut per family function).
- Family 16 set `vUV` (the FST UV of forms 1 / pass-through with w5 bit 2) after its own meshOut, which zeroes vUV. That
  write moved too: the family stores it in the globals `kUv` / `kUvOn`, and meshKind writes `vUV = kUv` after meshOut
  (and after the kCull position) when kUvOn is set. Same values as before, only the call structure changed.
- `gs_mesh_kinds.cpp` is LF again (the gow2-gen copy had turned CRLF, which made git see the whole file as one
  conflict); the merge was done 3-way on LF copies.

Checks (PC, `GOW_GPU_MESH=0x73F35`, `port/gen/run.sh` default inputs or t7 = `G0=15:x,22:x,30:x` (intro movie, wind
scene); script `port/gen/int_checks.sh`, totals by `port/gen/intsum.py`; logs `port/gen/runs/i1-i7`, not in git):

| run | inputs, s | switches | result |
|---|---|---|---|
| i1 | default, 330 | VCHK=3 SETCHK | 591.8 k batches / 37.4 M vertices: debug program 0 bad, **real compile 0 bad** (all ten lanes), 0 bad triangle lists; SETCHK 0 |
| i2 | t7, 300 | VCHK=3 SETCHK | 832.5 k batches / 35.9 M vertices: 0 bad, real compile 0 bad, 0 bad triangle lists; SETCHK 0 |
| i3 | default, 330 | CHECK KEYCHK VSTATE | CHECK 0 bad in every family (s28 1.18 M runs / 66.2 M vertices, gen fam 17 37.8 k runs / 2.16 M vertices, fam 18 1.9 k runs / 120 k vertices, particles 3.8 M elements, unlit / ab / pos / coldiv / wind 0); KEYCHK 67.8 M + unlit 86.9 M hits 0 differing; VSTATE only k4 / k5 with the old qwords 931 / 933 / 934, every other kind 0, packet-prefix / carry 0; particle VSTATE 0 |
| i4 | t7, 300 | CHECK KEYCHK VSTATE | as i3: CHECK 0 bad (gen fam 17 83 k runs, fam 18 4.2 k runs, wind 36.9 M vertices), KEYCHK 0, VSTATE only k4 / k5 931 / 933 / 934 |
| i5 | default, 330 (`GOW_GPU_MESH=0`) | FAMCHK=6 | 1.90 M kind 6 runs, all typed, 0 data / 0 packet differences |
| i6 | default, 430 | tee (shots 6000-12000) | 120 / 121 shots 0 px; 11300 max 2 on 0.0013 % of the pixels (the known residue, section 17 part 3); stale 0 |
| i7 | t7, 430 | tee | **121 / 121 shots 0 px**, stale 0 |

So the merged branch keeps gow2-gen's exactness (families 13 / 16 / 17 / 18) and gow2-gpuk's tee fix; the residual
max-2 shot is the one still open on gow2-gpuk.

## 22. Strip-clip kinds 33 / 7 on the mesh path: family 14 (kind 33), family 15 (kind 7) (agent gpu-k33, 2026-11-21, PC)
Ext branch **gow2-gpuk** (worktree `ext/PS2Recomp-gpu17`), scripts `port/gpu17/` (`kindtime.py`: per-kind worker time from
`[vu1-kind]`). Before it: gow2-gen's header bit 14 fix (9f21c68 / 5ea1ae1) and the 16-bit sign extensions (daea32c)
cherry-picked onto gow2-gpuk (1795680 / 63b6e25 / dbdf13d), so the strip-clip census matches gow2-gen's.

**What the runs are** (census, t7 inputs): kind 33's strip-clip runs (fight, ~48 k runs / 2.7 M vertices per 10 s, every one
named, without the clip path, at most 32 tags) run the generic entry's **loopAd23** (`tv::Ad23` = `Ad23T<false>`, nmisc
loop kind 31; not loop3ee4 as section 17 assumed) and the strip output loop 0x2250 (`tv::outl::L2250`). The batches keep
the ST qword (Ad23 stores ST = the normal's x / y + vf8.z), so the GIF tag is the usual ST NOP RGBAQ XYZ2: no second tag
format was needed. Kind 7 (intro movie): its strip-clip runs before the bit 14 fix ran b66a3e7a's own loop (nmisc loop
kind 24, `nwind::ownLoopB66a`) and 0x2250; **with the fix kind 7 has no strip-clip runs** (`[gpu-mesh-sad] fam 15 paths`:
~125 k named runs + ~244 k clip-path runs per 10 s, none with the strip bit).

**Family 14** (`gsmesh::kinds::kStripAd`, `GOW_GPU_MESH` bit 0x4000; worker `ps2_vu1_pkt_mesh_stripa.inl` = `tv::meshsa`):
family 13's design (section 17) with Ad23 in place of Skin28 and L2250 in place of Unlit11.
- Eligible: kind 33, the generic loop selection, named, strip clip, no clip path / continuation / 0x15d0 copy, at most 32
  tags, TV bits kKRStrip + kKAd23, no KCHECK. The hook is the generic branch's typed call for loop kind 31 (`typedK`).
- Per tag (`meshsa::tag`): fit test (XYZ / normal int16), Skin's compact vertex with the ST / RGBA words 0 (Ad23 reads
  neither qword: better key hits), rows 0-19 = Ad23's set-up (row 19 = (0, 0, vf8.z, min(vf7.w, 255.5)): the carried colour
  w), the exact kernel (`tagT<Ad23>`) on the tag's last vertex only (exit registers), `stripAdPos` (Ad23's position: the
  kernel's operations) into XYZ.xyz of vertices 0 .. n - 2 for the strip test.
- The strip test runs exactly; the polygon clipper declines the run (undo log). `meshsa::outPass` in place of the two
  `outTag<L2250>` calls: rows 20-23 = vf20 / vf21 / vf23 normalised and (0, 0, vf22.w + 0, 0), vi1 / 2 / 3 / 5 as the loop
  leaves them. `meshsa::finish`: the ADC bits from XYZ.w into the compact vertices and the key, `tv::mesh::finish`, the
  particle quad's outputs from the model.
- Model `stripAdOut` (gs_mesh_kinds.h: Ad23 in ExactOps form, then `sad::out2250` = L2250's pass on one vertex), shader
  `meshStripAd` + the shared `out2250k` (gs_mesh_kinds.cpp), handing its lanes to `kindOut` (one meshOut call site).
- `[gpu-mesh-sad] fam 14` every 10 s per worker thread (runs, vertices, begun, off, declines by step, quad, refusal reasons,
  CHECK); with `GOW_VU1PKT_KINDTIME=1` also `fam N paths` (the runs at the mesh begin by path bits: 1 named, 2 clip path, 4
  strip clip, 8 continuation, 16 0x15d0 copy, 32 > 32 tags; 63 = not the generic loop selection).

Ext commits: f084944 (family 14), bc019aa (shared `out2250` / `out2250k`, per-thread `[gpu-mesh-sad]` lines, family 15),
8f0dcf1 (paths census), 17f3d53 (family 15 removed), 4772ba8 (deko3d table: 92 shaders, 0 failed). Use
**`GOW_GPU_MESH=0x7F35`** (families 0x3F35 + 14).

Checks (PC, t7 inputs `G0=15:x,22:x,30:x`):
- k1 (0x7F35 CHECK KEYCHK VSTATE TAIL AFAIL KINDTIME, 300 s) and k4 (0xFF35, the same, after the out2250 refactor):
  family 14 **0 bad** of 13.8 M / 14.7 M vertices (242 k / 257 k runs; no declines: tag 0, clipper 0, out 0, finish 0; no
  refusals), every other family 0 bad (100 M vertices), KEYCHK 0 differing, VSTATE k33 0 diffs (16-23 k meshed runs),
  the other diffs only the old 931 / 933 / 934 of kinds 4 / 5, packet-prefix 0, carry 0.
- Tee k9 (`tee.sh`, 0x7F35, 430 s, shots every 50 presents 6000-12000; family 14: 916 k runs / 52.3 M vertices): **121 / 121
  shots 0 px** (not even the residual max-2 shots of section 17 part 3 this time).
- VCHK=3: a plain VCHK run is ~3x slower and the time-based pad script then never leaves the intro movie (k2 / k3 / k7: 0
  kind 33 runs; k7 still 113.7 M vertices 0 bad on the real compile, 0 bad triangle lists, SETCHK 0). New
  `GOW_GPU_MESH_VCHK_AT=<s>` (gs_hw_backend.cpp `meshVchkNow`): the checks only from s seconds after the first mesh batch,
  so the run reaches the fight at normal speed. k10 (VCHK=3, AT 150, 600 s): **147.1 M vertices / 2.18 M batches 0 bad on the debug program and
  on the real compile (x / y / Z / RGBA / STQ), 0 bad triangle lists, SETCHK 1.73 M 0 bad**; family 14 in the checked part:
  114 k runs / 6.5 M vertices (the fight at ~3 fps).

Worker time (KINDTIME, 300 s, `kindtime.py`, the 10 s lines with >= 5000 kind 33 runs; another agent's PC runs at the same
time, so ~10 % noise: kind 6, on in both, went 537 -> 474 ms):

| GOW_GPU_MESH | k33 runs / 10 s | k33 kind phase ms / 10 s | k33 run ms (incl. kick) | k33 kick | all kinds run ms |
|---|---|---|---|---|---|
| 0x3F35 (kt0) | 46.1 k | 240.6 | 298.5 | 162.2 MB | 3140 |
| 0xFF35 (kt1) | 41.3 k | 243.5 | 257.5 | 2.2 MB | 3104 |

Per run the kind phase is ~5.2 -> 5.9 us, the run (kick included) ~6.5 -> 6.2 us: the conversion saves the output pass
and the kick bytes, but the strip test (and Ad23's positions for it, `stripAdPos` in ExactOps form) stay on the worker, as
for family 13. The ExactOps position (maddc) costs more than the kernel's FastOps; a FastOps position with the exact redo
is the obvious later optimisation.

**Kind 7: nothing to convert on the strip-clip path.** A family 15 (`kStripB66`, bit 0x8000: b66a3e7a's own loop has no
typed form, so the tag ran on the generic branch's register file with the main call over the tag's last two vertices only,
the loop being one pass deep; model `stripB66Out`, shader `meshStripB66`) was built (ext bc019aa) but never begins: the
paths census gives kind 7 ~125 k named runs + ~244 k clip-path runs per 10 s and no strip-clip run, with the bit 14 fix and
also with `GOW_VU1PKT_BIT14=0` (k5). gpu-strip's census (s0, 72645ae) saw ~88 k kind 7 strip-clip runs per 10 s: a
property of that build (the miscompiled bit 14 test, section 21), not of the game. Family 15 was removed again (ext
17f3d53: no dead family in the mesh vertex text, cf. the miscompile of section 17 part 3); bit 0x8000 stays free. Kind 7's
real runs (named / clip path, ~230 k runs and ~230-260 ms of worker time per 10 s in the movie) need their own design.

## 23. Kind 7 (intro movie) on the mesh path: family 15 (agent gpu-k7, 2026-11-21, PC)
Ext branch **gow2-gpuk** (worktree `ext/PS2Recomp-gpu17`), scripts `port/gpu17/`. Ext commits 2cd85d6 (family 15 + census),
71392b9 (scratch test, VSTATE covers kind 7), fcf8527 (deko3d table: 92 shaders, 0 failed). Use **`GOW_GPU_MESH=0xFF35`**
(bit 0x8000 = family 15; 0xFF35 was the full gpuk mask already, the bit was free).

**What kind 7's runs are** (census `[gpu-mesh-k7]`, `GOW_VU1PKT_KINDTIME=1`, t7 inputs, movie ~t 5-40 s): every run is a
single tag of b66a3e7a's **texDivLoop** (nmisc loop kind 1, `tv::TexDiv` / `texDivTag`, prime count vi5 2), V 4, PACKED ST NOP
RGBAQ XYZ2, PRE with prim 0x05c (textured, Gouraud, alpha-blended triangle strip, STQ), named; ~78 % on the clip path
(header bit 13: clipTagsT writes the ADC words), none with the strip clip test. b66a3e7a's own loop (nmisc kind 24) only ran
in the old build's miscompiled strip-clip branch (section 21 / 22). texDiv per vertex: pos = vf23 + vf20-22 * itof4(XYZ),
Q = 1 / pos.w, XYZ.xyz = ftoi4(pos * Q) (b + 4), ST.xy = vf19 + vf16-18 * itof15(normal) (b + 2; the env map, not divided),
ST.z = vf8.z (b + 1), RGBA (b + 3) not touched; the loop is two passes deep (Q one pass later, prime stores into 931-938).

**Family 15** (`gsmesh::kinds::kTexDiv`, worker `ps2_vu1_pkt_mesh_tex.inl` = `tv::mesht`, model `texDivOut`, shader
`meshTexDiv` through kindOut): families 12 / 17's design.
- Eligible (runUnlit<7> after the sphere test): the generic loop selection, named, no strip clip test / continuation /
  0x15d0 copy, at most 32 tags, TV bit kKTexDiv; the clip path without the clipper too (`meshu::clipEligible`,
  `GOW_GPU_MESH_NOCLIP=1` = not), for the reason of section 16 (the ADC words are in the inputs' XYZ.w before the loop,
  nothing after the loop reads its outputs). Hook: the named generic branch's texDiv call (`kTex`, `texDivTag<SetA>`).
- Per tag (`mesht::tag`): V 4, vi5 2, vi3 930, vi2 = b3; vertices 0 .. n clear of the prime stores (931 .. 938: the short
  call below loads vertex n between the prime passes; vertex n + 1 is loaded after them by both calls); XYZ / normal lanes
  int16; rows 0-7 rowsPlain (every lane 0 or in [2^-60, 2^60]: then texDiv's x:: operations, maddc included, are the plain
  RZ ones, as for families 9-12). Compact vertex: kind 2's w0 / w1 (XYZ.w low 16 bits, bit 31 = ADC), w2 / w3 = the normal
  (int16), w6 = the RGBA low bytes. Rows: 0-2 vf20-22 (normalised), 3 vf23 + 0, 4-6 vf16-18, 7 (vf19 + 0).xy, 8 = (0, 0, vf8.z
  raw, 0). Then **the exact kernel on the tag's last vertex alone** (`texDivTag(b3 + (n - 1) V, 1)`): its prime stores depend
  only on the entry registers, its exit registers only on vertices n - 1 .. n + 1, so both are the full call's.
- At the kick (`mesht::finish`): `tv::mesh::finish` replaces the batch by the command; where it does not (a tag not
  converted, a tag the generic branch ran another way, an unexpected GIF tag) the converted vertices' ST / XYZ are written
  from the model and the batch kicks as it is (exact, the model is checked bit for bit); the particle quad's (q565 .. 571 /
  q795 .. 801) always (~1.9 per run: the movie's batches cover the quad).
- `[gpu-mesh-tex] fam 15` every 10 s per worker thread: runs, vertices, begun (clip path), off, mixed, finish-failed, quad,
  why (2 tags, 3 n, 4 vertices, 5 stride, 6 vi5, 7 vi3, 8 vi2, 9 kernel declined, 10 scratch, 11 int16, 12 rows), CHECK.
  `[gpu-mesh-k7]` (KINDTIME): kind 7's runs at the kick by path bits, loop kind, V, vi5, GIF tag.

Checks (PC, t7 inputs `G0=15:x,22:x,30:x`, 0xFF35):
- m7k2 (CHECK KEYCHK VSTATE TAIL AFAIL KINDTIME, 300 s): family 15 **0 bad of 23.4 M vertices (392 k runs, off 0, mixed 0,
  finish-failed 0, every why 0)**; all families 105 M vertices 0 bad; KEYCHK 2.95 M hits 0 differing (also the unlit one);
  VSTATE **k7 0 diffs** (all meshed kind 7 runs), packet-prefix 0, carry 0, the other diffs only the old 931 / 933 / 934 of
  kinds 4 / 5. (A first build, m7k1, tested the whole span n + 2 against the scratch: ~21 % of the runs off with why 10.)
- m7v1 (VCHK=3 SETCHK TAIL AFAIL, 300 s; at VCHK speed the run stays in the movie, so no VCHK_AT): **38.6 M vertices / 837 k
  batches 0 bad on the debug program and on the real compile (x / y / z / RGBA / STQ), 0 bad triangle lists** (family 15:
  513 k runs / 30.6 M vertices of them), SETCHK 359 0 bad.
- Tees (t7 inputs): m7t1 (`0x8000` alone, shots every 20 presents 400-2400 = the movie): **101 / 101 shots 0 px** (family 15:
  220 k runs / 13.2 M vertices); m7t2 (`0xFF35`, shots 400-2400 every 40 + 6000-12000 every 100, 430 s): **112 / 112 shots 0
  px**, stale 0 (the tee's slower clock kept this run in the movie all the way: family 15 4.35 M runs / 260 M vertices, no
  fight).
- Fight tees (`tee.sh` default inputs, shots every 50 presents 6000-12000, family 15 idle there: no kind 7 runs in the
  fight): m7t3 (`0xFF35`) 117 / 121 shots 0 px, 4 shots with max 14 / 8 / 8 / 2 on <= 0.055 % of the pixels (presents
  9850-10350); A/B m7t4 (`0x7F35`, the same build) 121 / 121 0 px; repeat m7t5 (`0xFF35`) **121 / 121 0 px**, stale 0 in all.
  So m7t3's shots are the open residual of section 17 part 3 (moving between runs), but larger than the max 2 seen before:
  coordinator item.

Worker time, kind 7 (KINDTIME, the same build, t7 inputs, 330 s, the 4 movie lines; `kindtime.py <log> 7`):

| GOW_GPU_MESH | k7 runs / 10 s | k7 kind phase ms / 10 s | k7 run ms (incl. kick) | k7 kick | all kinds run ms (movie) |
|---|---|---|---|---|---|
| 0x7F35 (m7k0) | 198.4 k | 271.8 | 424.8 | 376.1 MB | 1598 |
| 0xFF35 (m7kt) | 198.2 k | 272.3 | 313.7 | 8.3 MB | 1439 |

Per run 2.14 -> 1.58 us: the kick's copy of ~1.9 KB per run is gone; the kind phase stays (packing, rows, the last vertex's
exact kernel cost about what the cheap texDiv loop cost). Later optimisation: the per-run set-up / pack, as for the other
converted kinds.

**Census: what VU1 work is still drawn by the CPU on gow2-gpuk** (m7kt: `0xFF35`, `GOW_VU1PKT_KINDTIME=1`, t7 inputs, 330 s;
`port/gpu13/kindsum.py`, movie = `[vu1-kind]` lines 0-3, fight = lines 17-31; PC worker per 10 s). A converted run kicks the
header packet + one mesh command (~25-90 B per run); a kind whose kick is KB per run still sends its vertices to the GS.

| kind (path) | movie runs / kick per 10 s | fight runs / kick per 10 s | fight run ms | status |
|---|---|---|---|---|
| 255 particles | 2.3 k / 13.0 MB | 10.9 k / 86.9 MB (8 KB / run) | 332 | CPU here; gow2-part's family 16 (sprite / strip1) moves most, axes / point / streak stay on the CPU (section 18) |
| 18 (lit_st loop, lit callbacks) | 6.7 k / 19.9 MB (3 KB / run) | 39.4 k / 73.9 MB (1.9 KB / run) | 79 | **CPU, not designed**: shares kind 4's loop (family 2), never converted (no begin for K 18) |
| 28 (generic loop 22 = f46) | - | 2.9 k / 10.3 MB | 14 | CPU here; gow2-gen family 17 |
| 29 / 32 (generic loop 27 = 66bf, kX) | - | 5.0 k / 7.5 MB, 0.3 k / 0.7 MB | 11 / 1 | **CPU, not designed** (typed tagX, no family) |
| 31 (loop 17 + polygon clipper) | - | 2.4 k / 6.8 MB | 24 | CPU by design (the clipper creates vertices) |
| 35 / 34 (generic loop 32 = 3ee4 Div; 35 on the clip path) | - | 2.3 k / 6.5 MB, 0.15 k / 0.4 MB | 19 / 1 | CPU here; gow2-gen family 18 |
| 19 (generic loop 11 = 541e, kX) | - | 1.0 k / 2.5 MB | 7 | **CPU, not designed** |
| 6 / 33 strip-clip runs that need the polygon clipper | - | declines: k33 0, k6 few | - | CPU by design (decline whole run) |
| 7 texDiv (family 15) | 198 k / 8.3 MB (42 B / run) | - | - | GPU (this section) |
| 2, 3 cb, 4, 5, 6, 10-17, 33 | | 25-115 B / run | | GPU (families 0 / 2 / 8-14) |

So on gow2-gpuk after family 15 the movie draws nothing per vertex on the CPU but kind 18 (20 MB / 10 s) and the particles
(13 MB); the fight's CPU-drawn VU1 traffic is ~200 MB / 10 s: particles 87, kind 18 74, the generic kinds 28 / 29 / 31 / 35 / 19
/ 32 / 34 ~35. With gow2-gen merged (families 16-18) what is left without a design: **kind 18, the kX generic loops (27 = 66bf
in kinds 29 / 32, 11 = 541e in kind 19; 17 = 7137 only in kind 31 with the clipper, 26 = fb1e not seen)**, the particle axes / point / streak forms; the
clipper runs (kind 31, strip-clip runs with a clipped triangle) stay on the CPU.

## 24. Kind 18 and the kX loops 66bf / 541e on the mesh path: families 2 (bit 19), 20, 21 (agent gpu-k18, 2026-11-22, PC)
Ext branch **gow2-gpuk** (worktree `ext/PS2Recomp-gpu17`), scripts `port/gpu17/` (`seq18.sh`: the VCHK run, the tees and
the timing A/B in a row). Ext commits 36373f8 (kind 18 + census), 2560021 (families 20 / 21, with the nreg layout fix), c116ad8
(deko3d table: 92 shaders, 0 failed; the mesh vertex program grew from ~306 KB to ~416 KB of DKSH). New `GOW_GPU_MESH` bits (from 0x80000 up, the bits below are
taken by gpuk / gow2-part / gow2-gen): **19 = 0x80000 kind 18, 20 = 0x100000 loop 66bf, 21 = 0x200000 loop 541e; full mask
on gpuk 0x38FF35**.

**Kind 18** (b12c8560: runUnlit<18> reaches the lit loop only through its module callbacks: the second plane pair or the
clip path, `cbLoop` = kLoopLit, prime count 1). Its tags are kind 4's lit_st tags (same 0x1210 / 0x1218 conventions, V 4,
PACKED ST NOP RGBAQ XYZ2), so it needs no family of its own: the runs become **family 2 commands** (the Lit model / shader:
Skin with the weighted rows zero, `tv::mesh::tag<tv::Lit>`), gated by bit 19 (`gsmesh::kinds::kLit18`; `tv::mesh::begin`'s
`gate` argument) so it can be switched apart from kind 4. Unlike kind 4, the clip path without the clipper is eligible
(`meshu::clipEligible`, section 16's reason: clipTags wrote the ADC words into the inputs before the loop; the clipper sets
stripClip). Census (x2, fight, 330 s): 195 k runs not on the clip path + 119 k on it, all eligible (no other loop, all
named, no strip clip, no continuation). The tag set-up is not deferred for kind 18 (gpu23's stage 2 stays kinds 4 / 5).
`[gpu-mesh]` line: `k18 eligible ... / not: ...` (with bit 19).

**Census of kinds 19 / 29 / 32** (KINDTIME, `[gpu-mesh-k<kind>]`, fight): every run one tag, named, not on the clip path:
kinds 29 / 32 = loop 27 (66bf), V 4, vi5 2, PACKED ST NOP RGBAQ XYZ2, prim 0x05c (textured); kind 19 = loop 11 (541e), V 3,
vi5 1, PACKED **NOP RGBAQ XYZ2** (nreg 3), prim 0x04c (untextured, Gouraud, alpha-blended strip).

**Family 20 = loop 66bf** (`gsmesh::kinds::litTex`, shader `meshLitTex`) and **family 21 = loop 541e** (`litCol`,
`meshLitCol`), worker `ps2_vu1_pkt_mesh_lx.inl` (`tv::meshx`, in place of `tv::tagX<L66bf / L541e, SetA>` in the generic
branch's kX form), family 15's design: eligible as kind 7 (named generic run, no strip clip / continuation / 0x15d0 copy,
<= 32 tags, the clip path without the clipper); per tag the fit test (XYZ / normal int16; family 21 the RGBA words 0..255),
the compact vertex (w0 / w1 XYZ as kind 2 narrow with XYZ.w's ADC, w2 / w3 the normal, w6 the RGBA bytes), the rows, then
the exact kernel on the tag's last vertex alone (`tagX` from b3 + (n - 1) V, n 1: prime stores and exit registers are the
full call's); the scratch test covers the vertices the full call loads after a prime store (`(n + kPrime - 1) V`).
- 66bf (two deep): ST.xy = vf19 + vf16-18 * itof15(normal), ST.z = the entry's vf8.z (never rewritten), XYZ as posDiv,
  RGBA.xyz = min(vf29 + vf27 l.z + vf28 l.w, 0x4b0000ff) with l = max(st, vf11), RGBA.w = the register chain
  min(min(vf7.w, entry I), I) (one value per tag: row 8 .w). The input ST / RGBA are not read.
- 541e (one deep): light = vf16-18 * itof15(normal) (MUL, MADD, MADD), l = max(light, vf11), f.xyz = ((vf29 + l.z) + vf9
  l.w + vf27 l.x) + vf28 l.y, f.w = vf30.w, RGBA = min(vf31 + f * itof0(rgba), 0x4b0000ff), XYZ as posDiv. The tag has no
  ST: `mesh::finish` takes nreg 3 / NOP RGBAQ XYZ2 for family 21 only and untextured only (the vertices' S / T are the GS's,
  `gsmesh::tagLacks` bit 1; the model's STQ (0, 0, 1) is not used by an untextured draw), and its layout test uses nreg
  qwords per vertex (was 4 always: the first build's family 21 failed every finish).
- Exactness: the kernels run the nlit::x operations (normalised operands, maddc's exact path, clamps). They equal the plain
  RZ / FTZ operations of the model / shader when no product underflows or overflows: the worker converts only tags whose
  rows are rowsPlain (66bf rows 0-7 and 9-12, 541e rows 0-15), and only vertices whose multiplied light lanes (66bf l.z /
  l.w, 541e l.x / l.y / l.w) are 0 or >= 2^-66 (then products with rows >= 2^-60 stay normal); a light floor vf11 >= 2^-66
  in those lanes proves it for the whole tag, else the worker computes l per vertex (`litTexL` / `litColL`, `notTiny`).
  Overflows cannot change a result: every sum stays below 2^124 except 541e's last MADD, whose MIN with 0x4b0000ff maps
  FLT_MAX and +Inf to the same value. A zero's sign never reaches the low bytes.
- `[gpu-mesh-lx] fam 20 / 21` every 10 s: runs, vertices, begun (clip path), off, mixed, finish-failed, quad, why (2 tags,
  3 n, 4 vertices, 5 stride / family, 6 vi5, 7 vi3, 8 vi2, 9 kernel declined, 10 scratch, 11 fit, 12 rows, 13 light tiny),
  CHECK; `[gpu-mesh-lx-check]` the first differing vertices.

Checks (PC, `run.sh` fight inputs, 0x38FF35):
- x2 (CHECK KEYCHK VSTATE TAIL AFAIL KINDTIME, 330 s): **family 20 0 bad of 975 k vertices (18.9 k runs), family 21 0 bad of
  463 k (7.9 k runs)**, every why 0, finish-failed 0; all families 493 M vertices 0 bad; KEYCHK 0 differing (mesh and
  unlit); VSTATE k19 0 / 7.6 k meshed, k29 0 / 14.4 k, k32 0 / 4.1 k, k18 84 k / 157 k with diffs **only at qwords 931 / 933 /
  934** (the lit loop's prime scratch, as kinds 4 / 5: every run writes them before reading), packet-prefix 0, carry 0. k18c1
  (kind 18 alone, earlier build): CHECK 475 M vertices 0 bad, KEYCHK 0, VSTATE the same 931 / 933 / 934 only.
- v1 (VCHK=3 VCHK_AT=150 SETCHK TAIL AFAIL, 330 s; families 20 / 21 / kind 18 active in the window): **46.0 M vertices /
  701 k batches 0 bad on the debug program and on the real compile (every lane), 0 bad triangle lists**, SETCHK 23.4 k 0 bad.
- Tees (`tee.sh`, fight, shots every 50 presents 6000-12000, 430 s): **ta `0x80000` (kind 18 alone) 121 / 121 shots 0 px**
  (318 k + 148 k clip-path kind 18 runs), **tb `0x300000` (families 20 + 21 alone) 121 / 121 0 px** (47 k / 22 k runs, 2.4 M /
  1.3 M vertices), **tc `0x38FF35` (full mask) 121 / 121 0 px**; stale 0 in all three. (The known residual of section 17 part
  3 / 23 did not show in these three runs.)

Worker time, fight (KINDTIME, the same build, `run.sh` inputs, 330 s, the [vu1-kind] lines with >= 5000 kind 18 runs;
`kindtime.py`; per 10 s; ka = `0xFF35`, kb = `0x38FF35`; k18t0 / k18t1 = the kind 18 build, `0xFF35` / `0x8FF35`):

| kind | runs (ka / kb) | run ms incl. kick (ka -> kb) | us / run | kind phase ms | kick |
|---|---|---|---|---|---|
| 18 | 36.6 k / 38.9 k | 93.9 -> 62.2 | 2.57 -> 1.60 | 54.8 -> 52.9 | 93.0 -> 1.5 MB (2.5 KB -> 39 B / run) |
| 18 (k18t0 / k18t1) | 36.2 k / 37.3 k | 67.8 -> 56.9 | 1.87 -> 1.52 | 42.5 -> 48.6 | 57.7 -> 1.4 MB |
| 29 | 4.4 k / 4.7 k | 13.9 -> 9.4 | 3.12 -> 1.98 | 9.1 -> 8.0 | 9.8 -> 0.16 MB |
| 32 | 0.7 k / 0.2 k | 2.6 -> 0.6 | | 1.7 -> 0.5 | 1.9 -> 0.01 MB |
| 19 | 0.9 k / 0.9 k | 5.9 -> 6.5 | 6.4 -> 7.2 | 4.0 -> 5.5 | 1.7 -> 0.08 MB |

The run's kick is what goes: ~105 MB per 10 s of GIF traffic in the fight (kind 18's share varies with the content, 58-93
MB). The kind phase stays (packing, rows, the last vertex's exact kernel); kind 19 is slower per run (its light floor is not
above 2^-66, so the worker computes l per vertex for the tiny test; 5 ms / 10 s). Later optimisation: the per-run set-up /
pack, kind 18's set-up deferral (gpu23's stage 2 is kinds 4 / 5 only), a floor-free bound for the light test.

**What the CPU still draws per vertex after this section** (gow2-gpuk, 0x38FF35): the particles (gow2-part's family 16
moves sprite / strip1, axes / point / streak stay), the generic loops of gow2-gen's families 17 / 18 (kinds 28, 35 / 34;
on the CPU on gpuk until the merge), the clipper runs (kind 31, the strip-clip runs with a clipped triangle: CPU by design),
loop 26 (fb1e, only in kind 31's clipper second pass) and 17 (7137, kind 31 with the clipper). The VU1 kinds without a
GPU design are now only the particle forms above.

## 25. Particle axes on the GPU, exact: integer VU arithmetic in the shader (agent gpu-part2, 2026-11-22, PC)
Ext branch **gow2-part2** (worktree `ext/PS2Recomp-part2`, off gow2-gen f4dd2e5: family 16 already through kindOut / kUv),
scripts `port/part2/` (`seed.sh` / `seed.py`: worktree + build folder seeded from ext/PS2Recomp-part; `pcbuild.sh`, `run.sh`,
`tee.sh`, `checks.sh`, `svtest.sh` / `svtest.cpp`, `tools/ed.py`). Family 16, new **form 3 (`kinds::kPartQuad`)**: the axes
routine 0x1a68. `GOW_GPU_MESH_PARTQ=0`: axes stay on step A (as before).

Why it was left on the CPU (section 18): after its cull test the axes routine only does the four corners' `corner()`: Q =
DIV proj.w / r.w, xyz = (projOff * r.w + proj * r) * Q. The game puts Z at the bottom of the float range (projOff.z near
FLT_MIN, the depth in the low mantissa bits), so the Z lane's product proj.z * r.z lies below FLT_MIN; vu1n's maddcM then
takes maddExact (the product kept as a denormal, the sum corrected from the exact value) **for all three lanes of the
FMAC**, and the fast path's value is not always maddExact's (a sum exactly at FLT_MIN whose exact value lies under it).
A GPU's float unit flushes or rounds those differently.

The exact design: **the shader does these operations in integers** (gs_mesh_kinds.cpp, text between `// sv-begin` and
`// sv-end`): `svMul` = vu1n mul (clampv(a * b) under RZ + FTZ + DAZ), `svDiv` = vu1n::divv (24-step restoring division of
the mantissas), `svFmac` = one lane of vu1n::maddcM: the fast value (FTZ product, then sum, both RZ), the exact engine's value
(maddExact1: product rounded toward zero keeping denormals; the sum with a denormal product entering as its signed zero, as
maddExact's float -> double conversion does under DAZ / FZ; the exact sum's zero / below FLT_MIN / beyond FLT_MAX rules
decided in a 64-bit window with a sticky bit) and the lane's "bad" bit; `meshPartQuad` gives every lane of the DEST field the
exact value as soon as one lane is bad, as maddcM does. No float operation reaches the result, so neither the GPU's own
denormal flush nor its rounding matters. 64-bit integers are `uvec2(lo, hi)`; GLSL 4.30 core only (findMSB).
- **Checked bit for bit against vu1n on the CPU**: `port/part2/svtest.sh [count] [seed]` compiles the shader text itself as
  C++ (uvec2 / uvec3 / findMSB shims) and compares it with vu1n under the worker's MXCSR on random and edge operands (edge
  exponents, products around FLT_MIN, acc = -product +- a few ulp, Z-like FLT_MIN * w operands, huge values) and on
  4-lane vectors (DEST 7 / 15 / 14, a bad lane beside good ones): **0 bad in 20 M + 50 M iterations (two seeds) of madd,
  msub, mul, div and the lane vectors**. (The first version kept the denormal product in the sum and took the exact value
  per lane: the test found both.)
- Worker (ps2_vu1_pkt_part.inl): `quadCorners<G>` / `quadFrom<G>` / `axes<G>`: the routine up to its cull test as before
  (qw 0 = c16 written, its EOP set as the sprite's), then `meshp::gpuQuad` (ps2_vu1_pkt_mesh_part.inl): four records, w0-w3 =
  the corner's homogeneous position (the vector corner() takes), w5 = family | form 3 | corner << 3 | UV | restart / ADC (a,
  b), w6 = the RGBAQ bytes (ftoi0 of qw 546); triangles a b c / b c d; the register state the packet leaves (RGBAQ, UV of
  corner d). Rows: 0 = proj, 1 = projOff (bits as the registers hold them), 2 / 3 = the corners' UV (a c17.xy, b (c18.x,
  c17.y), c (c17.x, c18.y), d c18.xy, & 0x3FFF). The packet layout is the sprite's (gpuBegin's check). The replay of the last
  converted element per buffer now keeps qw 546-549 (axes reads 549).
- CPU model (gs_mesh_kinds.h `partQuadXYZ`): the routine's own vu1n operations (divv, mul, maddcM<7>), used by ExpandMesh,
  CHECK and VCHK.

Checks (PC, ext 10bccd2, `port/part2/checks.sh`; logs port/part2/runs, not in git):
- a1 (`0x73F35 CHECK KEYCHK SETCHK VSTATE TAIL AFAIL`, 330 s, default inputs): step B 3.64 M elements converted (gpu-part's
  b1: 1.71 M without axes), **CHECK 3.64 M 0 bad**, replays 0 failed, **VSTATE 86.3 k particle runs (84.0 k with converted
  elements) 0 data / 0 Carry diffs**, KEYCHK 0 differing; other families' VSTATE only the known k4 / k5 qwords 931 / 933 / 934.
- a2 (`0x73F35 VCHK=3 VCHK_AT=150 SETCHK`, t7 inputs): **VCHK 38.25 M vertices 0 bad, real compile (transform feedback) 0
  bad, 0 bad triangle lists**, SETCHK 0 bad; family 16 drawn on the GPU (`part gpu N cpu 0`).
- deko3d table regenerated (uam compiles the integer code): 92 shaders, 0 failed (ext f93ae12).
- svtest: 0 bad (above).
- **Tee (family 16 alone, `0x10000`)**: t1 121 shots, 9 differ (10250-11800, max 54, up to 11 % px: the blade trail of
  Kratos' swing); **t2 the same with `GOW_GPU_MESH_PARTQ=0` (axes off): 9 differ, the same shots and size**. So it is not
  form 3; it is in the gow2-gen base (gpu-part's t3 on gow2-part 0320f3b was 121 / 121 0 px; gow2-gen changed family 16
  to kindOut / kUv and merged gow2-gpuk). Open, not chased here.

**Point / streak / dot stay on the CPU (no exact design on the mesh path yet).** After their cull test only one multiply by Q
(the second vertex) and the stores remain; what keeps them off the GPU is the primitive, not the arithmetic. Point (0x1128)
draws a GS **sprite** (PRIM 0x156: TME, ABE, FST; RGBAQ, UV, XYZ2, UV, XYZ2), streak (0x0f88) a **line** (PRIM 0x089:
Gouraud, ABE; RGBAQ, XYZ2 x 2), dot (0x0ea0, not seen in these inputs) a single XYZ2. Step A already refuses them (`type`)
and kicks their packets. The mesh path draws triangles from an index list; the hardware backend expands sprites and lines
on the CPU in `submit()` (gs_hw_backend.cpp): a sprite's corners, its sampled-texel clamp (`sampled()`, a float division per
axis in the GS thread's rounding mode), the side shared with the previous sprite of the batch (`openSharedSide`, which
rewrites that sprite's vertices), `centreToHost` / `coverNative` at scale > 1; a line as a one-pixel quad around the
segment (sqrt / normalisation, short lines extended). Exact GPU drawing needs those expansions in the mesh vertex stage bit
for bit, the previous-sprite state included: framework work in the GS backend, for < 0.5 % of the drawn particle elements
(per 10 s in the fight: point ~3-8 k, streak 0.1-3.5 k, against ~550 k). Decision for the coordinator.

Worker time (PC, `GOW_VU1PKT_KINDTIME=1 GOW_VU1PKT_PARTCENSUS=1`, 330 s, `0x73F35`, k0b `GOW_GPU_MESH_PARTQ=0` / k1b form 3;
fight lines with >= 9 k particle runs): kind 255 **median 13.10 -> 12.30 us per run (-6 %)** (each run has 2-5 lines of a
heavier scene at 27-30 us, more of them in k1b: the means, 14.1 / 16.7 us, compare different scene mixes); the axes routine
itself (census: up to the cull test + records vs the whole routine + packet) **0.143 -> 0.107 us per element** (1.07 M /
1.12 M elements); kick bytes unchanged (family 16's packets were already one mesh command per run).

## 25. gow2-mile: restarted fans, merges, the tee on PC (agent gpu-mile2, 2026-11-22, PC)

- **Restarted fans in mesh expansions** (ext cdeef89): family 16 expands to strips / fans that restart inside one run
  (`GSVertex::restart`). `submitKicks`' first loop honoured it, but the raw bulk path (`submitKicksBulk`), the run info
  (`GSRasterBackend::KickRunInfo`) and pulled runs took the run's first vertex as every fan triangle's first corner. Now the
  bulk loop refills its window at a restart, `KickRunInfo` uses the restarted fan's start and sets `GSKickRunInfo::restarts`,
  and such runs are not pulled. Affects the CPU expansions only (meshToCpu, CPU fallbacks, the tee's shadow renderer).
- **Family 16 sprite UV**: the CPU model now keeps 14 bits (`u & 0x3FFF`), as the GS's UV register and the shader's `kUv`.
- **Tee on PC**: the raw-vertex stage's Z is 1 ulp off on the PC GPU (docs/gs-gpu.md, console exact), which shows as small
  (max <= 10) differences where the shadow renderer's expanded mesh vertices go through it: tee runs use
  `GOW_GS_HW_RAWCPU=1`. Tee windows must be long: some effects appear at run-dependent times.
- **Open: family 16 step B** draws a small glow effect (vertex-alpha batches, Kratos' hand / blade) differently from the CPU
  model once it appears (`GOW_GPU_MESH_PARTB=0`: 0 px); VCHK=3 finds no vertex / index difference. Details and the runs:
  history/status-2026-11.md, gpu-mile2 handoff.

## 26. GS sprites and lines on the GPU mesh path: point / streak / dot, family 16 forms 4 / 5 (agent gpu-sprite, 2026-11-22, PC)

Ext branch **gow2-part2** (`ext/PS2Recomp-part2`), commits on top of d8b1a12 (the amended f93ae12: the same tree plus the
dk_work files): 93f5050 the path, abab3cd / bc8c2da the checks, 22da1a6 the deko3d table. Scripts `port/part2/spchecks.sh`,
`sftest.sh` / `sftest.cpp`. `GOW_GPU_MESH_PARTP=0`: off (the packets are refused by type and kicked as before).
**Merged onto gow2-sh 24ceed4 as branch gow2-spr (agent gpu-spr, 2026-11-27; gow2-sh stays at 24ceed4)**: 93f5050 / abab3cd / bc8c2da cherry-picked (ext
0a71adc / 3668082 / d19d554; conflicts: pool segment size kSegVerts + the corner records, MeshDiag counters, cpuMesh next to
gpu-sh8's empty-batch diagnostics and the PLAINTBP debug path, slot words 96-99 after gpu-sh8's word 93), deko3d table
regenerated (e44d76c: 126 shaders, 2115 KB, 0 failed; the family 16 stage 59 KB / 35 GPRs before the axes, 210 KB / 54 GPRs
now). Census of what is still CPU-drawn after it: [gs-gpu.md](gs-gpu.md) last section.
Checks of the merge (PC, port/spr/checks.sh + tees.sh, runs port/gen/runs/spr*): chain-stream 13.6 M segments 0 bad, KEYCHK 0,
CHECK 0 bad, VSTATE only 931 / 933 / 934, particle VSTATE 0, VCHK=3 / SETCHK / VCHK=4 0 bad, family 16 corners (VCHK=3 after the
fix 5862bb0: on gow2-sh the transform-feedback ids are relative to uMeshSlot0, gpu-sh3) 28.5 k primitives / 114 k corners 0 bad,
PRIMTEST 102.4 k corners 0 bad, menu CHECK / VCHK=3 / VCHK=4 0 bad + tee 0 / 13. **Fight tees not exact: 1-2 of 121 shots
differ by 1 in one pixel** (RAWCPU and not, 6 of 6 runs; also with `GOW_GPU_MESH_PARTP=0`), the default's binary 0 / 121 in
the same session, the merged binary with family 16 off the mesh (`GOW_GPU_MESH=0x3EFF35`) 0 / 121: the bigger family 16
vertex stage (the sf code linked in) changes something in forms 0-3 on NVIDIA GL, not the sprite / line path itself (VCHK of
the stage alone is 0 bad: link-time codegen again, as section 27). Console (update_spr1 = e44d76c, md5 862f090d, port/spr/m1):
ACCEPT ok, pictures correct, but fight 48.2 / 48.4 / 47.0 fps vs the default 51.2 / 50.9 / 48.8, GSThread 16.9 / 17.6 / 19.6 vs
15.6 / 15.2 / 15.2 ms/f: **not the default**. Next: give forms 4 / 5 a vertex stage of their own (family 16's stage text as
before the merge, the sprite / line commands drawn with a separate stage family), then tee + console again.

The last particle forms drew GS primitives the mesh path could not: point (0x1128) a **sprite** (PRIM 0x156), streak (0x0f88)
a **line** (PRIM 0x089), dot (0x0ea0) a **point**. The hardware backend expands sprites and lines on the CPU in submit();
that expansion now also runs in the mesh vertex stage, bit for bit, so those packets go to the GPU like the others.
- **Worker** (ps2_vu1_pkt_mesh_part.inl, step A's `decode`): a point / line / sprite PRIM is taken. Every XYZ2 is a form 0
  record as before; the vertex that closes a line / sprite (the second since the PRIM write, not ADC; the GS's vertex queue)
  adds 4 **corner records** (form 4 sprite / 5 line: w0 = the primitive's first vertex record, w5 bits 3-4 = the corner) and
  two triangles of corners 0 1 2 / 1 3 2 (the CPU's six vertices in their order). At flush the corners go after the vertex
  records (`Cmd::extra`), w0 becomes a pool index, sprites get w1 / w2 = the previous / next sprite of the command, and the
  index list is offset past the vertex records. A point draws nothing (the backend draws no GS points): its command has no
  triangles and ends on the CPU path, which skips it as before. The element routines run exactly as before.
- **CPU path** (gs_backend.h): `ExpandMesh`'s kick for these commands is the GS rule (every vertex of a point, every second
  one of a line / sprite since the restart, not ADC), `MeshPrims` pairs the vertices into primitives, and SubmitMesh
  (the tee's shadow renderer) / the hardware backend's CPU fallback (`cpuMesh`, also meshToCpu) send them through
  SubmitRun -> submit() one by one, as the frontend's packets did.
- **Backend** (gs_hw_backend.cpp): submit()'s expansions became `lineVerts` / `spriteVerts` (same operations, same order;
  `convertVertex` = addVertexC's conversion; `sharedSide` = openSharedSide's test). The mesh gate takes a family 16 sprite
  command with FST 1 and without centreToHost (a point-sampled render-target texture at scale > 1, whose pendingHostSub is
  the batch's), and every line command. Slot words 96-99: coverNative on (scale > 1 and nativeTexelMode), the texture
  width / height, a line's centre offset 0.5 - 0.5 / scale (computed on the GS thread as lineVerts does). A sprite command
  that joins a pending mesh batch whose last command draws sprites goes to the CPU (with the pending batch: meshToCpu) when
  the two commands' facing sprites share a side (`meshSpriteSeam`): the CPU path opens it across commands, the vertex
  stage links the sprites of one command only (`[gs-hw-mesh] ... sprite / line gpu N cpu N (seam N)`).
- **Vertex stage** (gs_mesh_kinds.cpp, `meshPartSprC` / `meshPartLineC`): from the corner's records the GS vertices as
  ExpandMesh decodes them, then the expansion: sprites' sampled-texel clamp (`spSampled`), the side shared with the previous /
  next sprite of the command (`spShared` = sharedSide, opening this sprite's cur / prev side), `spCover` = coverNative;
  lines' direction / length (sqrt, the two divisions), short-line extension, the quad around the segment. Every rounded
  operation is **integer IEEE arithmetic** (`sfAdd` / `sfMul` / `sfDiv` / `sfSqrt` between `// sf-begin` and `// sf-end`,
  correctly rounded to nearest or toward zero as the batch's slot word 87 says: the GS thread's MXCSR / FPCR at submit,
  the rounding submit() runs in); comparisons, min / max, ceil and sign flips stay float (exact). meshKind converts the
  corner's own position (kPos, addVertexC's `x - offX + half` in sf) past meshOut's 12.4 lanes and replaces STQ (sprites:
  texel / texture size, Q 1), UV and the clamp range (kStqF / kUv / kClamp). One meshOut call site, as section 22 requires.

Checks (PC, ext 93f5050 / bc8c2da; logs port/part2/runs, not in git):
- **sftest** (`port/part2/sftest.sh [count] [seed]`: the sf text compiled as C++ against the CPU's own add / mul / div /
  sqrt, nearest and toward zero, both FTZ + DAZ; random bits, edge exponents, 1 / 16-grid coordinates, near-equal
  subtractions): **0 bad in 5 M + 40 M + 3 M operations per mode**.
- s1 (`0x73F35 VCHK=3 VCHK_AT=150 SETCHK`, default inputs, 330 s): 502.7 k batches / 32.9 M vertices 0 bad, real compile 0
  bad, 0 bad triangle lists; **sprite / line commands 122, 4040 primitives, 16.2 k corners 0 bad** (real compile, transform
  feedback of position, colour, STQ, UV, clamp range against spriteVerts / lineVerts in the batch's rounding).
- s1b (`0x10000 VCHK=3 VCHK_AT=150 PRIMTEST=400`, 400 s): **1571 commands, 26.1 k sprites + 8.3 k lines, 137.7 k corners 0
  bad, 0 bad index lists**, every command on the GPU (cpu 0, seam 0); family 16 records 17.2 M vertices 0 bad.
  `GOW_GPU_MESH_PRIMTEST=<n>`: n synthetic commands through the real vertex stage from a buffer of their own before the
  first real check (sprite chains whose neighbours share a side with the texture continuing, flipped corners, empty
  extents, lines of every length down to 0, random XY offsets / texture sizes / rounding mode; the game's particles rarely
  reach those paths): **400 commands, 12.8 k sprites (6.3 k placed on a shared side) + 12.8 k lines, 102.4 k corners 0 bad**.
- s2 (`0x73F35 CHECK KEYCHK SETCHK VSTATE`, default inputs, 330 s): step B CHECK 4.35 M elements 0 bad, every family's CHECK
  0 bad, KEYCHK 174 M hits 0 differing, **particle VSTATE 102.3 k runs (99.6 k with converted elements) 0 data / 0 Carry
  diffs**, other families' VSTATE only the known k4 / k5 qwords 931 / 933 / 934; 19.9 k sprites / lines converted.
- **Tee t1s (`0x10000`, family 16 alone, 430 s): 121 / 121 shots 0 px, stale 0**; 56.6 k sprites / lines converted, 2294
  commands drawn on the GPU.
- deko3d table regenerated (uam compiles the sf code): 92 shaders, 780 KB (was 630 KB: the mesh vertex stage grew), 0 failed.

**Own stage for the corners (gpu-spr2, 2026-11-27, ext gow2-spr2 4eea8e7).** With forms 4 / 5 inside family 16's stage, that
stage grew from 59 KB / 35 GPRs to 210 KB / 54 GPRs (uam). NVIDIA GL then compiled the existing particle forms a little
differently: fight tees showed 1-2 / 121 shots off by 1 in one pixel. Now the corner code (the sf block, spEdges ..
meshPartLineC, the form 4 / 5 branches in meshPart, the kPos / kStq / kClamp tail of meshKind) is compiled only under
`MESH_ALL || MESH_FAM == 22`. Stage 22 = `kMeshFamPrim` in gs_hw_backend.cpp: `meshStageFam(cmd)` gives it to family 16
commands whose PRIM is a sprite or line (`MeshIsPrim`). The VCHK corner transform feedback (primTf) uses that stage too.
`tools/switch/dk_shaders.py` builds stage 22 (plain + store) when the kinds source contains `MESH_FAM == 22`.
Proof: `port/spr2/famtext.py` + `cpp -P` show that family 16's preprocessed stage text (plain and store) is byte-identical
to 24ceed4's. deko3d: family 16 is back to 59 KB / 35 GPRs, stage 22 is 210 KB / 54; 128 shaders, 2234 KB, 0 failed.
Fight tees with and without RAWCPU: 0 / 121 (port/spr2/tees_a.out, checks_a.out stages 3 / 6 / 7).

## 27. Particle step-B fault: NVIDIA GL link-time miscompile of the mesh vertex stage (agent gpu-glow, 2026-11-22, PC)

Ext branch **gow2-glow** (`ext/PS2Recomp-glow`, off gow2-mile b01d789), commit **66a0312** (one file,
`gs_hw_backend.cpp`). Symptom (gpu-mile2, section 25 / the gow2-mile handoff): with family 16 step B on, from a
run-dependent moment a small cyan glow + halo at Kratos' hand / blade is missing on the GPU mesh side of the tee, later
most shots differ; PARTB=0 0 px; VCHK=3 0 bad.

**Cause.** A tee trace after the onset (`GOW_GPU_MESH_TEE_TRACE=17500 .. _TO=17504`, PIXCMP; run port/glow/runs/p1) shows the
glow batches (family 16 strip1 fans: PRIM fan, TME 0, ABE, key 40201000) drawing **0 samples** on the GPU side (target hash
unchanged by the draw, `[tee-fsn]` samples 0) while the CPU side draws them; the differing pixels are the target's alpha
the glow writes (a later pass uses it). The trace's `[tee-tfb]` probe re-links the draw program (mesh vertex stage +
this key's fragment stage) with gl_Position captured by transform feedback: **variant 0 (as drawn) gives wrong x / y**
(e.g. a rim corner x -0.2827 instead of -0.2749, y -0.0281 instead of -0.0444 NDC), variant 1 (the vertex stage linked
alone) is right. The NVIDIA GL linker (RTX 3080 Ti, driver 616.56) re-optimises the vertex stage for the fragment stage
it is linked with; with the fragment variants that read only part of the varyings (untextured 40201000, FST 1
40202825 / 40206c25) it miscompiles the step-B corner arithmetic (strip1 rims, sprite corners). VCHK=3 links the vertex
stage alone, so it could not see it. The "onset" is the first time such a batch is drawn (the effect's first use in the
pad script's fight), afterwards the missing alpha propagates through the later passes. Same family of driver fault as
section 17 part 3 (family 8's x), there worked around by the single meshOut call site.

**Fix (GL only).** `compileVariantFs`: a mesh variant's fragment stage (key bit kMeshBit) gets a wrapper main (`#define
main gsMeshMain` after #version, the original text unchanged, then `void main() { gsMeshMain(); if (uMeshKeep != 0) oColor
+= vCol + vColFlat + vec4(vSTQ, vUV.x) + vec4(vUV.y) + vUVClamp; }` with `uniform int uMeshKeep` never set = 0). Every
varying is read, so the linker keeps the vertex stage as it is linked alone (the compile VCHK=3 proves equal to the CPU
path); the pixels do not change (the branch is never taken). `GOW_GPU_MESH_FSKEEP=0` = off (debug). The mesh uber program
(kMeshUber, unspecialised fragment stage) already reads every varying. **deko3d is not touched**: uam compiles each stage
on its own (tools/switch/dk_shaders.py builds the mesh vertex stage once and the fragment variants from kFsSource +
kReinterpretSource + kFsTail), so there is no cross-stage re-optimisation on the Switch and the table needs no
regeneration; the console most likely never had this fault (not verified on the console).

The integer-IEEE rewrite of the step-B corner math (as forms 3-5) was the other option; it costs Switch shader size and
time for a PC-only driver fault, and VCHK=4 shows the keep fix is enough (0 bad in every key, every family).

**New check `GOW_GPU_MESH_VCHK=4`** (PC GL debug, with `GOW_GPU_MESH_VCHK_AT`): every GPU mesh batch's draw program
re-linked as drawn (meshVsId + compileVariantFs(key), gl_Position by transform feedback over the batch's triangles) and
compared bit for bit with meshVsId linked alone; `[gs-hw-vchk4] batches / verts / bad (keys n) | key batches / bad` every
10 s, the first bad corners in full. Hooked at the batch's first useDrawProgram (meshChk / meshLinkCheck). `[tee-tfb]`
now re-links with compileVariantFs too.

Checks (PC, `GOW_GPU_MESH_PARTB=1`, scripts port/glow/checks.sh, runs port/glow/runs, logs only):

| run | mask, inputs, s | switches | result |
|---|---|---|---|
| r1 | 0x10000, default, ~250 (stopped) | VCHK=4, **FSKEEP=0** | 9.24 M vertices, **4.86 M bad** (40201000 1.24 M in 2822 batches, 40206c25, 40202825) |
| r2 | 0x10000, default, 430 | VCHK=4 | 179 k batches / 139.2 M vertices **0 bad** (3 keys) |
| r3 | 0x3FFF35, default, 430 | VCHK=4 | 456.5 k batches / 313.9 M vertices **0 bad** (6 draw keys, every family) |
| t1 | 0x10000, default, 430 | tee, RAWCPU=1 | **120 / 121 shots 0 px** (11700 max 1 on 0.0002 %), stale 0 (before: e1 on b01d789 57 / 121, max 227) |
| t2 | 0x3FFF35, default, 430 | tee, RAWCPU=1 | 117 / 121 0 px; 10250 max 8, 10850 max 2, 11450 max 10, 12000 max 21 (<= 0.08 % px, a few pixels at Kratos' blade) |
| t3 | 0x3FFF35, t7, 430 | tee, RAWCPU=1 | 117 / 121 0 px; 4 shots max 6-7 (<= 0.03 %) |
| c1 | 0x3FFF35, default, 330 | VCHK=3 (AT 150), SETCHK | 940 k batches / 62.5 M vertices 0 bad, real compile 0 bad, 0 bad triangle lists; SETCHK 1.09 M 0 bad |
| c2 | 0x3FFF35, default, 330 | CHECK, KEYCHK, VSTATE | CHECK 0 bad in every family (step B 4.33 M elements checked 0 bad, 195 k replays 0 failed); KEYCHK 104.6 M + unlit 83.6 M hits 0 differing; particle VSTATE 0 diffs; other VSTATE only k4 / k5 qwords 931 / 933 / 934 (known) |
| t4 | 0x3FFF35, default, 430 | tee, RAWCPU=1, **PARTB=0** (baseline) | 117 / 121 0 px; 4 shots max 1-10 (<= 0.06 %): the same residual class as t2 / t3 |

So step B on adds no difference beyond the full mask's known small residual (t2 / t3 vs t4); family 16 alone is 0 px but
one max-1 shot. For the merge into gow2-mile: cherry-pick 66a0312 (only `gs_hw_backend.cpp`; no shader table change), then
`GOW_GPU_MESH_PARTB` can go back on (gsmesh::kDefaultPartB on the Switch). On the console the fault most likely did not
exist (separate stage compiles), so the Switch gain of the fix is nil; its value is a correct PC oracle.

## 28. gow2-mile on the console: the GPU mesh draw faults deko3d (agents gpu-mile3, gpu-dk, 2026-11-22)
- **Switch defaults** (`gs_mesh.h`): mask 0x3FFF35, TAIL 1, AFAIL 1, particle step B on (`gsmesh::kDefaultPartB`, as on
  PC; `GOW_GPU_MESH_PARTB=0` turns it off). gpu-mile3 had it off while the step-B fault was open; gow2-mile now carries
  gpu-glow's fix (section 27, cherry-pick of ext 66a0312). PC re-check on gow2-mile (port/mile/checks6.sh): VCHK=4 full mask
  ~90 M vertices 0 bad, tee full mask RAWCPU=1 5 / 121 shots with tiny residuals (max 17), as before.
- **Console crash**: the first console runs of the GPU mesh path (update_mile4 / update_mile4b) end ~10 s after boot with
  "software closed because of an error". Crash report: User Break, `svcBreak` <- `dk::detail::RaiseError` <- `submit()`
  `dkQueueFlush` (gs_dk.cpp) <- `present()` <- `GSHwBackend::Present`, i.e. the queue is in error state after a GPU fault
  in an earlier submission. Bisect (1b runs): `GOW_GPU_MESH=0` alive; `GOW_GPU_MESH_CPU=1` (mesh commands built, every batch
  expanded on the CPU) alive; any GPU mesh family (0x1 alone, 0x10000 alone, 0x000F35, 0x3FF000) crashes. So the GPU mesh
  draw itself faults (vertex stage with storage buffer 3 = pool + slots, 20 MB; 32-bit index lists with ids slot << 19 |
  vertex; indexed draws). Not the cause on its own: the queue's per-warp scratch (the mesh vertex stages' DKSH headers ask
  for 10 KB against deko3d's default 2 KB): gs_dk.cpp now sizes it from the shader table (`[gs-dk] queue scratch`), the crash
  stayed. The deko3d debug callback printed nothing before the break.
- **gpu-dk diagnostics** (gow2-mile): `PS2X_DK_DEBUG=ON` (env of switch/build.sh -> CMake option) links `libdeko3dd`, the
  debug deko3d: API misuse and GPU queue errors (page fault address + read / write, method error) reach the debug
  callback. The release library prints nothing (that is why the callback was silent). The callback writes every message
  synchronously to `sdmc:/switch/gow2/dk_debug.txt` (`GOW_DK_LOGFILE`) with the last draw's program (vertex / fragment
  source hashes); the log ring is lost when deko3d aborts. On an error it aborts itself (result 359-x, a normal crash
  report): the debug library's own fallback (`errorApplicationShow`) crashed the system error applet and left the console
  on an Atmosphère fatal screen (2002-0001, program 0100000000001005) that only a POWER press clears. `GOW_DK_SYNC=1`
  submits and waits after every draw, so the error names the faulting draw. `[gs-dk] bind ssbo3 / index` (and the same
  lines in dk_debug.txt) give the first GPU addresses of the mesh storage / index buffers. `port/mile/dkfetch.sh` fetches
  and removes dk_debug.txt. Also fixed on the way: a vertex array without attributes (the present quad, the mesh stage)
  now disables the attribute fetch (deko3d kept the previous draw's attribute state, so mesh draws with indices
  slot << 19 | vertex fetched the previous vertex stream; `GOW_DK_STALE_ATTRIBS=1` = old behaviour). It was not the crash
  fix on its own (update_dk1 crashed both ways).
- **Particle step B cause (PC)**: GOW_GPU_MESH_TEE_TRACE + PIXCMP after the onset: the step-B batches draw 0 samples
  ([tee-fsn] 0 even with depth ALWAYS); [tee-tfb] variant 0 (the vertex stage linked with the draw's fragment stage, as
  drawn) gives other corners than the CPU model for sprites (all) and fans (rim points), variant 1 (the vertex stage alone,
  which VCHK uses) 0 bad. The float `mzk` / `azk` corner arithmetic (with `precise`) is not kept exact by the driver in the
  linked program; the run-dependent onset is when the specialised draw variant gets used. Not used: the adopted fix is
  gpu-glow's (section 27). Kept as an alternative (`port/mile/stepb_sv.patch`, applies to gow2-mile a68d4f3; the shader
  text changes, so the deko3d table would need regenerating): forms 1 / 2 in the integer VU arithmetic (`svMul`, new
  `svAddF` / `svSubF` = `svMadd(a, +-b, 1.0)`, checked against vu1n add / sub by `port/mile/svtest.sh`, 10 M 0 bad). PC with
  the patch, step B on: tee 0x10000 121 / 121 0 px, [tee-tfb] 0 bad in both variants, full-mask tee 3 / 121 (max 15) and 8 / 121
  (t7, max 33) tiny residuals as with step B off, VCHK=3 93.1 M 0 bad.
- `port/ee1/console_hw.sh`: ACCEPT also requires the game's last `[gow-perf] t=` >= `ACCEPT_MIN_T` (60 s): a crashed test
  run printed "ACCEPT ok" before.
- **Cause found (gpu-dk2): uam lost the mesh vertex stage's exit block.** The debug deko3d first stopped at a debug-only
  check (`dkCmdBufPushConstants` "misaligned size: uboSize": a program's uniform block must be a multiple of 256 bytes; the
  release library rounds it; fixed in gs_dk.cpp, ext 0da70f7), then (update_dk5, `GOW_DK_SYNC=1`) reported **"Queue
  entered error state ... GPU timeout"** at the first mesh draw (vertex stage ba9ca866aa34b090). Disassembly (envytools'
  envydis, `-m gm107`, built in WSL /root/envytools; graphics code starts 0x80 bytes into the DKSH code section) showed the
  stage starting with `pret` whose target is 0 and ending with `ret`, with **no `exit` anywhere**: kVsMeshMain had an early
  `return` in main (after meshKind), which nouveau's codegen (uam) turns into PRET (to the exit epilogue) + RET; in this
  large stage the epilogue block got no position, so every vertex returned to the start of the program and never ended.
  The older, smaller mesh stage (gpu8, console-tested) had the same PRET but a real target (its `exit`). Fix (ext
  bfa017b): main has no return (`if (fam != 0u) meshKind(...); else meshSkin();`, the Skin body moved into meshSkin), the
  new stage 527d71dbe4064394 ends in `exit`; deko3d table regenerated (96 shaders, 0 failed). `tools/switch/dk_shaders.py`
  now rejects any uam output whose PRET does not reach a later EXIT (`pret_check`), so this cannot reach a package again.
  Ruled out on the way: the graphics CRS (call / return stack) spill area, which uam leaves at 0 for vertex / fragment
  programs (update_dk6 with 0x800 still timed out; kept as `GOW_DK_CRS=<bytes>`, default off).
- **Correction (gpu-fam): update_mile5b does not render correctly.** Its console shots (port/mile/t5: run1b
  fight_end.jpg flat yellow, s_6 a huge black shape, run1x s_4 black shards) differ from the default's (runPb); "ACCEPT
  ok" only meant no crash. update_fam1 (per-family stages, section 12 of gpu-mesh.md) shows the same garbage geometry
  (port/fam/t1/run1b s_10: stretched green triangles). Cause (strong hypothesis, under test): **the mesh path's storage
  buffer writes are not ordered with the GPU on deko3d.** The backend rewrites storage buffer 3 in place (the 8192-slot
  ring of tag set-up rows, the two pool halves reused by generation) with BufferSubData, which GL orders after the draws
  recorded before it; gs_dk.cpp's BufferSubData was a CPU memcpy into GPU memory, so draws recorded earlier but run
  later by the GPU read the next lap's slots / the next generation's vertices (wrong matrices: giant triangles, screens
  covered by one colour; also a large part of mile5b's GPU time). Fix (ext 64a0538): on the SSBO target the write is
  staged and copied on the GPU (dkCmdBufCopyBuffer) with a Primitives barrier before it when a draw with a storage
  buffer bound came since the last barrier (write after read) and a Full barrier with image / shader / L2 invalidation
  before the next draw or dispatch (read after write); `GOW_DK_SSBO_COPY=0` = the old CPU write; `[gs-dk-ssbo]` counts
  copies / KB / barriers. Every console check of this path is now judged by its shots against the default's
  (port/fam/montage.py: test | Pb side by side, mean grey difference per shot), not by ACCEPT alone.

## 29. Worker per-run cost of the converted kinds (agent gpu-wk, 2026-11-22, PC)
Ext branch **gow2-wk** (head 8fbd941; worktree `ext/PS2Recomp-wk`, off gow2-mile d5db75a; worker files only: `src/lib/vu/ps2_vu1_pkt*.inl`,
`ps2_vu1_nat_run.inl`; nothing in the GS / deko3d backends), scripts `port/wk/` (`seed.sh`, `pcbuild.sh` (`OUT=<dir>`: the
exe into `port/wk/<dir>`), `run.sh`, `tee.sh`, `prof.sh` (one run + the sampler; waits for a free PC slot), `ab.sh` /
`kab.sh` (interleaved A/B of two builds: GSWorker ms/f / KINDTIME us per run), `wkms.py`, `kcmp.py`, `sampcmp.py`).

**Measuring on PC.** The PC build runs VIF1 / VU1 on the EE thread unless `PS2X_GS_WORKER=1` (the Switch runtime sets it
and `GOW_GS_FINISH_ASINCRONO=1`): `prof.sh` sets both, so the PC worker is the console's GSWorker thread. New tool
`tools/prof/linesamp.cpp` (build with the VS x64 tools, copy VS's `dbghelp.dll` next to it: the system one cannot read
the 2.7 GB PDB): suspends the thread named by SetThreadDescription every ~1 ms for a window, then reports samples by outer
function, innermost inline function and innermost file:line (DbgHelp inline frames), plus the thread's CPU time over the
window (`LINESAMP_RATE=0`: CPU time only, no sampling). Raw samples are kept (`<out>.raw`, `linesamp --sym` re-symbolises
offline; the exe's PDB must be the one it was linked with). Windows: gameplay t 165-185 s, fight t 197-317 s of
`run.sh`'s blind pad script. **ms/f is noisy** (other agents' load, and the blind script's fights differ: the strip-clip
run count differed by 35 % between two runs), so builds are compared interleaved (`ab.sh`, pairs) and per run kind
(`kab.sh`: KINDTIME us per run).

Baseline profile (gow2-mile d5db75a, fight, s0): the worker's busy time spread over many places, nothing dominant:
converted Skin / Lit / unlit tags + kicks ~26 %, the strip-clip families' worker part (positions, strip test) ~18 %, the
VIF walk / unpacks ~10 %, the set-up (prologue, path A, later tags) ~9 %, particles ~6 %. Hottest single spots: the key
table lookup (a cold cache line per run), the per-vertex key hash (two 64-bit multiplies per lane per vertex), the FNV-1a
of the callback loop on every clip-path run, setLast's read of the pool.

Changes (all exact by construction; each has an A/B switch where the old form stays):
1. **callbackLoop<K> memoised** per code generation and entry pair (`CodeInfo::cb`; dropped when an invalidateCodeInfo
   touches a byte it read: the callback pair or the loop): the FNV-1a over the callbacks' loop (120-192 bytes, one
   multiply per byte) ran on every clip-path / second-pair run of kinds 3 / 8-11 / 17 / 18 (kind 11: ~210 k runs / 10 s).
   `GOW_VU1PKT_CBMEMO=0` off.
2. **KeyTab**: key and entry in one 32-byte slot (one line per probe, was a 1 MB key array + a 2 MB entry array), 8 k slots
   (256 KB; peak use ~1.9 k keys per pool half, `[gpu-mesh] ... tab peak`), clear() by generation (O(1), was a 1 MB fill
   on every pool-half switch, ~11 / s).
3. **The run key from the compact vertices**: Skin / Lit (`mesh::tag`, every vertex packed by byte shuffles: `PackSse`,
   pack()'s words bit for bit where the fit test passes) and the unlit families (`meshu::tag`) hash the compact vertex
   (what the pool holds and the GPU reads) with one multiply per lane (`mesh::H4`, the lanes in locals: through memory
   the 32-bit stores did not forward into the 64-bit loads), was two per lane on the raw qwords plus the vertex index /
   S / n / tag per vertex (the tag shape is in the per-tag record). A lane step is a bijection of the lane for a fixed
   word, so two runs that differ in one vertex word always differ in that lane. Skin / Lit runs then need no packRest.
   `GOW_GPU_MESH_RAWKEY=1`: the old Skin / Lit key.
4. **setLast from the run's own last compact vertex** (Skin / Lit / strip families, unlit, wind; on a hit equal to the
   pool's, which KEYCHK checks) instead of the pool's copy written frames ago (a cache miss per run).
5. **Families 13 / 14's worker positions in FastOps** (`mesh::stripPos`: strip28Pos / stripAdPos, 7 FMACs each, in
   nlit::x::FastOps with one ok() test per tag, the ExactOps forms for the tag where it fails); their fit test + pack()
   by `PackSse`. `GOW_GPU_MESH_FASTPOS=0` off. (On PC about as fast as maddc's own per-FMAC test; the A57 saves the
   per-FMAC UMAXV + branch, as the kernels' FastOps did.)
6. Small: coversQuad / quadHit by a 1024-entry table; the families' 10 s reports checked every 256th run (a clock read
   per run before); the packed bits set by range.

Results (PC, GSWorker CPU ms/f, interleaved pairs, base = d5db75a):
| build | fight ms/f (pairs) | gameplay ms/f (pairs) |
|---|---|---|
| base d5db75a | 5.91 / 5.71 (ab1), 6.15 / 5.74 (ab2): mean 5.88 | 4.75 / 4.47, 4.44 / 4.34: mean 4.50 |
| step 1 (a291468: items 1-3 with the key through memory) | 5.67 / 5.64 (ab1): -2.7 % vs its pairs | 4.67 / 4.20: -3.8 % |
| new2 (1f8c71a: items 1-6 but the KeyTab still 16 k slots) | 5.39 / 5.25 (ab2): **-10.5 %** vs its pairs | 4.17 / 4.21: **-4.6 %** |

Samples in the exe over the fight window (same 110 s, same rate): 18999 (base) -> 17720 (new2), -6.7 %; gone or shrunk:
fnv 304 -> 0, setLast 336 -> 54, meshu::tag 2311 -> 1657, mesh::tag<Skin> 387 -> 161, packRest 189 -> 80, KeyTab::find 655
-> 570 (then 8 k slots, item 2). Final build 8fbd941 (s3): 17079 samples in the exe (**-10.1 %** vs base; mesh::tag<Lit> 859 -> 528, meshs::tag 589 -> 384).
KINDTIME A/B base vs 8fbd941 (`kab.sh`, one pair, us per run incl. VIF, fight): k2 1.75 -> 1.60, k4 1.72 -> 1.59, k11 2.33 -> 2.12, k12 2.12 -> 1.94, k18 1.70 -> 1.58, k5 3.24 -> 3.11, k6 6.10 -> 5.89 (the converted kinds -7..-9 % per run); all kinds 3815 -> 3602 ms / 10 s (-5.6 %; the machine was loaded by other agents in this pair).

Exactness (mask 0x3FFF35, TAIL=1, AFAIL=1, check switches 0 for the timings):
- CHECK (`GOW_GPU_MESH_CHECK=1`, every family): 0 bad (c3: s28 84.0 M, sad 29.4 M, unlit 243 M, coldiv 157 M, Skin / Lit
  194 M vertices ...); KEYCHK: 0 differing in 322 M hits (Skin / Lit 177 M, unlit 145 M); VSTATE: only the known k4 / k5
  qwords 931 / 933 / 934 (5496 runs, the same in every build of this branch), k6 0 / 7287, particles 0.
- VCHK=4 (v3, 430 s): 876 M vertices 0 bad.
- Tee, full mask, `GOW_GS_HW_RAWCPU=1` (t3): 121 shots, 5 nonzero: max 11 (0.06 % px), 4, 3, 31 (0.058 % px, > 8 on
  0.0014 %), 6; stale 0. Same session, same tee: base d5db75a (t4) 7 / 121 nonzero, max 19 on 0.141 % px (> 8 on 0.009 %); repeat on 8fbd941 (t5) 11 / 121, max 32 on 0.039 % px (> 8 <= 0.0004 %). The residual is run-dependent and of the same size with and without these changes (the base itself exceeds 0.08 % px in one shot; no shot of either has a pixel > 32 off).

Open: the console measurement (after gow2-mile's crash fix; the hash and memory-latency cuts should count for more on the
A57 than on PC: 64-bit MUL throughput, DRAM latency). Next candidates on the worker, by the profile: the strip-clip
families' strip test (tclip::strip / cull::run, ~15 % of the fight worker), the unlit tags' scalar per-vertex code
(~9 %), the VIF walk (~11 %), the set-up's exact VU arithmetic (pro / path A / later tags, ~9 %).

## 30. Worker cuts 2: the strip clip test and the unlit packing (agent gpu-wk2, 2026-11-22, PC)
Ext branch **gow2-wk** (worktree `ext/PS2Recomp-wk`), fast-forwarded to gow2-mile 56b7632 (gow2-sh with section 29's 8fbd941
merged), then worker-file commits only (`ps2_vu1_pkt_clip.inl`, `ps2_vu1_pkt_mesh_unlit.inl`, `ps2_vu1_pkt_vtx.inl`).
Scripts `port/wk/seq5.sh` .. `seq9.sh` (the measuring tools of section 29).

1. **tclip::strip** (the strip clip test 0x1728: kind 6 = family 13 Skin28, kind 33 = family 14, the unlit clip kinds) as
   `stripT<Fast>`. The exact form (`Fast` 0) is the old code: per vertex four FMACs through `maddcM` (a magnitude / tiny test,
   a UMAXV and a branch each on the A57). `Fast` 2, the default, runs them as `nlit::x::FastOpsF` (plain mul / add, the
   results' magnitudes tracked in their DEST lanes, one `ok()` per call): the factors' xyz lanes (vf1 per vertex, vf22 /
   vf23 once per call) are tracked as "zero or >= 2^-32", which is FastOpsF's argument that no product underflows and no
   sum ends tiny (the FastOpsF comment in `ps2_vu1_nat_lit.inl`). FastOpsF's one caveat, the MAC flags of a
   cancelled sum, cannot reach the call's `mac` (the last FMAC's state): that FMAC is `msub.xy` with ACC.xy = +0, its sum is
   -product (no cancellation; a zero factor gives the same zero in both forms); the cancellable lane, madd.z with ACC.z =
   vf22w, is a value only, +0 in both engines. If `ok()` fails (or the 128-entry log of the ADC stores runs full) the ADC
   bits written are restored (newest first; the run's Undo log keeps its entries, so a declined run still restores
   exactly), nothing is written back, and the exact form runs on the unchanged state. `Fast` 1 is FastOps (per-FMAC tiny
   test, no factor bounds). Switch: `GOW_VU1PKT_STRIPFAST=0 / 1 / 2` (default 2), read once in `n30Switches()`.
   On PC the strip's remaining cost is x86 `clipValv` (scalar compares: ~40 % of tclip::strip's samples); the A57's
   clipValv is the NEON form, so the FMAC part is a larger share there.
2. **meshu::tag** (families 8 / 9 / 10 / 12: kinds 2, 10 / 15, 16 / 17, 12): the per-vertex packing (fit test, word
   assembly, the RGBA byte test) by byte shuffles, branch-free per vertex: both compact forms (int16 XYZ, or wide: x, z, y as
   int32 with the ADC bit in word 5) are built and one chosen by the vertex's fit mask; the key is fed the same words (H4),
   so keys and pool contents are unchanged. The particle-quad test (q565 .. 571 / q795 .. 801) runs per vertex only when the
   tag's address span reaches those qwords (`spanHitsQuad`). The per-vertex code stays for its declines (kC: an RGBA lane >
   0xFF; kP: a wide vertex) and runs from the same key lanes. `GOW_GPU_MESH_UVEC=0`: the per-vertex code only.
   A first form (bin_new6) tested fit over the whole tag and redid failing tags per vertex: in gameplay ~37 % of the unlit
   vertices are wide and ~39 % of the tags touch the quad span, so it ran twice on most tags (gameplay worker +4.7 %);
   the branch-free form replaced it.

Base observation (not from these changes): on gow2-mile 56b7632 the PC worker's `mesh::finish` / `meshu::finish` /
`packRest` samples are ~2.3x section 29's (the mesh storage is written straight into the GPU buffer since gow2-sh 04c5720:
on PC a mapped GL buffer), and the KEYCHK hit counts per run are far lower than section 29's (Skin / Lit 46 M vs 177 M,
unlit 7.9 M vs 145 M per c-run, the same in the base and the new builds). Both are the GS / pool side (gow2-sh), not the
worker code; noted for the owner.

Results (PC, `PS2X_GS_WORKER=1`, base = bin of 56b7632, new = af36acb; another agent's builds loaded the machine in ab9
pairs 1-2):
| measure | base | new | change |
|---|---|---|---|
| fight GSWorker ms/f, 4 pairs (ab9 x3, kb9) | 8.24 / 7.89 / 6.28 / 6.32 (mean 7.18) | 6.79 / 7.17 / 6.39 / 6.29 (6.66) | -7 % (quiet pairs ~0 / +2 %) |
| gameplay ms/f (20 s window), same pairs | 6.08 / 5.17 / 5.13 / 5.29 (5.42) | 6.43 / 5.96 / 4.77 / 5.06 (5.56) | noise (+-10 % per pair) |
| KINDTIME fight, all kinds ms / 10 s (kb9) | 3476 | 3356 | **-3.5 %** |
| KINDTIME gameplay, all kinds ms / 10 s | 2967 | 2759 | **-7.0 %** |
| us / run fight: k2 / k11 / k12 / k3 / k6 / k33 | 1.64 / 2.10 / 1.91 / 2.51 / 5.47 / 6.34 | 1.47 / 1.90 / 1.76 / 2.38 / 5.37 / 6.25 | -10 / -10 / -8 / -5 / -2 / -1 % |
The CPU-time ms/f includes the worker's back-pressure spins (`[gpu-mesh] waits`), KINDTIME only the runs; on PC the
strip test's x86 clipValv hides most of item 1 (the A57 should gain more on kinds 6 / 33: console measurement open).

Exactness (check switches 0 for the timings): KCHECK (mesh off, k6): 0 strip differences (the 6 `poly differs ... vf6`
lines are the base's as well: k7); CHECK 0 bad in every family (c6 / c9: unlit 200 M, coldiv 125 M, s28 71 M, sad 24 M,
Skin / Lit 152 M vertices ...); KEYCHK 0 differing; VSTATE only the known k4 / k5 qwords 931 / 933 / 934 (5496 runs, as the
base: c7), k6 0 / 72 k; VCHK=4 692 M (v6) / 544 M (v9) vertices 0 bad; tee full mask RAWCPU=1: new7 t11 5 / 121 nonzero
max 5, new7 with both switches off t10 2 / 121 max 6, new6 t8 6 / 121 max 18; base t9 3 / 121 max 3, t12 4 / 121 max 10
(the known run-dependent residual, no pixel > 32 off in any).

Follow-up (gpu-sh4, 2026-11-23): item 2's packing now runs only on a key-table miss; the key comes from the raw input
qwords by AES rounds ([gpu-mesh.md](gpu-mesh.md) section 15, `GOW_GPU_MESH_URAW=0` = this section's form).

## 26. Display output: the PCRTC merge and the anti-blur switch (agent gow2-af, 2026-11-27, PC)
Ext branch **gow2-af** (worktree `ext/PS2Recomp-af`, off gow2-sh c013dc2), scripts `port/af/` (seed, PC build, shots).

**What the game outputs.** GoW II sets PMODE 0x8023 (EN1 + EN2, MMOD = 1, ALP 0x80) with both read circuits on the same
frame buffer (same FBP / FBW / PSM) and DISPFB1 DBY 1, DISPFB2 DBY 0: every output line is the 50 / 50 mean of frame
line n and n + 1, the PS2's anti-flicker filter for interlaced CRTs. The present (`GSHwBackend::Present`,
`gs_hw_backend.cpp`: "compose the read circuits on the GPU") reproduced it exactly: circuit 2 drawn, circuit 1 blended
over it by ALP. On a progressive screen it halves every thin horizontal detail (text edges, the X glyph of the Power Up
text: [pcsx2-compare.md](pcsx2-compare.md) item 5).

**`GOW_DISPLAY_ANTIBLUR` (default 1 = filter removed; 0 = the PS2's merged output, the old present).** The rule is
PCSX2's "PCRTC Anti-Blur" (default on there; `GSState.cpp` `CalculateFramebufferOffset`): when both circuits are
enabled and read the same buffer (FBP, FBW, compatible PSM: equal or CT32 / CT24), a DBX difference of exactly 1 (same
DISPLAY DX) is set to the smaller DBX, and a DBY difference of at most 1 is removed: the circuit whose DBY changed
since the previous present (PCSX2's "alternating") moves onto the other one, otherwise (neither or both) the larger
offset moves onto the smaller. PCSX2's display-offset part (DISPLAY DY differences < 4) has no counterpart: the port's
present does not place circuits by DISPLAY DX / DY. With equal offsets both circuits are the same image and the merge
of an image with itself is that image (for MMOD and for the alpha factor alike), so the present draws circuit 1 once
(one draw less per present). SLBG = 1 (circuit 1 over BGCOLOR) is not touched. The first triggers are logged
(`[gs-hw] display anti-blur: pmode=.. dispfb1=.. dispfb2=.. -> one circuit at dbx .. dby ..`, at most 8 lines).

Only the final output merge changes: render targets, `GOW_GS_HW_SHOTS` / tee shots (they read the displayed render
target, not the merged image) and every exactness check are untouched. No shader source changed: **the deko3d shader
table does not need regenerating**; the Switch runs the same C++ (the GL calls go through the deko3d shim).
In the console default since update_sh24 (agent gpu-sh24, 2026-11-27): sharper text, equal fps, no extra railing shimmer.

**PC result (ext gow2-af 24ceed4, runs `port/pcsx2cmp/runs/afa1` = on / `afa0` = off, `port/af/shots.sh a`; montages
and crops in `port/pcsx2cmp/shots/af/`, pairs `port/af/pairs.txt`).** The log shows the rule firing on both buffers the
game flips (`pmode=8023 dispfb1=800000090e8 dispfb2=90e8 -> one circuit at dbx 0 dby 0`, DBY 1 / 0 -> 0). Against
PCSX2 (its default Anti-Blur on), mad after the shift search, on / off: title 4.39 / 4.46 (best shift now (0, 0), was
(0, -1)), load list 3.96 / 4.26, Load Complete 2.31 / 2.00 (fire animation phase), Power Up 1.91 / 2.18, Power Up vs
PCSX2's software renderer 2.77 / 3.02. The Power Up X glyph: peak (122, 122, 204) = the render target's colour and
PCSX2's (was (113, 113, 185)), 79 px with B > 150 (PCSX2 68, old 16). Menu text, the slot frame's 1-px line, the HUD bar
borders and gameplay detail (railings, Kratos' armour) are as sharp as PCSX2's; the old output is visibly softer
(`crop_glyph.png`, `crop_menu.png`, `crop_hud.png`, `crop_game.png`). A second opinion (stagista, by eye on the crops):
the new output is better on every crop; thin diagonal background geometry (the railing) shows the native pixel
stepping the blend used to soften, which may shimmer slightly in camera motion (not checked on the console).

**Checks (gow2-af 24ceed4, `PCBIN=../af/bin TAG=af ONLY=1m6 port/sh18/checks.sh`, `port/af/checks1.out`)**: chain-stream
12.5 M segments 0 bad, KEYCHK / unlit KEYCHK 0 differing, VSTATE only the known 931 / 933 / 934 qwords, part-vstate 0,
fight tee 0 / 121; menu: CHECK 0 bad, VCHK=3 0 bad (real compile 0), VCHK=4 0 bad, menu tee 0 / 17. The menu brazier
crop vs L3 (9.6 / 6.6) is the same with `GOW_DISPLAY_ANTIBLUR=0` (run `mc_af_ab0`: 9.7 / 7.4) and on gow2-sh before
(sh18a: 10.4 / 7.3): L3 predates the haze fix, not an anti-blur effect.

## 31. Particle key part: census, the cull constraint, step C (colour / angle tracks on the GPU) (agent gow2-partgpu, 2026-12-22, PC)
Ext branch **gow2-partgpu** (worktree `ext/PS2Recomp-pg`, off gow2-switch 99d7b3c = update_comb3's source), scripts
`port/partgpu/` (seed.sh, pcb.sh / pcbuild.sh, census.sh, sigsum.py, lrun.py, checks.sh + gapseq.sh, dbg.sh).
`GOW_GPU_MESH_PARTC=1` turns step C on (**default off**).

**Census** (`GOW_VU1PKT_PARTCENSUS=2`: per-run signature = routine, stride, key lists, tracks `pc@offset`, track-key targets;
the key part split by phase; `python port/partgpu/sigsum.py <run.log>`). Fight (port/gen/runs/pg_cen1, 330 s, 7.8 M
elements), menu (pg_cenm), RHOD50 / BOG80 / PEGA50 (port/partgpu/runs/pg_cen_*): only **5-6 signatures** everywhere:
| share (fight) | routine | tracks (0 -> 546 = colour) | routed |
|---|---|---|---|
| 39 % + 8 % | strip1 0x1db0 | 06e8@32 colour, 0530@35 rim colour, 05a0 / 07d8@36 centre, 05a0@38 size | k 546 547 548, kw 548 |
| 16 + 10 + 7 + 3 % | sprite 0x1488 | 0600 / 06e8 colour, 0668 / 05a0 position, 05a0 size, 05a0 angle (operands = random w lanes) | k 546 547, kw 547 548 |
| 13 % | axes 0x1a68 | 06e8 colour, 0530 x 3 (547 / 548 / 549), 05a0 size | k 546-549, kw 547 |
Phases (PC, with the census' own timer cost): copy 15 %, random 23 %, age 20 %, tracks 27 %, track keys 15 % of the key part.
Menu = two sprite signatures (braziers); the levels = the same sprite / strip1 signatures.

**The cull constraint.** Exactness keeps on the worker every value the cull test reads (a culled element changes the GIF
buffer parity = the Carry, which buffer the replay rewrites, the GS register state after the command): sprite 547 (position,
size), strip1 548, axes 547-549, i.e. the copy keys, the random generator, the age and the position / size tracks. What is
left for the GPU exactly: the **colour track (546)**, the **sprite's angle (548.w)** and **strip1's rim colour (547)**:
~2 of 4-5 tracks and their key copies, about 15-20 % of the key part (~0.05-0.1 ms/frame on the console). Moving the rest
needs a conservative cull on the worker (plain-float position + rigorous error bound, exact path only near the clip
planes) and the whole key evaluation per vertex on the GPU (strip1 = 2 segs + 2 vertices per element: a compute pre-pass
would be needed; the GPU is already at 89 % at max rates, history gow2-opt): not built.

**Step C** (ext 578be6f): per run (`TRun::keyPlan`, after the set-up, step B forms only) the key lists / tracks are decoded
once; track A = the output routed whole to 546, B = the sprite's 548 (w lane) / strip1's 547 output; taken when the snippet
is one without side outputs (0530 0580 05a0 0600 0668 06e8 0728), its operand qwords are not written whole by a key, not a
track output / key target / packet buffer, and the CPU tracks read neither A's nor B's output / target (strip1 needs A and
B). A key-written w lane of an operand becomes an element word. The worker skips A / B and their key copies (`tracksPlan`);
the record carries the element's words in its free slots (slot 0 = 31(TOP).w, the birth time; sprite with B / axes w4
w6, sprite without B / strip1 w6; **never w7**: it is the vertex's tag, which the CPU paths read: AFAIL, tee, VCHK, setLast);
rows 5-13 = mode, the pcs, 21(TOP).w ("now"), the w-lane map, A's / B's
operand qwords (gs_mesh_kinds.h `kPartKeyRow`). The vertex stage (`pkEval`: the age and the snippet in sv integer VU
arithmetic, maddcM's DEST-wide exact rule included) and the CPU model (`kinds::partKeyEval`, vu1n) compute the RGBA (ftoi0
bytes) and the angle. VU memory exact: A / B's outputs (265 + i) and targets written at the run's end for the last tracked
element (model), into a replayed element's inputs (model), and before an exact routine for the current element (CHECK's
checkEl, an element of another routine) by the snippet itself (`keyFixCur`, so CHECK compares the model with the real
track). The register state's RGBA after the command = the model's colour of the last record (`resolveRgba`, at flush /
check / a step-A element). `[gpu-mesh-part] step B ... | step C runs N (B n) elements M`.

The vertex stage evaluates the vertex's tracks once (`pkTracks` in meshPart: the colour, the sprite's angle) and every
FMAC of `pkEval` (the age's msub, then the track's maddcM steps lane by lane, the DEST-wide exact rule after each 4th lane)
goes through **one** `svFmac` in a loop with a run-time count, the operands read from the constants on use (`pkOp`):
inlined per call / step / lane, NVIDIA GL compiled for minutes and failed ("too many instructions") on the VCHK=3
transform-feedback variant. deko3d family 16: 60 KB / 35 GPRs before, **88 KB / 60 GPRs** with step C (78 with the operands
held in registers); the GPRs are the stage's whatever the flag, so the code is only worth keeping if the console measures
it at least equal.

Bugs found by the checks: (1) the rows / words read with `ilw` (ILW = the low 16 bits): CHECK passed but VSTATE differed in
every run (fixed: full-word reads). (2) element words in record word 7 (the tag): the GPU path takes the tag from the
index, so CHECK / VSTATE / VCHK=4 passed, but the CPU paths index the constants with w7: tee runs and VCHK=3 segfaulted
(PARTC off: no crash), and AFAIL batches on the console would have read wild constants. Without w7 the sprite's angle
track (3 words: birth + two random w lanes) no longer fits: B is now only strip1's rim colour.

PC checks of the final layout (ext 75f51ef, `GOW_GPU_MESH_PARTC=1`, port/partgpu/gapseq_e.out): s1 CHECK 5.72 M elements 0
bad, particle VSTATE 0 diffs (8.5 k runs), KEYCHK 0, step C on 130 k of 132 k step-B runs; s2 VCHK=3 (the GL stage by
transform feedback vs the model) 6.4 M vertices 0 bad, SETCHK 0; s5 VCHK=4 37.3 M vertices 0 bad; fight tees 0 / 121
(s6) and RAWCPU 0 / 121 (s3); menu tee 0 / 5; level tees (port/partgpu/runs/lt_*, fullcheck start cards) BOG80 0 / 64,
RHOD50 0 / 68, PEGA50 0 / 70.

**Console** (handheld, max EMC / GPU, one package update_pgc1 = ext 75f51ef, gssum fight fps; port/partgpu/c1, c2,
montage port/partgpu/c1_montage.jpg looked at: correct, particles drawn):
| run | step C on (1b) | step C off, same package (1x) | default update_comb3 (Pb) |
|---|---|---|---|
| fps | 43.2 / 45.2 / 48.9 (45.8) | 49.8 / 49.7 (49.8) | 52.4 / 52.5 / 43.7 / 47.0 (48.9) |
| worker ms/f | 21.5 / 19.9 / 18.7 | 18.5 / 18.6 | 17.5 / 17.5 / 21.2 / 19.1 |
| GSThread ms/f | 16.7 / 20.3 / 18.1 | 16.2 / 16.2 | 15.5 / 14.5 / 16.1 / 17.4 |
With step C on, every round is below the default's median and both the worker and the GS thread get slower: the
per-vertex evaluation (each strip1 vertex repeats its element's tracks: up to 9 sv FMACs + the age per vertex instead of
once per element on the worker) and the worker's own step-C bookkeeping (key plan per run, model evaluations for the
replays and the register-state colour) cost more than the skipped tracks saved. Dormant (flag off) the bigger stage is
not measurable. **Not the default**: kDefaultPartC stays a branch-only setting; branch gow2-partgpu is kept for reference.
A worthwhile version would need the whole key part (copy / random / age / all tracks) on the GPU once per element (a compute
pre-pass writing the records) and a conservative worker cull; see the cull constraint above.

## 32. Particle key lists decoded once per run, EEXP skipped without a 0x07d8 track (agent gow2-pgo, 2026-12-22, console)
The two CPU-only ideas from the census of section 31, ext branch **gow2-ppart** (worktree `ext/PS2Recomp-ppart`, off gow2-pgo
= gow2-comb4 e0079f4 + the PGO plumbing; 6d26a62, e7a1291), both in `ps2_vu1_pkt_part.inl`, **both off by default**:
- `GOW_VU1PKT_PARTKEYS=1`: the per-element key lists (copy 23 / 24, random 25 / 26, after-track 27 / 28) and the track list
  (29 pcs / 30 data offsets) are decoded once per run (`TRun::km`, `decodeList` / `decodeTracks`: the same itof / ftoi / rotate
  steps on the 16-bit key fields as the live loops, nothing stored) into key sequences; the element loop then only loads,
  stores and calls the snippets (`keyCopyM` / `keyRandomM` / `tracksM`). Exact by construction: the decoded sequence is a
  pure function of the list qword, and every use compares the qword read at that moment with the one decoded (a key write
  into a list re-decodes it; a list longer than 24 keys takes the live loop).
- `GOW_VU1PKT_PARTEEXP=1`: the element's `EEXP` (the age's P) is skipped when the run's track list, read at that moment
  (same compare), has no 0x07d8 snippet: P is read only by 0x07d8 (the facing routine's `ERLENG` writes its own P before
  reading it), and nothing carries P out of the run.
- Counters with either flag on: `[vu1pkt-part-memo] keys .. eexp .. elems .. decodes .. eexp-skipped ..` every 2^20 elements.

**Console check** (package update_ppart2 = e7a1291, main md5 e95e7573f7beee08dd958adef25bbac8, non-PGO; session k1, handheld,
max EMC / GPU, `port/pgo/con2.sh`, ACCEPT ok all three, default restored and read back c009ed51, SD = logs / users / lang):
`GOW_VU1PKT_KCHECK=1` runs every particle run also on the register-file oracle and compares memory / packets / Carry.
1b (KCHECK + both flags): **0 `part differs`** over 2.1 M elements (eexp skipped on 90 %: 1.89 M; decodes 0.17 per element,
i.e. once per run and list); 1x (KCHECK alone): 0 as well. Both runs print the same 6 + 6 `skin (named)` / `lit (named)`
differences (not particle runs: the base's typed skin / lit kernels against their oracle on the console) and KCHECK's
pictures are wrong in both (the oracle's result is kept: camera inside geometry), so this checks the particle runs the
check scenes reached, not the pictures. 1y (both flags, no KCHECK): fight 47.5 fps, worker 19.4 ms/f, 11.5 M elements,
eexp skipped 10.5 M (91 %), pictures correct (montage `port/pgo/k1_montage.jpg`: 1y left, 1x right).
Expected gain ~0.05-0.1 ms/f of worker time (section 31's phase split: list decode and the age part of the key part):
below the console's run-to-run noise, so no paired fps rounds. **PC exactness pending** (PC runs paused): CHECK / particle
VSTATE / KEYCHK, fight tees 0 / 121 with and without RAWCPU with both flags on.
