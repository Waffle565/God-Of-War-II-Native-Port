> Retired study (moved here unchanged by gow2-tidy, 2026-11-21): measured slower and superseded by [../gpu-mesh.md](../gpu-mesh.md) / [../native-render.md](../native-render.md); relative links below point into docs/.

# Vertex work on the GPU (design, agent gow2-gpu1, 2026-11-13)

User order 2026-11-13: move the graphics vertex work from the CPU to the GPU and optimize it there. Target: fights
>= 50 fps handheld (20 ms per frame), then lower clocks (CPU first). Earlier work this builds on: [gpu-vu1.md](gpu-vu1.md)
(Steps 1-4: feasibility, the no-GPU cost ceiling, lighting by reference, 39f38df4 positions on the GPU: exact, kept on
ext branch gow2-gpu4) and GoW1's `docs/vu1-gpu.md` (GPU path measured and dropped there: the vertex math was 6.7 % of
its VU1 thread, and the GPU became the limit at default clocks).

## 1. Where the frame goes (console, fight, default clocks, [profile.md](profile.md))
| thread | ms / frame | of which per-vertex math a GPU can take | the rest |
|---|---|---|---|
| GSWorker (core 2, critical) | 26.1 | family kernels, their stores included: Skin 2.18, d3::verticesColDiv 1.70, Lit 1.35, d3::vertices 0.84, windTag 0.83, Ad23T 0.63, Skin28 0.46, verticesUnlitAb 0.26 = **8.3** (32 %); position-dependent: cull strip 1.72, tclip::strip 0.47 (clip codes: GPU clipping, not bit-exact); particles tpart::run 1.30 | set-up per tag (tset::tagT 1.52, pathA 0.88, pro 0.57, OnA setup 0.31 = 3.3), VIF unpack (unpackFastT 1.9, processVIF1Data 1.1, memmove 1.3 = 4.3), per-run code, waits 1.5 |
| GameThread (core 1) | 21.1 | none (EE game code, IOP) | |
| GSThread (core 0) | 19.5 | per-vertex translation: addVertexC 2.3, part of submitKicks 3.5 and memmove 2.3 | draws, CLUT / texture records, present |
| GSStage (core 3) | ~14.6 work | per-vertex GIF register parse of the same vertices | state, batching |
| GPU at 307 MHz | ~15 (estimated; 13.6 measured in gameplay) | | fragment-bound draws, shuffles |

Measured ceiling (gpu-vu1.md Step 1, `GOW_VSKIP`, older build at 30.5 ms worker): skipping every family loop's
arithmetic and stores saved **8.8 ms** per frame of the worker. The kernel sum in today's profile (8.3 ms) matches.
So in GoW II, unlike GoW1 (6.7 %), about a third of the critical thread is per-vertex math: moving it pays only if the
per-call cost that replaces it is small. Step 4 (39f38df4 on the GPU, old register-file kernel) kept only 0.6 of the
1.44 ms ceiling, because each call still ran one store-less pass, one whole pass and wrote a 352-byte block, and the
per-vertex marker / undo stores.

## 2. Design
**CPU keeps** (unchanged, native typed code): VIF decode, the run's control flow and carried state ([vu1.md](vu1.md)
sections 17-18: Carry layout, named values), the per-tag set-up (`tset`: matrices, lights, sphere tests), GIF tags,
PRIM / A+D state, ADC from the input w words, XGKICK, the GS packet semantics in the frontend.
**GPU takes** per vertex: transform (one or two blended matrices), lighting (normal matrix, light matrix, colours,
ambient, min clamp), ST * Q, the perspective divide, ftoi4 / Z conversion to the backend's vertex, in the backend's
vertex stage. Later: the colDiv / unlit / wind families, then clipping (GPU clip-space instead of kCullClip / the VU
clipper: not bit-exact, needs the screenshot check), particles.

**Data flow, no CPU round trip** (the gpu4 transport, on today's typed path):
1. The typed tag (`tv::tagT<K>`, `ps2_vu1_pkt_vtx.inl`) computes the prime pass, the **last** vertex and the loop's
   exit registers (A of the qwords past the last vertex, B of the last: the code after the loop sees the CPU path's
   registers). Vertices 0 .. n-2 are not computed: their raw input qwords (ST, normal, RGBA, XYZ + weight / ADC word)
   are already in the output slots (the output is in place), so the kicked packet carries them as they are. One 32-bit
   marker per vertex goes into the NOP qword's unused w lane (ring index of the call's constant block), undone at the
   run's end (`gpuv::restore`; a marker left in VU memory would mark a later CPU vertex in the same slot).
