# Meshes on the GPU: static vertex buffers + per-frame constants (study, agent gow2-gpu5, 2026-11-15)

Question (user, 2026-11-15): instead of replaying the VU1 microprograms bit-exactly per vertex (the path of
[gpu-vertex.md](history/gpu-vertex.md) / [gpu-vu1.md](history/gpu-vu1.md), measured slower: per-vertex CPU bookkeeping, deferred
outputs that later runs read), recognise the game's meshes, upload their vertex data to GPU buffers once, and per frame
send only matrices / camera / lights; deko3d vertex shaders do the rest. Exactness relaxes to "visually identical"
(screenshot diffs). **Study only**: no runtime code, builds, game runs or console use. Lessons used from GoW1
(`God Of War/docs/vu1-gpu.md`, read only): the backend reads CPU positions per draw, and the vertex math alone was too
small a share there (6.7 %); in GoW II it is ~45-50 % of the critical thread ([profile.md](profile.md) section 12).

**Phase 1 step 1 (section 7, gow2-gpu7): Skin on the GPU, verified on the PC, console pending.** **Phase 0 (section 6, gow2-gpu6): GO for phase 1**: 99.9 % of the vertex-stream bytes come from REF blocks that never
change while loaded; only the particle program (and one kind-3 state word) reads converted runs' data; design
corrections in section 6.

**Verdict: feasible, and the first GPU design whose cost model pays.** The mesh vertex data is static (pre-built VIF
packets in the WAD, sent by DMA REF tags), so the per-vertex CPU work disappears on all three CPU threads that touch
vertices (GSWorker, GSStage, GSThread), not only on the worker. Expected fights (default clocks, handheld): worker
24 -> ~15-17 ms/f, GSStage ~12 -> ~5-7, GSThread ~17-19 -> ~12-13, GPU 15.2 -> ~16 ms/f; the frame then sits at
GameThread's ~17 ms: **~39 -> ~50-55 fps** after phases 1-3 (+-30 %, see 4). Phase 1 (skinned characters) alone:
worker -2.5..3 ms, GSStage / GSThread -2..3 ms each.

## 1. Where the mesh data lives
**Mesh format** (mogaika god_of_war_browser, `pack/wad/mesh/mesh.go`, `gow2.go`, `dmaVif.go`; read 2026-11-15, see
[prior-work.md](prior-work.md)): a WAD MESH resource = parts (`Part.JointId` = parent joint) -> groups (LOD:
`HideDistance`) -> objects (`Type` 0x1D static / 0x0E dynamic or transparent, `MaterialId`, `TextureLayersCount`,
`InstancesCount`, `DmaTagsCountPerPacket`, `JointMappers`). Per object `InstancesCount x TextureLayersCount` DMA tag
lists, each `DmaTagsCountPerPacket` tags long, **only REF tags and a closing RET (qwc 0)**, addresses relative to the
object: the lists are made to be CALLed from the game's per-frame chain. Each REF block is VIF code: UNPACKs into the
targets 0x000 / 0x155 / 0x2AB (= 0 / 341 / 683, exactly the three triple-buffered input slots of [vu1.md](vu1.md)
"Optimization 7"), STCYCL, STROW, MSCAL (ends a batch). Streams per batch, told apart by format: VertexMeta (V4-32 at
the slot base: the batch tag; two joint indices in bytes 12 / 13), Boundaries (V4-32 elsewhere: bounding sphere,
= the "sphere +244" that `tset::pro` tests), XYZW (V4-16: position, w = 15-bit skin weight | bit 15 strip skip = ADC),
UV (V2-16 or V2-32), normal (V3-8), RGBA (V4-8). This is the input layout every family in [gpu-vu1.md](history/gpu-vu1.md)
"What the families compute" decodes (8 / 16-bit streams converted by ITOF in the loop).

**So the vertex qwords are static model data in EE RAM** (the loaded WAD); the EE does not generate them per frame.
What the EE builds per frame (CNT / DIRECT parts of the VIF1 chain, `sendDmaChain` in ext `ps2_memory.cpp`, which
walks refe / cnt / next / ref / call / ret with a 2-deep return stack): the object's header buffer at ITOP (rows
0..15 the header GIF packet = A+D state: TEX0 / ALPHA / TEST ...; 16 + tag.w the per-tag matrices = the bone / model
palette rows, the whole palette for kinds 5 / 6 / 28 / 33; 64..78 run constants: camera / projection / fog / light
rows by kind; 69 flags; 79-85 bookkeeping, vu1.md "Optimization 8" read sets), then the CALL into the mesh's REF list.
The per-batch set-up on the VU1 side (`tset::tagT` / `pathA` / `pro`: ERLENG of the first row, the second matrix,
light rows of both matrices, scaled rows, sphere test) turns those rows into the kernel constants (`Setup`, 20 qwords
for Skin: history/gpu-vertex.md 2b). Bone matrices come from the EE's skeleton code (GoW1: world palette at skeleton + 0x8C,
same engine; GoW II address not looked up), lights / camera from the EE's per-object set-up: all already in the chain.
Not verified on GoW II's own stream yet (phase 0): that every vertex UNPACK of the fight comes from a REF block inside a
loaded WAD (and none from CNT data), that the game CALLs the lists as the format implies, and that the blocks never
change while loaded (EE patching, STROW / STMOD from the per-frame part).

**Stable mesh / draw identity**: the guest address (+ qwc) of the REF block (one batch = the UNPACKs up to its MSCAL),
or of the CALLed tag list (one object instance / texture layer). Addresses are reused when a level streams, so the
key also needs a content check: a 64-bit hash of the block taken on first sighting (the EE copies these bytes today
anyway: `appendGuestBytes`, 1.7 ms/f of memmove), with invalidation on writes into the range (native disc reads into
RAM, `GOW_*` verify mode re-hashing every sighting). The VIF stream the worker parses has no source addresses today:
`sendDmaChain` must pass them (a side table {stream offset -> guest address, qwc} per chain, or a marker the walker
knows).

## 2. Per family
Kinds / entries from history/gpu-vu1.md and vu1.md; ms/f = fight, profile.md section 14 (s1 / c1).
| family (kind, entry) | computes per vertex | as a vertex shader | per-frame inputs | ms/f now |
|---|---|---|---|---|
| Skin (5, 39f38df4) | `M_B p + w (M_A p)` (two joints of the batch, weight from XYZ.w), normal through both, lit with the light matrix + colours, ambient, min 255; divide, ST * Q, ftoi4 | yes: skinning with 2 bones / batch, lighting, projection | the batch's two `Setup` matrices + light rows (tagT) | 1.65-2.09 |
| Skin28 (6, 6df5c750) + unlit11 | as Skin, float XYZ to VU memory, then a project / divide / ftoi pass; colours through 0x2320 (ftoi0) | yes (one shader, both passes) | bone palette rows | 0.79 |
| Lit (4, 93febeec) | one matrix, normal lighting, divide, ST * Q | yes | Setup (model-view-proj, light rows) | 1.35 |
| Ad23T / F46 (Ad23 entry, kind 28 loop0f46) | transform + divide (+ colour) | yes | Setup | 0.60 |
| colDiv / d3 vertices / unlitAb (kind 12, 9ffe612e; d3::vertices; verticesUnlitAb) | transform, divide, RGBA * vf30 + vf31 min 255 | yes | Setup + colour scale / offset | 0.87 + 0.73 + ~0.3 |
| cull strip / clipper (kind 11 kCullClip = clipTagsT, tclip::strip, kinds 3 / 31 polygon clipper) | clip codes against the guard band, ADC 0x8001 for rejected triangles, partly-outside triangles to the VU clipper | **GPU clipping**: clip-space `gl_Position`, the rasteriser clips; rejected = outside the viewport anyway. Not bit-exact at clipped edges | as colDiv | 1.23 + 0.70 |
| "wind" (kinds 8 / 9 / 13 / 14 windTag, outTag) | **winding**, not wind animation: ADC from the screen-space winding of each strip triangle (back-face cull) | yes: the rasteriser's face culling with the strip parity fixed in the static index list | Setup | 1.02 |
| particles (255, tpart::run) | sprites from per-frame particle records (EE-built, dynamic) | later: instanced quads from a per-frame record buffer; not static data | records per frame | 1.20 |
| movie (254), menus / HUD (EE PATH2 / PATH3) | | stay as they are | | |

