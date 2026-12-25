# cpu2: one PGO session for items 1, 3, 4 of optimize-plan.md s.14.1 (+ GOW_GS_DRAWCACHE)

Agent cpu-cut1, 2026-12-25, coordinator's job. Preparation only: nothing heavy was built, nothing ran on the PC or the
console, nothing was installed.

## Branch

ext **gow2-cpu2** (worktree `ext/PS2Recomp-cpu2`) = gow2-irxfix 6947872 (= gow2-comb10 3bffa1f + the two IOP-only SMPD
commits; a fast-forward of the merge) + **cb5240e** = gow2-cpu1's GOW_GS_DRAWCACHE commit 9e64b57 cherry-picked.

## Items: status (item 1: first slice written, W1a below; items 3 and 4: not written)

| item | flag (reserved; off by default) | status | files (PGO TU = needs this session) |
|---|---|---|---|
| DRAWCACHE | `GOW_GS_DRAWCACHE=1` (=2 check) | **done** (cb5240e); PC tee pending; no console run before the tee shows 0 | `gpu/gs_hw_backend.cpp` (not PGO) |
| 4 output by reference | `GOW_GSOUT_REF=1` | **not written** | `gs/gs_stage.cpp`, `inc/gs/gs_stage.h`, `ps2_memory.cpp`, `ps2_vif1_interpreter.cpp` (PGO), `vu/ps2_vu1_pkt.inl` (PGO) |
| 3 VIF segment plan replay | `GOW_VIF_PLAN=1` (=2 check) | **not written** | `ps2_vif1_interpreter.cpp`, `vu/ps2_vu1_pkt.inl`, `vu/ps2_vu1_pkt_stream.inl`, `vu/ps2_vu1_native.inl`, new `vu/ps2_vu1_pkt_plan.inl` (all PGO) |
| 1 W1 set-up into the vertex stage | `GOW_W1_SETUP=1` (=2 check, =3 poison) | **W1a written** (ext 875dd7c, cpu-w1): path A's float groups of Skin / Lit runs deferred to the first tag's record; only `-fsyntax-only` of the VU1 core TU (aarch64, clean); not built, not run. Rest of W1 (strip families, the last tag) not written | `vu/ps2_vu1_pkt_setup.inl`, `vu/ps2_vu1_pkt_mesh.inl`, `vu/ps2_vu1_pkt_lazy.inl`, `vu/ps2_vu1_pkt_batch.inl` (all in the PGO TU); **not** `gs_mesh.h`, the shaders or `vu/ps2_vu1_pkt.inl` |

Why not written in this job: the plan's own efforts are M (item 4), M-H 4-6 days (item 3) and M-H 5-8 (item 1), each
with its own check mode (chain-stream / KEYCHK-style walker-vs-plan, SETCHK + VCHK + RZCHK), and this agent's context
is used up by the ranking, update_cpu1 and this preparation. Recommendation: one agent per item on gow2-cpu2 (disjoint
files except `vu/ps2_vu1_pkt.inl`: items 3 and 4 touch it, so 4 after 3 or one agent for both), each committing to
gow2-cpu2 behind the flag above; the GEN build waits until all three are in and their PC check modes pass.

Handoff notes per item (what was found here):
- **4**: the LR sample (optimize-plan s.10, t1) puts the worker's out-of-line memcpy mostly in `KeyTab::rehome` (5.3 %
  of memcpy samples) and `ps2_gs_stage::push` (4.8 %); the XGKICK copy cannot be by reference. By reference only for
  DIRECT / PATH2 payloads read in place from guest RAM (`PS2Memory::submitGifPacket` <- `ps2_vif1_interpreter.cpp:516`)
  when the arbiter is empty and the stage runs (the condition `gifDirectBuffer` already uses). Lifetime: the stage is
  part of the worker for sync (`waitIdle` in the worker-idle wait), so the bytes are protected exactly as long as the
  worker's own reads of them are - check that the pointer is guest RAM and not a worker scratch copy. Stage side: a
  Packet entry kind (path, ptr, size) processed in order with the copied ones. Expected gain small (ceiling ~0.3 of the
  0.93 memmove at 1785); ranked #4 for that reason.
- **3**: entry points `vu1pktGameWalk` (`vu/ps2_vu1_pkt.inl` ~3410, `vu1pkt::walk`) and `PS2Memory::processVIF1Data`
  (`ps2_vif1_interpreter.cpp` 499 / 769); plan key = the segment's VIFcode words + VIF register state (CYCLE / MASK /
  ROW / COL / STMOD / ITOP / BASE / OFST) + MPG upload generation; design in gs-worker-lots.md lot 2.