2. The constant block is the kernel's `Setup` struct (the named set-up values), 20 qwords, written into the
   `gs_vu1ref` ring only when it differs from the last one; the GS thread mirrors new ring records into a GPU buffer.
3. GS frontend: a NOP with the marker makes the next RGBAQ / XYZ2 a GPU vertex (`GSVertex::ref = 2`): the raw lanes are
   packed into the vertex as received; ADC / kick as for any vertex.
4. Backend: `addPosVertex` stores the raw lanes in HwVertex (no CPU position); draws with such vertices take the
   scissor as their extent and skip the CPU checks that read positions (z inversion, flat soft blend). The vertex
   stage (`kVsRefSource`, aRef <= -2) runs the family's arithmetic and the backend's own XY / Z conversion.
5. Step 2 for the GS threads (after the worker steps): one marker per call instead of per vertex and a bulk copy of the
   raw block in the frontend / backend (no per-vertex GIF parse or addVertexC), which takes the GSThread / GSStage
   share of the same vertices.

**Float semantics**: the shader reproduces the VU results exactly (`gs_vu1pos_model.h`, same algorithm as the GLSL):
round-to-nearest ops stepped toward zero by their fma / TwoSum error (= VU round toward zero), ITOF rounded toward zero
beyond 2^24, 1 / w toward zero from fma residuals, ftoi4 truncating and saturating. The inputs are the CPU's
normalised Setup values (no denormals / Inf / NaN: `x::N`, the ADDA-with-0 rows), the raw integers are exact in
float. A vertex whose raw lanes do not fit the packing (normal lane outside int16, RGBA lane above 255) stays a CPU
vertex. Clipping (later) is the one place exactness is given up (GPU clip-space vs the VU clipper's polygons).

**Correctness checks**
- `GOW_GPU_VU1_CHECK=1` (console / PC): every GPU vertex also runs on the CPU, its outputs go into a check record, the
  vertex stage compares XYZ ints, STQ bits and colour bytes and paints mismatches magenta; `[gpuvu1-check] mismatching
  N of M`. Tolerance: **0** (bit-exact) for the transform / light families; clipping: screenshot comparison only.
- The backend's CPU model of the same stage on the HwVertex lanes (`[gpuvu1-cpu]`).
- Screenshots of fixed scenes (title, Rhodes deck, combat tutorial fight) `GOW_GPU_VTX=0` vs `1`.

**Exclusions**: runs with an undo log (strip clip test / clip path: a later pass reads the loop's outputs or can
decline the run), KCHECK runs, calls with fewer than 3 vertices, vertex layouts other than 4 qwords.

## 2b. Interface between the VU1 side (gow2-gpu1) and the GS side (bulk path: gow2-gpu2)
The VU1 side only writes into the kicked GIF packet and the `gs_vu1ref` ring; everything after XGKICK is the GS side's.
- **Packet**: a GPU vertex is an ordinary PACKED vertex of the family's GIF tag, regs `ST, NOP, RGBAQ, XYZ2` (4 qwords,
  V == 4), holding the **raw input** instead of the outputs: ST = the raw ST qword (as the VIF unpack left it), NOP =
  the raw normal (x / y / z int16 in 32-bit lanes; w = the marker), RGBAQ = the raw RGBA lanes (0..255 each), XYZ2 =
  the raw X / Y / Z integers with the weight / ADC word in w (ADC bit 15 as for a CPU vertex). CPU vertices (the last
  of every call, any vertex that does not fit the packing) appear between them unmarked, as today.
- **Marker** (NOP.w, 32 bits): bits 31..20 = `0x7FB` (`gs_vu1ref::kPosMagic`; a NaN pattern, never a raw normal w),
  bit 19 = check record (`kPosCheckBit`, only with `GOW_GPU_VU1_CHECK=1`), bits 18..0 = ring index (`kMask`) of the
  call's constant block (or of the vertex's 2-record check record). **Every** GPU vertex carries it; one call = a run
  of consecutive marked vertices with the same index under one GIF tag. The bulk path keys on that run (no VU-side
  per-call marker is needed; the per-vertex store costs ~1 ns).
- **Constant block** (ring record at the index, 32-byte records): header qword {family, 0, 0, 0} (family 4 = Skin),
  then `gs_vu1pos::kConsts` = 20 qwords in the order of `gs_vu1pos_model.h` (n11 n16 n17 n18 n24 n25 n26 n27 n28 n29 a31
  n12 n13 n14 a15 n20 n21 n22 a23 f9.z). Written once per distinct Setup, reused while equal and younger than half the
  ring (`gpuv::block`); the GS thread uploads ring records it has not mirrored yet. New families add their own family
  number and block layout (documented here and in the model header) without changing the marker.
