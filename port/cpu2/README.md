# cpu2: one PGO session for items 1, 3, 4 of optimize-plan.md s.14.1 (+ GOW_GS_DRAWCACHE)

Agent cpu-cut1, 2026-12-25, coordinator's job. Preparation only: nothing heavy was built, nothing ran on the PC or the
console, nothing was installed.

## Branch

ext **gow2-cpu2** (worktree `ext/PS2Recomp-cpu2`) = gow2-irxfix 6947872 (= gow2-comb10 3bffa1f + the two IOP-only SMPD
commits; a fast-forward of the merge) + **cb5240e** = gow2-cpu1's GOW_GS_DRAWCACHE commit 9e64b57 cherry-picked.

## Items: status (HONEST: the items' code is NOT written yet)

| item | flag (reserved; off by default) | status | files (PGO TU = needs this session) |
|---|---|---|---|
| DRAWCACHE | `GOW_GS_DRAWCACHE=1` (=2 check) | **done** (cb5240e); PC tee pending; no console run before the tee shows 0 | `gpu/gs_hw_backend.cpp` (not PGO) |
| 4 output by reference | `GOW_GSOUT_REF=1` | **not written** | `gs/gs_stage.cpp`, `inc/gs/gs_stage.h`, `ps2_memory.cpp`, `ps2_vif1_interpreter.cpp` (PGO), `vu/ps2_vu1_pkt.inl` (PGO) |
| 3 VIF segment plan replay | `GOW_VIF_PLAN=1` (=2 check) | **not written** | `ps2_vif1_interpreter.cpp`, `vu/ps2_vu1_pkt.inl`, `vu/ps2_vu1_pkt_stream.inl`, `vu/ps2_vu1_native.inl`, new `vu/ps2_vu1_pkt_plan.inl` (all PGO) |
| 1 W1 set-up into the vertex stage | `GOW_W1_SETUP=1` | **not written** | `vu/ps2_vu1_pkt_setup.inl`, `vu/ps2_vu1_pkt_mesh*.inl` (PGO), `inc/gs/gs_mesh.h` (in the generated code's include chain: full rebuild on both platforms), `gs/gs_mesh_kinds.cpp`, the mesh GLSL + `tools/switch/dksh_rz.py` |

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