- **1**: the later tags already run their set-up on the GPU since gow2-gpu23 (`tagDefer`, `gsmesh::setupRows`); W1
  extends it to path A / pro / first and last tagT of Skin / Lit, then the strip families 13 / 14 (stripPos,
  tagT<Skin28> / <Ad23>); design in gs-worker-lots.md lot 3 and native-render.md s.14.

## W1a: path A's set-up groups on the GPU (agent cpu-w1, 2026-12-25; code only)

**What.** gow2-gpu23 (native-render.md s.14) already sends the later tags' set-up groups of Skin / Lit runs to the mesh
vertex stage (`tset::tagDefer`: the record carries the inputs, `meshSetup` in `kVsMeshMain` / `gsmesh::setupRows` compute
them). The run's first tag still had path A compute them on the worker. W1a does for path A what tagDefer does for a
later tag: with `GOW_W1_SETUP=1`, `tset::pathA` skips its four float groups (0x0428 the second matrix, 0x05f0 the light
rows and the second matrix's, 0x0760 the matrix and the second matrix scaled) and leaves their inputs in `tset::g_defer`
in tagDefer's format (raw matrix rows, raw loaded second-matrix rows, light rows and scale rows normalised, flags
kSetM2 / kSetLr, `full`), so **the first tag's record is a deferred record like any later tag's: gs_mesh.h, setupRows, the
GLSL and dksh_rz.py are unchanged** (no generated-code rebuild; only the VU1 core TU and what it includes).
ERLENG, the lights' ERSQRT / RSQRT, the colour rows, texGen, 0x11d0 and everything integer stay on the worker.

**Where it is taken.** Path A runs before the run knows whether it is on the mesh path, so the groups are "pending":
- `tv::mesh::begin` (Skin / Lit runs, default gate: kinds 5 / 4, not 18): the run active and `deferOk` (stage 2's own
  conditions) -> `g_defer.on = true`, the first tag's `tv::mesh::tag` records them as it records a deferred later tag;
  otherwise the groups are finished there (`w1Settle` = `tagFloat` with `keepP`: P is path A's ERSQRT, not ERLENG).
- every other path-A run with the full set-up (kinds 6, 7, 28, 33-35, the kX / generic loops) finishes them in
  `lazy::flushAll` (runUnlit calls `flushAll(kFwNotMesh)` for every such run after the mesh begins and before the first
  vertex loop: a safety net, exact whenever it runs).
- after begin the run's registers m, m2, lr, lr2, ACC, MAC are stale (`g_w1.stale`): the next tag's set-up (`tagT` /
  `tagDefer`, hook `w1Retire`) drops them when it is a full set-up from the same header flags word (i10: the same branch
  words, so it writes every one of them), else finishes them first; a fallback of the first tag (`mesh::tag`'s undef)
  finishes them; the run's values are dropped at its end (`ra` is a local of runUnlit; mesh::finish / the CPU uses of a
  record go through setupRows).
- arming only where all of this holds: in place on the run's values (pathAChecked's typed form, no KCHECK, typed set-up
  on), full set-up, no texGen (i1 >= 0), no 0x11d0 (i5 >= 0), **>= 2 tags** (`sv::g_runTags`: a one-tag run's first tag is
  its last, whose rows `gsmesh::setLast` would compute again on the worker), stage 2's static conditions (Skin or Lit
  family on, `tailMode() >= 1`, no CHECK / vskip), every group input in the bounded form (`bigWithin<kBoundF>`, as
  tagDefer), and the header packet kicks (`w1HeaderKicks` = kickHeader's test: the only decline between path A and
  begin, so pending groups never outlive the run). A run start (`proChecked`) clears both states without touching them.

**Exactness argument.**
1. The groups are the same operations on the same inputs as tagT's (secondMatrixV with I = -2^-9, lightRows3V,
   scaleRows4V; order second matrix -> light rows -> scaled rows), so the record is bit for bit tagDefer's for those
   inputs, and gpu23's SETCHK (8.43 M deferred tags, 0 rows different) and VCHK cover the record -> vertex step.