Static per batch, built once at upload: the decoded streams (XYZ int16 + weight, normal int8, UV, RGBA u8) in one GPU
vertex buffer per mesh, and an **index list from the strip ADC bits** (the skip flag is in the static XYZ.w), odd
triangles flipped for the winding kinds. Indexed triangles run the vertex stage ~once per vertex (post-transform
cache) instead of 3 (n - 2) times (history/gpu-vu1.md's non-indexed plan, and the cause of part of gpu2's +2.3 ms GPU).
Per frame per batch call: one constant record (the family's `Setup`, ~20 qwords; unchanged from history/gpu-vertex.md 2b),
written by the worker straight into a CPU-mapped deko3d memory ring (no copy on GSThread, which cost ~1 MB/f in
history/gpu-vu1.md Step 3), indexed by a call id.

**CPU keeps** (worker): the VIF walk of the per-frame part, the header buffer, the per-run / per-tag set-up (tset,
~2.7 ms/f: exact, it also writes the header bookkeeping words later runs read), the GIF tag and A+D state, the kick
order. **CPU drops**: the UNPACKs of the static streams, the vertex kernels, their in-place output stores, the kick
copy of the vertex payload (~0.6 of memmove's 1.4), and on the GS threads every per-vertex step.

**GS side** ([gs.md](gs.md); `ps2_gs_stage`, `gs_frontend.cpp`, `gs_hw_backend.cpp`, `gs_dk.cpp`): a new native
command in the GS stage queue, in kick order between the GIF packets: {mesh id, batch / index range, call id, the GIF
tag the run would have kicked (PRIM bits: IIP / TME / FGE / ABE / AA1 / FST = 0, context)}. The frontend applies it
with the current GS state (the header packet's A+D state goes through as today, so state / texture / blend order is the
GS's own order) and hands the backend a batch with no CPU vertices. The backend: extent from the batch's bounding
sphere projected on the CPU (Boundaries, one point per batch) or the scissor (as gpu4 did); no z-inversion /
shadow-volume / flat-soft-blend checks for these draws (characters and scenery are none of those; the shadow volume
batch and the full-screen passes stay on the CPU path); consecutive mesh batches with the same GS state stay one draw:
`dkCmdBufDrawIndexed` (deko3d.h: indexCount, instanceCount, firstIndex, vertexOffset, firstInstance) over a per-frame
index stream where each index carries its call slot in the high bits, and a vertex stage that pulls its vertex and
constants from storage buffers (`dkCmdBufBindStorageBuffer` on the vertex stage; `dkCmdBufDrawIndexedIndirect` and
primitive restart also exist). Vertex outputs feed the existing fragment variants unchanged: S/w, T/w, 1/w and colour as
today's varyings (noperspective, so clipped edges interpolate as now), depth with the backend's Z format conversion and
inverted depth folded into the clip-space z.

## 3. Ordering and interaction hazards
- **Draw order**: kept by construction (the mesh command sits where the run's XGKICK was; the GS state is the GS's).
  Merging only of consecutive same-state batches, as the backend does now.
- **Multi-pass geometry**: objects with `TextureLayersCount > 1` draw the same batches once per layer (gs.md: no
  depth-EQUAL passes in the gameplay frame; the layers rely on equal positions under LEQUAL / GEQUAL). All layers of an
  object must take the same path and the shader must be `invariant` / `precise` so both passes get identical depth.
  Route per object (CALL target), never per run.
- **Mixed paths**: a CPU-path draw tested against GPU-path depth (the shadow volume batch, GEQUAL against the
  environment; decals; the fog sheet ZTST GREATER; bloom weights from Z) sees depth that differs by ~1 LSB / 1/16 px.
  Harmless for the volume counting and fog unless surfaces are coplanar with another path's draw; the screenshot diffs
  of each phase must include the shadow and fog areas. Seams between batches of one mesh cannot appear when the mesh is
  routed whole.
- **Clipping**: GPU clip-space clipping replaces the guard-band reject + VU polygon clipper (kinds 3 / 31): equal
  geometry up to the clipped edges; the "giant polygons" class of bugs (ps2-web-recomp's notes) cannot occur on this
  path. Near-plane (w <= 0) is handled by the rasteriser instead of the clipper.
- **Runs reading earlier runs' outputs**: only the particle program reads kicked vertex data (history/gpu-vu1.md Step 2: one
  quad per frame reads four XYZ of a lit run, q567 / q571 / q797 / q801): keep a CPU computation for vertices whose
  output slots fall there (or for that one lit call). The in-place outputs and V3 W lanes that later runs carry
  (history/gpu-vertex.md 6: RGBA.w under a later normal, ending in a NOP qword the GS ignores) no longer need exact
  bookkeeping: only lanes that reach a visible register matter. Phase 0 proves that on the recordings (below).
- **CPU-side consumers of VU output**: none (XGKICK feeds the GS only; the EE never reads VU1 memory in these runs).
- **Set-up stays exact**: the header bookkeeping words (0.x, 69, 79-85) that consecutive runs read are written by the
  set-up, which keeps running, so non-converted runs see the same header state.
- **Per-frame changes of "static" data**: STROW offsets / masks set by the per-frame part, EE writes into a loaded
  mesh (morphs, vertex colour baking), level streaming reusing addresses: the hash key + phase 0's census.

## 4. Cost estimate (fight, default clocks: profile.md section 14, b1 39.5 fps / s1 / c1)
| thread | now ms/f | removed | added | after phases 1-3 |
|---|---|---|---|---|
| GSWorker | 24.3 (b1) / 21.8 (s1) | kernels: Skin 1.9, Skin28 0.8, Lit 1.35, colDiv 0.87, vertices 0.73, Ad23 0.6, unlitAb ~0.3, wind 1.0, clip 1.9 = ~9.5; static UNPACKs ~1.0 of ~1.4; kick copy ~0.4 | constant records ~3.5 k calls x ~60-100 ns = 0.2-0.4; mesh lookup ~0.05 | **~14.5-16.5** |
| GSStage | ~15 work (processGIFPacket 9.6, vertexKick 1.3, memmove 1.4) | per-vertex GIF parse of ~75-85 % of the frame's ~100 k vertices: ~6-8 | one command per batch: ~0.3 | **~6-8** |
| GSThread | 17.2 (b1) / 19.0 (s1) (submitKicks 3.7, addVertexC 2.8, memmove 2.8, draw 2.4) | per-vertex conversion / copies of those vertices: ~5-6.5 | per-frame index stream ~0.2-0.5, call table ~0.1 | **~12-13** |
| GameThread | 16.7-17.0 | (phase 4: skipping the copy of cached REF blocks: ~1-1.5 of the 1.7 memmove) | hash on first sighting only | 17 (phase 4: ~15.5) |
| GPU (307 MHz) | 15.2 (draw 11.1, shuffle 2.9, scale 0.5, present 0.4) | gpu2's exact rounding emulation not needed | ~100 k vertices x ~100-250 plain-float ops, indexed, vertex pulling: **~0.4-1.0** | **~16** |

Phase 1 alone (Skin + Skin28, the characters): worker -2.5..-3.0 ms, GSStage / GSThread -2..-3 each (Skin is
~12-18 k vertices per frame in fights, history/gpu-vertex.md 7), GPU +0.2-0.4.

After phases 1-3 the slowest thread is GameThread (~17 ms, ~30 % of it VBlank pacing wait today) and the GPU (~16 ms):
**~50-55 fps in fights**; 60 fps (16.7 ms) then needs GameThread work (profile.md section 6 rows 4-8, phase 4) and
GPU headroom. **The GPU becomes a co-limiter at 60 fps, not at 50.** GPU-side levers, all fragment-side (draw is ~73 %):
the shadow pass's per-column CT16 shuffles (~2.9 ms with the rest of the shuffles) as a native stencil count; the bloom
chain at native-resolution targets instead of the upscaled ones; the internal render scale in handheld (the panel is
1280x720); early-Z friendly draw order is not available (GS order is fixed); 384 MHz GPU clock in fights as the fallback
(the clock plan lowers the CPU first, and this design lowers CPU work on three cores). Batching: consecutive
same-state batches as one indexed draw; ~200 draws per frame today, the mesh path should not raise it.

## 5. Phased plan
Every phase behind an env switch (proposed `GOW_GPU_MESH=<family mask>`, 0 = today's exact path), A/B per 5 s window in
one run (`GOW_GPU_MESH_AB=1`, as `GOW_GPU_VU1_AB`), `[gpu-mesh]` counters (meshes cached / uploaded KB, batches and
vertices on the path, fallbacks by reason). Verification per phase: (a) PC first, fixed scenes from the same save
(title, Rhodes deck, combat tutorial fight frame; GS dump replay where possible) `GOW_GPU_MESH=0` vs mask, per-pixel
difference image, differences counted and allowed only as sub-pixel edge / 1-LSB colour noise; (b) a check mode that
also runs the CPU kernel for a sample of batches and compares screen XY within 1/16 px, Z within a few LSB, colour within
2/255 (tolerances, not bit-exact); (c) console A/B: GSWorker / GSStage / GSThread / GPU ms per frame (profsum.py,
gpuabsum.py) and fight fps, the stop rule unchanged (each phase must save >= 1 ms on the critical thread).
| phase | what | verification | risk | effort (agent-days) |
|---|---|---|---|---|
| 0 | Census, PC only, tools: (1) `sendDmaChain` tag histogram for fight / gameplay chains: share of vertex UNPACK bytes from REF blocks, CALL / RET use, per-address content hash over frames (does any block change while loaded?); (2) `OUTPOISON` replay on the recordings (par_f1, rec_*): poison every output lane and every static-stream lane of the to-be-converted runs after their kick, count later packets whose visible lanes change (expect only the particle quad) | numbers, stop if REF share < ~70 % or blocks change | low | 1-2 |
| 1 | Skinned characters: Skin + Skin28 (kinds 5 / 6), routed per object; mesh cache (decode the REF blocks' UNPACKs once into a vertex + index buffer), source addresses from `sendDmaChain` to the worker, worker skips UNPACK / kernel / stores and writes the constant record, GS-stage mesh command, frontend / backend batch without CPU vertices, `kVsMesh` vertex stage (plain float), extent from the sphere | screenshots Kratos / soldiers (incl. the shadow pass), check mode, console A/B | the source-address plumbing through the chain copy and the walker; Skin28's 0x2320 colour pass; objects with several texture layers | 6-10 |
| 2 | Lit, Ad23 / F46, colDiv / vertices / unlitAb (scenery, props); the particle-read quad kept on the CPU | screenshots of the environment, fog / shadow areas | coplanar mixes with CPU-path draws (decals, shadow volume GEQUAL) | 4-6 |
| 3 | Cull strip / clipper and winding kinds: GPU clipping, face culling from the static indices | screenshots with geometry crossing the screen edges and the near plane | clipped-edge differences, guard-band rejects that hid something | 3-5 |
| 4 | EE side: skip copying cached REF blocks in `sendDmaChain` (the worker gets the mesh token, not the bytes); particles as instanced quads | GameThread ms/f, fps; particle screenshots | DMA completion semantics (the copy is what lets the EE reuse its buffers; static WAD data is not rewritten, so only the per-frame parts must still be copied) | 3-4 |

**Main risks**: (1) the census contradicts the format (vertex data generated / patched per frame, or STROW-relative
positions from the per-frame part): then only the constant path of history/gpu-vertex.md remains; (2) the GS backend's
CPU-position logic (extents for texture reinterpretation, z inversion) misfiring on a draw class not foreseen: kept
per family / per object with a fallback; (3) depth equality between texture layers and against CPU-path draws;
(4) the worker still runs ~2.7 ms of exact set-up plus the VIF walk, so the worker floor is ~13-15 ms, not 0;
(5) memory: all loaded meshes as decoded vertex buffers (int16 / int8 streams kept compact: about the size of their
REF blocks, a few MB per level; evict with the WAD).

## 6. Phase 0 results (agent gow2-gpu6, 2026-11-15, PC only)
**Verdict: GO for phase 1**, with the design corrections at the end of this section. The stop criterion did not trigger:
99.9 % of the vertex-stream bytes come from REF blocks whose bytes never changed while loaded.

**Tools** (ext worktree `ext/PS2Recomp-gpu6`, branch gow2-gpu6, not merged; scripts in `port/gpu6/`):
- `GOW_MESH_CENSUS=1` (PC instrumentation, `ps2xRuntime/src/lib/gow_mesh_census.h`). `sendDmaChain` tags every byte range
  of a VIF1 chain with its source: the 8 transferred tag bytes, a by-reference block (REF / REFE / REFS), an inline block
  (CNT / NEXT / CALL) or the scratchpad. Each block, keyed by guest address + qwc, is hashed at every sighting:
  "stable" = same bytes as at its last sighting, "first" = new key, "changed" = other bytes at the same key. The GS
  worker (packet walker off in this mode) gives each UNPACK's payload bytes these classes and books them at the next
  MSCAL / MSCNT to that run's nrun kind (`vu1pktGameRun`'s classify; 253 MSCNT, 254 movie, 255 particles). Chain
  streaming and the chain copier are off in this mode. Every 10 s it prints `[mesh-census]` (per kind: bytes by class,
  vertex streams = everything but V4-32, ROW / mask use), `[mesh-blocks]` / `[mesh-tags]` / `[mesh-chg]` (block table,
  tag ids, the most-changed REF blocks) and `[mesh-row]`. `port/gpu6/censum.py <log> [t0 t1]` summarises a log.
- Replay `GOW_VU1N_REPLAY_PAR_OUTPOISON=<kinds|all>` (+ `_OUTPOISON_HDR=all`), next to KICKPOISON in
  `ps2_vu1_native.inl`. It models what the mesh path leaves in VU memory. After each run of a converted kind, every
  qword the VIF wrote for it (its streams) and every qword it stored (its outputs) is poisoned, except header windows
  (itop + 0..85: this run's only, or with `_HDR=all` every itop seen so far). A VIF write or a run of a kind that is not
  converted clears the poison. Each run is replayed with the live poison XORed, and if its packets change the qwords
  that matter are bisected (`[vu1n-opq]`, summary `[vu1n-op]`). Harness: `port/gpu6/harness.sh` (WSL x86, `h_gpu6`),
  `port/gpu6/op.sh <rec prefix> <kinds> <name>`. Recordings: `port/vu1rec/par_f1` (fight), and `par_g1` / `par_g2`
  made from `vif_g1` / `vif_g2.vifr` with `tools/vu1/vifr2rec.py` (in `port/gpu6/rec/`, not in git).
- Runs: `port/gpu6/run.sh <name> <s>`. This runs New Game without Skip Cutscenes: title / menus, the in-engine scenes
  and the intro movie (kind 254 present), the combat tutorial and arena fights from ~165 s (blind pad script), then a
  static screen from ~460 s (no new blocks). Runs used: long1 (610 s) and row1 (330 s, ROW counters). Both were silent,
  in a background window, with `GOW_PC_NOPAD=1`.

**1. Where the VU1 input comes from** (long1, all 610 s; KB = UNPACK payload over the run):
| kind (family) | UNPACK MB | stable % (all bytes) | vertex-stream MB | stable % (vertex streams) | rest |
|---|---|---|---|---|---|
| 2 (3d0d1206 unlit) | 5290 | 99.35 | 4920 | 99.87 | 0.61 % changed (V4-32) |
| 3 (7ab32108 noDiv) | 2122 | 97.47 | 1921 | 99.89 | 2.5 % changed (V4-32) |
| 4 (93febeec Lit) | 4045 | 98.18 | 3749 | 99.92 | 1.8 % changed |
| 5 (39f38df4 Skin) | 1818 | 93.86 | 1502 | 99.91 | **6.1 % changed = the per-frame bone palette blocks (V4-32, sent by REF)** |
| 6 (6df5c750 Skin28) | 2553 | 97.97 | 2228 | 99.97 | 2.0 % changed |
| 7 | 887 | 99.93 | 858 | 99.94 | |
| 11 (kCullClip) | 4280 | 99.08 | 3614 | 99.92 | |
| 12 (colDiv) | 754 | 96.95 | 679 | 99.85 | |
| 28 (F46) | 123 | 98.32 | 105 | 99.88 | |
| 33 / 18 / 15 / 16 / 17 / 29 / 31 / 35 | 980 / 821 / 289 / 129 / 83 / 89 / 54 / 44 | 98.4 / 99.6 / 91.1 / 98.0 / 97.5 / 99.9 / 96.5 / 97.5 | | 99.76-99.98 | 15 / 16: 15 % / 5 % inline but stable |
| 9 / 14 (winding, V4-32 only) | 244 / 762 | 99.8 / 99.9 | 0 | | static V4-32 positions |
| **8 / 13 (winding, V4-32 only)** | 244 / 762 | **2.7 / 0.4** | 0 | | **97-99 % from REF blocks rewritten every frame (EE-built)** |
| 10 (V4-32 only) | 721 | 94.1 | 0.3 | | 5.9 % changed |
| 255 particles | 408 | 60.5 | | | 32.5 % changed (per-frame records), as expected |
| 254 movie | 0.9 | 99.9 inline | | | |
- All kinds but 253-255 together: 27.1 GB of UNPACK payload, **94.5 % stable**. The vertex streams (21.7 GB) are
  **99.91 % stable**. Vertex-stream bytes from a *changed* REF block: **0.00 % in every kind**. Inline (CNT) vertex
  bytes: 0.02-0.10 % per kind ("inC", per-frame, small). First sightings: 0.00-0.04 % (streaming).
- **Blocks while loaded**: 51 434 REF blocks (34.1 MB) were seen. 30 551 of them (15.9 MB) changed at least once,
  21 134 three times or more, and those are the per-frame V4-32 buffers (palettes, records). No block that carried
  vertex streams changed between two sightings in 610 s.
- **Tags** (610 s): REF 28.7 M (39 GB), of which 11.6 M (40 %) inside a CALLed list; CNT 3.5 M (0.29 GB);
  CALL 3.9 M; RET 0.35 M. So **60 % of the REF tags are in the per-frame chain itself**, not in a CALLed mesh tag list.
- **ROW / mask** (row1): UNPACKs that read a ROW set by a per-frame (non-REF) STROW are 5.2 % of kind 3's bytes, 0.9 %
  of kind 12's, 0.66 % of kind 18's, 0.63 % of kind 2's and 0.33 % of kind 11's; 0.01-0.08 % for kinds 4 / 5 / 6. The
  per-frame ROW values really vary (39 k distinct in 320 s). Masked UNPACKs (mask lanes from ROW / COL, or MODE != 0)
  are 10 % of kinds 2 / 3 and 30 % of kind 17. Most of them use static rows.

**2. Who reads the converted runs' data** (OUTPOISON, 6000 consecutive runs per recording, every kind but 254 / 255
converted = 5958 / 5900 / 5940 runs, `_HDR=all`):
| recording | runs whose packets change | readers |
|---|---|---|
| par_f1 (fight) | 3 | particle program only: q565 / 567 / 569 / 571 and q795 / 797 / 799 / 801 (inputs and outputs of the lit run, kind 4, that last used those slots), the frame's first particle run |
| par_g1 (gameplay) | 20 | 12 particle runs (the same 8 qwords, last written by kind 3, 4 or 6), and 8 kind-3 runs (7ab32108): **q930, one word that each pc 0x00 / pc 0x18 run stores and the next run of that kind reads**, once per frame (a state word, not vertex data) |
| par_g2 (gameplay) | 4 | particle program only (kind 4's quad) |
- Phase 1 alone (kinds 5, 6 converted): f1 0, g2 0, g1 4 (the particle quad, last written by Skin28).
- With only the run's own header window kept (`_HDR=own`), f1 gives 21 more runs. They all read q587, row 0 of the
  header buffer at itop 587, which the VIF wrote before an earlier batch that had another itop. So header buffers must
  stay UNPACKed on the CPU whatever block they come from.
- Nothing else reads converted outputs or streams: the in-place outputs, the V3 W lanes and the leftover slot data are
  dead for every other run.

**3. Mesh identification**: the key {guest address, qwc} of a REF block plus its content hash is stable for the
whole level. No vertex-carrying block changed its bytes at the same key in 610 s, including the gameplay and fights
with streaming (0.3-9 MB of new REF blocks per 10 s while playing, all new keys). A full level change with eviction
(death / restart, area load reusing addresses) did not happen in these runs, so it is not covered. The content hash at
first sighting plus a re-check is still needed there.

**Design corrections for phase 1 onwards**
1. **Identity per REF block, routing per run kind, not per CALL target.** 60 % of the REF tags sit in the per-frame
   chain, not in a CALLed list, so "the object = the CALLed tag list" does not hold for most draws. The mesh cache is
   keyed by {REF guest address, qwc, hash}. A batch is the REF blocks between two MSCALs, and the decision is per run
   (kind + its batch's blocks all cached). The texture-layer rule (all layers on one path) becomes: a kind is on the GPU
   path whole, with no per-batch mixing within a kind except for the fallbacks below.
2. **Only UNPACKs into the input slots are skipped.** UNPACKs into any header window (itop + 0..85 of every itop in
   use) always run on the CPU, whatever their source. The V4-32 REF blocks that change per frame (Skin's bone palette:
   6 % of its bytes; similar for the other kinds) are per-frame constants for the set-up, which stays exact on the CPU.
3. **Per-frame ROW**: an UNPACK that reads ROW (MODE != 0 or a mask lane = ROW) after a STROW from the per-frame part
   makes the decoded stream depend on that frame. Either pass ROW as a per-call constant and apply mask / mode in the
   vertex shader, or send those batches down the CPU path (fallback reason `row`). That is 0.01-0.08 % of Skin / Skin28 /
   Lit bytes (negligible for phase 1) but 5 % of kind 3's.
4. **The particle quad**: before a particle run, the 8 qwords q565..571 / q795..801 must hold what the CPU path would
   have left there. The run that left them can be a lit, a Skin28 or a kind-3 run, not only 93febeec. So the mesh
   path computes (materialises) those slots on the CPU for the last GPU-path run that covered them, or only for the run
   before each particle run.
5. **Kind 3's q930** (phase 2): one stored word is read by the next run of the same kind. Its store must stay on the
   CPU (check whether it belongs to the set-up).
6. **Winding kinds 8 / 13 are not static**: their V4-32 input comes from REF blocks the EE rewrites every frame
   (~25 / ~80 KB per gameplay frame, estimated from 244 / 762 MB over ~300 s at ~30 fps). In phase 3 they need a per-frame vertex upload, or they stay on the CPU. Kinds 9 / 14 use
   static V4-32 data.
7. **Change detection**: no vertex block changed while loaded, so invalidation is rare. Hash once at first sighting.
   On later sightings do a cheap check (e.g. hash of the first / last qwords plus a sample; a full re-hash every N
   frames in a verify mode), plus invalidation on native disc reads into the range. Phase 4's "skip the copy of cached
   REF blocks" depends on this check.

## 7. Phase 1, step 1: Skin (kind 5) on the GPU (agent gow2-gpu7, 2026-11-15, PC verified, console not run yet)
Ext worktree `ext/PS2Recomp-gpu7`, branch **gow2-gpu7** (gow2-switch 71ed310 + gpu6's census / OUTPOISON / NOPAD
commits + merge of gow2-iopn38-sw 0e6ea82 = the sources of CURRENT_DEFAULT update_iopn38a). Not merged. Switch
`GOW_GPU_MESH=<mask>` (bit 0 Skin; Skin28 not done), unset = today's exact path.

**How it works** (code: `runtime/gs/gs_mesh.h`, `vu/ps2_vu1_pkt_mesh.inl`, `gs_frontend.cpp` `GS::meshDraw`,
`gs_hw_backend.cpp` `submitMesh` / `kVsMeshSource`):
- Worker (`runUnlit<5>`, path A on named values, no clip path / strip clip test / continuation): per tag, in place of
  `tv::tagT<Skin>`: the tag's 20 set-up rows (the kernel's `Setup`, in the order of `gs_vu1pos_model.h`) and its
  vertices' input lanes as compact 32-byte vertices (x y z int16, the w word = weight + ADC, S T int32, normal int16,
  RGBA u8, the vertex's tag); the exact kernel only on the **last vertex** (`tagT` with n = 1: the loop's exit
  registers and that vertex's outputs, so the code after the loop and the next tag see the CPU path's state); the
  model's outputs into the particle program's 8 qwords (q565..571 / q795..801) where the tag's other vertices cover
  them (correction 4). A tag that does not fit (more than 32 tags in the batch, odd layouts) leaves its run on the CPU
  path; a run with some converted tags gets the model's outputs written for them (`fillOutputs`) and kicks normally.
- At the kick (`mesh::finish`): the vertices in packet order (0x13f8's interleaved tags by VU address); a 64-bit hash
  of them is the cache key (**content key, not the REF address**: no `sendDmaChain` plumbing, address reuse cannot
  alias; the cost is hashing 32 B per vertex); on a miss the pool (2 x 256 K vertices, a half is cleared when full)
  and the index pool (strip triangles from the ADC bits, corners `tag << 19 | vertex`) get the batch. The batch's GIF
  packet is replaced by PRE / PRIM / EOP of its tag + one A+D write to 0x7E (no GS register) whose data names a
  `gsmesh::Cmd` in an 8 MB ring (counts, pool / index offsets, per-tag constants).
- GS: `GS::meshDraw` -> `SubmitMesh(state, serial, cmd)` (threaded backend: `Op::Mesh`, the command stays in the ring).
  The hardware backend draws from storage buffer 3 (the pool + 8192 per-tag slots of 22 qwords: the constants + this
  draw's XYOFFSET / half pixel / zmax / Z mask / Z inversion) with `kVsMeshSource` (vertex pulling, `gl_VertexID =
  slot << 19 | pool vertex`, the Skin arithmetic in plain float, then `addVertexC`'s conversion), the same fragment
  variants (key bit 30), an attribute-less VAO and the per-frame index stream; consecutive mesh batches of one state
  are one draw. Extent = the scissor; no CPU z-inversion / wrap / vertex-alpha plans for these draws. Everything else
  (16-bit targets, Z in colour memory, COLCLAMP 0, FST / FGE, GOW_GS_HW_FAILSPLIT, `GOW_GPU_MESH_CPU=1`, other
  backends) expands the command on the CPU with the same model (`GSRasterBackend::ExpandMesh`) into normal kicks.
- deko3d: `gs_dk.cpp` binds SSBO 3 to the vertex stage; `tools/switch/dk_shaders.py` compiles `kVsMeshSource`; table
  regenerated (92 shaders, 79 draw variants; one new vertex shader, hash 0xe70d336566402167).

**Tools**: `GOW_GPU_MESH_CHECK=1` (worker: every converted tag also through the exact kernel on a copy; model vs exact
per vertex, tolerance 1/16 px, Z 1/64, colour 2, STQ 2^-12), `[gpu-mesh]` every 10 s (runs, vertices, cache hit / miss,
pool use, fallback reasons `why` 1..11), `GOW_GPU_MESH_AB=<n>` (on / off every n GS presents in one run),
`GOW_GS_HW_SHOTS=<p,...>` / `GOW_GS_HW_SHOTAT=<s>:<count>:<step>` (displayed buffer to `gs_shot_<p>_mesh<0|1>.ppm`).
Scripts in `port/gpu7/`: `pcbuild.sh`, `run.sh <name> <s> [ENV=..]` (PAUSE_AT=<s> presses Start), `abdiff.py`,
`build_sw.sh <update>` (private WSL copy, tag gpu7), `console_hw.sh` (nat35's: EXTRA_ENV / EXTRA_ENV2 runs).

**PC results** (300 s runs: menus, intro, combat tutorial, arena fights):
- Check run: **0 of ~40 M checked vertices outside tolerance; largest deviation 0** in X / Y / Z / colour / STQ (the
  typed kernels' fast path is round-to-nearest float, so the plain-float model equals it).
- Cache: once loaded every run hits (e.g. 27 335 runs / 1.5 M vertices per 10 s, 0 misses); 65 K pool vertices /
  127 K indices for the whole session. ~20-30 k Skin runs and 1.1-1.8 M vertices per 10 s go through the mesh path;
  fallback only for batches with more than 32 tags (~160 runs / 10 s).
- Screenshots (`port/gpu7/shots/ab4/<present>_side.png`: mesh | CPU path 8 presents later | |diff| x4 | CPU-CPU
  |diff| over the same 8 presents x4): characters, lighting, textures, shadows and draw order are right; the
  differences are motion (mesh-vs-CPU stays at the CPU-vs-CPU level). No same-frame pixel comparison yet (Start opens a
  full-screen menu that hides the scene).

**Not done**: Skin28 (kind 6: strip clip test + output pass 0x2320; needs clip-space output = GPU clipping), the
console build and A/B (the Switch build `update_gpu7a` was stopped by the low-memory guard; nothing installed), a
same-frame pixel check, a cheaper key (packed UNPACK bytes or the REF address), skipping the input-slot UNPACKs.

## 8. Phase 1 on the console and same-frame pixel check (agent gow2-gpu8, 2026-11-15)
Build `update_gpu8a` = ext gow2-gpu7 0065b56 (f45f881 + gow2-switch 336e648, the sources of CURRENT_DEFAULT
update_lang3b + the mesh path; main md5 c0b913ef...), handheld, `port/gpu8/ab_run.sh` (console_hw.sh pad-script save +
fight, `1b` = GOW_GPU_MESH unset, `1x` = GOW_GPU_MESH=1), tools/switch/profsum.py, fight window t = 105-330 s:

| run | fps avg (min-max) | GSWorker job ms/f (per run us) | GSThread ms/f | GSStage ms/f | GPU ms/f |
|---|---|---|---|---|---|
| 1b off | 44.8 (39.4-49.4) | 21.20 (10.15) | 17.97 | 2.58 | 10.28 |
| 1x on | 45.1 (39.0-50.2) | 21.13 (10.54) | 16.37 | 1.98 | 11.10 |
| 1x_2 on | 48.0 (45.6-51.0) | 19.67 (11.19) | 13.72 | 1.55 | 11.05 |
| 1b_2 off | 48.5 (45.8-52.8) | 19.40 (10.92) | 14.67 | 1.89 | 9.99 |
| kt1 1x on | 47.1 (43.2-50.0) | 20.15 (10.62) | 15.25 | 1.78 | - |
| kt1 1y off | 46.2 (39.4-51.6) | 20.47 (10.71) | 15.95 | 2.18 | - |

Gameplay window (t = 35-60 s): 52.0 / 51.2 / 52.0 / 52.2 fps (off / on / on / off). **No fps change**: the GSWorker
(VIF1 + VU1, core 2) stays the limiter at 95 % busy and its time does not drop (per run +0..4 %); GSThread -0.3..-1.6
ms/f and GSStage -0.3..-0.6 ms/f as expected, the GPU +0.8..+1.1 ms/f (vertex pulling). The mesh path covers ~150 Skin
runs / ~8.4 k vertices per frame of ~2000 runs (~7 % of the runs; 0.1 % cache misses, no pool half switch). Fight
screenshots with the mesh path look right (`port/gpu8/shots/ab1_grid.jpg`: top mesh on, bottom off).

**Same-frame pixel check** (`GOW_GPU_MESH_TEE=1`, PC debug, ext 042a8a9): the GS frontend's backend calls go to two
native renderers (`GSTeeBackend` in gs_threaded_backend.cpp), each on its own GS thread and GL context; the second one
(`GSHwBackend::SetShadow`) gets every mesh batch expanded on the CPU with the model (= the exact kernel's vertices,
check mode) and only draws. `GOW_GPU_MESH_TEE_SHOTS=<p,...>`: the tee counts the frontend's presents and both renderers
write that present's displayed buffer (`gs_shot_<p>_mesh1.ppm` / `gs_shot_<p>_tee.ppm`); `port/gpu8/teediff.py` diffs
them. Null test (tee, mesh off): **0 differing pixels** in all 11 frames (2400..14400). With the mesh path: **0
differing pixels** up to present ~8100 (menus, intro, first fights with Kratos and enemies on the mesh path), then
from ~8250 (the same scene in two runs) characters differ: in `port/gpu8/shots/tee3/8250_side.png` (GPU mesh | CPU |
diff x8) parts of a character and an object are missing on the mesh path, and the renderers stay different afterwards
(state-dependent). Bisection of the batch properties: `GOW_GPU_MESH_CPUIF=<bits>` (gs_hw_backend.cpp submitMesh:
batches with those properties drawn from the CPU expansion), `port/gpu8/bisect.sh`.

A fourth console pair with `GOW_VU1PKT_STATS=1` (kt2: 1x on 42.6 fps, worker 22.41 ms/f; 1y off 40.1, 23.87) is the
only one with a worker gain; the mean of the four pairs is 45.7 (on) vs 44.9 (off) fps, inside the run-to-run spread.
(The console's FTP dropped twice at the end of runs, so the script's restore could not read back; both times the
default was put back afterwards with `console_hw.sh <upd> <dir> none` = restore only, md5 read back.)

**Why the worker does not gain** (`GOW_GPU_MESH_TIME=1`, PC, fights, ext cad3baa): a Skin tag averages **7.3
vertices**; the exact kernel (tagT) costs 258 ns per tag (35 ns per vertex), the mesh path's `mesh::tag` 280-290 ns
per tag (37-39 ns per vertex) plus `mesh::finish` 820-910 ns per run. Per tag the mesh path still does the set-up
normalisation (kSetup, 20 rows) twice (its own constants and the exact kernel on the last vertex), the kernel's prime
pass and one step for the exit registers, the packing and the particle-program quads; the kernel's per-vertex work it
removes is small at 7 vertices per tag. On the A57 the ratio is expected to be the same (console per-run job time
+0..4 % with the mesh path). Ways out: raw set-up rows (normalised in the shader), no exit-register kernel where the
code after the loop does not read them, or the per-tag work skipped on cache hits altogether; and in any case the
other families (Skin is ~7 % of the runs) - the worker is 95 % busy in fights, so only worker time buys fps.

**Fail-pass bug** (tee bisection over present 7650..10050, 17 frames, ext cad3baa + this): with mesh batches drawn on
the GPU, frames differ from ~8250 on (12 of 17); differences vanish when the batches with an **alpha test** go to the
CPU expansion (`GOW_GPU_MESH_CPUIF=2`: 0 of 17) or with blending (`=4`), not for Z inversion (1), no Z write (8),
vertex alpha (16), ZTST (32); `GOW_GS_HW_NOFAIL=1` (no fail draws in either renderer) also gives 0 of 17,
`GOW_GS_HW_ASEL=0` does not help, nor `invariant gl_Position` / `precise` in kVsMeshSource. The batches are Kratos' /
the enemies' Skin parts with TEST 0x360b (ATST GEQUAL 0x60, AFAIL RGB_ONLY) and dual-source blending (plans TwoPass
and Select, `GOW_GPU_MESH_LOGAB=1`): their bodies are drawn by the RGB_ONLY fail draw, which on the mesh path leaves
them out from ~8250 on (`port/gpu8/shots/tee3/8250_side.png`, `shots/tint/8550_side.png`). Cause not found.
**Workaround** (submitMesh): batches with an alpha test and AFAIL != KEEP expand on the CPU (`GOW_GPU_MESH_AFAIL=1`
draws them on the GPU anyway, to debug); tee check with it: 0 of 16 frames differ. `[gs-hw-mesh]` every 10 s: GPU /
CPU batches (of them AFAIL).
But **every** Skin mesh batch in the game has that test (`[gs-hw-mesh]`, PC 200 s: 0 GPU batches, 74-105 k CPU
batches per 10 s, all AFAIL), so with the workaround nothing is drawn on the GPU and the GS thread expands every batch
with the model (more work than the plain path). The frames before ~8100 were exact with the same batches on the GPU,
so the fail draw works until something changes at that point (a new draw variant, a slot / stream wrap, a state the
fail draw does not rebind - candidates, not checked). **GOW_GPU_MESH stays off; no default change.** Next: find the
fail-draw cause with the tee (`GOW_GPU_MESH_AFAIL=1`, shots 8100..8400 every present, GOW_GS_HW_DUMP of the batch),
then the cheaper worker side above; Skin28 (GPU clipping) not started.

## 9. Fail-pass bug and the worker cost, second round (agent gow2-gpu9, 2026-11-15/16, PC only)
Ext branch **gow2-gpu9** (in the `ext/PS2Recomp-gpu7` worktree, from ca125db): becf4ca, b0d6e76, 8bbbcc1. Not merged;
no console run (the PC numbers below show no worker win); GOW_GPU_MESH stays off. Scripts: `port/gpu9/` (`run.sh` with
`BIN=<dir>`, `teediff.py`, `exp1.sh` = tee runs with switches, `tm.sh` = GOW_GPU_MESH_TIME runs, `pcbuild.sh`).

**Fail-pass bug: causes found** (tee runs, `GOW_GPU_MESH=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_AFAIL=1`):
1. *The mesh vertex stage was not bit-exact.* GLSL may contract `a + b * c` into fma and the GPU's `1.0 / w` and `x / y`
   are approximate (NVIDIA: reciprocal + multiply); `gsmesh::skin` (= the exact kernel, check mode) rounds every
   operation. Z = ftoi4(p.z * q) is ~2^28 in 12.4, so one ulp of q moves Z by several units; the RGB_ONLY fail draws
   test GEQUAL against Z written by the same surface's other draws and lost whole bodies (present ~8100-8400:
   `port/gpu8/shots/tee3/8250_side.png`). Fix (becf4ca): every arithmetic temporary `precise`, `rcpExact` (one fma
   Newton step from the hardware reciprocal, then the nearest of three neighbours by exact residual; checked against
   `1.0f / b` for every mantissa at three exponents, start up to 2 ulp off: 0 wrong) and the Z quotient as
   `fma(fma(-q0, zmax, zq), rz, q0)` with rz = 1 / zmax in slot word 86 (= `float(double(z) / zmax)` of addVertexC for
   all Z16 / Z24 values and a Z32 sample). Tee: presents 7950-8400 every 30: **0 px** (16 of 16; before 12-16 of 16 differ).
   A double-precision Z alone (no other change) also gave 0 there; the fma Z alone did not (the reciprocal / contraction
   were part of it).
2. *ftoi4 saturation* (8bbbcc1): the shader clamped to 2147483520 where `gsmesh::ftoi4` gives 0x7FFFFFFF / 0x80000000 /
   0 (NaN): vertices behind the eye got other X / Y / Z lanes than the CPU expansion (max diff per frame 200-250 -> ~100).
3. *Batch split* (b0d6e76): a mesh batch is a draw of its own, but the CPU path draws consecutive same-state kicks as
   one batch (one pass draw over all of it, then one fail draw). Kratos' / the enemies' parts of one GS state come from
   Skin and other families, so the mesh path split those batches and changed the pass / fail order between parts.
   Now a mesh batch that the CPU path would merge with the pending CPU kicks expands on the CPU (`joinCpu`), and CPU
   kicks that would merge with pending mesh batches turn those into CPU vertices first (`meshToCpu`); `[gs-hw-mesh]`
   counts both. PC fights: ~22 k GPU batches vs ~56 k joined per 10 s (most Skin batches have a same-state neighbour).
- **Still open**: presents >= 9000 still differ in some frames (af7: 9000 46 %, 10000 37 %, 11500 20 %, 9500 0.01 %;
  max |diff| ~100-120), always with fail draws (GOW_GS_HW_NOFAIL=1 gave 0 in 5 of 5 frames 9500-12000, before fix 3);
  the null tee (mesh off) is 0 in 7 of 7 frames 9000-13000. Ruled out: stale ring commands (new `Cmd::seq` check in the
  threaded backend, 0 hits), the scissor extent (`GOW_GPU_MESH_EXTENT=1`: the model's extent, still differs), Select
  (`GOW_GS_HW_ASEL=0`), the no-Z-write batches (`CPUIF=8`). Next candidates: remaining precision differences in colour /
  STQ (alpha-test outcome flips), denormal flushing (GPU FTZ vs CPU), a per-batch tee readback to find the first
  differing draw. Until then the gpu8 workaround stays the default (alpha-tested batches with AFAIL != KEEP expand on
  the CPU; `GOW_GPU_MESH_AFAIL=1` draws them on the GPU).

**Worker cost** (`GOW_GPU_MESH_TIME=1`, `GOW_GPU_MESH_AB=300` = mesh on / off alternating in one run, PC fights, per 10 s):
| build | mesh::tag ns/tag | tagT (CPU) ns/tag | finish ns/run |
|---|---|---|---|
| gpu8 (ca125db + VS fix) | 270-289 | 249-276 | 565-803 |
| gpu9 (kSetup once per tag, key in call order: no reorder on hits) | 263-276 | 245-278 | 561-769 |
A Skin tag is ~8 vertices (~32 ns each in the kernel). The mesh tag still costs what the kernel costs: the exact tail
(tagT on the last vertex: prime pass, two A / B steps, exit; ~100 ns) plus the packing of every vertex for the key
(~15 ns per vertex) replace ~7 kernel vertices. **Experiment `GOW_GPU_MESH_NOEXIT`** (tail skipped, only vi1 set; not
kept): the game stops rendering Skin after the first seconds (stuck at t ~30 s), so the exit registers / last-vertex
outputs are read later: the tail kernel cannot simply go. Per run the finish (~700 ns) comes on top. Estimate of the
best case with the tail kept: key from the raw VU qwords (no packing on hits) and the set-up rows written straight into
the ring: ~200 ns per tag + ~150 ns per run vs ~255 ns per tag: ~10-15 % of the Skin kernel time (~1.9 ms/f on the
console) = ~0.2-0.3 ms/f, inside the console's run-to-run spread. **Verdict: the Skin GPU path cannot buy GSWorker
time**; a real gain needs per-tag work near zero (a REF-address key that also skips the UNPACKs, and a proof of which exit
registers the following code reads) or the families with more vertex volume (Lit kind 4, winding, the clip families:
GPU clipping), sections 2 / 5.

## 10. Per-kind worker profile, the cheap Skin tag (agent gow2-gpu10, 2026-11-16, PC)
Ext branch **gow2-gpu10** (worktree `ext/PS2Recomp-gpu7`): gow2-gpu9 8bbbcc1 + merge of gow2-switch c5e7783 (the sources
of CURRENT_DEFAULT update_ee2b) + this section's commits. Scripts `port/gpu10/` (`run.sh`, `tm.sh`, `pcbuild.sh`,
`kindsum.py`). Not merged; GOW_GPU_MESH stays off.

**Where the worker's time goes, per run kind** (`GOW_VU1PKT_KINDTIME=1`: `[vu1-kind]` / `[vu1-phase]` every 10 s;
`port/gpu10/kindsum.py <log> [first last]`; PC, fights, 90 s window, ms per 10 s of worker time; "kind" = runKind /
runFamily, phases = runUnlit<K>'s set-up / vertex loops / kick):
| kind | runs / 10 s | us / run (kind) | vertex-loop phase us / run | kind ms / 10 s | ~vertices / run |
|---|---|---|---|---|---|
| 6 Skin28 | 60 k | 6.87 | (not through the timed return) | 410 | 73 |
| 4 Lit | 133 k | 1.62 | 1.18 | 215 | 68 |
| 11 kCullClip | 124 k | 1.62 | 0.58 (set-up 1.24) | 201 | 60 |
| 5 Skin | 55 k | 3.50 | 2.93 | 192 | 70 |
| 33 | 26 k | 6.22 | - | 162 | |
| 2 unlit | 169 k | 0.80 | 0.35 | 135 | 57 |
| 255 particles / 3 / 13 / 14 / 18 | | | | 85 / 70 / 47 / 47 / 46 | |
The VIF walk before the MSCALs is 0.3-0.4 us per run in every kind (7 % of the worker). On the PC another ~1.8 us per run
follows the run (the packet commit into the GS stage, which on the PC runs the GS work inline); on the console that part
is GSStage's (core 3), so only the "kind" column is GSWorker time there. The vertex loops of all runUnlit kinds are ~21 %
of the PC worker time, Skin28 / kind 33 another ~16 %.

**Exit registers** (step 1 of the brief): `GOW_GPU_MESH_VSTATE=1` runs every Skin run on the mesh path twice from the same
VU data (mesh path, then the exact path, which is kept) and compares the 16 KB outside the converted vertices' in-place
outputs, the packets before the batch kick (mixed runs: all) and the carried words (CarryK). With
`GOW_GPU_MESH_TAIL=1` (no exact kernel on a tag's last vertex; the integer registers tagT leaves are set: vi1 = the last
pass's vi3, vi2 = b3 + (n + 1) V, vi3 = b3 + n V, vi5 = 0; every vf register the exit writes poisoned): 550 k runs over 200 s,
**packets 0 diffs, carried words 0 diffs, data only 931 / 933 / 934** = the prime pass's scratch stores, which every run
writes before it reads them (ps2_vu1_pkt_carry.inl). gpu9's NOEXIT stall was vi2: after1218 sets the next tag's vi2 from
vi3, which only the tail kernel advanced. So the tail kernel is not needed.

**Raw key**: the mesh key is now a hash of the tag's raw input qwords (b + 1 ST.xy, b + 2 normal.xyz, b + 3 RGBA, b + 4 XYZW;
the unused lanes masked) + the tag / run shape, with the int16 / u8 fit test vectorised; the compact vertices are packed
only on a miss (and the particle quad's vertices, whose inputs the run overwrites). `GOW_GPU_MESH_KEYCHK=1` packs every hit
and compares it with the pool.

**Worker cost now** (`GOW_GPU_MESH_TIME=1 GOW_GPU_MESH_AB=300`, PC fights, ns; tagT = the CPU path's Skin tag in the same run):
| build | mesh::tag per tag | tagT per tag | finish per run |
|---|---|---|---|
| gpu9 | 263-276 | 245-278 | 561-769 |
| gpu10 raw key, exact tail | 226-229 | 231-238 | 292-309 |
| + `GOW_GPU_MESH_TAIL=1` | 135-140 | 221-237 | 311-346 |
| + constants straight into the reserved ring command, open-addressing key table (no unordered_map), vertex addresses only on a miss, per-tag particle-quad span test | **120-128** | 210-222 | **202-221** |
Per Skin run (~9.5 tags, ~70 vertices) that is ~1.4 us on the mesh path vs ~2.0 us of tagT; the whole kind-5 run time in
`[vu1-kind]` drops ~20 % (2.0 vs 3.5 us / run in two separate runs; normalised by kinds 2 / 4, whose time also moved
~-28 % between the two runs, ~-20 %). Kind 5 is ~9 % of the worker, so this is **~-2 % of the GSWorker**: not a console
A/B candidate on its own (the console's run-to-run spread is larger), and on the console the AFAIL workaround still sends
every Skin batch to the GS thread's CPU expansion (gpu8), which costs GSThread time.

**Correctness** (PC, TAIL=1): `GOW_GPU_MESH_KEYCHK=1` 524 k hits re-packed and compared with the pool: 0 differ;
`GOW_GPU_MESH_CHECK=1` 13.8 M vertices model vs exact kernel: 0 outside tolerance, largest deviation 0; VSTATE above.
The TEE fail-draw differences from present ~9000 (section 9) are not touched by this (GPU side) and still open.

**What this means for the plan** (brief steps 2 / 3): the per-tag CPU work of the mesh path is now ~55 % of the
kernel's, but at ~7 vertices per tag a family on the mesh path keeps ~half of its vertex-loop time (set-up per tag, the
loop driver, kSetup, the key). The vertex-loop phases of all runUnlit kinds are ~21 % of the worker, so converting every
non-clip family this way is worth ~10 % of the GSWorker at best; the clip families (Skin28 kind 6, the strip clip test
of kinds 4 / 5 / 11) need their clip decision from CPU positions first. Order by worker share: Lit (kind 4, same loopA
machinery as Skin, layout `kLitLayout`: needs its model, its shader branch and the deko3d table), then kind 2 (unlit,
0.35 us vertex phase / run), then Skin28 / kind 33 with a CPU position-only pass for the clip test.

## 11. Rounding mode, Lit on the mesh path, console per-kind table (agent gow2-gpu13, 2026-11-16)
Ext branch **gow2-gpu13** (worktree `ext/PS2Recomp-gpu7`): gow2-gpu10 c1011ae + merge of gow2-switch f0563e8 (ee3 in-place
chains + iopn39; `GOW_MESH_CENSUS` turns in-place chains off) + this section's commits. Scripts `port/gpu13/` (`build_sw.sh`,
`pcbuild.sh`, `run.sh`, `runcon.sh` / `waitrun.sh`, `teediff.py`, `tracecmp.py`, `kindsum.py`). Not merged; no default change.

**Console per-kind table** (update_gpu13b, handheld, max clocks, fight t = 105-330 s, `GOW_VU1PKT_KINDTIME=1`,
session `port/gpu13/s1`, mesh off, % of the worker's run + VIF time, `kindsum.py <log> 10 32`):
| kind | runs / 10 s | us / run (kind) | share | mesh on (Skin + Lit): us / run |
|---|---|---|---|---|
| 5 Skin | 138 k | 13.24 | 23.6 % | 9.23 (-30 %) |
| 4 Lit | 162 k | 6.56 | 15.0 % | 4.60 (-30 %) |
| 2 unlit | 233 k | 2.87 | 11.1 % | |
| 11 kCullClip | 94 k | 7.60 | 9.6 % | |
| 255 particles | 9 k | 67.1 | 7.1 % | |
| 28 | 37 k | 14.9 | 7.1 % | |
| 12 | 79 k | 4.10 | 4.8 % | |
| 3 / 6 / 10 / 13 / 14 | | | 3.4 / 2.8 / 2.4 / 2.0 / 2.0 % | |
The console's split differs from the PC's (section 10): Skin and Lit are 39 % of the worker there (PC ~12 %), so the
mesh path's ~30 % per run on them is worth ~2 ms/f of GSWorker. Kick bytes of kinds 4 / 5 drop from ~1 GB to ~18 MB per
10 s (GSStage / GSThread relief).

**Rounding mode (the TEE diffs' first cause).** `GOW_GPU_MESH_VCHK=1` (debug, PC GL, gs_hw_backend.cpp `meshVchk`): per
GPU mesh batch a vertex-only variant of kVsMeshSource runs over the batch's pool vertices (points, rasterizer discard),
stores x / y / z / colour / STQ, and the result is compared bit for bit with ExpandMesh + addVertexC (+ the Z flip), and
the index list with the CPU path's strip. Before: z / colour / STQ 1-2 ulp off in most vertices (GPU larger): the CPU
side runs with the EE's MXCSR / FPCR = **round toward zero + flush-to-zero** (ps2_runtime.cpp; the worker's VU kernels,
the model on the GS threads), the GPU rounds to nearest; gpu9's "exact" reciprocal / Z quotient were nearest-exact. Now
every operation of the mesh vertex stage is rounded toward zero by hand (`rz` / `mz` / `az`: the nearest result and its
exact residual by fma / TwoSum, one step toward zero; FTZ; overflow -> largest finite; `rcpZ`, `itofZ`, the Z quotient
one step down when above): **VCHK 0 of 6.0 M vertices (Skin), 0 of 6.8 M (Skin + Lit)**, 0 triangle lists differ.
`GOW_GPU_MESH_VCHK=3` (gpu-tee3): as 1, plus the real compile: the batch's records through `meshVsId` itself (the shader
object every mesh draw program links) with gl_Position / vCol / vSTQ captured by transform feedback, bit for bit against
the CPU path. VCHK 1 / 2 read a debug copy of the text (a record appended), which is another compile: it missed an NVIDIA
GL miscompile of family 8's x (native-render.md section 17, part 3). Use 3 after any change of the mesh vertex text.
`GOW_GPU_MESH_VCHK=2` (the check right before the batch's draw) then found 0.5 % of the vertices differing again (CPU
larger): the GS threads take the EE's MXCSR through the threaded backend's Mxcsr op, which is not always RZ, so the CPU
expansion (fallback batches, joined batches, the tee's shadow) rounded to nearest at times. Fix: `gsfp::RzScope`
(runtime/gs/gs_fp_rz.h, RZ + FTZ) around every ExpandMesh on the GS threads and in the tee. The CPU path's own Z
conversion (addVertexC, double division) still follows the GS thread's current mode; the shader assumes RZ (open point).

**Lit (kind 4) on the mesh path** (`GOW_GPU_MESH` bit 2, mask 5 = Skin + Lit): Lit (lit_st) is Skin with the weighted rows
zero, so it reuses the Skin model and shader unchanged: the tag's set-up rows go into Skin's slots (lights vf16-18,
colours vf27-29, position vf20-23, ST row vf8; kN12-15 / kN24-26 = 0) and the packed vertex weight is 0 (only the ADC bit of
XYZ.w kept). Same 0x1210 / 0x1218 entry and exit conventions as Skin (V = 4 only: Lit's stream layout equals Skin's
there). `GOW_GPU_MESH_CHECK=1`: 8.3 M Lit vertices model vs exact kernel, 0 differ. VSTATE (exit registers with
`GOW_GPU_MESH_TAIL=1`) not yet run for kind 4 (`GOW_GPU_MESH_VSTATE=1` now covers kind 4).

**Console A/B** (s1, update_gpu13b = gow2-gpu13 5f7c8ba on gow2-switch f0563e8, inputs-ee2, main md5 c5a3a6f5...,
`GOW_VU1PKT_KINDTIME=1` in all four, order 1b 1x 1x 1b; 1x = `GOW_GPU_MESH=5 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1`):
| run | fps | GSWorker job ms/f (us / run) | GSThread ms/f | GSStage queue ms/f | GameThread busy |
|---|---|---|---|---|---|
| 1b off | 42.1 | 21.64 (10.63) | 16.38 | 2.08 | 12.33 |
| 1x on | 44.5 | 20.36 (9.87) | 15.88 | 1.51 | 12.53 |
| 1x_2 on | 48.6 | 18.47 (9.97) | 14.12 | 1.30 | 11.98 |
| 1b_2 off | 38.6 | 23.81 (11.32) | 16.67 | 2.13 | 12.36 |
Mean on 46.6 vs off 40.4 fps; the worker per run -7 % (9.92 vs 10.98 us), GSThread per run 7.66 vs 7.99 us (the GS
thread does not become the limiter). AFAIL=1 draws the alpha-tested batches on the GPU (not yet proven exact by the tee).
Second session s2 (update_gpu13c = f50ad50, main md5 3506f2b4..., **no KINDTIME**, same order / switches):
| run | fps | GSWorker job ms/f | runs/f | us / run | GSThread ms/f (us / run) |
|---|---|---|---|---|---|
| 1b off | 45.2 | 20.03 | 1865 | 10.74 | 14.81 (7.94) |
| 1x on | 42.6 | 21.33 | 2028 | 10.52 | 15.32 (7.55) |
| 1x_2 on | 40.7 | 22.39 | 2192 | 10.21 | 16.57 (7.56) |
| 1b_2 off | 44.3 | 20.46 | 1879 | 10.89 | 14.82 (7.89) |
The on runs had 9-17 % more VU1 runs per frame (fight content), so fps / ms per frame do not compare; per run the worker
is -3.5 % (10.37 vs 10.82 us) and GSThread -4.5 % (s1's -7 % was inflated by KINDTIME's timers on the CPU path). Worth
~0.5-0.9 ms/f of GSWorker at ~2000 runs/f: real but small; Skin + Lit alone cannot reach 50 fps.

**TEE status.** With the RZ shader the tee still differs in some presents from ~8300 (Skin only, t2 / t3: 8300 14 %,
8350 59 %, 8400 / 8450 0, ...; the null tee 0 in all 12 comparable frames of the same window, t5). The remaining cause
found so far is the MXCSR one above (fixed after those runs; re-check pending). `GOW_GPU_MESH_TEE_TRACE=<present>` logs per
batch draw both renderers' target colour / depth hashes (`tracecmp.py`): the shadow's hashes change per draw, the mesh
renderer's stayed constant (its readback is not valid yet: likely the wrong target object, `findTarget` by fbp only).
After the RzScope fix `GOW_GPU_MESH_VCHK=2` still showed Z differences (CPU larger): the GS thread rounds to nearest
at some batches' submit, and addVertexC's x / y / Z conversion follows it. Now each mesh batch carries that mode (slot
word 87, `gsfp::nearestNow()` at submitMesh) and the shader converts x / y / Z with it (f50ad50; deko3d shaders regenerated).
Tee after that (t7, Skin only, slow PC: only present 8300 reached): **still differs (7.8 %)**: Kratos' body region, the
mesh renderer shows the golden armour tint where the shadow shows him pale (`port/gpu13/shots/t7/8300_small.png`, flipped
upright: mesh | CPU | diff). Candidate: a later pass that reads what the Skin batches leave besides colour (destination
alpha of the pass / RGB_ONLY fail draws, or the depth read as a texture), not the vertices (exact). Next: fix the trace
readback (use `target(fbp, fbw)`), trace present 8300, find the first differing draw.
Trace fixed (d4fb0fb, `target(fbp, fbw)`); t8 (Skin only): displayed 8000 8.8 %, 8100 45 %, 8200 1.1 %, 8300 0 %; the
trace of 8300 shows all 49 draws before equal (colour + depth) and the first difference at draw 50: a sprite into
**fbp 120 = the Z buffer's memory as a colour target** (zbp 120 of fbp 8; test 0x31001, alpha 0x8000000064, tex0 tbp
0x1300), i.e. a depth-based pass whose target content carries over from earlier frames, which already differ. The
divergence starts before present 8000: trace earlier presents (from where the shots first differ) to find the first
draw; the depth-as-colour path (Z buffer memory read / written as colour) is the prime suspect (mesh Z equal in the GL
depth buffer, but that pass may read the Z memory image another way).

## 12. Per-family stages, set-up on the GS thread, GL-ordered storage writes on deko3d (agent gpu-fam, 2026-11-22)
**Stages.** The mesh vertex stage is built per family: `meshVsSource(fam)` puts `#define MESH_FAM <fam>` after the
`#version` line; gs_mesh_kinds.cpp's `meshKind` keeps only that family's branch (`#if MESH_ALL || MESH_FAM == n`) and
main() calls it directly (0 = Skin / Lit: `meshSkin`). Without the define it is the all-kinds stage (dispatch on the
vertex's family marker), still built as the fallback (`GOW_GPU_MESH_FAMVS=0`: every batch uses it). The stage family is
in the draw-variant key (bits 24-28; mesh uber programs `meshUberKey(fam)`, VCHK=4's "stage alone" key `0xE0000000 |
fam << 24`). A pending draw can hold commands of several families (one GS state): `meshSlotFam[slot]` (written at
submit) splits its index list into runs, `drawRange` draws each run with its family's program, in order (so the alpha
passes stay whole-batch, as before). `[gs-hw-mesh] fam draws / runs` (PC fight: ~4 % of the draws have 2+ runs).
tools/switch/dk_shaders.py compiles the 14 family stages + the all-kinds one (`MESH_FAMS`) and reports each vertex
stage's size / GPRs / local memory.
**Set-up.** A deferred Skin / Lit tag's stage-2 set-up (gow2-gpu23) is computed once per tag when its slot is written
(`gsmesh::setupRows` under `gsfp::RzScope`, the defer flag cleared in the slot): no per-vertex `meshSetup`, no `R[20]`
local array (that array was the 320 B / thread of local memory).
| stage (uam) | size | GPRs | local |
|---|---|---|---|
| all-kinds before (update_mile5b) | 586 KB | 73 | 320 B |
| all-kinds now | 502 KB | 35 | 0 |
| Skin / Lit (0) | 45 KB | 26 | 0 |
| kinds 8-21 | 17-74 KB | 22-35 | 0 |
PC (port/fam/checks1.sh): VCHK=3 4.06 M vertices 0 bad, VCHK=4 ~31 M / 10 s 0 bad (38 keys), tee RAWCPU=1 8 / 121 shots
nonzero, max 14 (<= 0.035 % px).
**deko3d storage-buffer order** (the console's garbage geometry; native-render.md section 28): gs_dk.cpp's
BufferSubData on the SSBO target is staged + `dkCmdBufCopyBuffer` with a write-after-read barrier (Primitives, when a
draw with a storage buffer bound came since the last barrier) and a read-after-write barrier (Full, image / shader / L2
invalidate) before the next draw or dispatch. `GOW_DK_SSBO_COPY=0`: the old CPU write. With it the console renders the
GPU mesh path like the default (port/fam/t2/run1b vs runPb, port/fam/montage.py).
**Console cost** (update_fam3, handheld, fight, `GOW_DK_GPU_TIME=1` `[gs-dk-gpu-vs]` per vertex stage, port/fam/t2/run1x):
GPU busy ~97 %; per fight frame: Skin / Lit ~7 ms, family 8 (kind 2) ~6.5, 12 ~4, 11 ~3, 17 ~1.8, 16 ~1.3, 13 ~1.2,
14 ~1.1, 9 ~1.0, the rest < 0.3 each; the storage-buffer copies + their barriers ~11 ms (`copy`; ~2000 copies, ~4 MB,
~140 + 140 barriers per frame). Fight 21.9-25.3 fps, gameplay 33.4 (default update_gpu25b: 46.8 / 51.0, same session).
Every family costs the GPU more per frame than its whole CPU share of the worker (section 11's table: Skin 23.6 % of
~20 ms, kind 2 11 %, ...), and the GPU path still builds the commands on the worker (Skin / Lit -30 % per run): no
family is cheaper on the GPU on the Switch with this design, so no partial mask either. Default kept.
**What would change that** (not done): the exact round-toward-zero arithmetic is emulated per operation (`mz` / `az`:
~15-20 instructions per float op); Maxwell has .RZ / .FTZ forms of FADD / FMUL / FFMA (a DKSH post-pass setting them on
plain `precise` operations would cut the stages several times, but the PC GL oracle cannot check that code); the slot
rows are ~100 storage loads per vertex (a per-batch constant / uniform block instead); the storage writes could avoid
copies + per-batch barriers with fences at the ring's overwrite points only (slot wrap, pool half generation).

## 13. Branch-free stages, CPU-written storage, the barrier count (agent gpu-sh, 2026-11-22)
**Barriers.** The mile packages draw ~410 TextureBarriers per console fight frame against ~30 in update_gpu25b. They are
not the mesh path's: gow2-gpu18 (ext 52cd917, on the gow2-gen line only, not in gow2-switch) draws a non-indexed CPU
batch that samples its own render target (`texSelf`) and the target-reading batches (`selfRead`: DATE, shader blend, Z
alias) as barrier runs (triangles with disjoint boxes per draw, a barrier between runs) so that overlapping triangles
see each other's results as on the GS. `GOW_GS_HW_SELFRUN=0` turns both off: console 38 barriers / frame (414 with them),
fps unchanged (the GPU is not the limit; port/sh/t1 run1y). Kept on (defined results; the PC tee checks rely on them).
**Native round-toward-zero (gow2-rz, 2026-12-22).** The emulated rz / mz / az above are replaced, behind `GOW_GPU_MESH_NATRZ=1`, by plain operations that a post-pass on uam's DKSH sets to Maxwell `.RZ` (`tools/switch/dksh_rz.py`; uam already emits `.FTZ`): see [optimize-plan.md](optimize-plan.md) section 6. **uam pitfall found there:** an ATOM / RED on a storage buffer with a *constant* index folds the byte offset into the instruction's 20-bit immediate without a range check: `atomicAdd(mipw[18612224u], 1u)` (byte 0x4700000) ran as `RED [base + 0x0]`. Keep large constant parts of atomic indices in a register (e.g. `c ^ (id >> 31)`); loads / stores (LDG / STG) were not affected (the address is formed in a register).
**Stages without divergent branches.** uam (nouveau's codegen) compiled the exact-rounding helpers' `if` / early
`return` forms into divergent branches: the Skin stage had 308 SYNC / 154 SSY / 154 BRA in 4616 instructions (envydis
of the DKSH code). Now (gs_hw_backend.cpp kVsMeshHead, gs_mesh_kinds.cpp rcpwk / ftoik):
- `rz(r, e)`: one step toward zero when e is non-zero and its sign bit differs from r's (`(rb ^ eb) >> 31`); the same as
  the comparison form for every value the GPU's arithmetic gives (FTZ comparisons; a NaN result of FADD / FMUL / FFMA
  is the positive default NaN); no `r != 0` test (a zero r has a zero e: exact, or flushed with its residual);
- `mz(a, b) = rz(a * b, fma(a, b, -a * b))` without an overflow test: finite factors whose product overflows give
  r = +-inf and e = -+inf, so rz steps to +-FLT_MAX (the old explicit result); an infinite factor gives e = NaN as before;
- `az(a, b)`: the residual as Fast2Sum (`(larger - s) + smaller`, exact for a sum rounded to nearest = TwoSum's) which
  also gives -+inf on an overflow of finite operands, so again no overflow test (TwoSum gave NaN there);
- rcpZ, itofZ, ftoi4, rcpwk, ftoik, the Z step in meshOut: selects (`&&` / `||` of side-effect-free comparisons and
  `?:` compile to predicates, not branches);
- slot rows and the compact vertex as 128-bit loads: a second view `uvec4 mw4[]` of storage binding 3 (`C(b, k)`).
Skin stage 4616 -> 2090 instructions (14 SYNC left, uniform), loads 95 -> 27; uam sizes 46 -> 22 KB, the kinds roughly
halved. NVIDIA GL no longer links the branch-free all-kinds stage ("assembly compile error"); the all-kinds stage is
only GOW_GPU_MESH_FAMVS=0's, so meshReady() then holds family 0's stage in kMeshUber, and GOW_GPU_MESH_VCHK's debug
program is built per stage family (meshDbgProgF). Console GPU per fight frame (GOW_DK_GPU_TIME, update_fam3 ->
update_sh1): Skin 6.94 -> 2.87 ms, family 8 5.90 -> 3.53, 12 3.92 -> 1.88, 11 2.74 -> 1.33, 17 1.83 -> 0.81, 16 1.25 ->
0.52, 13 0.96 -> 0.37; busy 41.5 -> 20.0 ms.
**Storage written by the CPU (deko3d).** gpu-fam's GL-ordered writes (a staged dkCmdBufCopyBuffer + a WAR and a RAW
barrier per BufferSubData, ~2000 copies and ~280 barriers per fight frame, ~10 ms of GPU) are replaced by CPU writes
straight into the storage buffer (`meshCpu` = BufferCpu of meshBuf, `meshWrite`: memcpy + BufferFlush). Nothing in
flight is overwritten: the pool is rewritten only in a half's next generation and the slot ring by quarters, and the
first write into a half's new generation / a quarter's new lap waits (`meshReuse` -> GpuSerialWait, gs_dk.cpp
dkGpuSerialWait: submit if needed, wait for that list's fence) for the command list that last drew from it
(meshHalfSerial / meshQuarterSerial: GpuSerialOpen() after a pending mesh draw is recorded, flushPending). Visibility:
deko3d invalidates the image / shader / descriptor / L2 caches after every queue flush (Queue::postSubmitFlush), so a
list reads the CPU writes made before its submit. `GOW_GPU_MESH_DIRECT=0`: BufferSubData (gpu-fam's copies);
`[gs-hw-mesh] direct writes N, ring waits M (ms)`. A list's serial completes only with the whole list (about a frame),
so the slot ring must lap in well over two frames: 8192 slots lapped in ~1.7 fight frames and the GS thread waited
~8 ms / frame (update_sh1); kVtxBits 19 -> 18 gives 16384 slots (pool 2^18 vertices; its halves still last many frames).

**Pool segments, segment submits, publishing back-pressure (gpu-sh2).** Console t2 / t3 (port/sh) showed the GS thread
spending ~1 / 3 of its time in meshReuse's GPU wait before writing into a pool region, not in the slot ring: all families
together use ~128 k pool vertices per fight frame, so the 2^18-vertex pool comes back after ~2 frames, while a list is
submitted only at present and finishes ~20 ms later. The pool is now kPoolSegs = 8 round-robin segments (gs_mesh.h
nextSeg: the worker waits for the segment's previous generation, kPoolSegs - 1 back; the backend tracks generation,
upload level and last serial per segment), and entering a segment submits the open deko3d list (`GOW_GPU_MESH_SEGSUBMIT`,
default on) so its serial completes soon after its last draw. 8 segments alone did not reduce the waits (t3); the submit
is in update_sh5. The worker's back-pressure wait (waitConsumed) first publishes what the GS has not been handed yet:
the GS frontend stage's gathered packets (ps2_gs_stage::publish) and the threaded backend's open 64 KB chunk
(GSThreadedBackend::PublishFromProducer, `gsmesh::publishHooks`), again every 0.5 ms while it waits; a 200 ms timeout
prints `[gpu-mesh] wait timeout` (first 20). If the pool waits remain, the next step is a per-draw slot base (a pending
mesh draw holds contiguous slots of one pool segment), so kVtxBits can grow without shrinking the slot ring.

## 14. Key table across segments, draw-relative slots, forward-only ring quarters (agent gpu-sh3, 2026-11-23)
**Why update_sh3 / sh4 were slow.** The worker's key table (content hash of a run's input -> its pool entry) was cleared
at every pool segment change, and gow2-sh's 2^18-vertex pool in 8 segments made a segment (32 k vertices) shorter than a
frame. Static scenery is drawn once a frame, so it never hit: console t3 fight, per 10 s, unlit 178 k runs **0 hits**,
coldiv 113 k **0 hits**, Skin / Lit 16 % hits (update_sh1 with 262 k-vertex halves: 66 / 70 / 78 %). Everything was
packed and uploaded again each frame (~110 k pool vertices per fight frame), the pool lapped in ~2 frames, segments
changed ~130 times / s, and the GS thread waited for the GPU before rewriting a segment (~200 waits / 10 s, ~10 ms each).
**Changes (ext gow2-sh 0f00a99, 362ea47, 1b6ab60):**
- The key table is kept across segments. A slot records the pool generation it was uploaded in (`pgen`); find() hits only
  while `S.gen - pgen <= kHitAge` (4 of the 8 segments). A command names its vertices' generation (`Cmd::gen =
  entryGen(S, poolBase)`; S.half and S.gen advance together) and is that generation's last command for the worker's
  back-pressure (`genLastSeq[cmd->gen]`); the backend keys its per-segment upload level / GPU serial on the command's
  segment as before, so a hit into an older segment costs no upload. A segment is rewritten 8 generations after it was
  filled, i.e. at least 4 after its last draw. The table has 16 k slots (512 KB) and is cleared only when half full.
- Pool 2^19 vertices again (kVtxBits 19, segments of 65536) with 16384 ring slots: an index is now `(slot - the draw's
  first slot) << 19 | pool vertex`, the draw's first slot is the uniform `uMeshSlot0` (DrawUniform locMeshSlot0, set at
  flushPending); a pending draw names at most kDrawSlots = 8192 slots (more: flushed, counted in wrapFlush). The vertex
  stages read `id & 0x7FFFF`, `uMeshSlot0 + (id >> 19)`, slots at word 4194304; the VCHK / tee probes set the uniform.
- No GS-stage publish in the worker's back-pressure wait (update_sh5 froze: the worker may hold uncommitted bytes in the
  stage's directBuffer, gs_stage.h). The threaded backend's chunk publish (update_sh4) stays.
- The worker's ring quarters are entered forward only. The families reserve different sizes (Skin / unlit / wind a
  maximal command, particles their exact size), so the "end of the reservation" quarter toggled across a boundary and the
  worker waited for commands of the same lap: the 200 ms back-pressure timeouts (need = the last command issued).
- `GOW_GPU_MESH_SEGSUBMIT=1` (submit the open deko3d list at each segment entry) is off by default now.
PC (fight, 10 s): Skin / Lit 83 % hits, unlit 72 %, coldiv 77 %. Exact: CHECK 0 bad, KEYCHK 0 differing (3.8 M + 3.5 M
hits), VSTATE only the known k4 / k5 931 / 933 / 934, VCHK=3 real compile 0 bad, VCHK=4 0 bad (38 keys), tee RAWCPU=1
5 / 121 shots nonzero, max 8, <= 0.04 % px (port/sh/checks5.out); worker back-pressure timeouts 0.
Console t5 (update_sh6, handheld): GS-thread GPU waits 0-2 / 10 s (were ~200), GSThread 14-17 ms / fight frame (t3
20-29, update_gpu25b 8.5) and idle a third of the time; fight 39.4 / 46.1 fps vs update_gpu25b 47.1 / 45.4, gameplay
50.2 / 49.5 vs 51.0 / 51.3. The GS worker (19-24 ms/f) is now the limit; the unlit tag's packing before the key lookup
is its largest item (handoff in history/status-2026-11.md).

## 15. Raw-input keys by AES rounds, packing on a miss (agent gpu-sh4, 2026-11-23)
**Unlit families (8 / 9 / 10 / 12, `meshu::tag`).** gow2-wk2 packed every vertex (branch-free shuffles) and hashed the
compact vertex before the key lookup, so the ~70 % hits paid for the packing. Now (ext gow2-sh a4445bb, 3cb0df5) the key
is taken from the raw input words the compact vertex is made of: the ST qword's x y (kinds 16 / 17: x y z), the RGBA
qword's lane low bytes (kind 12: whole lanes, an RGBA lane > 0xFF still declines the tag in tag()), the whole XYZ qword;
the family, tag index, block parity and the tag's shape are absorbed too, so equal keys mean equal compact vertices. The
vertices are packed only on a miss (`finish`: `packAll`), for KEYCHK, under CHECK (all in tag(); finish packs them again
and compares: `[gpu-mesh-unlit-defer] ... repacked differing`), the hit's last vertex (setLast), and the particle quad's
vertices (packed in tag() before the exact loop writes its outputs over their inputs). A kinds 16 / 17 wide vertex (no
word for Q) now declines at the miss (`wideQ`), the same exact loop as before. `GOW_GPU_MESH_URAW=0`: gow2-wk2's form.
**The hash.** One AES round per input qword and lane (`tv::mesh::aabs`: A57 AESE + AESMC, x86 AESENC with the word as the
round key), three 128-bit lanes per run, folded by four more rounds (`aesFold`). Each step is a permutation of the lane for
a fixed word and of the word for a fixed lane, so two runs that differ in one absorbed word never meet in that lane (the
argument H4's multiply steps had). Cost per vertex: 3 loads, 2 ANDs, 3 rounds, no 64-bit multiply (A57: 64-bit MUL
throughput 1 / 3 cycles, plus the NEON-to-GPR moves the multiply hash needed). The Switch build's last `-march` has no
`+crypto` (PS2Recomp's CMakeLists adds `-march=armv8-a+fp+simd` after the toolchain's `+crc+crypto`), so sse2neon's
`_mm_aesenc_si128` is its table form there; `aabs` uses inline-asm AESE / AESMC (`.arch_extension crypto`) instead.
**Skin / Lit (`mesh::tag`).** `GOW_GPU_MESH_RAWKEY=2`: the raw-qword key by AES rounds (four lanes, two kept per run),
packing on demand (packRest, now by PackSse, and the hit's setLast vertex packed alone); default still 0 (gow2-wk's compact
key with every vertex packed in tag()); 1 = the old multiply raw key.
PC exactness (a4445bb, port/sh/checks6.out): CHECK 0 bad, defer 0 differing, KEYCHK 0 differing (unlit 3.5 M, Skin / Lit
3.8 M hits; also with RAWKEY=2), VSTATE only the known k4 / k5 931 / 933 / 934, VCHK=3 real compile 4.5 M vertices 0 bad,
SETCHK 0, VCHK=4 0 bad (38 keys); hits unlit 69 %, coldiv 74 %, Skin / Lit 81 %. Tee RAWCPU=1, same session
(port/sh/tee1.sh): new 4 / 121 nonzero, max 10; update_sh6 5 / 121 max 5, 3 / 121 max 5; base gow2-mile 56b7632 4 / 121
max 29 (one shot 0.60 % px) and 5 / 121 max 9, 3 / 121 max 10: the residual is the base's.
**Console t6 (update_sh7 = gow2-sh 3cb0df5, handheld, `M 1b Pb Pb 1b 1x 1y`, port/sh/t6, montage port/sh/t6_1b.jpg:
renders right)**: fight 45.5 / 45.9 fps vs update_gpu25b 45.3 / 42.3, gameplay 50.1 / 51.1 vs 50.7 / 50.4; GSWorker
19.4 / 19.6 ms/f (update_sh6 19.3-23.9; Pb 20.0 / 21.5), GSThread 15.5 ms/f (Pb 8.7). 1x (RAWKEY=2): fight 45.8, gameplay
50.8, GSWorker 19.3: no clear gain, default stays 0. Worker samples (1y): meshu::tag 10.2 % -> 3.2 % + packAll 2.0 %.
**update_sh7 became the console default** (standing rule: exact and at least gpu25b's fps in fights and gameplay).
Next on the worker (1y): clipTagsT 5.4 %, tpart::run 3.9 %, memmove 3.5 % (callers unknown: the sampler has stacks only
for system calls), pathA 3.5 %, vu1pktGameWalk 3.0 %, mesh::tag Skin / Lit 2.8 / 2.4 %, __aarch64_read_tp 2.5 % (TLS under
-mtp=soft), finish (unlit / Skin) 2.3 / 2.1 %. On PC the hottest single line is KeyTab::find's first probe (a cold line
per run, ~4 % of the busy worker).

## 16. Worker overheads on the A57: TLS, copies, FPCR, key-table misses (agent gpu-sh5, 2026-11-23)
**Where the console worker's non-kernel time went** (t6 run1y, fight window, per source line by `addr2line -i`, first
frame outside headers; leaf callers by the sampler's link register, `GOW_PC_SAMPLE_LR` now takes up to 4 ranges):
`__aarch64_read_tp` 2.9 % (thread_local under `-mtp=soft`: GCC calls it once per basic block that touches a
thread_local, 66 call sites in meshu::tag alone), memmove (= memcpy, one symbol) 3.5 %, KeyTab::find's first probe
1.5 %, the FPCR writes around each run 0.4 %. memmove's callers (t7 1y, update_sh8): the GS stage's push (29 %, GIF
path 2 data from the VIF stream into the stage, needed), path A's SetA copies in / out (15 %), the prologue's
`p = pro(in)` (7 %), the pool copies of the finishes (~14 %), VU1State zeroing in runUnlit (memset, ~6 %).
**Changes (ext gow2-sh):**
- 91c693d: the packet path's statics (`ps2_vu1_pkt*.inl`) are plain statics (`VU1PKT_TLS`, empty; one thread runs the
  packet path at a time; `-DVU1PKT_TLS=thread_local` = the old form; the vu1nat files keep theirs: VU0 / VU1).
  Console t7 (update_sh8): gameplay worker per run 9.11 / 9.10 -> 8.76 / 8.75 us (-3.9 %), gameplay 50.8 -> 51.6 fps;
  fights 45.1 / 47.8 vs 47.9 / 46.3 (the fight's content moves more than this); update_sh8 was the default in between.
- ebf7f3a: the cull strip's undo hook called directly (it was an indirect call per ADC store, ~14 % of clipTagsT);
  unlit / Skin / Lit misses write and count their indices in one pass (the index segment is tested with the run's
  bound 3 (n - 2): an index segment holds 8 corners per pool vertex), Skin / Lit vertices reordered straight into the
  pool. 127da05: the clip path's second pass gets the first pass's VU1State / SetA by pointer (two whole-state copies
  per run fewer). 797d31a: KeyTab successor hints (each slot remembers the slot looked up after it, 32 KB; a lookup
  prefetches its successor: the runs come in about the same order every frame). 465736a: lazy VU float mode (the
  first run sets RZ + FTZ, `processVIF1Data` / the VU1 job restores the caller's mode when it returns;
  `GOW_VU1PKT_FPLAZY=0` = per run). 639aaca: the prologue built in place, a named run's path A on its own SetA, and
  Skin / Lit `GOW_GPU_MESH_RAWKEY` default 2 (t6 / t7 1x: per run -1 % in gameplay, fights not slower).
PC exactness: port/sh/checks7.out (91c693d + the hook), checks8.out (465736a): CHECK 0 bad, KEYCHK 0, VSTATE only the
known k4 / k5 qwords, VCHK=3 / SETCHK / VCHK=4 0 bad; tee RAWCPU=1 5 / 121 nonzero, max 10 (the base's level).
**Console t8 (update_sh10 = 639aaca vs update_sh8, handheld, `M 1b Pb Pb 1b 1x 1y`, port/sh/t8, montage port/sh/t8_1b.jpg
looked at: correct)**: all ACCEPT ok; fight 48.1 / 48.0 fps vs 46.7 / 47.5, gameplay 52.2 / 51.4 vs 51.8 / 51.3; worker
per run (`[gsw-split]` job_ms / runs) gameplay 8.44 / 8.47 vs 8.85 / 8.80 us (-4.4 %; update_sh7 in t7: 9.11 / 9.10, so
-7 % over the session), fight 9.27 / 9.35 vs 9.49 / 9.87 us; GSWorker 18.1 / 17.8 ms/f (Pb 18.9 / 18.5), GSThread
16.7 / 17.4. 1x = `GOW_VU1PKT_FPLAZY=0`: gameplay 8.62 us per run (the lazy FPCR is ~2 % of a run). **update_sh10 is
the default.** Worker samples (1y, fight): idle 15.0 % (t6: 11.4 %), clipTagsT 5.5 %, tpart::run 4.4 %, pathA 3.6 %,
memmove 2.8 % (3.5), tagT 2.8 %, meshu::tag 2.8 %, vu1pktGameWalk 2.7 %, tclip::strip 2.7 %, mesh::tag Skin 2.5 %,
pro 2.2 %, mesh::finish 2.2 %; `__aarch64_read_tp` gone. GameThread (1y): 44 % in the pacing wait
(`EeScheduler::processDueDeadlines`), 42 % EE code.
**The frame is not the worker alone:** in fights the worker idles ~2.5-2.9 ms/f in about two waits per frame (no EE
job queued, `[gsw-idle]`) while GameThread is ~50 % busy and sleeps in its VBlank-paced waits; making the worker
faster per run has so far moved the gameplay fps a little and the fight fps not measurably (fight content spread
+-3 fps). Over t7 / t8, fight fps ~= 1000 / (GSWorker busy ms/f + ~2.7): the gap is the game's
frame structure (gs-gpu.md, console d1 / d2: the EE waits for the frame's FINISH, which the GS stage posts, then runs
its own code before kicking the next chain). Both levers count: the worker's busy time per frame and that gap (the
FINISH's latency through the stage, the EE's code before its first kick).

## 17. The frame gap: FINISH round trip, EE pacing lead, chain walk (agent gpu-sh6, 2026-11-23)
**What the worker waits for between frames** (console, fight, `PS2X_GS_WORKER_TRACE=<s>`: 2 s of host-us events, ext
gow2-sh 1cceb7d / 8603284 / bbfa72d; `port/sh6/trace_frame.py` timeline, `port/sh6/gapsplit.py` per-gap split). GoW II's
frame: vid::WaitForDMAComplete (0x186E08) waits in its countdown loop for the FINISH of the frame's main chain, then
the VSync wait 0x186D38 and 0x186C48 (a 56-byte chain via 0x14E380 when flag 0x20 is set, the display set-up, the
FINISH word 0x2D8104 = 1), then the game kicks the next main chain (~160 KB, in place). The worker idles ~2.6-2.9 ms per
fight frame in two gaps:
- after the main chain (~0.9-1.5 ms): **stage lag** 0.55-1.4 ms (worker job-done -> the GS stage processes the FINISH;
  the stage waits for room in the GS thread's queue, `gsq_wait_ms` 1.3-3 ms/f, `gsq-wait` trace events) + the EE's
  **pacing lead** 0.5 ms + ~0.1 ms of EE code;
- after the small chain (~0.8-1.4 ms): the lead again 0.3-0.8 ms + ~0.45 ms of EE code, of which ~0.39 ms is the EE's
  walk of the main chain (`chain-start` -> `kick`).
**The pacing lead**: the countdown skip (gow2CountdownSkip, ee-native.md) takes the guest clock to the next pacing
point (1/16 field, ~1.04 ms) and the EE sleeps to that point's host time; the FINISH's ExternalWake wakes it early, the
handler runs, but the guest clock is still at the pacing point, so the next checkpoint sleeps again until that host
time. Guest time may not run ahead of the wall clock by more than one pacing step; that is the game-visible rule (game
speed, T0, the IOP's sample clock) and it is kept. **Change**: `GOW_EE_PACE_STEPS` (EeScheduler, default now 64 = 1/64
field, ~0.26 ms; was 16): the same rule with a finer grid, so the lead after a FINISH is at most ~0.26 ms. Lead sleeps per
fight frame 1.27 -> ~0.5 ms (c1 / c2 traces); fight fps over c1 / c2: PACE 64 48.3 / 50.2 / 48.8 vs 16: 47.2 / 49.0 /
44.6; audio unchanged (no missing samples in the fights); 256 did not cut more (0.42 ms) and costs more sleeps.
**Not changed (why)**: FINISH earlier than the stage. The EE's FINISH read (`gsFinishPending`) and the flip
(`ps2_gs_display::setDisplay`) both sync with the worker *and* the stage (the stage is part of the worker: every EE
access that synced sees all queued GS work done; the flip's sync also orders the next VBlank's Present after the
frame's draws in the GS thread's queue). A FINISH posted by the worker would still wait for the stage at the flip;
moving SIGNAL / FINISH / LABEL to the worker plus a presentation fence is possible but not done. A deeper GS thread
queue (`PS2X_GS_QUEUE_CHUNKS` 32 / 96, c2) does not help: the GS thread falls behind the GPU (mesh ring / pool segment
waits) and the worker waits on the stage instead.
**Chain walk**: `GOW_CHAIN_INPLACE_STREAM` (default 1, ext d85fdab): an in-place VIF1 chain's closed segments go to the
worker while the EE walks (GsChainStream with segMode: published / consumed count segments, base = the inline bytes;
the EE reallocates the segment list or the inline bytes only while the worker waits with everything published consumed;
the job is queued at the first publish, >= 16 KB of RAM data or 64 segments). The worker's runVif1SegsT runs the same
segments in the same order, each parsed in streaming mode unless it is the last (it waits until the next segment is
published or the chain is done before it parses one), so its results are those of the whole chain at once.
**GS thread**: mesh batches without indices (`idxCount == 0`: every triangle ADC; gate 0x200, ~61 k of ~110 k CPU mesh
batches per 10 s in fights) were expanded by the CPU model and drew nothing; they are now skipped
(`GOW_GPU_MESH_EMPTY`: 0 old, 2 expand and count drawing kicks: PC 764 k batches, 0 with one). GS thread fight profile
(t8 1y): cv idle 17.5 %, svcWaitSynchronization 10.7 %, memmove 10.9 % (submitMesh's storage writes are the largest
memmove caller), CPU mesh model ~15 % (setupRows 4.6, ExpandMesh 3.2, skin 2.9, strip28Out 2.8, vertexK 2.1).

**Console c3 (update_sh12c = these three, handheld, port/sh6/c3)**: fight 45.5 / 50.0 vs update_sh10 48.5 / 41.4 fps (the
blind fight script took different paths; paired by path +4.1 / +1.5), gameplay 52.6 / 53.1 vs 51.4 / 51.6; worker idle
in the fight trace 1.1 ms/f (was 2.6-2.9). **update_sh12c is the default.** With the gap closed the fights are
**GPU-bound**: `GOW_DK_GPU_TIME` busy 19.3 ms per 20.7 ms frame (draw 16.6, shuffle 2.0), the GS thread waits for the GPU
18 % of its samples (pool segment / slot ring reuse), the stage for the GS thread 2-5 ms/f. `GOW_DK_CACHED_SSBO=1`
(the mesh storage in CPU-cached memory) made the GS thread slower (18.2 vs 16.7 ms/f): off.

## 18. Where the fight frame's GPU time goes; mesh draws on the uber fragment stage (agent gpu-sh7, 2026-11-23)
**Tools.** `GOW_GS_GPU_TIME=1|2` now works on deko3d (ext gow2-sh ec21909 / 8c2627b): the backend's GL time queries
(`GpuSpan` around each draw batch, shuffle, CLUT readback, clear, present) are end-of-pipe timestamp reports in gs_dk.cpp
(`qMem`, available once the list's serial is done); `=2` also reads the fragment / vertex shader invocations of each span
(pnames 0x7F01 / 0x7F02, deko3d only). Kinds are the shader-path letters of gpuKindName plus `M` (GPU mesh draw); shuffles
are tagged `R` (own target) / `Z` (Z source). `GOW_DK_DIAG_NOFILL=1` (diagnostic, wrong picture) gives mesh-stage draws a
1x1 scissor: their time is then the vertex stage's. Summaries: `port/sh7/gsgpu.py <log> [w0 w1]` (per kind, per frame:
ms, spans, fragments, vertex invocations, ns / vertex), `port/sh7/gputime.py <log>` (GOW_DK_GPU_TIME per vertex stage).
**Console m1** (update_sh13t = update_sh12c + the tools, handheld, fight windows 35-60; port/sh7/m1): GPU busy ~19-20
ms per fight frame (1b, DK_GPU_TIME); with GS_GPU_TIME=2 (1x, ~10 % slower) per frame:
| kind | ms/f | fragments | vertex inv. | note |
|---|---|---|---|---|
| mesh TIFLM (textured, alpha-test fail pass) | 9.41 | 991 K | 168 K | NOFILL: 4.30 ms, 142 K vertices |
| mesh WM / TILM / M / TIFL | 1.33 / 1.31 / 0.56 / 0.13 | 35 / 219 / 140 / 22 K | 27 / 10 / 11 / 10 K | NOFILL: 1.23 / 0.72 / 0.42 / 0.34 |
| barrier runs AV / TXV / TRAVFL / TRVFL / BV / DV | 0.92 / 0.78 / 0.77 / 0.47 / 0.38 / 0.15 | 0.22-0.45 M each | - | ~410 barriers / frame |
| other plain draws TRFL / draw / TIBL | 0.76 / 0.36 / 0.11 | 612 / 559 / 33 K | - | |
| shuffles R / plain / RZ | 0.89 / 0.75 / 0.40 | 448 / 448 / 224 K | - | 2.0 ms, ~1.7-2 ns / fragment |
| present span | 3.2 | 1.35 M | - | scale + present ~0.6 ms, the rest GPU idle before the next list |
So the mesh draws are ~12.7 ms, about 7 ms of it vertex stages (~30 ns per vertex invocation; ~2 x the frame's unique
vertices: the alpha-test fail pass draws every two-pass batch again) and ~5.5 ms fragments (~5 ns per mesh fragment
against ~2 ns for the full-screen passes). **Why the mesh fragments are slow:** every GPU mesh draw ran the *uber* fragment
stage. `meshFsKeep()` (gpu-glow, a GL linker work-around: the mesh variant's fragment text gets a `gsMeshMain` wrapper and
a never-taken tail) was on on the Switch too, and that text is not in the deko3d table, so each mesh variant missed
(`[gs-dk] no deko3d build of draw variant key=205425 / 203425 / ... (uber used)`: the pass-1 / pass-2 keys of the
alpha-tested textured batches) and drew with the uber stage (`[gs-dk-gpu-prog]` p21 / p22 / p25 ...: fragment hash
15705cb0, the uber). **Change (ext, next commit):** `meshFsKeep()` is false under PS2X_DK (uam compiles each stage on its
own, the work-around is GL's); the mesh variants then use the specialised fragment stages the table has, as the PC does.
No change on the PC.

**Console m2 (milestone, update_sh13 = ext 43706d1 vs update_sh12c, handheld, port/sh7/m2, montages port/sh7/m2_1b.jpg /
m2_1b2.jpg looked at: correct)**: all ACCEPT ok; variant misses 74 -> 2 per run; fight 50.1 / 48.7 fps vs 44.0 / 45.4,
gameplay 53.6 / 53.6 vs 52.4 / 53.0; GSThread 14.6 / 14.5 vs 17.8 / 17.5 ms/f (the GS thread's ring / pool waits for the
GPU 2.4 s -> 0.3 s per run), GSWorker 18.8 / 19.4 vs 20.6 / 20.1. GPU per fight frame (1y, DK_GPU_TIME): busy 19.8 ->
17.7 ms, draw 17.0 -> 14.8 (fam 8 3.27 -> 2.83, Skin / Lit 3.28 -> 2.76, 12 1.95 -> 1.73, 11 1.36 -> 1.00, 17 1.08 ->
0.54). PC exact (port/sh7/checks1.out, the PC paths are unchanged). **update_sh13 is the default.**
1x `GOW_GPU_MESH_SEGSUBMIT=1`: fight 51.0, GSThread 13.7 ms/f, GS-thread GPU waits 0 (segment submits 441 per run): no
fps gain outside the fight's spread from one run; worth a paired check (the waits are gone) before making it default.
**What is left on the GPU** (17.7 ms per fight frame): plain GS draws 4.6 ms (barrier runs ~3.5 of it, ~410 barriers /
frame), mesh vertex stages ~6-7 ms (about twice the frame's unique vertices: the alpha-test fail pass draws each two-pass
batch again with the same vertex stage), mesh fragments, shuffles 2.1 ms (~1.8 ns / fragment, like the other full-screen
passes). Next levers, by size: (1) the fail pass's vertex work: pass 1 stores each vertex's outputs (x, y, z, colour,
STQ: 32 bytes) in a per-slot region (slot word 93 = region base - pool base; a command's vertices are contiguous in the
pool, so the region index is base + (id & 0x7FFFF)) and the fail pass draws them with the plain vertex stage (its
gl_Position formula is the mesh stage's, gow2-gpu23) through a remapped index list: up to ~3 ms; (2) Maxwell colour / Z
compression for render targets (deko3d allocImage has no DkImageFlags_HwCompression; lossless, but the comptag life of
images re-initialised inside 32 MB chunks must be checked first) against the ~2 ns / fragment of the full-screen passes;
(3) the barrier runs (`GOW_DK_NOBARRIER=1` diagnostic to size them on the console).

## 19. Fail-pass vertex reuse, exact barrier runs, barrier / SEGSUBMIT sizing (agent gpu-sh8, 2026-11-23)
**Fail-pass vertex reuse (`GOW_GPU_MESH_FREUSE`, default on; ext gow2-sh 996f53e).** An alpha-tested GPU mesh batch with
AFAIL != KEEP is drawn as two passes over the same indices (pass draw, then the fail draw); the fail draw ran the family's
vertex stage again (~half of the mesh vertex time, s. 18). Now:
- at submit, a command of an alpha-tested state with AFAIL != KEEP gets an **output region** of `nVerts + extra` entries in a
  ring of kOutVerts = 2^18 entries of 3 rows (48 bytes) after the slots in the mesh storage buffer (word 6029312 =
  gsmesh::kGpuWords, +12 MB); slot word 93 = region base - the command's pool base, so a vertex's entry is word 93 + its
  pool vertex (a command's vertices are its pool range, each with one tag). The ring is filled forward; a pending draw
  holds at most a quarter (else it is flushed first); entering a quarter waits for the GPU serial of the list that last
  drew from it (meshOutQuarterSerial, set at flushPending, as the slot quarters);
- the pass draw uses the family's **store stage** (`#define MESH_STORE 1` after the MESH_FAM line; draw-variant key bit 29,
  its uber fallback = the family uber key with bit 23 clear): main() ends by writing gl_Position x y z, vCol, vSTQ, vUV
  (`mo4[]`, a writable view of binding 3; gl_Position.w is always 1, vColFlat = vCol, vUVClamp is constant);
- then a **storage barrier** (deko3d `dkStorageBarrier`: DkBarrier_Primitives + shader / image cache invalidate; GL:
  glMemoryBarrier(SHADER_STORAGE)) and the fail draw as one draw of the whole batch with the **replay stage**
  (kVsMeshHead with `MESH_REPLAY` + kVsMeshReplayMain, family id kMeshFamReplay = 30): the stored bits as its outputs.
  Not for split / wrap-group / barrier-run / traced draws or VCHK=4's checked ones; a family whose store stage does not
  build draws as before. `[gs-hw-mesh] fail-pass reuse draws N (indices), fail draws without it M`.
deko3d table: 15 store stages + the replay stage (1 KB, 16 GPRs), 126 shaders. tools/switch/dk_shaders.py builds the
same texts (mesh_store_text / mesh_replay_text). VCHK=3's debug stage patches meshSkin's `cb` line by its last
occurrence (meshOutAt in the head has the same text).

**Barrier runs of own-pixel reads (`GOW_GS_HW_RUNEXACT`, default on; ext a77b5f0 / d38899d).** Console c1: ~386 of the
~415 barriers per fight frame are barrier-run barriers (drawRuns: a barrier before a triangle whose vertex box meets a box
of the current run, closed intervals), and `GOW_DK_NOBARRIER=1` (diagnostic) gave GPU busy 14.8 / 15.5 ms per fight frame
against ~17.7 with them. For batches that read the target only at the pixel they write (DATE, shader blend, Z alias; not
texSelf, which samples anywhere) two triangles now meet only when they may share a sample: the host-pixel boxes of the
sample centres they can cover (`ceil(v * scale - 0.5 - 1/32)` .. `floor(v * scale - 0.5 + 1/32)`: the margin covers the
GPU's 1/256 snapping) overlap, and they are not a shared-edge pair (two bit-identical vertices, third vertices more than
1/64 host pixel on opposite sides: GL / Maxwell rasterise a sample on a shared edge for exactly one of them). A triangle
covering no sample centre joins any run. `[gs-hw-mesh] ... barrier-run triangles joined without a box barrier N`.

**PC checks** (port/sh/bin8 = 996f53e, bin9 = a77b5f0, bin10 = + VCHK patch; port/sh8/checks_t*.out): s1 KEYCHK 0, chain-
stream check 0 bad, VSTATE only the known k4 / k5 931 / 933 / 934; SETCHK 0 bad; VCHK=3 (bin10) 2.25 M vertices 0 bad, real compile 0 bad; VCHK=4 19.4 M
vertices 0 bad (38 keys); tee RAWCPU=1: reuse 5 / 121 nonzero max 10 (tee_sh8s3), reuse + RUNEXACT 10 / 121 max 11 and the same binary with RUNEXACT=0 10 / 121 (tee_sh8r0), all
<= 0.04 % px (tee_sh8r1; the base's residual: sh7 6 / 121 max 14, earlier up to max 29), ~53 k triangles / 10 s joined
without a barrier on the PC fight; fail draws without reuse 0.

**Console c1 (update_sh13 = the default, paired, port/sh8/c1)**: 1b fight 53.1 / 51.6, gameplay 53.9 / 53.3; 1x
`GOW_GPU_MESH_SEGSUBMIT=1` fight 51.2 / 49.9, gameplay 53.8 / 53.4 (GS-thread waits 0, but not faster): **SEGSUBMIT stays
off**. 1y NOBARRIER + DK_GPU_TIME: fight 53.2 / 51.1 (same as 1b: the fight was not GPU-bound in these runs; GSWorker
17.5-18.8 ms/f).

**Console m1 (update_sh15 = ext d38899d: reuse + RUNEXACT, md5 bde655f9, vs update_sh13, handheld, port/sh8/m1)**: ACCEPT
ok; reuse ~42 k fail draws / 10 s in fights, 0 without it; barriers 341 / 355 per fight frame (default 409 / 415); fight
48.0 / 44.7 vs 47.2 / 48.1 fps, gameplay 53.9 / 53.6 vs 53.8 / 53.6. **Not adopted**: run1b_2 had 221 GS-thread ring
waits (2.45 s; pool segment waits only 10, the default's runs ~50 / ~0.4 s) and GSThread 18.3 ms/f: the **output-region
ring laps too fast** (each command reserves nVerts + extra entries, ~60-170 k a fight frame, against 2^18 entries: a
quarter comes back within ~1-2 frames and meshReuse waits for the open list). Next: a larger ring (2^20 entries = 48 MB)
or smaller entries (colour packed to one word once every family's colour is proven 0-255 integers: 32 bytes), or regions
only for commands that are drawn as two passes; then the same milestone again.

## 20. Z rounding across paths (menu braziers), fail-pass ring 2^20 (agent gpu-sh9, 2026-11-23)
**The fault** (docs/pcsx2-compare.md finding 3): on the load-menu backdrop the braziers / columns looked chrome-like with the
GPU mesh path (bit 0x100, family 8 alone reproduces it), right on the exact path. Every vertex check passed on that route
(CHECK, KEYCHK, VSTATE, VCHK=3, VCHK=4: the mesh vertices are right); `GOW_GPU_MESH_CPUIF` 2 (alpha test) or 4 (blend) and
`GOW_GS_HW_RAWCPU=1` hid it. The tee trace of a menu present (port/sh9/tracecmp.py) showed the object drawn as two layers
over the same triangles: layer 1 (alpha 0x44) a **raw** batch of another kind, layer 2 (alpha 0x01, ZTST GEQUAL, AFAIL
RGB_ONLY) a family 8 mesh batch that rasterised but wrote nothing.

**Root cause**: the Z -> depth conversion rounded differently per path. The raw / pulled stages (zUnit) round z / zmax to
nearest; the CPU path (convertVertex: `float(double(z) / zmax)`) and the mesh stage (meshOut, told by slot word 87) used
the GS thread's rounding mode, the EE's MXCSR / FPCR, toward zero in the menu. The mesh layer came out one ulp below the raw
layer and failed GEQUAL. Exact path: both layers raw; RAWCPU=1: both on the CPU: they agreed. The fight tee runs with RAWCPU=1
and so never saw it.

**Fix (ext gow2-sh 5959401)**: Z always rounds to nearest, in every path and mode: `gsZUnit` (the CPU twin of zUnit, bit
for bit; `port/sh9/zunit_check.py`: every Z16 / Z24 value and 18.9 M Z32 samples equal `float(double(z) / zmax)` rounded to
nearest) in convertVertex, rawDepth and the VCHK / RAWCHECK references; `gsOneMinus` (1 - z to nearest) for the inverted
depth (draw's flip, the references); meshOut's Z = the nearest quotient (its toward-zero step removed), 1.0 - z. X / Y are
exact in either mode (1/16 steps), colours / STQ are passed through. deko3d table regenerated (bc23104, 126 shaders, 0 failed).

**Fail-pass ring (ext 46c8640)**: kOutVerts 2^20 entries (48 MB after the slots; 2^18 lapped in 1-2 console fight frames,
s. 19), and no output region for ATST NEVER / ALWAYS (one draw: alphaPlanFor's FailOnly / PassOnly).

**Checks** (PC bin12 = 46c8640): menu route (`port/pcsx2cmp/menucheck.sh bin_sh12`, port/sh9/menu12.out): brazier crop as the
exact path, CHECK 1.17 M vertices 0 bad, KEYCHK 0, VSTATE only k18's known 931 / 933 / 934, VCHK=3 1.74 M vertices 0 bad
(real compile 0), VCHK=4 10.9 M vertices 0 bad (20 keys), **tee without RAWCPU 17 / 17 menu shots 0 px**. Fight route:
port/sh9/checks1.out (s6 = the fight tee without RAWCPU, new).

## 21. Render-target compression; the barrier runs are already minimal (agent gpu-sh10, 2026-11-23)
**Measured first (console c1, update_sh17, port/sh10/c1).** Fight: GSWorker 17.4-21.4 ms/f (idle ~7 %, a flat profile:
clipTagsT 5.2 %, tpart::run 4.1 %, pathA 4.1 %, meshu::tag 3.9 %, tclip::strip 3.7 %, memmove 3.0 %, nothing above), GSThread
14.3-16.1 ms/f, GPU busy 17-19.5 ms/f. Both the worker and the GPU sit near the frame time; the fight fps spread is +-4 (47.0 /
52.4 / 42.9 for one package). GPU per fight frame by kind (1x, `GOW_GS_GPU_TIME=2`, windows 19-39): mesh TIFLM 8.4 ms with
**2.0 M fragments** (991 K before the Rhodes hall was drawn), present 2.0, TILM 1.3, shuffles 2.1, barrier-run kinds AV 0.9,
TXV 0.8, TRAVFL 0.5, TRVFL 0.5, BV 0.35, DV 0.1, plain TRFL 0.8.

**Render-target compression (`GOW_DK_COMPRESS`, deko3d only, default 3; ext gow2-sh 5b5b9ce).** Bit 0 colour, bit 1 depth:
images allocated without pixels (glTexImage2D(..., nullptr): render targets, depth buffers, the CLUT / present targets) of at
least 512 KB in RGBA8 or ZF32 get `DkImageFlags_HwCompression` (Maxwell C32_2CRA / ZF32_2CZ kinds; DEPTH32F_STENCIL8 and the
integer formats never). The compression state lives in the comptag lines of the memory, not in the image, and images share
32 MB chunks (`imageAlloc`): a new image may sit on lines an older compressed image left compressed, and writes through the
generic (uncompressed) kind of a later image on the same memory do not update them. **Clear-on-allocate rule**: `allocImage`
clears a compressed image as a whole render target right after placing it (`clearNewImage`: bind, full scissor, clear colour
0 / depth 0, a fragment barrier with the texture cache invalidated, the bound targets / viewport marked dirty), before
anything else reads or writes it; a clear is a ROP write of every tile, and every compressed image starts and ends on a big
page (dkImageLayoutGetAlignment), so no comptag line is shared with a neighbour. Readbacks are GPU copies (through L2, which
decompresses); the swapchain image already was compressed (decompressed by dkQueuePresentImage). `[gs-dk-img] ... compressed=N`
counts them (13 per console run). PC unchanged. Console A/B (c2, m1; `GOW_DK_COMPRESS=0` vs on in the same package):
gameplay 53.8 / 53.8 / 53.8 off vs 54.2 / 54.5 / 54.6 / 54.6 on; fights within the route noise; the full-screen passes and
shuffles kept their per-frame GPU time, so the gain is small. No visual fault (montages c2_1b / m1_1b). In the default since
update_sh19.

**Barrier runs: layering does not remove any (PC diagnostics `GOW_GS_HW_TEXSELFLOG` / `TEXSELFSUM` / `RUNSIM`).** The
texSelf runs are three kinds: the glow blur (target 152, 256 x 256, eight 32-px strips per pass at u = x - 0.25 / x + 0.75,
bilinear: each strip reads one column its neighbour wrote and the two halves of a strip read each other's pixels, so every
barrier is a real read-after-write), and the T8H fog-alpha pass (reinterpreted own target, 16 sprites, nearest, u = x). A
read-footprint rule (texel box +-1 against write boxes, both ways) gives the same count as the box rule for all of them.
`GOW_GS_HW_RUNSIM=1` also places every barrier-run batch's triangles in **layers** (a triangle goes after the last layer
holding an earlier triangle it conflicts with: a shared sample for own-pixel reads, the footprint rule for texSelf, a shared
GS pixel for the T8H pass; one draw per layer through an index list, a barrier between layers; never more barriers than the
greedy runs): fight windows gave exactly the greedy count for every kind (Z alias, shader blend, DATE, glow, T8H): the
triangles of these batches form one conflict chain each (geometry of the T8H / Z-alias sprites not looked at), so the barriers are the minimum for an
exact picture. The layered draw was written and removed again (an O(n^2) pass on the GS thread for nothing). What is left
for these kinds is the barrier's own cost (`DkBarrier_Fragments` + texture-cache invalidate with wait-for-idle).

## 22. Who limits the fight frame: the worker; the fail draw's fragments are not the GPU's cost (agent gpu-sh11, 2026-11-24)
**Console c1** (update_sh19 = the default, handheld, port/sh11/c1, phases `1b 1x 1y`): 1b sampler on GSStage + GameThread
(`GOW_PC_SAMPLE_THREADS=GSStage,GameThread`), 1x `GOW_GS_GPU_TIME=2`, 1y the same + `GOW_GS_HW_FAILGT=1` (inexact
experiment: the fail draw tests GREATER, so the pass draw's own fragments are rejected by early Z instead of shaded and
discarded: the upper bound of any exact fail-draw fragment skip). Fight 46.3 / 52.1 / 47.0 fps (route noise), GSWorker
19.8 / 17.9 / 19.6 ms/f, GSThread 16.2 / 14.5 / 15.3.
- **Fail draw fragments (task a)**: FAILGT cut TIFLM's fragment shader invocations 1856 K -> 1319 K per fight frame (-29 %:
  ~540 K re-shaded passing fragments), but TIFLM's GPU time did not drop (8.14 -> 8.49 ms/f, its vertex invocations 138 K ->
  170 K: other content; at the fight's ~15 ns / vertex that is +0.5 ms, so the 540 K fragments were worth <= ~0.2-0.6 ms).
  The fail draw's discarded fragments are cheap (the shader exits at the alpha test's discard; Maxwell already runs the
  fail draw early-Z, it writes no Z). An exact skip would also need a per-pixel primitive id (MRT; gs_dk has one colour
  target and the two-pass batches use dual-source blending): **not worth building**. Early Z for the *pass* draw is not
  possible exactly (Z write + discard is late Z; a stencil pre-test is late too). TIFLM's cost is its vertex stage and the
  ~1.0 M fragments of the pass draw, not the fail pass.
- **The GPU is not the limit**: 1y ran slower (47 vs 52) with *more* GPU idle (present span 4.3 vs 2.1 ms/f, the idle
  before the next list), as sh8's NOBARRIER run (-3 ms GPU, no fps change).
- **The worker is**: GSWorker job 94 % of the wall clock (idle 1.4-1.7 ms/f = the EE kick round trip), GameThread waits
  8.6 ms/f (40 %, guest_wait 1.7-2.0 s / 5 s: the EE waits for FINISH, i.e. for the worker), **GSStage is 83 % idle** (busy
  3.7 ms/f: its loop 1.1, processGIFPacket 0.47, SubmitMesh 0.28; core 3), GSThread 14.5-16.2 ms/f (core 0). So the frame is
  the worker's ~20 ms; core 3 has ~17.9 ms/f and core 1 ~8.6 ms/f free.
- Worker by stage (sh10 m1 1y, `port/gpu12/stages.py`, ms/f of 20.6 busy): GPU-mesh worker side 6.8 (meshu::tag 0.89, packAll
  0.58, mesh::finish 0.53, mesh::tag Skin / Lit 0.47 / 0.41, meshu::finish 0.33, stripPos 0.47, tagDefer 0.25, KeyTab 0.15,
  ...), CPU kernels 4.1 (clipTagsT 1.21, tpart::run 0.94, tclip::strip 0.71), set-up 2.45 (pathA 0.91, tagT 0.60, pro 0.59),
  unpack 1.97, runUnlit bodies 1.75, VIF walk 1.31, output 1.19, glue 1.06. The mesh misses' pool / index writes into GPU
  memory are small (~330 misses, ~18.5 K new vertices = ~0.6 MB per fight frame): deferring them to the stage saves < 0.2 ms.
- **What is left (task b)**: no single worker item is above ~1.2 ms/f; the only lever of several ms is a **second executor**
  on core 3 (GSStage's idle 83 %): profile.md s. 12's schedule simulation assumed ~35 % of core 3 free (-3 .. -8 % with the
  footprint hazards); with a nearly free core the bound is its "whole free core" case (-20 .. -24 % before cross-core costs,
  ~2 runs in flight: consecutive runs share the header buffer's bookkeeping words 0.x / 69 / 79-85, input slots repeat every
  3 runs). Needs: per-run footprint (input region + header buffer + the words each kind writes), a second VU1 state / scratch
  on the helper, results committed in run order (the stage stream, the mesh ring / pool / KeyTab, the VU1 state carried by
  the next run), and the exactness checks (VSTATE / KEYCHK / chain-stream) on the split. Not started (gpu-sh11 measured only).

## 23. A second run executor on core 3: the dependency / commit rule, and its bound on today's run stream (agent gpu-sh12, 2026-11-24)
**What the executor must keep identical.** A run reads and writes the VU data block (its input region: [0, 246),
[341, 587) or [682, 928) by TOP + entry pc 0x00 / 0x18 / 0x30, rotating every run; its ITOP header buffer [itop,
itop + 95) at 246 or 587; the scratch 928..1023, written before read in every run; CarryK, never written), the GS stage
stream (its GIF / mesh-command packets, after the earlier runs' and the VIF walk's DIRECT / PATH output), and on the
mesh path the worker's mesh store: the ring (a run's command is reserved at `S.ringPos` in mesh::begin with the
largest size, its per-tag constants written straight into it, and `ringPos` advanced by the real size in finish), the
key table (find / put by content hash), the pool segments (vUsed / iUsed, nextSeg's back-pressure), `S.seq`, the
quarter / generation bookkeeping. Every one of those store operations depends on the previous run's: the next run's
ring position is known only after the previous run's finish, the key table's hit or miss decides whether pool space is
taken. So the GPU command stream is bit-identical only if every mesh run's store operations happen in run order.

**The rule (two runs in flight at most; run k on the helper, the worker continues with the gap and run k + 1):**
1. *Footprint*: run k + 1 may run while k runs only if F(k + 1) and F(k) are disjoint (input regions never collide:
   they rotate; header buffers collide when both runs draw the same object), and the gap's UNPACKs wrote nothing into
   F(k). Kinds 254 / 255 (layouts over all of qw 0..927), 3 / 31 (the clipper writes outside F), and MSCNT runs
   conflict with everything. The scratch must be per executor (a private VU image for the helper, or its own scratch
   window): two runs in flight both use 928..1023.
2. *Commit in run order*: each run is split into a body (VU-data work, private outputs) and a commit (the mesh store
   operations above, the stage packet append, the copy of the private VU writes back); commit(k + 1) starts after
   commit(k). For the mesh families this needs the ring reservation and the constants moved out of mesh::begin / tag
   (constants into a per-executor buffer, reserved and copied at the commit) and find / put / pool / seq / ringPos in
   the commit (on a miss it packs from the run's VU image, which the footprint rule keeps intact until then).
3. *Speculation on the header (the only form with a gain, below)*: run k + 1 of the same object starts against the
   header as it was before run k (a snapshot in its private image); when k ends, if k left every header value as it
   was, k + 1's inputs were exact and its header writes are applied; else k + 1 is discarded and re-run after k. A
   discarded run must have done nothing irreversible: no store operation before its commit (rule 2), no write to the
   shared VU data, no stage bytes.
4. Everything else a run touches must be per executor or immutable: `vu1pkt::g_game` (MainState, PartState, counters),
   the families' TLS run state (already thread_local), `sv::resolveStreams`' scratch, the classify / loop caches, the
   stats counters (port/par1/globals.sh lists the mutable globals of the run path).

**The bound, measured on the live stream** (`GOW_VU1_PAR2SIM=1`, ext gow2-sh, `ps2_vu1_pkt_par2.inl`: per run its time,
the worker time since the previous run, F, whether it moved `S.seq` (a mesh run), the gap's UNPACK addresses, and
whether the header's values changed; rule 1 + 2 scheduled online for helper cost M x T and commit share C of a mesh
run's T; gaps > 30 us are the worker waiting for the EE and close the schedule). PC fight (port/sh12, s2, 10 s windows,
~1.45 M runs, 1.28 M of them mesh runs; serial busy ~3.3 s of the 10 s on the PC):

| pairs k-1 / k | share |
|---|---|
| same header buffer | 76 % |
| a whole-memory kind (k3 52.6 K, k255 13 K, k31 3 K runs per 10 s) | 6 % |
| same input region / gap write into F(k-1) | 0 / 0 |
| free | 18 % |

| rule | M 1.0 | M 1.3 | M 1.5 |
|---|---|---|---|
| 1 + 2 (footprint, commit in order), C 0.10 / 0.25 | -2.7 % | 0.0 % | +1.6 % (slower) |
| 1 + 2 + 3 (header speculation, a changed header = conflict: 39 % of the runs change their header's values) | -13 % | -8 .. -9 % | -5 .. -6 % |

M is the helper's slowdown from reading data the worker unpacked on another core: 1.5 (GoW1's PS2X_VU1_ASYNC) and
2.8 for the VIF part (the VIF pre-decoder) on this console (threads.md). The table is before the hand-off cost (~450 K
of 1.45 M runs go to the helper: ~600 cross-core hand-offs per fight frame, a run is ~5-10 us on the console) and
before the re-runs of rule 3's misses (the simulation knows which runs change their header; a real executor finds out
after the run). The old -20 .. -24 % (vu1.md Optimization 7) is the footprint rule at M 1.0 on recordings without the
mesh store; with the mesh path every mesh run's store operations are serial, and the footprint rule alone gives
nothing at a realistic M.

**Decision: not built.** The only form with a gain (rule 3, -5 .. -9 % of the worker's busy time at M 1.3-1.5, before
hand-off and re-run costs: about 1-2 fps in fights) needs all four parts: a private VU image per run in flight with
copy-in / copy-out, header value validation and re-runs, the mesh store operations of every family moved into an
ordered commit (mesh.inl, mesh_unlit, mesh_wind, mesh_part, mesh_strip / stripa, mesh_tex, mesh_lx, mesh_gen: each
reserves and writes the ring in its own begin / tag), and every mutable global of the run path made per executor. The
gain is within the console's fight-route noise (+-4 fps) and smaller than the risk to exactness. If it is ever taken
up: measure M first on the console (the helper re-running a copied run on its private image and discarding the
result, which needs part 4 done), then the commit split (part 2) on its own in serial mode, where VSTATE / KEYCHK /
chain-stream must stay identical.

## 24. Key-table misses by cause; expired keys rehomed, full table keeps live entries (agent gpu-sh14, 2026-11-24)
**Console worker by line (update_sh19, sh10 m1 run1y, fight 105-330 s, `port/sh14/lines.py`: addr2line -i, first frame
outside headers / sse2neon)**: flat. No source line is above 0.16 ms/f; the hottest lines are unpack loads / stores
(`unpackFastT` ~1.9 ms/f in all), `nrm()` (ps2_vu1_native.h:891, 0.44 ms/f summed over every caller), sse2neon loads.
Outputs `port/sh14/w1y_{func,line,outline,pair}.txt`.
**Miss census (PC, `GOW_GPU_MESH_MISSCENSUS=1`, port/gen/runs/sh14cen, fight, per 10 s report, Skin / Lit / unlit / wind
share one KeyTab)**: ~1.11 M finds, ~826 K hits, ~285 K misses, of which **~160 K expired at age 5** (one generation past
kHitAge = 4; age 6 ~33 K, 7 ~0.2 K, 8+ ~1.5 K), lost to a full clear at age <= 4 ~10 K, keys last put 16+ generations
ago ~30 K, new keys ~40 K. The pool advances ~2.3 segments per fight frame (particles and the uncached families fill
it), so a static run's entry is about 5 generations old when it is looked up again: it misses about every fifth frame,
and its records are still intact (a segment of generation g is rewritten at g + kPoolSegs).
**Change (ext gow2-sh 8174e07, PC build only)**: `KeyTab::rehome` (GOW_GPU_MESH_REHOME, default 7, 0 = off): find
remembers an expired matching slot; the miss site (mesh / unlit / wind finish) calls rehome first, which copies the
entry's pool records (wind: + its corner records) and indices from the old segment into the current one (nextSeg first
if needed, as a miss), sets pgen = now and returns it as a hit. The indices are relative to the batch's first record,
so they copy as they are. `KeyTab::full` (GOW_GPU_MESH_KEEPLIVE, default on): a full table re-puts its live entries
(age <= kHitAge) in a fresh generation instead of dropping them all. The `[gpu-mesh]` line shows `rehomed N (records M)`.
Expected: misses -70 % (the packing / finish / pool-write share of the worker, ~1.5 ms/f on the console, then mostly a
copy).
**Checked and measured (agent gpu-sh15, 2026-11-24; in the default since update_sh20)**. PC (`ONLY=12356m port/sh14/checks.sh`,
port/sh14/checks1.out / checks2.out): KEYCHK 0 differing (5.2 M hits, rehomed hits included), chain-stream 0 bad, VSTATE
only the known k4 / k5 / k18 qwords 931 / 933 / 934, VCHK=3 4.4 M vertices / SETCHK / VCHK=4 7.1 M vertices 0 bad, tee
RAWCPU=1 0 / 121 twice, tee without RAWCPU 0, 1 (max 1, 0.0004 % px), 0 of 121 (the known intermittent residual, not worse),
menu 0 bad, menu tee 0 / 17 (the brazier crop numbers ~10 / ~7 against L3 are the fires being drawn, as menuref L4).
PC fight `[gpu-mesh]` per report: ~100 K misses of ~540 K runs (census run) -> ~8-10 K of ~260 K, rehomed ~90-106 K
(~6 M records copied). Console m1 (update_sh20, port/sh14/m1, `M 1b Pb Pb 1b 1x 1y`, `port/sh/sum.py`): misses per 5 s
~3-10 K with rehome vs ~63 K with `GOW_GPU_MESH_REHOME=0` (1x); fight 51.9 / 52.4 / 49.9 fps vs update_sh19 49.8 / 50.5,
GSWorker 17.8 / 17.8 / 18.6 vs 18.7 / 18.5 ms/f; 1x (keep-live only) 52.0 fps / 18.0 ms/f; gameplay unchanged (~54.3).
So the gain is real but small (~0.5-0.9 ms/f of worker, +1-2 fps in fights, inside the route noise of single runs): a
miss's packing was cheaper on the A57 than the PC census suggested, and a rehome's record copy is not free.
Micro items left (assessed, not done): `nrm()` on values already clamped (pathA / pro / tagT): each nrm is 3 NEON ops
and a blended register keeps raw lanes outside its mask, so only per-lane-proven cases may drop it; total nrm time
0.44 ms/f over every caller, the redundant part well under 0.1 ms/f.

## 25. The tee residual: forced flushes split two-pass batches (agent gow2-cmp3, 2026-11-24, PC)
Ext branch `gow2-cmp` (worktree `ext/PS2Recomp-cmp`, on gow2-sh f93ac7d), scripts `port/cmp3/` (`pcbuild.sh`, `tee.sh`,
`checks.sh`, `hashcls.py`, `align.py`, `crop.py`).

**The fault**: the fight tee without RAWCPU (and with it) showed 0-2 of 121 shots differing, 4-155 pixels on character
edges, max up to 17, at varying presents. A shot every 50 presents sees ~1 / 50 of the faults: with every present compared
the base differs in ~50-90 presents per run (t2 / t3), and per draw in ~250-350 presents (most never reach the screen).

**Tools (debug only, all with `GOW_GPU_MESH_TEE=1`)**:
- `GOW_GPU_MESH_TEE_SHOTS` takes ranges (`6000-12000`); `GOW_GPU_MESH_TEE_PRESCMP=1`: every shot is compared in the process
  (`[tee-pres] p= px= max= box=` in GL rows), only differing shots are written (`gs_shot_<p>_mesh1.ppm` / `_tee.ppm`).
- `GOW_GPU_MESH_TEE_GPUHASH=1`: after every batch draw a compute pass hashes the draw's colour target (RGBA and RGB) and
  depth buffer on the GPU into a per-draw slot (no CPU wait; one read per shot); at present the two renderers' draw streams
  are aligned (a batch drawn as more draws in one renderer is skipped over) and the first draw after which the target
  states differ is printed with its state (`[tee-hash]`; `port/cmp3/hashcls.py` classifies the origins = mismatches whose
  previous present matched). It costs ~half the PC frame rate and does not hide the fault (the old per-draw readback trace,
  `GOW_GPU_MESH_TEE_TRACE`, ran at ~0.1 fps and caught none).
- `GOW_GPU_MESH_TEE_VCMP=1`: the tee keeps each mesh command's CPU expansion from submit (by `Cmd::seq`); the mesh renderer
  expands it again when its GS thread consumes it (where pool / slot data go to the GPU) and compares (`[tee-vcmp]`).
  **14.4 M commands, 0 bad, 0 missing**: no race between the worker and the GS thread on the command data.
- `GOW_GPU_MESH_TEE_AUTOTRACE=<n>` (+ `_D` / `_L`): a TRACE window a few presents after a PRESCMP hit (the faults are
  single-present events, so it mostly traces clean presents; kept for other uses).

**Root cause**: `submitMesh` flushes the pending mesh draw when a command would overrun one of its resources (the tag-slot
ring laps, a pool segment changes generation, more slots than a draw can name, the fail-pass region quarter) even in the
middle of one GS state's batch. The CPU path (the tee's reference, and the console's exact path) draws that whole batch as
one pass draw followed by one fail draw (alpha test with AFAIL != KEEP; RGB_ONLY in the fight: Kratos', enemies' bodies)
or as counting groups (adds first). Split, it became pass 1, fail 1, pass 2, fail 2: wherever triangles of the two parts
overlap, a part-2 pixel that passes lands over a part-1 fail pixel (or the reverse) in the other order. That is the edge
pattern on overlapping layers (straps on Kratos' arm guard), and it is timing dependent only through where the slot ring /
pool segments happen to lap. The per-draw trace slowed presents ~500x and
caught none in its windows.

**Fix (ext gow2-cmp, `GOW_GPU_MESH_SPLITCPU`, default on; `=0` old)**: at such a forced flush, when the command belongs to
the same batch and the batch is split-sensitive (`splitSensitive`: ATST other than NEVER / ALWAYS with AFAIL != KEEP, or
`meshWrapState`), the pending mesh commands are converted to CPU vertices (`meshToCpu`, while their pool / slots are still
valid), this command too, and the state's later commands join that CPU batch by gpu9's join rule: the batch's passes cover
it whole, as on the CPU path. To keep these conversions rare, a split-sensitive batch that starts in the slot ring's last
quarter starts a new lap right away (`GOW_GPU_MESH_EARLYLAP`, default on). Counters: `[gs-hw-mesh] ... split batches to cpu
N (slot lap N, pool generation N)`.

**Result**: Every present 6000-12000 compared (PRESCMP), PC fight route, `GOW_GPU_MESH=0x3FFF35`: base (t2 / t3) **94 / 47
differing presents**; with the fix (t4, t7) **1 / 1** (8 px max 8; 3 px max 1). The split conversions came almost all from
pool generation changes (t7: ~490 / 10 s, slot laps 0 with EARLYLAP); a generation change now flushes only when the
pending draw reads that segment (ext f9e3256, `GOW_GPU_MESH_GENFLUSH=1` = old), which also removes most of the plain
forced flushes (t2: ~330 / 10 s). Checks on bin8 (f9e3256): chain-stream 15.1 M segments 0 bad, KEYCHK 0 (5.2 M + 4.9 M hits), VSTATE only the known 931 / 933 / 934 qwords, VCHK=3 6.22 M vertices 0 bad (real compile 0), SETCHK 46 k 0 bad, tee RAWCPU=1 121 / 121 0 px; t8 (GPUHASH, every present): 3 differing presents (6 px max 1, one class-B present 8489 px max 51, 122 px max 1), split conversions 0, forced flushes 0. Still running when handed off: VCHK=4, tee without RAWCPU x2 (port/cmp3/checks8.out), menucheck (port/cmp3/menu8.out), then t9 = class-B experiment GOW_GPU_MESH_OPAQUEUV=1 (port/cmp3/t9.out, ext bcea959).

**Still open (per-draw hashes, invisible in almost every shot)**, both classes unchanged by the fix:
- A: the shadow-volume counting pass (family 11, FRAME mask ffff00ff = G only, COLCLAMP 0, `Cs * FIX + Cd`): the G counts
  differ after the draw in ~80 presents per run, both when the mesh path draws it (`meshWrapPlan` groups) and when it went
  to the CPU (`meshToCpu`); with family 11 off (`GOW_GPU_MESH=0x3FF735`, t6) the class is gone. Inputs equal (VCMP), so
  the batch's grouping / composition differs from the CPU path's somewhere (next: per-draw triangle list + group order dump
  at a GPUHASH origin of this class).
- B: two-pass batches (test 5360b) drawn whole in both renderers, colour and depth differ after the draw (~60 origins per
  run; families 0, 2, 8, 12, 13, 14, 16, 17): not splits, not the command data (VCMP), not the fragment text alone
  (`GOW_GS_HW_FSKEEPALL=1`, the mesh keep text on every variant, t5: same classes). Next: at an origin, dump the target box
  before / after in both renderers (a readback only for that draw: keep the last N draws' targets on the GPU by copy, or
  re-run with TRACE on the origin's present p, which is now known from GPUHASH).


## 26. The worker budget by what the work is; deferred vertex-stream UNPACKs (agent gpu-sh16, 2026-11-24)
**Budget of a fight frame on the worker** (update_sh19 / sh20, console; sources: sh10 m1 1y samples by stage = section 22,
sh14 m1 `[gsw-split]` / `[gpu-mesh*]` counters, the gpu13 KINDTIME table = section 11; ~2000 runs per frame, ~8.7 us per
run, GSWorker ~18-20 ms/f, idle 1.1-1.7 ms/f):

| what the work is | ms/f | scales with |
|---|---|---|
| VIF side (`[gsw-split]` vif_ms: walk 0.6, processVIF1Data 0.5, UNPACK expansion ~1.9-2.0, dispatch 0.25) | ~4.0 | the bytes unpacked: ~8 MB of qwords per frame, ~3/4 of them static REF data (the same every frame) |
| GPU-mesh worker side: tags (key hashing over the unpacked vertices, constants), finish, KeyTab, packing on a miss | ~6.8 | hits ~96 %: the hash reads every vertex of identical content |
| CPU kernels still on the worker (clip path clipTagsT 1.1-1.2, particles tpart 0.85-0.94, strip clip 0.64-0.71) | ~4.1 | content in view, the camera |
| set-up (pathA 0.8, tagT 0.55, pro 0.53, tagDefer 0.22, OnA 0.13, setupRows 0.13) | ~2.4 | per run / tag (matrices change every frame) |
| runUnlit bodies, glue (classify, runKind, VtxView), output (stage push / memmove) | ~4.0 | per run |
| idle (EE kick round trip, section 17) | 1.1-1.7 | the frame structure |

The categories that repeat identical content frame to frame are the vertex streams: their UNPACK expansion (~2 ms/f of
qwords nobody reads on a key hit) and the key hash over the expanded qwords. Everything else depends on per-frame
inputs (matrices, the view) or is per-run overhead.

**Options weighed.** (a) Whole per-draw command caching across frames: the command's constants come from the per-frame
header (camera / bones), identical only for a still camera: ~0 in fights. (b) VIF unpack / key prefetch on core 3 as a
pipeline stage: the worker would read core 3's output (the pre-decoder lesson, vu1.md "Fight levers": 2.0 -> 5.6 us per
run); only a key-sized hand-off could pay, and the key needs the source bytes anyway (cheaper on the worker than the
cross-core traffic). (c) Deeper EE / worker pipelining: the idle is 1.1-1.7 ms/f after gpu-sh6, and the FINISH sync
orders the flip (section 17): <= ~1.5 ms, a game-visible change. (d) **Do not expand what is never read**: a converted
run whose tags all hit never reads its unpacked vertex qwords (the GPU has them in the pool); the key can be taken from
the UNPACKs' source bytes (static model data in EE RAM, ~1/3 of the expanded size) instead. Chosen: (d).

**Design (ext gow2-sh, `ps2_vu1_pkt_lazy.inl`, `GOW_VU1_LAZY`: 0 off, 1 on, 2 on + poison; the Switch build's default 1).**
- *Records*: the walker (`vu1pktGameWalk`) records an UNPACK instead of expanding it when it writes whole lanes (not V3,
  not masked), CL >= WL, MODE 0 / 1, no wrap, inside one input slot, from EE RAM (an in-place chain's RAM segment on the
  worker's direct run: stable while the chain runs; join buffers and inline CNT bytes are expanded). A record keeps the
  UNPACK, its ROW and the bit mask of the qwords it would have written that are still its own ("live").
- *Writes*: any later whole-lane write takes its qwords out of every record (they would have been overwritten unread:
  "dropped"); a partial-lane write (V3, masked) materializes the records it overlaps first.
- *Readers*: everything that may read VU data materializes first. Whole-block readers (the general VIF loop's UNPACK, a
  non-direct VIF call, MSCNT, kinds 3 / 31 / 254 / 255, unknown kinds, declined runs, VSTATE / FAMCHK, the chain's end)
  materialize everything; the other typed kinds the records in their own input slot (section 23's footprint rule: input
  slot + header buffer + scratch; the latter two never hold records). The unlit families' runs (kinds 2 / 10 / 15 / 16 /
  17 / 12 = families 8 / 9 / 10 / 12) keep other slots' records and read their own as follows: the tag scan, the sphere
  and the tag qwords one qword at a time (touch: that vector of that UNPACK alone), the clip path / strip clip test /
  clipper copy / non-mesh loops everything.
- *Lazy key* (`meshu::lazyTag`): if every qword of the tag's range [a0, a0 + S n) is live in a record of this run, the
  key lanes absorb, per such record in order, its source bytes (two AES lanes, hashed once per record), its parameters
  (format, sign, mode, CL / WL, NUM, start relative to a0, bytes, ROW in mode 1), then the tag's shape as the raw key.
  The qwords are a function of exactly these (no other write reached them: they are live), so equal keys mean equal
  vertices; a hit reads none of them. The particle quad's vertices (a later particle run reads their outputs) are
  materialized alone after the key and run through the exact loop as before.
- *Hit*: setLast's vertex (the run's last) is materialized alone. *Miss* (and KEYCHK): everything materialized, then
  tag()'s data test the raw key did per vertex (kind 12's RGBA lanes > 0xFF; family 10's wide quad vertices) and the
  packing as before.
- *Proof modes*: KEYCHK on lazy hits (materialized vertices against the pool), `GOW_VU1_LAZY=2` fills pending qwords
  with a NaN pattern (a reader that skipped the materialization reads it: the tees / checks show it) and counts writes
  that reached a pending qword without taking it out of its record ("clobbered", must be 0).
- `[vu1-lazy]` every 10 s: records, deferred / dropped / materialized / touched qwords, lazy tags / hits / misses, the
  not-lazy reasons and who materialized everything (fa: FlushWhy index).

**Class B / A experiments (agent gow2-cmp4, 2026-11-24; every present 6000-12000 with `GOW_GPU_MESH_TEE_GPUHASH=1`,
`port/cmp3/hashdep.py <run.log>` = origins by family / test and which hashes differ)**. Origins per run (A = family 11,
B = two-pass 5360b): t8 base 28 / ~40; t9 `GOW_GPU_MESH_OPAQUEUV=1` 138 / ~110 (not the folded constants); e1
`GOW_GPU_MESH_FREUSE=0` 9 / ~37 (not the fail-pass reuse); e2 `GOW_GPU_MESH_TWOPASSCPU=1` (ext e01c879: every
two-pass / counting mesh batch as CPU vertices in the mesh renderer) 42 / ~205, now all `mesh=0` (not the GPU vertex stages);
e3 `GOW_GS_HW_RAWCPU=1` 45 / ~60 (not the raw / pulled stages); e4 `GOW_GPU_MESH=0` (both renderers on the same path) 0 / 2:
the same kind of draw (two-pass, PSMT8, depth differs) differs even between two identical renderers, rarely. Most B origins
(and all four e4 / e2 CPU-vs-CPU ones looked at) read PSMT8 / PSMT4 textures. e5 (ext 74e3a7e: the draw's decoded texture
and palette hashed too, `tx=` / `pl=`): equal at every origin. e7 (ext 4f433fc: `vin=<hash>/<n>` = the batch's input kicks
as the renderer received them, GSVertex x .. fog in order, CPU and raw runs alike; with TWOPASSCPU so the mesh batches are
kicks too): **the inputs differ at every A / B origin** (238 of 240 with a different vertex count, mostly more in the mesh
renderer), and **232 of 247 first mismatches are the last draw before a present** (t8 80 / 84, e3 104 / 109, e5 264 / 268,
e4 2 / 2).

**Cause of A / B: the tee itself.** `GSTeeBackend` forwarded each call as `a->X(); b->X();` without a lock, and the calls
come from more than one thread (the mesh commands / kicks from the VU1 / GS worker side, the present from the EE). A command
submitted while the other thread presented reached one renderer before the present and the other after it: the last batch
of that present (in the fight a two-pass or counting batch into the draw buffer of the next frame) was cut at a different
point in each renderer, so its pass / fail (or add / subtract group) order differed where its parts overlap. Mostly invisible
(the buffer is not the displayed one yet, and the next present redraws over it), sometimes shown (t8's 8489 px present).
Not a renderer fault: each renderer on its own draws what its stream says. **Fix (ext 922bbda)**: every tee call reaches both
renderers under one recursive lock (`GOW_GPU_MESH_TEE_NOLOCK=1`: as before). Debug-only code (PC tee); the normal path and
the console are unchanged. **Proof** (e9, bin14 = ext 922bbda, default switches, every present 6000-12000 with GPUHASH):
**0 differing presents, 0 per-draw hash mismatches** (the same route before: 84-278 per-draw mismatches per run). A kick-ring-full flush (`ringIdle`) was suspected too and kept whole in a trial (8a64723, reverted
ea7782a / f6cc585): it never fired on the PC fight route.

Still true for one renderer (not a path difference, not fixed): a present flushes the pending batch, so where the present
falls inside the next frame's first two-pass batch decides that batch's pass / fail order at its overlaps (timing dependent
on the console too). The GS draws primitive by primitive; both paths approximate that the same way.

**Results (PC, ext gow2-sh 2193453 .. 187c1da; port/sh16: checks.sh stages K / 3 / P, split.py; runs with the GS worker
`PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1`: without it the PC has no in-place chains and nothing is recorded).**
- Exactness: KEYCHK with lazy keys 0 differing (8.9 M unlit + 9.2 M Skin / Lit hits, sh16aK); tee RAWCPU=1 with the
  poison (`GOW_VU1_LAZY=2`) 0 / 121 (tee_sh16f3, prediction build) and 2 / 121 max 36 px 0.11 % on the first build
  (tee_sh16d3; the same build's LZ=0 tee 0 / 121: within the known intermittent residual, not proven either way);
  clobbered 0 in every poison run. VCHK / SETCHK / VSTATE / menu not run on it (the feature is off by default).
- What it removes (fight, per 10 s): ~900 K records, ~65 M qwords deferred, ~52 M of them dropped unread (81 %), 10.5 M
  materialized, 1.9 M touched one by one; lazy tags ~243 K (of ~470 K unlit-family tags; 141 K with particle-quad
  vertices, 35 K not covered), lazy hits ~228 K runs, misses ~2 K. Without the prediction (record only after a lazy-kind
  run) the typed Skin / Lit runs materialized their own records right away (216 M deferred, 54 M dropped).
- **Speed: slower.** Worker job per run in the fight window (`[gsw-split]`, windows 20-60, ~16.6 M runs each): LZ=0
  2.209 / 2.289 / 2.173 us (three builds: the PC's noise is ~4 %); LZ=1 2.733 (first form), 2.411 (fast path when
  nothing is pending in an UNPACK's extent), 2.411 (O(1) record removal; its own LZ=0 2.173: +11 %): vif 0.41-0.44 ->
  0.52 us, vu 1.77-1.85 -> 1.89 us per run. The ~62 qwords
  per run left unexpanded are worth ~0.06-0.09 us on the PC; the record / mask / coverage bookkeeping costs more (the
  unlit families are only ~24 % of the eligible qwords; Skin / Lit's ~55 % are not covered: V3-8 normals need
  lane-wise records). By the console's VIF / VU ratio (~4.6x / 3.8x the PC's per run) the A57 would gain ~0.4 us per run
  only if the overhead did not scale the same way; not run on the console (no default candidate).
- **State**: `GOW_VU1_LAZY` stays 0 on both builds (code kept, env-gated). To make it pay: (1) Skin / Lit (mesh::tag,
  qwords b+1 .. b+4; the normal's xyz from a V3-8 UNPACK: lane-wise live masks, materialization that keeps the w lane),
  which roughly triples the dropped share; (2) cut the per-run overhead first measured by a PC sampler on lazyTag /
  flushSpan / unpackSlow (each typed run's flushSpan and every eager UNPACK into a slot with records pay the mask work);
  (3) then one console run with `1x = GOW_VU1_LAZY=0` paired against it.

## 27. The worker's clip tests: what the CPU still runs, and the passes whose result is proved (agent gpu-sh17, 2026-11-24)
**What is still CPU work on the worker** (gpu-sh16's ~4.1 ms/f; console line profile sh10 m1 1y, port/sh14/w1y_func.txt):
`tv::clipTagsT` 1.09 ms/f (the clip path's cull loop 0x0cd8: per vertex its clip codes and the rejected triangles' ADC
words), `tpart::run` 0.85 (the particle program up to the cull test), `tclip::strip` 0.64 (the strip clip test of the
strip-clip runs, families 13 / 14) + `mesh::stripPos` 0.42 (Skin28 positions for it), the rest < 0.3 each. None of these
can move to the GPU as such: their result decides on the CPU whether the run needs the polygon clipper (929.z bit 1 /
0x1808: the run declines and takes the CPU path), which must be known before the mesh command is built, and their ADC
stores go into the inputs the key and the index list are built from. A GPU-side rejection would also need per-triangle
culling (a geometry stage or 3 corners per triangle: the mesh draws share vertices).

**Census** (PC fight, `GOW_VU1_CLIPCEN=1`, per 10 s: ~145 K clip-path runs, ~200 K tags, ~12.6-15 M vertices; the
clipper ran in 0-1300 runs): per vertex (double model) code 0 ~5 %, outside A only ~45 %, outside B ~20 %, front
(depth >= 0, behind the camera) ~28 %. Whole tags are rarely one class (10-15 % of the vertices in tags proved code 0),
but chunks of 8 consecutive strip vertices mostly are: most clip-path vertices belong to triangles rejected as a whole
(outside one plane, or behind the camera).

**Design (ext gow2-sh, `tv::cullc` / `cull::runSkip` in ps2_vu1_pkt_vtx.inl, `tclip::stripSkip` in ps2_vu1_pkt_clip.inl).**
- *Codes*: on the behind path (depth < 0) a vertex's code is (outcode A << 6 | outcode B) against |depth|; on the front
  path 3055 - (outcode -A << 6 | outcode -B) with the negated positions' z lanes 0, so at most 15 per group and bits 5
  and 11 always set. A triangle closing at a vertex is rejected (ADC 0x8001 / the strip test's ftoi15 word) when the AND
  of its three codes is not 0, drawn as is when the OR & 63 is 0, else it needs the clipper.
- *Proof per chunk*: the box of the chunk's input XYZ (clip path: ITOF4 integers through the tag's view rows; strip clip:
  the positions, already in clip units) against 16 affine tests (depth, P + depth, P - depth for each A / B lane) as
  center +- radius in float SIMD, with a margin E = 2^-17 x the tests' no-cancellation magnitudes + 1e-30 (the kernel's
  FMACs <= 2 ulp each, ITOF of large integers, this evaluation's own float rounding, denormal flushes are all far below
  it). A chunk is *zero* (every code 0) or has *common code bits* (front: 5 and 11 while the negated z lanes are 0;
  behind: every plane the whole box is outside of), else nothing.
- *Skip*: in a run of zero chunks [s, e) every triangle closing at a pass in [s + 2, e) has three code-0 corners: no
  store; in a run with a common bit k every such triangle is rejected: its ADC word is stored directly (through the run's
  undo hook) at every closing vertex (flags >= 0). The strip runs its passes up to s + 2, skips, and resumes with the state
  the skipped passes leave, at q = min(e, n - 3) - 2: code = codeP = 0 (zero range) or bit k (common-bit range) and the
  clip register 0 (passes q, q + 1 close triangles of range vertices only: no store / rejected with these values as with
  the real ones, and they make vf15-17 real again before a vertex outside the range closes a triangle: the strip clip test
  can break to the clipper there and the clipper reads them; a first form resumed zero ranges at min(e, n - 3) and the
  check caught 2409 such breaks with stale vf16 / vf17 per 10 s; from q + 2 on the window is real); vi2 / vi5 of that pass and (clip path) the
  vertex's exact view position (the kernel's FMAC chain). Every other pipe value is written by a pass before it is read;
  vf16 / vf17 (posB1 / posB2) hold stale values two passes, gone before the strip's last three passes, which always run.
  The strip clip test also sets vi6 = 0 where the skipped zero range had a closing (the inside closings' write).
- *Switches*: `GOW_VU1_CULLSKIP` / `GOW_VU1_STRIPSKIP` 0 off, 1 on (default), 2 on + check (every skipping strip also
  run in full on copies: memory, registers, MAC state and next pc compared; `[cullskip-chk]` / `[stripskip-chk]` lines
  on a difference), 3 on + the per-10 s `[cullskip]` / `[stripskip]` lines; `GOW_VU1_SKIPTIME=1` times the strip clip
  test (any mode), `GOW_VU1_CLIPCEN=2` times clipTagsT (1 = also the census above, slow).

**Results (PC, ext gow2-sh 77d0157 .. b5c4a0a, port/sh17: seq.sh / checks.sh, fight route, per 10 s).**
- Skipped: clip path 64-66 % of the cull passes (~2.2 M zero, ~6.0 M rejected of ~12.5 M vertices, ~155 K of ~200 K
  strips skip something), strip clip test 77-81 % (~2-3 M zero, ~4-7 M rejected of ~10-11 M).
- Check (mode 2, every skipping strip against the full one on copies): clip path 0 differing in every run (sh17k2 /
  k3 / k4: ~155 K strips per 10 s); strip clip test: two faults found and fixed by it (zero ranges resumed too late:
  stale vf16 / vf17 at a clipper break; a clipper break inside a later run segment returned that segment's vi5 count),
  then 0 differing (sh17k6: ~189 K skipping calls per 10 s; clip path 153 K strips, 0). Full checks on that build with the skips on (port/sh17/checks.sh ONLY=12356m, checks1.out): chain-stream 0 bad, KEYCHK 0 (5.6 M hits), VSTATE only the known k4 / k5 / k18 qwords 931 / 933 / 934, VCHK=3 1.07 M vertices / SETCHK / VCHK=4 20.6 M vertices 0 bad, tee RAWCPU=1 2 / 121 (max 19 on 0.62 % px, max 2), tee without RAWCPU 1 / 121, menu 0 bad + menu tee 0 / 17. The tees compare two renderers fed the same VU output, so they cannot see this change (the mode-2 check is its proof); their residual is the known tee race gow2-cmp-r fixes.
- Time (`GOW_VU1_CLIPCEN=2`, `GOW_VU1_SKIPTIME=1`, same build, skips 0 vs 3): clipTagsT 1.37 -> 1.23-1.26 us per run
  (-8 .. -10 %), strip clip test 0.80 -> 0.69-0.72 us per call (-10 .. -14 %). The skipped passes were cheap on the PC
  (the fast cull pass ~16 ns per vertex); the chunk tests (16 slots, float SIMD, cached per constants) and the extra
  segment calls take most of what the skipped passes cost. A first form in double per chunk saved nothing (1.34 vs
  1.35 us per run).
- Console m1 (update_sh22 md5 c9ee3af6 = ext gow2-sh b0e2ef9, port/sh17/m1, `M 1b Pb Pb 1b 1x`, 1x = the same build with
  `GOW_VU1_CULLSKIP=0 GOW_VU1_STRIPSKIP=0`, `port/sh/sum.py`): fight 50.5 / 52.9 fps, GSWorker 18.6 / 17.6 ms/f (1b); 1x
  51.7 fps / 18.1 ms/f; default update_sh20 (Pb) 49.4 / 50.6 fps, 18.8 / 18.2 ms/f; gameplay 53.5-53.8 vs 54.2-54.3.
  ACCEPT ok every test phase, pictures correct. **No measurable gain on the A57** (skips on = skips off within the route
  noise; the ~0.2 ms/f the PC ratios predict is below it), so update_sh22 did not become the default. The code stays on
  gow2-sh with both switches 1 (exact, neutral); a later build may set them 0 if they ever cost.
- What would pay more: the per-call cost of these kernels is mostly not the passes (set-up, the Fast path's checks and
  write-backs, the segment calls); a whole strip proved in one class could skip the call itself, and the particle
  program (tpart, 0.85 ms/f) is untouched.

## 28. Mesh commands that still fall back to the CPU, by reason; two-pass batches drawn as parts (agent gow2-meshcpu, 2026-11-28)
Ext branch `gow2-meshcpu` (worktree `ext/PS2Recomp-gen`, off gow2-spr3 94d1e52), scripts `port/meshcpu/`.

**Census (`GOW_GS_HW_MESHCEN=1`, off by default)**: every mesh command that does not reach the GPU path is counted by
reason with its model vertices (`nVerts + extra`), every 10 s as `[gs-hw-meshcen]` (the tee's shadow renderer not
counted). Reasons: `gate` (submitMesh's state gate: primitive / FST / FGE / frame format / COLCLAMP / Z alias / fail split /
mesh not ready; the gate bits as in `[gs-hw-mesh]`), `afail` / `tgt16` / `cpuif` (old or debug switches), `join` (a command
joining pending CPU kicks of the same state, gow2-gpu9), `tocpu` (pending mesh commands turned into CPU vertices because
CPU kicks of their state came next), `seam` / `split` / `wrap` / `twopass` / `mip` (meshToCpu from those places), `empty`
(no indices: nothing is drawn either way, no CPU work). `join` / `tocpu` also by class bits (1 two-pass alpha test, 2
counting state, 4 reads its own target, 8 sprite / line command, 16 ABE, 32 alpha test on, 64 the CPU side is a raw /
pulled batch, 128 sprite primitive) and by family.

PC, Switch default mesh mask 0x3FFF35, per 10 s (fight: run port/gen/runs/mcen_f, 60 fps; menu / load route: port/pcsx2cmp/runs/mcen_m):

| reason | fight commands / vertices | menu commands / vertices |
|---|---|---|
| GPU | 1.17 M / 103 M | 0.70-0.93 M / 61-76 M |
| join | 45 k / 2.6 M (class 71, families 0 / 2 / 13) | 45-59 k / 2.6-3.4 M (class 71) |
| tocpu | 7.4 k / 0.38 M (class 31, families 0 / 13) | 8.0-8.4 k / 0.41-0.43 M (class 31) |
| empty (not drawn) | 111-118 k / 7.9-8.4 M | 53-85 k / 4.6-6.4 M |
| everything else (gate, mip, split, wrap, seam, afail) | 0 | 0 |

So **all** of the CPU fallback is one kind: two-pass alpha-test batches (ATST not NEVER / ALWAYS, AFAIL != KEEP; Kratos' /
the enemies' bodies, ABE on, not self-reading) whose primitives come partly from GPU mesh commands (Skin family 0, Lit
family 2, family 13) and partly from CPU kicks of the same state (raw / pulled batches). The CPU path draws such a batch
as one pass draw over all of it, then one fail draw over all of it; a separate mesh draw would reorder pass and fail
fragments between the parts (gow2-gpu9), so the mesh commands joined the CPU kicks as CPU vertices. Mipmapped mesh batches
(`GOW_GS_HW_MIP`, meshToCpu) do not occur on these routes (0).

**Parts with deferred fail draws (`GOW_GS_HW_MESHGRP=1`, off by default)**: such a batch is drawn as a group of parts in
the CPU path's order: when the next part starts (a mesh command after CPU kicks, CPU kicks after mesh commands), the
pending part gets its pass draw only (`drawPhase` 1) and is kept (`grpSave`: the pending batch's members moved into a
`GrpPart`; a direct batch's vertices copied, its ring runs held by `ringRetire`); when the batch ends (any flush of the
pending batch that does not continue the group) every part gets its fail draw in order (`grpFinish`, `drawPhase` 2): pass 1,
pass 2, .., fail 1, fail 2, .. = the CPU path's pass draw over all, then fail draw over all. Taken only where every part's
alpha plan is a form of the two passes (Z written: alphaPlanFor's AllPass / Select / state PassOnly need no Z write; the
vertex-alpha plans Split / PassOnly / FailOnly are the two passes per triangle), not self-reading / counting / sprite / mip
states (`grpRefuse`). Deferred mesh parts read their tag slots, pool segment and fail-pass output region at the end: a
later mesh command whose slots would lap, whose pool segment changes generation, or whose output region would lap onto a
deferred part's goes on as CPU vertices (a CPU part, `grpMeshGuard`). Counters `[gs-hw-grp]` every 10 s.

**Exactness hunt (gow2-meshcpu restart 3, 2026-11-28; per-draw hash tee `port/meshcpu/htee.sh`, route-flake retry
`port/meshcpu/hretry.sh`, sequences `port/meshcpu/hseq.sh`; ext 04d1f93 + the GRPEND / RNFORCE commit).** A fight tee run
only reaches the arena when the game boots fast: every run whose first `[gow2-fps]` line came after t = 32 s (5 of 5) never
formed a group (no fight); hretry.sh ends such a run at once and starts it again. Results (PRESCMP over presents 6000-12000,
all runs with groups formed): MESHGRP=1 418-535 differing presents (single GS pixels at Kratos' neck / pauldron, the mesh
renderer 2-6 levels brighter, e.g. mch7); the same with `GOW_GPU_MESH_FREUSE=0` (444), `GOW_GS_HW_RAWCPU=1` (463),
`GOW_GS_HW_PULL=0` (535), `GOW_GS_HW_CLUT_KEEP=0` (420), `GOW_GS_HW_FAILGT=1` (420). Debug knob
`GOW_GS_HW_MESHGRP_CPUDBG`: =1 (every group mesh part expanded on the CPU at its flush: the same split points and pass / fail
order, CPU vertices only) **0 differing presents, 0 hash mismatches** (mch3); =2 (GPU pass draw, fail draw from the CPU
expansion at the group's end) 506; =3 (pass draw from the CPU expansion, GPU fail draw) 460. So the split points and the
deferred fail order are right; what differs is the GPU mesh part's draws themselves, in this context only (standalone GPU
mesh batches of the same state, e.g. the 123-triangle Skin batch right before the group, match the CPU path). The
rounding mode at submit is always toward zero (`[gs-hw-grp] rounding at submit`: nearest 0 of 312 k commands, 0 of 17 k in
open groups; `GOW_GPU_MESH_RNFORCE` debug). `GOW_GPU_MESH_TEE_GRPEND=1` (only a group's end hashed, one record per CPU-path
batch): at the group's end the depth hash matches the CPU path's batch and the colour does not (236 of 236 group-end
mismatches: `dep` equal, `rgb` differs; the group is the same 1968-vertex Kratos batch, tex0 ...31c0, test 5360b = GEQUAL
alpha test, AFAIL RGB_ONLY, Z GEQUAL + write). Open: why a GPU mesh part's colour differs at those pixels while its depth and
its vertices (VCHK=3 with groups: 0 bad) match; candidates not yet tested: **a blend factor As above 1.0** (alpha = Cs-Cd)*As+Cd; texture alpha x vertex alpha above 0x80: fullcheck found the port clamping As at 1 in raw batches, ext gow2-full 5ebd617; the mesh renderer is the brighter one here, as a factor not clamped would be), the colour / STQ varyings of the mesh stage vs
the raw stage at pixels where a CPU part and a mesh part overlap at equal depth (GEQUAL lets the later one blend again),
the vertex order inside triangles (interpolation), the shadow's ExpandMesh kicks merged into the CPU kicks' run.

**Restart 4 (2026-11-28).** As > 1 / FIX > 128 is not the cause: both paths clamp the factor the same way on this branch
(same fragment shader `min(a * uBlendScale, 1)`, no shader blend for the group states). `GOW_GS_HW_MESHGRP_FAILNOW=1`
(ext b021fdf, debug: each mesh part's fail draw right after its pass draw) leaves 32 differing presents instead of
420-535, so the fault is in the **deferred** fail draw of a mesh part (FREUSE=1 and =0 alike). `GOW_GS_HW_MESHGRP_DATACHK=1`
(ext b3c5cca) hashes the part's slot / pool / output words at grpSave and at grpFinish (`[gs-hw-grpchk]`) to show whether
later commands overwrote them (grpMeshGuard runs only when a mesh command starts a part). Handoff in history/status-2026-11.md.

**Cause found and fixed (2026-11-29, ext gow2-meshcpu 99bc15b).** The DATACHK run (mdc1) never printed a `[gs-hw-grpchk]`
line over 6.6 k mesh parts: grpFinish tested `p.mesh` *after* `grpSwap(p)` had moved the part's members into the pending
batch, so `p.mesh` held the stash's value (false) for every part. Every grouped mesh part's deferred fail draw therefore ran
with `meshDrawing = false` and without its `uMeshSlot0` (a non-mesh draw with no CPU vertices: nothing drawn), i.e. the
fail-pass pixels of mesh parts (alpha-test failures at Kratos' neck / pauldron edges) were simply missing; FAILNOW drew them
at the flush, hence its much smaller residual. Fix: the loop reads `pendingMesh` (swapped in) instead. Run mfx1 (PC exe
port/meshcpu/bin13, `GOW_GS_HW_MESHGRP=1`, per-draw hash tee 6000-12000): **0 differing presents, 0 hash mismatches**
(22.6 k grouped mesh parts). Full checks with MESHGRP=1 (port/meshcpu/gapseq.sh: stages one at a time with a gap for the
fullcheck agent's PC runs) on ext **gow2-mgrp** 0c013e1 (= gow2-meshcpu 99bc15b + gow2-comb, the default's source; PC exe port/meshcpu/bin14), all with `GOW_GS_HW_MESHGRP=1` (port/meshcpu/gapseq_h.out): tee RAWCPU 0 / 121 (26.7 k grouped mesh parts), tees without RAWCPU 0 / 121 x2, VCHK=3 bad 0, SETCHK bad 0, VCHK=4 bad 0, menu check KEYCHK 0, tee 0 / 15. Console package update_mgrp1 (gow2-mgrp, main md5 a5376656720c24140082af78d12086fd, same file set as update_comb2; MESHGRP still env-gated, tested as phase 1x with EXTRA_ENV2 GOW_GS_HW_MESHGRP=1, port/meshcpu/runcon.sh). Console g1 (handheld, `1x Pb Pb 1x 1x Pb`, port/meshcpu/g1, gssum; ~1.9 k grouped mesh parts / 10 s): MESHGRP=1 51.0 / 50.8 / 49.9 fps (mean 50.6) vs update_comb2 52.2 / 50.3 / 52.7 (51.7): no gain (as in restart 2's c1), so MESHGRP stays off (env-gated, exact); update_mgrp1 deleted. The census's CPU-fallback vertices are no longer what limits the fight.

## 29. Mipmapped mesh batches on the GPU (agent gow2-mipmesh, 2026-11-29)
Ext branch `gow2-mipmesh` (worktree `ext/PS2Recomp-gen`, off gow2-switch / gow2-comb 99d7b3c), scripts `port/mipmesh/`.
Before: the GS mip fix (gow2-cmp5, `mipLevel()` in gs_hw_backend.cpp, PCSX2's GSVertexTrace rule: the draw's LOD
range from its vertices' Q, one level per draw) needs the vertices' Q on the CPU, so `flushPendingDraw` expanded every
mipmapped GPU-mesh batch on the CPU (meshToCpu).

**Census (`GOW_GS_HW_MIPCEN=1`, off; `[gs-hw-mipcen]` lines, port/mipmesh/census.py over every level, results
port/mipmesh/census/<LEVEL>.txt).** Fights: none. Every mipmapped mesh batch seen is a two-pass alpha-test batch, never a
sprite / line command, never LCM 1 / FST / MTBA:

| level | family | per batch | TEX1 | CPU path's level |
|---|---|---|---|---|
| BOG80 (temple light shaft) | 12 | 4 cmds, 256 verts | 0xffffffa000000164 (MXL 1, MMIN 5, K -6) | 1 (LOD 2.9..3.5) |
| BOG80 | 12 | 1 cmd, 28 verts | 0xffffff8000000168 (MXL 2, MMIN 5, K -8) | 0: across levels (LOD 1.18..1.21, trilinear) |
| PEGA50 (ice cave dust) | 12 | 1 cmd, 60 verts | 0xffffffa000000164 | 1 (LOD 3.6..5.1) |
| ATLAS220 / ATLAS240 | 8 | 2 cmds, 86 verts / 5 cmds, 343 verts | ...164 (K -4) / ...164 (K -8) | 1 / 0 (across levels) |

About 2 batches a frame where they occur (BOG80 ~475 per 10 s). (The census run over all levels was still going at
the handoff; the levels done are in port/mipmesh/census/.)

**Design (`GOW_GS_HW_MIPMESH`, default on in gow2-mipmesh 049f764; `=0` = the old CPU expansion).** `mipMeshDraw()`:
- K only (LCM 1 or FST) or MTBA: one ordinary mesh draw; mipLevel() decides from K alone (MTBA: level 0), as before.
- Else three or more draws of the same batch: (1) the **Q-range draw**: the mesh vertex stage (uMipGate.x = 1) does
  `atomicMax(~|Q| bits)` / `atomicMax(|Q| bits)` into words 94 / 95 of the batch's first slot (written 0 at submit;
  NaN skipped, as std::min / max skip it) and puts every vertex outside the clip volume (nothing is drawn; the fail
  pass's stored outputs are clipped too); a storage barrier; (2) one draw per level the range can pick (nearest-level
  MMIN 2 / 4: 0..MXL, else 0 and MXL), each with that level's state (`mipLevelState()`: MIPTBP1 / 2, sizes, CLAMP
  bounds halved, MXL 0, MMIN's in-level filter; level 0 = the state unchanged, as mipLevel()). Its vertex stage reads the
  range and draws only if the range picks its level (uMipGate.x = 2, .y = the level); a storage barrier between level
  draws (the previous one's fail pass reads the output region the next pass draw writes).
- The pick on the GPU is mipLevel()'s rule as **thresholds on the |Q| bits** (`mipPlan()`): LOD = mipF(Q) =
  -log2(Q) * 2^L + K is non-increasing in Q, so "LOD <= 0" is Q >= tPos, "LOD >= MXL" is Q <= tTop, and the rounded
  level floor(min(LOD, MXL) + 0.5) >= n is Q <= u[n]. The thresholds are found by bisection on the float bits with the
  same compiled mipF (noinline) that mipLevel() uses, on the GS thread at the batch's draw (same rounding mode), and
  passed as uMipT0 / uMipT1. No log2 on the GPU, so no GPU / CPU rounding difference. Shader: kVsMeshHead / main (all
  mesh stages; a writable alias `MeshMipBuf` of binding 3, as the store stages' `MeshOutBuf`).
- The Q set: the vertices the triangles use. The CPU path's mipLevel() used every vertex of the batch, and a raw bulk
  batch (submitKicksBulk) also holds a strip's unused (ADC) vertices; with MIPMESH on it scans the index list (PCSX2's
  GSVertexTrace does the same), so both paths see the same Q set.
- Known unhandled, both paths alike (level 0, counted in `[gs-hw-mip]`): a LOD range across levels with MMIN 3 / 5
  (per-pixel trilinear; BOG80's MXL 2 batch, ATLAS), MTBA = 1. MXL 7 (invalid) stays on the CPU path.

**Check mode `GOW_GS_HW_MIPMESH_CHK=1` (PC GL)**: after the range draw the GPU's two words are read back and compared
with the Q range of the CPU expansion (expandMeshRz over the batch's index list), and the shader's pick
(`mipPlanLevel`, the same comparisons) with mipLevel()'s rule on the CPU range: `[gs-hw-mipchk]`, totals in
`[gs-hw-mipmesh]`.

**PC proof** (exe port/mipmesh/bin2 = 78dd18b with the switch on by env, bin3 = 049f764 default on; port/mipmesh/seq1.out,
seq2.out, seq3.out):
- Check runs: PEGA50 838, BOG80 804, ATLAS220 724, ATLAS240 481 batches: Q range differs 0, pick differs 0.
- Level tees (`port/mipmesh/lrun.py <tag> <LEVEL> tee`, the GPU mesh renderer against the tee's CPU renderer, 200 s):
  PEGA50 55 shots 0 differ (and 55 / 0 with RAWCPU), BOG80 60 / 0 (60 / 0 with RAWCPU), ATLAS220 67 / 0 (62 / 0
  with RAWCPU); 6.4 k / 13.2 k mip batches
  drawn on the GPU in those runs.
- Fight / menu (port/mipmesh/checks.sh stages 3 6 7 2 5 m on bin3): tees RAWCPU 0 / 121, without 0 / 121 x2, VCHK=3
  2.33 M vertices 0 bad (gl real compile 0 bad), VCHK=4 22.5 M vertices 0 bad, menu tee 0 / 4, menu VCHK 0 bad.
- deko3d table regenerated (059898e): 128 shaders, 0 failed; every mesh stage's GPR count unchanged (+1 KB code each).

**Console** (update_mip2 = 049f764, handheld, fight fps by gssum): 49.8 / 48.8 / 48.3 / 50.0 vs update_comb3 48.8 /
46.5 / 51.7: a tie (fights draw no mipmapped batch; what differs there is the uniform-gated block in every mesh stage).
The tie-break session was stopped at the user's wrap-up after one unpaired round: **not the default yet**; handoff in
history/status-2026-11.md (gow2-mipmesh).

**Census so far** (port/mipmesh/census/, 19 of 122 levels; the run was stopped): mipmapped mesh batches in BOG80,
PEGA50, BOG10 (family 12, level 1), ATLAS220, ATLAS240, BOG210 (family 8, mostly across levels = level 0), BOG220
(family 8, level 1); none in ATLAS210 / 230 / 235 / 247 / 250, BOG05 / 20 / 30 / 215 / 225 / 245 / 250. All two-pass,
no sprite / line / K-only / MTBA batch. BOG10 / 210 / 220 were not tee'd (same families and paths as the tee'd ones).

## Tools / references
- Mesh format: github.com/mogaika/god_of_war_browser `pack/wad/mesh/mesh.go` (`Object`, `Packet`), `gow2.go`
  (`parseGow2`: `dmaCalls = InstancesCount * TextureLayersCount`, joint map after the tag lists), `dmaVif.go`
  (`ParsePackets`: REF / RET only, UNPACK targets, stream formats, joints from VertexMeta bytes 12 / 13, weight =
  XYZW w & 0x7FFF, skip = bit 15).
- deko3d (`/opt/devkitpro/libnx/include/deko3d.h` in WSL): `dkCmdBufDrawIndexed`, `dkCmdBufDrawIndexedIndirect`,
  `dkCmdBufSetPrimitiveRestart`, `dkCmdBufBindStorageBuffers`.
- Earlier GPU work this replaces: history/gpu-vertex.md (exact, per-vertex marker path, section 7 verdict), history/gpu-vu1.md
  (Steps 1-4); the reusable parts: the `Setup` constant block layout (history/gpu-vertex.md 2b), gpu4's extent-from-scissor
  backend changes, the `GOW_GPU_VU1_AB` / `gpuabsum.py` A/B method.