- **Per call the backend gets**: the block index (family + constants), the vertex range with raw lanes, the GS state of
  the tag (PRIM, TEX0, ...) as for any batch. **The backend owns** extents (`usedW / usedH`: the scissor for draws
  with GPU vertices), z-inversion / shadow-volume / flat-soft-blend decisions (skipped for these draws today) and the
  vertex stage (`kVsRefSource`, `HwVertex.ref <= -2`). The VU1 side guarantees: markers never stay in VU memory after
  the run (`gpuv::restore`), and no GPU vertex in runs whose later passes read or undo the loop's outputs.
- **Clipping (later step)**: not bit-exact; accepted only with the pixel comparison method: fixed scenes (title, Rhodes
  deck, combat tutorial fight frame from the same save) `GOW_GPU_VTX=0` vs `1`, per-pixel difference image, edges only
  (differences confined to the 1-pixel borders of clipped triangles), counted and shown.

## 3. Budget and expected gain
- Worker: per call (~16 vertices) the GPU form costs the prime pass + 1 vertex + 1 stage A (FastOps) + 15 marker / undo
  stores, ~2.5 of ~17 vertex computations; expected ~75 % of each family's kernel time saved. Skin first: ~1.5 of 2.18
  ms; Skin + Lit + Skin28 + colDiv + vertices + Ad23 + wind (all transform families): **~5.5-6.5 ms** of 8.3, worker
  26.1 -> ~20 ms. Clipping on the GPU (cull strip + tclip, 2.2 ms) is what closes the rest to 50 fps.
- GSThread: per-vertex `addVertexC` for GPU vertices becomes a lane copy; with the bulk form (design item 5) ~1.5-2.5
  ms of the 19.5 (it must reach < 19 for 50 fps anyway).
- GPU: ~100 k vertices per frame, ~300 k strip invocations x ~200-600 ops with the exact rounding emulation:
  ~0.6-2 ms per frame at 307 MHz on top of ~15 ms: ~17 ms, under the 20 ms of 50 fps. **The GPU clock cannot then go
  below 307 MHz in fights**; the clock plan lowers the CPU first, which this helps (less CPU work per frame).
- Does vertex math alone pay? Only together with item 5 and clipping: transform families alone bring the worker to
  ~20 ms, which still leaves GSThread (19.5) and GameThread (21.1) at the line. 50 fps needs the worker step plus the
  GS-side bulk path (GSThread) plus GameThread work (profile.md rows 4-8), not the worker alone.

## 4. Steps (each behind `GOW_GPU_VTX`, 0 = CPU path; console A/B in one run with `GOW_GPU_VTX_AB=1`)
| step | what | state |
|---|---|---|
| 1 | Skin (39f38df4, `tv::Skin`) on the typed tag; gpu4's frontend / backend / vertex stage ported (ext gow2-gpu 6729ada; 1b: 4c6cb5d / 73b02f6) | exact (PC and console check); console A/B **-6 fps** (worker +5 ms, GPU +2.3 ms): stopped, section 7 |
| 2 | Lit (`tv::Lit`; keep CPU XYZ for the particle-read slots, gpu-vu1.md Step 2), Skin28, Ad23 | |
| 3 | d3 colDiv / vertices / unlitAb, wind (ADC by winding in the shader) | |
| 4 | GS side: one marker per call, bulk raw copy (frontend + backend) | |
| 5 | clipping on the GPU (cull strip, tclip): clip-space positions, screenshot checks | |

Env: `GOW_GPU_VTX=1` all implemented families (or a gs_vu1ref mask), `GOW_GPU_VTX_AB=1` alternates per 5 s window,
`GOW_GPU_VU1_CHECK=1` the check mode. Log: `[gpu-vtx] mask .. on .. calls .. gpu verts .. cpu verts .. blocks ..`
every 5 s, `[gpuvu1-gs]` / `[gpuvu1-check]` from the GS side.