2. Nothing in path A after a group reads its outputs: m2 feeds only the second light rows, texGen (excluded) and its
   scaling; lr / lr2 only texGen; the scaled rows nothing; ACC after the second matrix is overwritten whole at 0x0480
   (`aFin<15>(acc, 0)`, which also sets the MAC state) and the second matrix's MAC result is never kept; after the light
   rows nothing reads ACC / MAC before the scaled rows overwrite both. So the deferred registers can be filled in later
   (tagFloat) with exactly path A's final values.
3. A bound failing mid-way (light rows or scale rows outside) computes the skipped groups on the spot in order
   (`catchUp`, ACC restored around the late second matrix), then path A goes on as before: the old result.
4. Between path A and the first tag's loop nothing reads the deferred registers (kickHeader reads the header buffer,
   the begins read flags); the first tag's loop on the mesh path is `tv::mesh::tag` (typed loop on, no KCHECK: deferOk).
5. A later full tag from the same i10 writes P, m2 (i6 < 0), lr (i3 < 0), lr2 (both), m, m2 scaled, ACC and MAC from its
   own inputs (tagT; a deferred later tag's tagFloat does the same), so the stale values are never read; any other
   reader finishes them first.

**Check modes (PC first, then console).** `GOW_W1_SETUP=2`: every path A that could defer also runs the old path A on a
copy (`g_w1Ex`): deferred ones finish the groups on a copy and compare every register, ACC, I / Q / P, vi, MAC and AOut
with it; not deferred ones (a bound, a catch-up, texGen, 0x11d0) compare the result itself; the record's rows go
through tv::mesh::tag's SETCHK against the old registers (`[gpu-mesh-setchk]`, the stats' setChk / setBad).
`[w1-setup] mode .. armed .. to record .. finished .. dropped .. check .. bad ..` every 2^16 arms (2^20 in mode 1).
`GOW_W1_SETUP=3`: the deferred registers are NaN until finished (a read that the argument says cannot happen shows as
NaN vertices in VCHK / the tees).

**Test plan (none run yet).**
1. PC (gs worker on, `GOW_GPU_MESH=5 TAIL=1 AFAIL=1`, fight + Rhodes Load): `GOW_W1_SETUP=2` -> check bad 0, setBad 0;
   `GOW_W1_SETUP=3 GOW_GPU_MESH_VCHK=1` -> 0 bad vertices; tees (`tee_ab.sh`, 121 shots) with `GOW_W1_SETUP=1` -> 0 px;
   `GOW_GPU_MESH_VSTATE=1` with =1: no new diffs. Also `GOW_W1_SETUP=1` with `GOW_VU1PKT_KCHECK=1` must not arm.
2. Console (after the PC passes, in the cpu2 GEN session's arm ON as planned): `[w1-setup]` armed / to record ratio,
   `GOW_VU1PKT_KINDTIME=1` set-up phase of K5 / K4 (path A was 0.86 ms/f at 1785), worker ms/f ABBA vs flags off; GPU
   time (`GOW_DK_GPU_TIME=1`): the first tag now pays the vertex stage's set-up like the later ones.

**Expected (ESTIMATED).** The deferrable share of path A is its four group calls (~40-50 % of path A's 0.86 ms/f at 1785,
p1 sampler s.1a): worker about -0.3 .. -0.5 ms/f at 1785, **-0.5 .. -0.7 at 1020**; GPU +0.05 .. +0.15 (one more
deferred tag per Skin run, ~1 in 7). Most of W1's -1.5 .. -3.0 ceiling is not in W1a.

**What is left of W1** (not written): (b) the last tag (`t + 1 < nTags` in the later-tag loop is in `vu/ps2_vu1_pkt.inl`,
owned by items 3 / 4; deferring it only pays if `gsmesh::setLast` stops recomputing its rows: setLast from the record's
last vertex on the GPU side or from a cached row set); (c) the strip families 13 / 14 (stripPos, `tagT<Skin28>` /
`<Ad23>` vertex kernels: they need their own vertex-stage code, i.e. the GLSL, `dksh_rz.py` and very likely
`gs_mesh.h` -> the 2-3 h rebuild); (d) the prologue `pro` (0.57 ms/f) is mostly the sphere / cull decision and stays.

## One profile for everything: yes, one console session, two arms per route

The flags are runtime env switches, so the instrumented package (PS2X_PGO=GEN) contains both the items' code and the
code they bypass. A profiling build with the flags forced on would leave the flags-off paths untrained, and the
control (flags off) would then run on cold code: the PGO gain and the items' gain would not separate. So each route is
run **twice in the same session, arm ON (all flags on) and arm OFF**, and the eight runs' .gcda are merged with equal
weights (`port/cpu2/merge.sh`, gcov-tool). Both paths get counts; shared code gets both arms' counts.

**Control = the same USE package with the flags off** (the flags are env, so the item build and the control are one
binary): `update_cpu2` flags off vs `update_irxfix` (old profile) = the new profile's gain; `update_cpu2` flags on vs
off = the items' gain. No second USE build is needed. (If the coordinator wants a control binary without the items'
code at all, it cannot use this profile: every function the items changed would fail `-Werror=coverage-mismatch`, as
update_comb10's USE build did on the old profile; it would need its own GEN session. The env-flag control is the only
clean one for a single session.)

