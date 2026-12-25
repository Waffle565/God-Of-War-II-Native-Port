# Fight fps: separable work lots on the GS worker, the GS thread and the GPU (study)

Agent gsw-eval, 2026-12-24. Read-only study: nothing built, run or changed on the console. Sources:
[optimize-plan.md](optimize-plan.md) s. 1-10 (p1 profile, the wprof per-function profile s. 9, proposals A / B / C s. 9a,
trim s. 10), [native-render.md](native-render.md) s. 3 / 7 / 14 / 29, [gpu-mesh.md](gpu-mesh.md) s. 18-26,
[threads.md](threads.md), [native-inventory.md](native-inventory.md) #5-#9, [gs-texbk.md](gs-texbk.md), [gs.md](gs.md),
the comb10 / trim2 handoffs at the end of [history/status-2026-11.md](history/status-2026-11.md). File names below are
in ext `gow2-comb10` (`ps2xRuntime/`, short form: `vu/` = `src/lib/vu/`, `gs/` = `src/lib/gs/`, `gpu/` = `src/lib/gs/gpu/`,
`inc/gs/` = `include/runtime/gs/`).

## 0. Where the fight frame is now (update_comb10, handheld, CPU 1785 / EMC 1600 / GPU 460.8)
| resource | ms/f | source |
|---|---|---|
| frame | 18.55 (53.9 fps, 3 pairs) | comb10 session 3 |
| GSWorker (core 2) | **16.1** busy (~87 %) | same |
| GSThread (core 0) | **15.7** | same |
| GPU | **not measured since NATRZ.** 17.97 busy on comb3 (p1, emulated RZ: mesh vertex stages ~9.3 of it); NATRZ made those stages ~4x smaller, so ~12-14 is likely but unproven | optimize-plan s. 1e / 6 |
| GameThread (core 1) | ~12.5 busy, 7-10 waiting | s. 1d |
| GSStage (core 3) | ~3-4 busy, ~18 idle | s. 1c / 5 |

Two facts bound every lot below:
- **fps moves only when the largest of worker / GS thread / GPU moves.** The worker is 0.4 ms above the GS thread: a
  worker saving above ~0.5 ms/f buys fps only together with a GS-thread saving. The frame (18.55) is also ~2.4 ms above
  the worker's busy time, more than the ~1.5 ms frame gap of gpu-mesh.md s. 17: part of the frame is not worker-bound
  (GS-thread queue / GPU fences). Hence lot M0 first.
- **Clocks.** The runtime already ships the handheld maximum (s. 8): CPU 1785, EMC 1600, GPU 460.8. No clock can go up;
  the clock sweep can only turn headroom into battery. So every fps gain must come from removing work, and the sweep
  comes after these lots (CPU first, once the worker is below ~14 ms, then GPU). Docked (GPU 768) only the CPU lots count.
- **PGO cost.** update_comb10's worker gains ~2.1 ms/f from PGO limited to the VU1 core TU (`vu/ps2_vu1_core.cpp` + every .inl
  it includes) and `ps2_vif1_interpreter.cpp`. Any change in those files makes the profile stale (coverage-mismatch
  errors), so each worker lot needs a new GEN session (~80 min console + ~1 h build) before its fight A/B, or an A/B
  against the no-PGO update_comb10a. Batch the worker lots into one GEN session where possible.

