# update_cpu1: GOW_GS_DRAWCACHE (GS thread, draw program / uniform delta)

Agent cpu-cut1, 2026-12-25. The top item of the ranking in docs/optimize-plan.md s.14.1 that the comb10 recipe can
build (same PGO profile): the GS thread's per-draw program / uniform work. **Not installed, not run.** The A/B pairs are
another agent's job.

## Package

- `port/switch/out/update_cpu1` (same layout as update_comb10: `atmosphere/contents/0100D0D0600C0000/exefs/main` + `main.npdm`)
- exefs/main md5 **2ef563c186d847669f59ce432e76a5d9**; ELF `/root/elf_update_cpu1.elf` (WSL); symbols `syms_update_cpu1.txt.gz`
- source: ext branch **gow2-cpu1 9e64b57** (worktree `ext/PS2Recomp-cpu1`) = gow2-comb10 3bffa1f + one commit in
  `ps2xRuntime/src/lib/gs/gpu/gs_hw_backend.cpp` (3bffa1f over update_comb10's a09a0fe only adds the PC-only
  `GOW_WINDOW_DISPLAY2`)
- recipe `port/cpu1/build_bg.sh` = port/stg1/build_bg.sh = comb10's: worker-only PGO USE with `/root/pgo-data`
  (update_comb10's profile; the two PGO sources are untouched, so they were not recompiled), PS2X_ORACLES=OFF,
  PS2X_DK_DEBUG unset, INPUTS `/root/g2sw/inputs-ee2` (lang patch / overlay), JOBS 4, nice 19. Incremental over
  comb10's finished build (`/root/comb10-ov`, read-only): only gs_hw_backend.cpp, ps2_runtime.cpp, ps2_pad_rumble_win.cpp
  rebuilt; overlay `/root/cpu1-ov` 1.2 GB; log `build_update_cpu1.log`. WSL caches dropped after.

## The flag

`GOW_GS_DRAWCACHE` (env.txt), default unset = 0 = update_comb10's code path (one extra branch on a const member in
`record()`, `sendUniforms()` and `useDrawProgram()`).

| value | what |
|---|---|
| `1` | (a) `record()` (u1i / u4i / u1f / u2f) sets a dirty bit for each draw uniform whose value differs from the recorded one; `sendUniforms()` to the **same variant as its last call** sends only the dirty uniforms instead of comparing all 57 against the variant's `sent` copy; after a variant change the full loop runs as before. (b) `useDrawProgram()` finds the variant of a key through a 64-slot direct-mapped cache of map-node pointers instead of `drawVariants.find` (cleared whenever the map grows: a new variant, an alias). |
| `2` | check mode: the old full loop runs and sends (default picture); every value it sends that the dirty bits would have skipped counts as `bad`, every cached lookup is compared with `drawVariantFor` (`bad_lookup`). |

Report (both modes, needs `GOW_PERF_DIAG=1`, written with the 5 s `[gs-hw-cpu]` line):
`[gs-drawcache] 5s mode M sends S fast F fast_sent N lookups L hits H | check: bad B bad_lookup K` (cumulative).
`fast / sends` = share of draws that skip the 57-entry loop; `fast_sent / fast` = uniforms sent per fast draw;
`hits / lookups` = variant cache hit rate.

**Why it is exact.** Only `record()` writes `drawUniforms` and only `sendUniforms()` writes a variant's `sent` (grep of
the file). After `sendUniforms(v)` every uniform with a type and a location has `v.sent[i] == drawUniforms[i]`; until the
next `sendUniforms`, a uniform can differ from `v.sent` only if `record()` changed it, which sets its dirty bit. So the
fast path issues exactly the GL / deko3d uniform calls the full loop would, in the same index order, and nothing else
changes (`UseProgram` is still called every time; the same variant is returned). A variant whose map entry is
assigned anew has `syncSerial` 0 and takes the full loop. The lookup cache returns the reference `drawVariantFor`
returns for a key already in the map (nodes keep their address; entries are only ever added).