Only if a GEN run crashes or an item's flag changes the picture would a second session be needed (a GEN re-run of the
failing arm after the fix): the session layout is per arm, so it can be repeated for one arm.

## Routes (sess_gen.sh, handheld, console_hw_c10.sh's default clocks for GEN as comb10's session)

| run | route | phase / card | length | GOW_PGO_DUMP_AT |
|---|---|---|---|---|
| f1_on / f1_off | fight 1: sw-ab3's fight (hw_test.mcd pad-script save, then the fight) | `1x` | ~330 s | 150,300 |
| f2_on / f2_off | fight 2: the CMBT11 arena (bonus arena, Load + stay, the stay attacks) | `3`, `st_CMBT11.ps2`, LOAD_STAY 180 | ~275 s | 100,250 |
| r_on / r_off | Rhodes Load: gameplay + the Zeus / Blade of Olympus in-engine cutscene | `3`, `st_RHOD50.ps2`, LOAD_STAY 150 | ~245 s | 100,220 |
| x_on / x_off | exploration: Bog of the Forgotten (BOG80, light shafts, mip) | `3`, `st_BOG80.ps2`, LOAD_STAY 150 | ~245 s | 100,220 |

Arm ON env: `GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1` (`ARM_ON` overrides); arm OFF: none.
8 runs, ~40 min of game + ~5 min per run of install / pull / restore: **~80-90 min hold**. The instrumented build runs
slower (comb10gen: ~37 fps in the fight), which is fine for counts.

## Scripts (all prepared, none run)

| script | what | when |
|---|---|---|
| `build_bg.sh` PGO=GEN `update_cpu2gen` | instrumented package (whole ps2_runtime), overlay `/root/cpu2g-ov` over `/root/irxfix-ov` + gow2-comb9's pair | coordinator's go (heavy) |
| `sess_gen.sh` | the GEN console session above | coordinator's go, after sw-clk3's queue |
| `merge.sh <run dirs>` | merge into `/root/pgo-data-cpu2` (`/root/pgo-data` = update_comb10's profile stays) | after the session |
| `build_bg.sh` PGO=1 `update_cpu2` | worker-only PGO USE with the new profile, overlay `/root/cpu2-ov` | coordinator's go (heavy) |
| `runcon.sh` | = port/comb10/runcon.sh with output in port/cpu2 | used by sess_gen.sh |
| PC: `port/cpu1/pcbuild.sh` + `checks.sh` | DRAWCACHE tee (0 / 121); a cpu2 PC build + the items' check modes come with the items | after the user stops playing |

## Heavy builds: estimates (not measured on this branch)

| build | what recompiles | estimated time (JOBS 4, nice 19) | estimated WSL peak RAM |
|---|---|---|---|
| GEN `update_cpu2gen` | the whole ps2_runtime instrumented (~63 C++ objects, as update_comb10gen: 63 steps) + link | ~45-70 min (comb10gen ran -j1; the VU1 core TU alone is the long pole, ~15-20 min) | ~6-8 GB (4 jobs, the VU1 core TU ~3-3.5 GB of it; trim1's -j1 build peaked at 3.6 GB) |
| USE `update_cpu2` | the two PGO TUs + the items' changed files (+ every generated unit if item 1 changes `gs_mesh.h`) + link | ~20-30 min; **~2-3 h** if gs_mesh.h changes (full generated-code rebuild) | ~4-5 GB (~8 GB with the generated units at -j4) |
| PC DRAWCACHE exe (`port/cpu1/pcbuild.sh`, MSVC -m:1) | gs_hw_backend.cpp + link | ~15-25 min (gsl1: one backend TU) | ~3-6 GB (comb10's PC build peak 5.6 GB) |
Peaks are logged by build_bg.sh in `peak_<name>.txt` (WSL used MB, 20 s samples).