## 5. Step 1 results (ext gow2-gpu 6729ada, PC x86 harness; console pending)
- **Exactness** (`tools/vu1/pkt/pktcheck.cpp` with `GOW_GPU_VTX=1`: every marked vertex of the typed path's packets run
  through `gs_vu1pos::skin` and compared with the family oracle's packet at the same offsets): vif_f1 **0 of 16 377**,
  vif_g2 **0 of 50 594** GPU vertices differ (XYZ ints, STQ bits, colour bytes, XYZ w); vif_g1 has no Skin tags. With
  `PKT_SYNC_ALL=1` (state synced after every run) 0 packets differ.
- **Deferred outputs (new, needed)**: without them ~120 / ~365 later packets differed. The second MSCAL over the same
  buffer (kind 5, pc 0x18, same TOP) reads the first run's in-place outputs (STQ, RGBA, XYZ), and so does the
  particle program. So every GPU vertex is remembered (raw qwords + block, `gpuv::Def`, per output lane) until UNPACKs
  rewrite its output lanes (`gpuv::unpacked`, hooked into `unpackInto`; V3 keeps w, masks keep protected lanes), or it
  is computed on the CPU (`materializeOne`) before a run that can read it (runKind / runFamily start: the run's TOP
  buffer, 341 qwords; every buffer for the particle program). Result: 0 differing qwords in any x / y / z lane; 69
  (f1) / 410 (g2) qwords differ only in the w lane of a NOP (normal) qword (a V3 normal unpack over an older RGBA output
  keeps its alpha on the PS2; the GS ignores NOP data and the marker test cannot match it). Root cause of the
  missed w lanes not found yet.
- **Coverage** (vif_f1 / vif_g2, Skin tag vertices): taken 17 451 / 53 756 (85 % / 91 %), short calls (n < 3)
  1 947 / 3 961, layout V != 4 1 044 / 1 080, run excluded (undo log) 0. Of the taken, 1 per call stays CPU (the
  last), and **37 % are materialized later on the CPU** (6 132 / 18 478: the pc 0x18 second pass).
- **Estimate for the console** (vif_f1 ~ 2.9 fight frames): ~7 k Skin vertices per frame (~1.1 ms at KTIME's 1155 ns
  per call), ~5.7 k on the GPU, ~2.1 k of them materialized: the worker saves roughly **0.4-0.6 ms per frame**, the
  same as gpu4 (0.6). Below the 1 ms rule unless the second pass stops reading CPU outputs: next step for Skin is to
  make the pc 0x18 run's vertices GPU vertices as well (its re-kick of the deferred block marked again instead of
  materialized), which would take the 37 % back.
- Tools: `port/gpu1/sync.sh` (harness pkxgpu, own copy /root/g2pkgpu), `pk.sh` (pktcheck CPU / GPU on f1 g1 g2),
  `pk2.sh <rec> VAR=..` (one run), `pk3.sh <rec> <run>` (a run's differing qwords), `pk4.sh <rec>` (w-only vs xyz
  differences).

