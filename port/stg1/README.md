# update_stg1: per-stage GPU timing (measurement only)

Agent gpu-stg1, 2026-12-25. Answers optimize-plan.md s.12.3 A0 (i) and (iii): how much of the 307.2 MHz draw time is
fragment work by fragment stage, and how much is the mesh vertex stages alone. Not installed, not run.

## Package

- `port/switch/out/update_stg1` (same layout as update_comb10: `atmosphere/contents/0100D0D0600C0000/exefs/main` + `main.npdm`)
- exefs/main md5 **c580252788183e8339fd523231ee0c4a**
- source: ext branch **gow2-stg1 3b1a05e** = gow2-comb10 3bffa1f + one commit in `ps2xRuntime/src/lib/gs/gpu/gs_dk.cpp`
  (3bffa1f over update_comb10's a09a0fe only adds the PC-only `GOW_WINDOW_DISPLAY2`)
- recipe `port/stg1/build_bg.sh` = comb10's: worker-only PGO USE with `/root/pgo-data` (update_comb10's profile),
  PS2X_ORACLES=OFF, PS2X_DK_DEBUG unset, INPUTS `/root/g2sw/inputs-ee2` (lang patch / overlay), JOBS 1, nice 19.
  Incremental: lower layers = comb10's finished build (`/root/comb10-ov`, read-only) over gow2-comb9's pair, so only
  gs_dk.cpp, ps2_runtime.cpp, ps2_pad_rumble_win.cpp were rebuilt; overlay `/root/stg1-ov` 1.2 GB, ELF
  `/root/elf_update_stg1.elf`; log `build_update_stg1.log`, symbols `syms_update_stg1.txt.gz`.
- build peak: WSL used 1.9 GB (`peak.txt`); Windows free RAM 12.5 GB / commit 18.1 GB at the start, lowest seen during the
  build 7.1 / 12.3 GB (the user's own load). WSL caches dropped after.

With none of the flags below set the package does what update_comb10 does: the new code is a return on `s->vsDiag == 0`
after each draw and two `if` in the 5 s stats print; with only `GOW_DK_GPU_TIME=1` the reports are 48 bytes apart
instead of 32 (same two counters per report).

## Flags (env.txt; all need `GOW_PERF_DIAG=1`, which console_hw_c8.sh always writes, and `GOW_DK_GPU_TIME=1`)

| flag | what it adds | picture |
|---|---|---|
| `GOW_DK_GPU_FS=1` | `[gs-dk-gpu-fs] pres=N stages=K hash=ms/Mfrag/m<mesh ms>/n<programs> ...` every 5 s: the existing per-program spans (a report at every program change) summed by **fragment stage** (source hash, low 32 bits; top 12). `m` = the part drawn behind a mesh vertex stage. | unchanged (print only) |
| `GOW_DK_VSDIAG=1` | every draw whose vertex stage is a mesh stage is issued **a second time right after itself with the rasterizer disabled**, after a full barrier, as its own timed kind: `[gs-dk-gpu-vsonly] pres=N mode=1 repeats=R total=ms/Mv hash=ms/Mv ...` by vertex stage (top 10), Mv = vertex shader invocations; `vsdiag=` on the `[gs-dk-gpu]` line. **Isolated vertex-only time.** | unchanged (timing only) |
| `GOW_DK_VSDIAG=2` | the same without the barrier: the repeat overlaps the original draw's fragment tail, so its span is a lower bound; cheaper | unchanged |

Suggested runs (stage A clocks `GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2`, the clk2 fight, as performance.md "A0 at stage A
clocks"): s1 `GOW_DK_GPU_TIME=1 GOW_DK_GPU_FS=1`; s2 `GOW_DK_GPU_TIME=1 GOW_DK_GPU_FS=1 GOW_DK_VSDIAG=1`; optionally s3
with `GOW_DK_VSDIAG=2`. Summary: `python -I port/stg1/stgsum.py <run dir> [T0 T1]` (default window 105-330 s): fragment
stage table with ns/fragment and the instruction count from port/gfxplan/stages_comb10.txt; vertex stage table with
vertex-only ms/f, K vertices/f, ns/vertex and the same stage's normal draw time ([gs-dk-gpu-vs]), whose difference is
the fragment side of the mesh draws.

## Why the vertex-only repeat does not change the picture, and its limits

- Rasterizer off = no fragments: no colour, depth, stencil or zcull writes, no fragment invocations. The rasterizer state
  bound for the repeat is flushFixedState's (defaults + no culling) with `rasterizerEnable = 0`, then the same state is
  bound back (the present pass binds the identical one), so later draws see the same state.
- The only vertex-stage side effect is MESH_STORE's write of each vertex's outputs (3 rows at meshOutAt); the stages are
  deterministic (`precise`, no atomics) and read the same slots / pool words, so the repeat writes the same bits to the
  same rows before any later command; the MESH_REPLAY reads and the CPU-side slot copies are ordered by the same
  barriers as before (the repeat precedes them; `ssboReadSinceBarrier` stays set).
- Not exact as a *time*: the mesh draws' vertex cost inside the real frame overlaps other work; mode 1 serialises each
  repeat (pipeline drain + refill per mesh draw: an upper-side figure, and it slows the frame, so fps / thread loads of
  that run are not comparable), mode 2 is a lower bound. Post-transform vertex reuse is the same as in the original
  draw. The repeats also add to `busy_ms` and to the backend's GOW_GS_GPU_TIME spans (do not combine with
  `GOW_GS_GPU_TIME=2`: its vertex counters double).
- `GOW_DK_DIAG_NOFILL` (wrong picture) is not needed any more.

## Pending

- PC oracle tee check of gow2-stg1 with the flags off (PC busy: user playing). The change is deko3d-only (gs_dk.cpp is
  not built into the PC exe), so the PC tee can only confirm the shared sources are untouched.
- Console session: done 2026-12-25 by sw-clk3 (runs port/clk3/r07_g1_fs, r08_g2_vs, r09_g3_off; FS and VSDIAG=1 at
  1785 / 307.2 / 1331.2, flags off at default clocks): results in docs/performance.md "update_stg1: per-stage fragment
  and vertex-only GPU time". VSDIAG=2 not run.