## Expected gain (ESTIMATED, not measured)

The sampler (optimize-plan.md s.1b, p1) put `useDrawProgram` (with the inlined lookup and loop) at 0.49 ms/f at 1785:
~0.74 at 1020 (x1.51). Expected **GS thread -0.2..-0.35 ms/f at 1785, -0.3..-0.5 at 1020**, depending on the fast
share in the fight. That is below the fight's run-to-run spread of one run (~1-2 ms/f on the GS thread), so it needs
the pairs and the counters, not single runs. Worker and GameThread: no change expected (no shared code).

## What to measure (console, another agent)

Per-thread ms per frame is the primary metric (GS thread first, then worker / GameThread / GSStage as controls), fps
second. Protocol: performance.md's (sw-clk1 / sw-clk2 method: `port/clk2/sess.sh` style, handheld, on the charger,
`port/comb8/console_hw_c8.sh` phase 1b fight, window 105-330 s, `absum.py`; default restored and md5 read back after
every run, env.txt removed); use sw-clk3's protocol section in performance.md once it is there.

1. **Check run** (once, either clock): update_cpu1 with `GOW_GS_DRAWCACHE=2 GOW_PERF_DIAG=1`: the last `[gs-drawcache]`
   line must show `bad 0 bad_lookup 0`; note `fast / sends` and `hits / lookups`. Montage looked at.
2. **Pairs at 1785 / 460.8 / 1600** (runtime defaults): 3 adjacent ABBA pairs (A B B A A B), A = update_cpu1 without
   the flag (= comb10), B = update_cpu1 with `GOW_GS_DRAWCACHE=1`. Both arms the same package, so only the flag differs.
3. **Pairs at 1020 / 307.2 / 1331.2** (`GOW_CPU_MHZ=1020 GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2`): the same 3 pairs.
4. Verdict rule (fixed before the runs): keep if the GS thread is lower by >= 0.2 ms/f at 1785 **and** by >= 0.3 at
   1020 on the pair means, every pair the same sign or the counters showing `fast / sends` >= 0.5, and the other
   threads and fps not worse beyond the spread. Otherwise close.

`GOW_PERF_DIAG=1` is on in all runs (console_hw_c8.sh writes it): its GS-thread clock reads (~0.5 ms/f at 1785) are in
both arms.

## Parity test (PC oracle, REQUIRED before the package counts: PENDING)

The PC is busy (the user plays), so nothing was run there. Prepared, run only when the PC is free:
1. `bash port/cpu1/pcbuild.sh` (Windows MSVC build under port/hw/build_lock.sh; seeds `ext/PS2Recomp-cpu1` from
   comb10's tree once; exe -> `port/cpu1/bin/ps2EntryRunner.exe` + `bin.md5`). The code is shared: the PC GL path runs
   the same `record()` / `sendUniforms()` / `useDrawProgram()`.
2. `bash port/cpu1/checks.sh` (stages under pc_lock, fc10 suite paused around each, `GOW_WINDOW_DISPLAY2=1`, audio off):
   - a: `GOW_GS_DRAWCACHE=2` check run: `bad 0 bad_lookup 0` expected;
   - c: `GOW_GS_DRAWCACHE=1` fight tee with RAWCPU: **0 / 121** expected;
   - d: `GOW_GS_DRAWCACHE=1` fight tee without RAWCPU: **0 / 121** expected;
   - z: flag off, tee without RAWCPU (A/A control): 0 / 121.
   The package counts only with c and d at 0 differences.

## Files

- `build_bg.sh` (Switch, WSL), `build_update_cpu1.log`, `syms_update_cpu1.txt.gz`
- `pcbuild.sh`, `checks.sh` (PC, not run)
- cleanup when closed: `rm -rf /root/cpu1-ov /root/elf_update_cpu1.elf; rmdir /root/src-cpu1 /root/cpu1-switch-build`;
  `git -C ext/PS2Recomp-comb10 worktree remove ../PS2Recomp-cpu1`