## 6. Step 1b: materialization cut (agent gow2-gpu2, ext gow2-gpu 4c6cb5d, rebased on gow2-switch cf19781)
- **Why 37 % were materialized**: `gpuv::beforeRun` scanned `[TOP, TOP + 341)`, but a run's input slot is TOP + 0 /
  341 / 683 by entry 0x00 / 0x18 / 0x30 (`runUnlit`'s base). TOP stays the same over a group of three runs, so the pc
  0x18 run materialized the 0x00 run's vertices, which it never reads (it works on the next slot). There is no "second
  pass over the same buffer": with the window on the run's own slot the readers are the runs that come back to the
  same slot three runs later.
- **What those readers read**: 86 % of the vertices still live then have only RGBA.w live (`Def::live == 0x080`): the
  later batch's layout puts a V3 qword (a normal, V3-8) over the old RGBA qword, and V3 keeps the w lane. That lane is
  then the NOP qword's w in the later packet (the GS ignores it), but it is computed exactly anyway:
  `Skin::alphaW` (the ops of `Skin::b` the w lane depends on: normal -> light, max with lightMax, + colour2.w,
  ambient + f8 * f7, min / max; no position / ST / divide), FastOps with the exact redo.
- **Result (pktcheck, x86)**: GPU vertices mismatching 0 (f1 16 377, g2 50 594); packets: 0 differing x / y / z lanes,
  w-only (NOP qwords) 3 (f1) / 28 (g2), down from 69 / 410. Materialized: f1 4 746 of 16 377 (29 %; 3 963 RGBA.w only,
  **full 783 = 4.8 %**), g2 12 950 of 50 594 (26 %; 11 140 RGBA.w only, **full 1 810 = 3.6 %**). The CPU path (VTX=0)
  stays at 0 differing packets.
- **Expected worker gain** (Skin 2.18 ms of the fight profile, ~81 % of its vertices on the GPU): full materialize
  ~4 % + RGBA.w-only ~22 % at ~0.4 of a vertex = ~13 % of a vertex each, vs 37 % before; plus defer / mark / undo
  bookkeeping: **~1.0-1.4 ms** per frame expected (was 0.4-0.6). Console A/B: section 7.
- Code: `ps2_vu1_pkt_vtx.inl` (`gpuv::beforeRun(d, top, pc, all)`, `Skin::alphaW`, `g_matA`), the Skin GPU code on
  nat21's stream views (`sv::Vtx::flat(d, b, V, Skin::kLayout)`). Log: `[gpu-vtx] ... materialized N (alpha M)`.
  Tools: `port/gpu2/` (dbg.sh / t.sh / w.sh harness probes, build_sw.sh, bench.sh console A/B).

## 7. Console A/B of step 1b (agent gow2-gpu2, update_gpu2a = ext gow2-gpu 4c6cb5d): the approach does not pay
Handheld, default clocks (CPU 1785 / EMC 1331 / GPU 307 MHz), `port/gpu2/bench.sh` (prof.sh scenario, fight t 105-330
s, GOW_PERF_DIAG + GOW_DK_GPU_TIME), runs in the order chk, off, on, off2, on2; every run reached the fight (31-39 fps,
not the ~57 of the pause menu). Logs `port/gpu2/con1/` (not in git), `tools/switch/profsum.py`.

| fight, ms per frame | VTX=0 (off / off2) | VTX=1 (on / on2) | change |
|---|---|---|---|
| fps | 38.8 / 37.4 | 31.2 / 32.9 | **-6.1 fps** |
| GSWorker job (vu + vif) | 24.61 (19.98 + 4.63) / 25.66 (20.95 + 4.70) | 31.03 (25.09 + 5.93) / 29.32 (23.48 + 5.84) | **+5.0** (vu +3.8, vif +1.2) |
| GSThread busy | 18.01 / 18.55 | 19.25 / 18.39 | +0.5 |
| GameThread busy | 19.91 / 20.59 | 20.98 / 20.85 | +0.7 (waits more) |
| GPU busy | 14.55 / 14.75 | 16.90 / 17.03 | **+2.3** |

Check run (`GOW_GPU_VU1_CHECK=1`): `[gpuvu1-check] mismatching 0 of 189 250`, `[gpuvu1-cpu] 0 mismatching of 83 M`:
exact on the console. Per 5 s of fight ~1.8-2.9 M GPU vertices (~12-18 k per frame, more than the 7 k estimated from
vif_f1), 26 % materialized (86 % of them RGBA.w only), as on the PC.

**Why it loses**: the CPU work that replaces Skin's arithmetic costs more than the arithmetic. The deferred-output
bookkeeping of 4c6cb5d visited every unpacked qword (`unpacked`, the vif +1.2 ms) and the run's 341 slot qwords
(`beforeRun`) whenever any deferral was live, which is nearly always (RGBA.w lanes stay live until the slot's next
run), through thread_local accesses. 73b02f6 replaces that by one `Track` (reached once per call) and a bitmap of
tracked qwords (exact, same pktcheck results). Measured on x86 with `tools/vu1/pkt/gpubench.cpp` (`port/gpu2/gb.sh`:
the stream replayed as the game does, feed = parser + UNPACKs, run = typed path), vif_g2, 6000 runs (~3 fight frames):

| x86, ms per 6000 runs (best of 5) | feed | run | total |
|---|---|---|---|
| VTX=0 | 4.14 | 10.19 | 14.32 |
| VTX=1 (73b02f6) | 5.23 | 10.65 | **15.88** |
| of which (GOW_GPU_VTX_TIME=1) | unpack tracking 1.0 | run starts 0.35, GPU tags 0.69 | |

Even with the bitmap the GPU path is slower than the CPU path on x86: Skin's arithmetic is ~12 ns per vertex there,
the GPU tag alone (raw copy for the deferral, 3 tracked qwords, marker + undo, block compare) ~14 ns, plus the
tracking. On the A57 the arithmetic is relatively dearer (the profile's 2.18 ms for Skin), so 73b02f6 may come out
near even there, but not with a margin that pays for +2.3 ms of GPU time (GPU 14.6 -> 16.9 of the 20 ms budget at
50 fps, with only one family moved).

**Status**: stopped here per the coordinator rule (console numbers say it does not pay). Not measured on the console:
73b02f6. What would have to change for a retry: no per-qword tracking at all (e.g. poison the output lanes after the
kick so later UNPACKs clear them for free, and check only the slot's poisoned qwords at the run start), no 64-byte raw
copy per vertex, one marker per call (design item 5) instead of per vertex; and a GPU-side cost below ~1 ms for all
transform families, which the exact rounding emulation in the vertex stage does not reach today (+2.3 ms for Skin).