## 1. Ruled out (do not re-propose) and why
| idea | why it is out | where |
|---|---|---|
| vifnat: skip UNPACKs nobody reads (per-slot records, source-byte keys) | 47 % of the qwords are never read, but they are the cheap ones: zero-bookkeeping ceiling 19-25 % of the UNPACK time (<= ~0.4-0.5 ms/f on the console); the source-byte key alone costs 2x that ceiling; the cheapest bookkeeping was 13-30 % slower than expanding everything | native-inventory #8 |
| mesh key from source bytes / address keys, GOW_VU1_LAZY | the key's hash + compact is only ~1.3 ms/f (wprof), lookups ~0.5; any key not taken from content needs "materialize before any reader" bookkeeping, which made LAZY +11 % per run | optimize-plan s. 9, gpu-mesh s. 26 |
| shuf: native shuffle chains | every chain's passes write disjoint target / channel / pixel sets; the shadow columns have a real draw between steps; same fragments, same draws: no saving | native-inventory #6 |
| tex / CLUT bookkeeping on the stage or deduplicated (TEXBK) | only ~6 % of uploads repeat byte for byte; the logged writes cost more than the copies + memcmp; fps a tie | gs-texbk.md |
| trim A (env once) + quadList trim | built, PC-checked all PASS (update_trim1); console session t1 measuring now; expected 0.3-0.5 ms/f worker | optimize-plan s. 10 |
| trim B (worker output by reference) | not built: in the Switch ELF `memcpy` = `memmove`, so the 0.87 ms/f counts every copy; the XGKICK copy (VU memory -> stage) cannot be by reference (the next UNPACKs overwrite VU memory). Waits for trim1's LR sample of the callers | optimize-plan s. 10 |
| second VU1 executor on core 3 (vu1-par, PAR2SIM), core-3 prefetch, VIF pre-decode | every mesh run's ring / KeyTab / pool steps are serial in run order: footprint rule ~0 % at the measured cross-core slowdown M 1.3; only header speculation reaches -8 .. -9 %, before ~600 hand-offs per frame and re-runs; VIF pre-decode measured M 2.8 | gpu-mesh s. 23, threads.md |
| set-up deferral to core 3 (#4b), set-up memos | moved work, did not remove it: a tie; tagT memo exact but slower on the A57 | optimize-plan s. 5, profile s. 13 |
| clip cull / sprite expansion / particle key on the GPU, MESHGRP, SEGSUBMIT, fragment / barrier reduction, whole-draw caching | measured: slower or a tie; the barrier runs are already the minimum for an exact picture | native-inventory s. 0, gpu-mesh s. 19-21 |
| lower render scale | the Switch already renders at 1x (`PS2X_GS_HW_SCALE=1`) | gs.md |

## 2. The worker's time by kind of work (update_comb9 wprof, sampled busy 19.4 ms/f; comb10 is ~16.1 after PGO)
| stage | ms/f | lot that owns it |
|---|---|---|
| GPU-mesh tag side except the key (constants, rows, finish, stripPos, tagDefer, setupRows) | 3.71 | W1 (part) |
| set-up per run / tag (pathA 0.86, pro 0.57, tagT 0.56, OnA::setup) | 2.78 | W1 |
| UNPACK expansion | 1.88 | closed (vifnat) |
| clip (cull, classify, strip clip) | 1.79 | closed (GPU cull out; skip proofs done, gpu-mesh s. 27) |
| runUnlit<K> bodies | 1.72 | C (part: per-run state), else flat (no line > 0.03) |
| mesh key: compact + hash + KeyTab | 1.69 | closed (key lever) |
| output copies | 1.40 | B (after trim1's LR sample) |
| classify / per-run glue | 1.21 | C |
| VIF walk / parse | 1.18 | C |
| particles (tpart) | 1.00 | memo landed in comb10; key on the GPU ruled out |
| CPU vertex kernels (tagT<Skin28>, <Ad23>, nlit) | 0.81 | W1 (strip families' set-up) |
| other (env guards, TLS) | 0.23 + ~0.55 of guards | trim1 (done) |

### VU1 microprogram kinds (the "native object renderer per kind" view)
The only console per-kind table is gpu13's (2026-11, before the GPU mesh path; worker 18.4 ms/f then): Skin 5 4.35 ms/f,
Lit 4 2.53, unlit 2 1.59, kCullClip 11 1.70, particles 255 1.44, kind 28 1.31, kind 12 0.77 (78 % of the worker).
Since then every kind below draws on the GPU mesh path; the worker keeps the VIF walk, UNPACK, content key, set-up and
the CPU clip tests per run. Today's per-kind split is **not measured on the console** (M0 does it with
`GOW_VU1PKT_KINDTIME=1`); the attribution by function (wprof, ms/f):
| kind(s) -> mesh family | what still runs on the worker per run | worker functions (ms/f) |
|---|---|---|
| 5 Skin, 4 Lit -> family 0 | path A / pro / first tagT, tag key, finish | mesh::tag<Skin> 0.50, <Lit> 0.36, mesh::finish 0.20, setupRows 0.16, most of pathA / pro / tagT (~2.0) |
| 2, 10 / 15, 16 / 17, 12 (unlit, colDiv) -> 8 / 9 / 10 / 12 | key loops, packing, run body | meshu::tag 0.78, runUnlit<2/4/5/6/11> 1.06, meshu::finish 0.22, packAll 0.16 |
| 6 Skin28, 33, 7 (strip clip) -> 13 / 14 / 15 | strip clip test, worker positions, tagT | tclip 0.29, stripPos 0.26, tagT<Skin28> 0.21, tagT<Ad23> 0.17 |
| 11 kCullClip (clip path) | clipTagsT / cull per triangle | cull::run 0.56, cull::classify 0.39, cullc::eval 0.29 |
| 13 / 14 / 8 / 9 wind -> 11 | wind key / corners | meshw::loopT 0.17, meshs / meshsa tags 0.24 |
| 28, 34 / 35, 18, kX 27 / 66bf / 541e -> 17 / 18 / 2 / 20 / 21 | generic loops, key | meshg::tag 0.18 |
| 255 particles -> 16 | key lists, records | tpart::run 0.94 |
| 3 / 31 (polygon clipper), 18's clip path | full CPU run + CPU vertices | ~0.3-0.5 (inventory #7: not exact on the GPU by construction) |
No kind is above ~2.5 ms/f now. A per-kind native renderer that **skips the run** (native-render s. 3, stage 1) would save
UNPACK + key + glue for cached batches, but it identifies a batch by address instead of content: the ruled-out address /
LAZY family (EE stores into the REF ranges are not trapped). The part of that design still open is **stage 2**: the
set-up arithmetic moved into the mesh vertex stage, which only the later tags have today (native-render s. 14). That is
lot W1.

## 3. Ranked lots
Disjoint file sets: no file appears in two lots. Gains are worker / GS-thread / GPU ms per fight frame at the shipped
clocks; "fps" assumes the named resource is the limiter after M0.

| # | lot | ms/f now | expected gain | risk | files (exclusive) | check method |
|---|---|---|---|---|---|---|
| M0 | **Measure comb10 / trim1**: GPU busy after NATRZ (`GOW_DK_GPU_TIME=1`), per-kind worker (`GOW_VU1PKT_KINDTIME=1`), `GOW_GSW_FINE=1` split, GS-thread fence waits; LR sample of memcpy callers (trim1 1x) | GPU ? (12-14 est.), worker 16.1, GSThread 15.7 | 0 (decides the order: which resource limits at 54 fps) | none | new scripts `port/gsl/` only (reuse `port/opt/stages2.py`, `port/sh7/gputime.py`, `port/gpu11/gssum.py`, `port/sh6/lrsym.py`) | 1y + 1x runs, one lock hold, default restored + md5 read back |
| 1 | **GS-thread / backend lot**: (a) #4a `setupRows` on GSStage re-based from ext gow2-c3 (built, exact: setstage 2.69 M tags 0 differing, tees 0 / 121); (b) #8 submitMesh slot records / pool vertices written in place into the mapped ring (no staging vector + memcpy); (c) only if M0 shows GPU >= worker: fold the full-frame shuffles into their consumer draws / limit them to the read region, deko3d command batching (svcSendSyncRequest 0.37, dk binds 0.29) | GSThread 15.7 (setupRows ~1.0, memmove ~2.8, deko3d ~1.0); GPU shuffle 2.1 | GSThread **-1.5 .. -2.0** (a: -1.2 measured, b: -0.5 .. -1.0); (c) GPU -0.5 .. -1.5 | low (a, b: bytes unchanged); medium-high (c: changes the draw pipeline) | `gpu/gs_hw_backend.cpp`, `gpu/gs_dk.cpp`, `gpu/gs_dk_shaders_gen.cpp`, `gs/gs_threaded_backend.cpp`, `inc/gs/gs_threaded_backend.h`, `gs/gs_stage.cpp`, `inc/gs/gs_stage.h`, `tools/switch/dk_shaders.py`, `tools/switch/dksh_rz.py` | (a) `GOW_GS_SETUP_STAGE=2` check; (b) VCHK=3 / 4, tees RAWCPU 0 / 121 + without; (c) tees + GPU spans; console paired ABBAAB vs comb10, GSThread ms/f |
| 2 | **Trim C: VIF segment plan replay** (s. 9a C): the first walk of a chain segment records its run list (VIFcodes, program -> kind / code info, UNPACK descriptors, MPG uploads); a later segment whose VIFcode words compare equal replays the plan without per-code dispatch or kind / code lookups. VIF registers (CYCLE / MASK / ROW / COL / STMOD / ITOP / BASE / OFST) and MPG uploads in the key or invalidate | walk 0.54 + processVIF1Data 0.36 + glue 1.21 (+ part of runUnlit's per-run state) = ~2.1-2.4 | worker **-0.5 .. -0.8** | medium (stale plan = wrong state; exact only with the register state in the key) | `src/lib/ps2_vif1_interpreter.cpp`, `vu/ps2_vu1_pkt.inl`, `vu/ps2_vu1_pkt_stream.inl`, `vu/ps2_vu1_native.inl` (runKind), new `vu/ps2_vu1_pkt_plan.inl` | check mode = walker and plan side by side on every segment (as KEYCHK), chain-stream check, VSTATE, PC tees 0 / 121; then PGO GEN + console pairs |
| 3 | **W1: set-up into the mesh vertex stage (object renderer stage 2, per kind)**: path A / pro / the first and last tags' tagT of Skin / Lit computed from the recorded inputs on the GPU (as the later tags since gow2-gpu23), then the strip families 13 / 14 (stripPos, tagT<Skin28> / <Ad23>); the sphere test (cull decision), the integer header bookkeeping words (0.x, 69, 79-85) stay on the worker; native RZ (NATRZ) makes the GPU side cheap | set-up 2.78 + the set-up share of the tag side (~1.0) + strip kernels 0.64 | worker **-1.0 .. -2.0**; GPU +0.2 .. +0.5 (~200 RZ ops per Skin vertex; a per-tag compute pre-pass if the vertex stage grows); GS thread +0 (its setupRows already deferred by lot 1a) | medium-high: ERSQRT / ERLENG / DIV bit-exact under RZ; the PC cannot run the native RZ code (GL), so PC checks run the emulated text | `vu/ps2_vu1_pkt_setup.inl`, `vu/ps2_vu1_pkt_mesh.inl`, `vu/ps2_vu1_pkt_mesh_strip.inl`, `vu/ps2_vu1_pkt_mesh_stripa.inl`, `inc/gs/gs_mesh.h` (in the generated code's include chain: a full rebuild on both platforms), `gs/gs_mesh_kinds.cpp`, `inc/gs/gs_mesh_kinds.h`. Its edit of the mesh head's `meshSetup` (in `gs_hw_backend.cpp`) goes through lot 1's owner as a patch, and the later-tag loop's deferral call (`tagDefer`, in `vu/ps2_vu1_pkt.inl`) through lot 2's owner | SETCHK (every deferred tag vs exact tagT, 20 rows bit for bit), VCHK=3 / 4, VSTATE, tees; console RZCHK-style check draws (as gow2-rz: native vs emulated outputs + A/A control) |
| 4 | **B: worker output by reference** (after M0's LR sample): DIRECT / PATH2 payloads from in-place chain bytes handed to the stage as (pointer, length) | <= 0.87 memcpy, minus the XGKICK copies | worker -0.2 .. -0.5 | low (lifetime: chain bytes live until the stage consumed them) | done by lot 2's owner after lot 2 (same `vu/ps2_vu1_pkt.inl`); the stage side through lot 1's owner | chain-stream check, tees |
| 5 | **Run skip by batch identity** (native-render s. 3 stage 1, per kind: 5, 4, 11, 2, 28, 12) | what lots 2-3 leave per converted run: UNPACK 1.9 + key 1.7 + glue | up to -3 .. -4 in theory | **high**: identity by address = the ruled-out LAZY / address-key family unless EE stores into REF ranges are tracked (no cheap trap on Horizon); research only | after lots 2-3 (same `vu/ps2_vu1_pkt.inl` / `ps2_vu1_pkt_mesh.inl`) | VSTATE "skip the whole run" on a copy, cache re-hash check, tees |
| 6 | **Header-speculation second executor** (the only parallel form with a bound above 0) | the whole worker | bound -8 .. -9 % (~-1.3) before ~600 hand-offs / frame and re-runs: likely ~0 | high, effort H | none assigned (would touch the whole VU1 core TU) | PAR2SIM bound already measured: not recommended |

The clock sweep is not a lot: it bounds the gain (no rate can rise) and spends what lots 1-3 free.

## 4. Recommendation
Start, in this order, with the two-agent limit:
1. **M0** (one console hold, no code): it answers whether the GPU (unmeasured since NATRZ) or the GS thread caps the
   frame at 54 fps, and gives today's per-kind worker split and the memcpy callers. If the GPU is >= ~15.5 ms, lot 1(c)
   comes before lot 3.
2. **Lot 1 (a + b)** and **lot 2 (trim C)** in parallel: disjoint files, low / medium risk, GSThread -1.5 .. -2.0 and
   worker -0.5 .. -0.8. Lot 2 ends with one PGO GEN session.
3. **Lot 3 (W1)** after lot 2's PGO session (both change the VU1 core TU; one GEN for both if they overlap in time),
   Skin / Lit first, then the strip families.
4. Lot 4 (B) only if M0's LR sample shows >= 0.3 ms/f of non-XGKICK copies. Lots 5-6 stay closed.

Expected after trim1 + lots 1-3, if M0 puts the GPU at <= ~14 ms/f: worker ~16.1 -> ~13.0-14.5, GS thread ~15.7 ->
~13.7-14.2, so the frame is bound at ~14-14.5 ms busy plus the measured ~2.4 ms beyond it: **fights ~56-60 fps** (from
53.9), with 60 reached only if the gap above the busy time also shrinks. If M0 shows the GPU at ~16-18 ms/f, the fight
stays at ~54-56 until lot 1(c) cuts the GPU. Beyond ~60 fps no lot here is enough: the next step is removing whole runs
(lot 5), which needs a way to prove a batch unchanged without hashing it.

## 5. Lot 1 status (agent gsw-lot1, 2026-12-24)
Ext branch **`gsw/lot1`** (worktree `ext/PS2Recomp-lot1`, off gow2-comb10 3bffa1f). Everything is behind env switches,
**off by default**: with neither set, the build does what update_comb10 does.
- **1a `GOW_GS_SETUP_STAGE=1`** (=2 check mode): gow2-c3's #4a (cc7245d, 127dd2d, aeedcd2) cherry-picked without #4b
  (52e8611, setLast on GSStage: not a lot-1 item, not better on the console). No conflicts. Its mode / check map moved
  from `inc/gs/gs_mesh.h` into a new `inc/gs/gs_setstage.h` (gs_mesh.h is in the generated code's include chain: a change
  there rebuilds everything, and it is lot 3's file). Lot 1a touches `gs/gs_frontend.cpp` (GS::meshDraw), not in the s. 3
  file list: no other lot names it.
- **1b `GOW_GS_LOT1_RING=1`** (`gpu/gs_hw_backend.cpp` submitMesh): each tag's slot record is written straight into the
  mapped storage ring (deko3d `meshCpu`, write-combined) in ascending word order, every word once and never read back
  (a deferred tag's rows computed first and stored in place of the ring rows; the set-up record's flag word and the
  sprite words 96-99 fixed in a local copy before the store), then one `BufferFlush`; no `meshSlotStage` + memcpy. Without
  `meshCpu` (PC GL) the same writer fills `meshSlotStage`, then BufferSubData, so the PC runs the new writer. `=2`: the
  default writer into meshSlotStage and the lot-1 writer into a scratch copy, compared word for word (`[gs-lot1-ring]`),
  default bytes uploaded. `=1` skips the `GOW_GS_SETUP_STAGE=2` comparison (it reads the slot back). Pool vertices are
  **not** written in place: the worker builds them in `gsmesh::Store` (VU1 core TU / PGO, lot 3's `gs_mesh.h`); the GS
  thread's pool upload stays one memcpy per new range.
- Not done: 1(c) (waits for M0).
- Scripts: `port/gsl1/pcbuild.sh` (PC exe, tree seeded from comb10's; port/gsl1/bin), `port/gsl1/checks.sh` (stages a-d,
  see below), `port/gsl1/build_sw.sh` + `sw.sh` (Switch, overlay on comb10's state, PGO=1 profile unchanged: lot 1 does
  not touch the two PGO sources).
- **PC exactness** (exe port/gsl1/bin md5 a89190b5..., ext cbc6d54; `port/gsl1/checks.sh`, port/gsl1/checks.out, runs
  port/gen/runs/gsl1a / gsl1b / tee_gsl1c / tee_gsl1d; each run under pc_lock with GOW_WINDOW_DISPLAY2=1, audio off,
  the fc10 suite paused around it): **all PASS**.
  a (=2 both, VCHK=3 + SETCHK): setstage 655 k tags 0 differing; lot1-ring 1.18 M batches / 2.83 M tags 0 differing
  words; VCHK 4.67 M vertices 0 bad (sprites / lines 0 bad); SETCHK 0 bad. b (=2 both, VCHK=4): setstage 1.18 M tags 0
  differing; lot1-ring 2.36 M batches / 5.88 M tags 0 differing; VCHK4 36.6 M vertices 0 bad. c (=1 both, the shipping
  form) fight tee RAWCPU 0 / 121; d (=1 both) tee without RAWCPU 0 / 121.
- **Switch package update_gl1a** (port/switch/out/update_gl1a, main **700122482fe7ffafe10aecc02b98dbba**, ELF
  /root/elf_update_gl1a.elf; update_comb10's recipe, PGO=1 with the same profile, no coverage warning; only
  gs_frontend / gs_hw_backend recompiled): **not installed, CURRENT_DEFAULT unchanged**. Same code as update_comb10
  unless the env switches are set; a console A/B needs env `GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1` vs update_comb10
  (paired ABBAAB, GSThread ms/f). Expected GS thread -1.2 (1a, c3 measured) and -0.x (1b; on the console the slot bytes
  still cross the write-combined bus once, only the staging write + read go away). User's decision.
- **Console (agent sw-ab1, 2026-12-24, port/ab1/r07_gl1a)**: only ONE gl1a run fitted in the 1.5 h hold (after the een1
  A/B), so no ABBA pair: update_gl1a with `GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1` (env lines confirmed in the log,
  installed md5 70012248, ACCEPT ok, montage correct) fps 52.0, GameThread 12.73, worker 16.90, **GS thread 16.95**,
  GSStage 5.00 ms/f vs the same hold's two comb10 runs (r02 / r03, not adjacent) fps 52.5, GameThread 12.30, worker
  17.06, GS thread 15.45, GSStage 2.87. No GS-thread gain seen (+1.5, inside the run-to-run spread 14.8-16.1 of comb10);
  GSStage +2.1 ms/f is the set-up work moved there by 1a, as designed. Not conclusive: 2-3 adjacent pairs still needed.
  M0 not run (no time left in the hold; it exists: `GOW_DK_GPU_TIME=1` + port/sh7/gputime.py, `GOW_VU1PKT_KINDTIME=1`,
  `GOW_GSW_FINE=1`).
- **Console A/B (agent sw-ab2, 2026-12-24, `port/ab2`): lot 1 CLOSES, no merge.** Method = sw-ab1's (`port/ab2/sess.sh`
  = port/ab1/sess.sh: handheld, runtime default clocks, FTP, `port/comb8/console_hw_c8.sh` once per run, so the default is
  restored and its md5 read back (d3e05ae0) after every run; fight window 105-330 s, `python -I port/ab2/absum.py`).
  Hold 1 (10:38-11:59): 3 adjacent pairs gl1a / comb10 in the order A B B A A B; gl1a = update_gl1a (md5 70012248,
  ACCEPT ok every run) with `GOW_GS_SETUP_STAGE=1 GOW_GS_LOT1_RING=1`.

  | run | package | fps | GameThread | GS worker | GS thread | GSStage ms/f |
  |---|---|---|---|---|---|---|
  | r01 | gl1a | 53.0 | 12.58 | 16.81 | 16.05 | 4.76 |
  | r02 | comb10 (death screen at the end) | 55.2 | 12.09 | 15.89 | 14.69 | 2.65 |
  | r03 | comb10 | 53.8 | 12.26 | 16.29 | 15.93 | 2.92 |
  | r04 | gl1a | 54.7 | 12.59 | 16.18 | 15.61 | 4.71 |
  | r05 | gl1a | 50.8 | 12.82 | 17.56 | 16.75 | 4.80 |
  | r06 | comb10 | 51.9 | 12.46 | 16.77 | 17.11 | 3.15 |
  | r07 | comb10 + GPU time | 53.9 | 12.09 | 16.45 | 15.53 | 2.83 |
  | r08 | gl1a + GPU time | 54.9 | 12.72 | 16.14 | 15.40 | 4.64 |

  Means of the 3 pairs gl1a / comb10: fps 52.8 / 53.6 (**-0.8**; pairs -2.2 / +0.9 / -1.1), GS thread 16.14 / 15.91
  (**+0.23 ms/f**; pairs +1.36 / -0.32 / -0.36), GameThread 12.66 / 12.27 (+0.39), worker 16.85 / 16.32 (+0.53),
  GSStage 4.76 / 2.91 (+1.85: the set-up work 1a moves there). With the M0 runs as a 4th adjacent pair (r07 / r08):
  GS thread -0.13, fps +1.0, still no gain beyond noise. Verdict rule (GS thread gain >= 0.3 ms/f and fps better): not
  met on either count, so **lot 1 closes; gsw/lot1 not merged, CURRENT_DEFAULT unchanged.** Montages
  port/ab2/r0*_montage.jpg looked at: pictures correct in every run.
- **M0, GPU time per fight frame (sw-ab2 r07 / r08, `GOW_DK_GPU_TIME=1`, `python -I port/ab2/gpusum.py <run dir>`,
  =port/sh7/gputime.py's spans in absum's 105-330 s windows)**: comb10 busy **15.58** ms/f (draw 13.03, shuffle 2.02,
  scale 0.32, present 0.10, clear 0.07), 562 draws/f, GS-thread GPU fence waits 0.16 / f = 1.44 ms/f, at 53.9 fps;
  gl1a busy 15.62 (draw 13.03, shuffle 2.03), 563 draws/f, waits 1.20 ms/f, at 54.9 fps. The GPU is busy ~84 % of
  the 18.5 ms frame: after the CPU threads (~16 ms each) it is the next limit, and a 60 fps frame (16.7 ms) leaves it
  ~1 ms. The GPU-time switch cost nothing visible (fps 53.9 / 54.9, both inside the pair runs' range).
- **Console incident (hold 2, 12:26)**: after r08's close the home-menu cursor sat on the Controllers icon (the
  custom theme), so the next four launches' A opened the grip / order applet ("game did not start", no log; the
  default restored and read back each time). Recovered by hand (pad pro, L+R, A, B, then **HOME on the home menu,
  which puts the cursor back on the first tile**); port/ab2/sess.sh now presses HOME before every run when nothing
  runs, and stops on "game did not start".
- sw-ab2 hold 3 (een1 with `GOW_EENAT_ALL=0` vs comb10, equal GameThread): docs/ee-native-plan.md s. 5.

## 6. After lot 1: GS-thread draw program delta (agent cpu-cut1, 2026-12-25)
Not one of the lots above: the ranking at CPU 1020 is optimize-plan.md s.14.1. Its top item buildable with update_comb10's
PGO profile (the GS thread's draw program / uniform work, `gpu/gs_hw_backend.cpp` only) is built as update_cpu1, ext
`gow2-cpu1`, env `GOW_GS_DRAWCACHE` (off by default; =2 check mode). Not run; PC tee pending. port/cpu1/README.md.

## 7. Lot 2 (trim C) first slice (agent cpu-vif, 2026-12-25)
Written as optimize-plan.md s.14.1 item 3 slice VIF-a (`GOW_VIF_PLAN`, ext gow2-cpu2, off by default; not built / run): span
plans of the walk only; the classify memo and the MSCAL glue are not written. port/cpu2/README.md "VIF-a".
