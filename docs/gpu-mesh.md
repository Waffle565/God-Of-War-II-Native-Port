# Meshes on the GPU: static vertex buffers + per-frame constants (study, agent gow2-gpu5, 2026-11-15)

Question (user, 2026-11-15): instead of replaying the VU1 microprograms bit-exactly per vertex (the path of
[gpu-vertex.md](gpu-vertex.md) / [gpu-vu1.md](gpu-vu1.md), measured slower: per-vertex CPU bookkeeping, deferred
outputs that later runs read), recognise the game's meshes, upload their vertex data to GPU buffers once, and per frame
send only matrices / camera / lights; deko3d vertex shaders do the rest. Exactness relaxes to "visually identical"
(screenshot diffs). **Study only**: no runtime code, builds, game runs or console use. Lessons used from GoW1
(`God Of War/docs/vu1-gpu.md`, read only): the backend reads CPU positions per draw, and the vertex math alone was too
small a share there (6.7 %); in GoW II it is ~45-50 % of the critical thread ([profile.md](profile.md) section 12).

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
UV (V2-16 or V2-32), normal (V3-8), RGBA (V4-8). This is the input layout every family in [gpu-vu1.md](gpu-vu1.md)
"What the families compute" decodes (8 / 16-bit streams converted by ITOF in the loop).

**So the vertex qwords are static model data in EE RAM** (the loaded WAD); the EE does not generate them per frame.
What the EE builds per frame (CNT / DIRECT parts of the VIF1 chain, `sendDmaChain` in ext `ps2_memory.cpp`, which
walks refe / cnt / next / ref / call / ret with a 2-deep return stack): the object's header buffer at ITOP (rows
0..15 the header GIF packet = A+D state: TEX0 / ALPHA / TEST ...; 16 + tag.w the per-tag matrices = the bone / model
palette rows, the whole palette for kinds 5 / 6 / 28 / 33; 64..78 run constants: camera / projection / fog / light
rows by kind; 69 flags; 79-85 bookkeeping, vu1.md "Optimization 8" read sets), then the CALL into the mesh's REF list.
The per-batch set-up on the VU1 side (`tset::tagT` / `pathA` / `pro`: ERLENG of the first row, the second matrix,
light rows of both matrices, scaled rows, sphere test) turns those rows into the kernel constants (`Setup`, 20 qwords
for Skin: gpu-vertex.md 2b). Bone matrices come from the EE's skeleton code (GoW1: world palette at skeleton + 0x8C,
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
Kinds / entries from gpu-vu1.md and vu1.md; ms/f = fight, profile.md section 14 (s1 / c1).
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
cache) instead of 3 (n - 2) times (gpu-vu1.md's non-indexed plan, and the cause of part of gpu2's +2.3 ms GPU).
Per frame per batch call: one constant record (the family's `Setup`, ~20 qwords; unchanged from gpu-vertex.md 2b),
written by the worker straight into a CPU-mapped deko3d memory ring (no copy on GSThread, which cost ~1 MB/f in
gpu-vu1.md Step 3), indexed by a call id.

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
- **Runs reading earlier runs' outputs**: only the particle program reads kicked vertex data (gpu-vu1.md Step 2: one
  quad per frame reads four XYZ of a lit run, q567 / q571 / q797 / q801): keep a CPU computation for vertices whose
  output slots fall there (or for that one lit call). The in-place outputs and V3 W lanes that later runs carry
  (gpu-vertex.md 6: RGBA.w under a later normal, ending in a NOP qword the GS ignores) no longer need exact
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
~12-18 k vertices per frame in fights, gpu-vertex.md 7), GPU +0.2-0.4.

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
positions from the per-frame part): then only the constant path of gpu-vertex.md remains; (2) the GS backend's
CPU-position logic (extents for texture reinterpretation, z inversion) misfiring on a draw class not foreseen: kept
per family / per object with a fallback; (3) depth equality between texture layers and against CPU-path draws;
(4) the worker still runs ~2.7 ms of exact set-up plus the VIF walk, so the worker floor is ~13-15 ms, not 0;
(5) memory: all loaded meshes as decoded vertex buffers (int16 / int8 streams kept compact: about the size of their
REF blocks, a few MB per level; evict with the WAD).

## Tools / references
- Mesh format: github.com/mogaika/god_of_war_browser `pack/wad/mesh/mesh.go` (`Object`, `Packet`), `gow2.go`
  (`parseGow2`: `dmaCalls = InstancesCount * TextureLayersCount`, joint map after the tag lists), `dmaVif.go`
  (`ParsePackets`: REF / RET only, UNPACK targets, stream formats, joints from VertexMeta bytes 12 / 13, weight =
  XYZW w & 0x7FFF, skip = bit 15).
- deko3d (`/opt/devkitpro/libnx/include/deko3d.h` in WSL): `dkCmdBufDrawIndexed`, `dkCmdBufDrawIndexedIndirect`,
  `dkCmdBufSetPrimitiveRestart`, `dkCmdBufBindStorageBuffers`.
- Earlier GPU work this replaces: gpu-vertex.md (exact, per-vertex marker path, section 7 verdict), gpu-vu1.md
  (Steps 1-4); the reusable parts: the `Setup` constant block layout (gpu-vertex.md 2b), gpu4's extent-from-scissor
  backend changes, the `GOW_GPU_VU1_AB` / `gpuabsum.py` A/B method.
