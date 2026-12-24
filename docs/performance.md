# Performance: Switch clocks and power

Where the console's clocks are set and how they move. The speed work itself (profiles, candidates, what was built
and rejected) is in [optimize-plan.md](optimize-plan.md); this file is the clock / power side of it.

## Power
Agent pwr-dyn, 2026-12-24, ext branch **gow2-pwr** (worktree `ext/PS2Recomp-pwr`, from gow2-comb10 3bffa1f), items 0
and 1 of optimize-plan.md s. 11. Both features are **off by default** and Switch-only: with the switches off the
build behaves as update_comb10 (same clocks, same 2 s keeper), and on the PC the code is not compiled at all
(`ps2_switch_runtime.cpp` / `ps2_switch_power.inl` are Switch sources; the one line in `ps2_runtime.cpp` sits in the
`PS2X_DK` block).

### Where the clocks are set (comb10 and gow2-pwr)
- `ps2xRuntime/src/lib/ps2_switch_runtime.cpp`: `startClocks` (called in `userAppInit`) reads `GOW_CPU_MHZ` /
  `GOW_EMC_MHZ` / `GOW_GPU_MHZ` (defaults CPU 1785, EMC 1600, GPU the mode's top: 460.8 handheld / 768 docked), sets
  them through clkrst (HOS 8+, else pcv) and starts the keeper thread, which re-applies them when the system changed
  them (dock change, HOME / sleep return). `stopClocks` (in `userAppExit`) restores the rates found at start.
- gow2-pwr: the keeper holds `hzTarget` (= the start-up rate, or the governor's), waits on two events (stop, wake),
  ticks every 250 ms when a switch is on (2 s otherwise, as before).

### GOW_PWR_LOG=1: power meter (read only)
Every 5 s `[switch-power] t=.. bat <%> (raw ..) charger <none|enough|low|unsupported> vstate <..> | fg <mA> avg <mA>
<V> avg <V> = <W> | bat <C> <mV> | soc <C> pcb <C> | clk cpu gpu emc | fps late`; at start one `[switch-power] on:`
line (services, battery %, psm battery age, fuel-gauge FullCAP / DesignCap in mAh); at exit one `summary` line
(minutes, % used, %/min and minutes per 100 %, Wh from the fuel gauge while discharging, mean W).
- psm: `psmGetBatteryChargePercentage`, `psmGetRawBatteryChargePercentage`, `psmGetChargerType`,
  `psmGetBatteryVoltageState`, `psmGetBatteryChargeInfoFields` (battery temperature, average voltage),
  `psmGetBatteryAgePercentage`. Only getters.
- Fuel gauge MAX17050 over i2c (`I2cDevice_Max17050`; the npdm grants every service): registers Current 0x0A,
  AvgCurrent 0x0B, VCELL 0x09, AvgVCELL 0x19, FullCAP 0x10, DesignCap 0x18, read as the Status Monitor overlay does
  (register pointer sent, two bytes read; nothing written). mA = (s16)raw x 1.5625 / (5 mOhm x CGAIN 1.99993);
  V = (raw >> 3) x 0.625 mV; capacity mAh = raw / 2. Negative current = discharging.
- ts: SoC (TMP451 external) and PCB (internal) temperature (`tsSessionGetTemperature` on HOS 10+).
Cost: ~10 IPC calls every 5 s plus 4 i2c reads per second for the energy integral, on the keeper thread.
The user decided 2026-12-24 that no battery tests will be run; the meter stays as a diagnostic.

### GOW_DYNCLK=1: clock governor
Header comment of `ps2_switch_power.inl` is the reference; in short:
- Two axes over official rates, never above the start-up (comb10) rates: CPU 1020 / 1224 / 1428 / 1581 / 1785, GPU
  307.2 / 384 / 460.8 (/ 768 docked); EMC 1331.2 only while CPU and GPU are both at the floor, else 1600.
- **Budget** = fps measured at the top rates. After 2 s without a change the GPU and the CPU take turns to try one
  step down; the step is kept if the next full second stays >= budget x (1 - `GOW_DYNCLK_TOL`, 0.03), else it goes
  back and that rate (and the ones below) is blocked 8 s, doubling to 64 s while it keeps failing. A CPU step is
  skipped when the guard threads (`GOW_DYNCLK_GUARD`, default GSWorker,GSStage,GSThread; their CPU time per window via
  `svcGetInfo(ThreadTickCount)`, registered from ThreadNaming's `ps2xSwitchPcSampleRegister`) would need >=
  `GOW_DYNCLK_UMAX` (0.85) of their core at the lower rate (`u x f_now / f_lower`).
- **Up**: at once to the top on an fps drop below budget x (1 - 2 x tol), and in a steady scene (60 or a locked 30:
  no frame at the top rates later than the steady interval + half a field) on the first late frame: the present
  thread (`ps2xSwitchFrameDone`, one call per main-loop iteration in `ps2_runtime.cpp`) wakes the keeper, so the
  clocks rise within the frame after the late one. Unsteady scenes (fights) re-measure the budget at the top rates
  20 s (`GOW_DYNCLK_REFRESH`) after the last change.
- So fights run at the lowest rates that still hold their top-rate fps (the scope of 2026-12-24: 50-60 fps in fights
  at stock clocks is the target, the governor spends whatever slack there is), menus / pause / loading screens walk
  down to the floor in ~11 s (6 trials), movies (MPEG pictures in the last 2 s, `g_gowLastMoviePictureNs`) go to
  `GOW_DYNCLK_MOVIE_CPU` / `_GPU` (index, default 0 = floor) at once and back to the top at their end or on a picture
  later than 41.7 ms. `GOW_DYNCLK_MIN_CPU` / `_GPU` = lowest index used.
- Logs: `[switch-dynclk] on:` at start; every change `[switch-dynclk] t=.. <cpu try|gpu try|kept|cpu back|gpu back|
  top|movie> (<why>) -> cpu gpu emc | fps budget [steady] | <thread> <u> ... | set <us>` (set = the clkrst calls'
  time, the EMC / GPU change latency the plan asked for); at exit a summary (time per rate per axis, trials kept /
  reverted, returns to the top, slowest change).
- Exit / HOME / sleep: while either switch is on the runtime takes `appletLockExit` and an applet hook. HOME-close
  sends an exit request: the hook restores the start-up rates, writes the summary, waits 250 ms for the log thread and
  calls `appletUnlockExit` (libnx: the system then ends the process; the 15 s lock timeout never comes into play);
  `appletMainLoop` returns false and the normal shutdown path runs in parallel, `stopClocks` restoring again. Without
  the switches nothing changes: no exit lock, HOME-close kills the process as before and the system applies its own
  rates to the HOME menu (11.1's "probably fine, unverified" stays for the default). Focus / resume / operation-mode
  messages re-apply the held rates at once (the system resets them on the HOME / sleep return). No hook exists before
  sleep (SuspendHomeSleep: the system suspends the process itself).

### Package and verification
- **update_pwr1** (ext gow2-pwr ad96bcc, recipe of update_comb10: `port/pwr/build_sw.sh` = port/gsl1/build_sw.sh's
  overlay over comb10's upper layer, PGO=USE from /root/pgo-data on the two worker sources, inputs-ee2 (generated code
  + lang patch), release deko3d, JOBS 1; rebuilt only ps2_runtime.o / ps2_switch_runtime.o): exefs `main` md5
  **07efb4b404f4f0dffe79ffe3bd0b9691**, `port/switch/out/update_pwr1/` (not installed; CURRENT_DEFAULT untouched).
  Build under the master build lock: `bash port/pwr/build_sw_locked.sh <name>` (WSL >= 10 GB free, page cache dropped
  after; peak 0.56 GB Windows RAM).
- Console env lines to test: `GOW_DYNCLK=1` (governor), optionally `GOW_PWR_LOG=1` (meter); both off = update_comb10.
- PC: the PC compiler sees the same tokens as comb10 3bffa1f (the only change outside the Switch sources is inside
  `#if defined(PS2X_DK)`, defined only for the deko3d Switch backend, CMakeLists.txt ~295), so the PC game is comb10's
  (fullcheck / tees in fullcheck.md). **PC check done** 2026-12-24 by sw-pkg: `port/pwr/seed.sh` (seed from
  ext/PS2Recomp-comb10), `port/pwr/pcbuild.sh` (one cl.exe: CL exactly `-FI<builtin.h>`, no /MP, MSBuild -m:1; the
  seed's untracked eenat lot files are deleted first, as port/irxfix/pcbuild.sh), exe port/pwr/bin md5 d2cbb062
  (MSBuild recompiled every TU incl. the 206 runner unity files, ~35 min, peak 5.1 GB; cause not found), then
  `port/pwr/tee.sh` between fc10 items (hold.req): tee_pwr1 **`shots 121 nonzero 0 noshot 0`, stale 0 = PASS**
  (port/pwr/tee.out, runs port/gen/runs/tee_pwr1). Re-run: `rm port/pwr/hold`, `bash port/pwr/seed.sh` (no-op once
  `out/.seeded` exists), `bash port/pwr/pcbuild.sh`, `bash port/pwr/tee.sh`.
- Open for the console run: the [switch-dynclk] lines (trials kept in menus and fights, set latency, no stutter at
  the changes), the guard threads' u values (GameThread as a guard too: `GOW_DYNCLK_GUARD=GSWorker,GSStage,GSThread,GameThread`),
  movie sync at the floor rates, HOME-close with the switch on (process ends within ~1 s, log has the summary).

## Clock sweep 2026-12-24
Agent sw-clk1, console (handheld, on the charger), measurement only: the installed default **update_comb10**
(main md5 d3e05ae0) in sw-ab3's fight (phase Pb of `port/comb8/console_hw_c8.sh`: hw_test.mcd card copy, pad-script
save at 60 s, then the Pb fight), `GOW_DK_GPU_TIME=1`, the clocks as env.txt lines through `CLOCK_ENV`
(`GOW_CPU_MHZ` / `GOW_GPU_MHZ` / `GOW_EMC_MHZ`, read by `startClocks`, see above; 0 = leave the system's rate). Each
run's clocks were checked in its start-up line `[switch] mode handheld; clocks (Hz, start -> now): ...` (all rc=0, the
rates asked for). After every run the default was put back (md5 read back) and env.txt removed (its state before:
absent). Scripts `port/clk1/` (sess.sh / sess2.sh / sess3.sh = copies of port/ab3/sess.sh, chain.sh, clksum.py for the
min window, absum.py / gpusum.py from port/ab3). Fight window t in (105, 330] s, 44-45 windows of 5 s; min = the worst
5 s window (the log's finest fps resolution). ms per frame. One run per row.

| run | CPU / GPU / EMC MHz | fps mean | min 5 s | GameThread | GS worker | GS thread | GPU busy | GPU fence wait |
|---|---|---|---|---|---|---|---|---|
| r01 a (default) | 1785 / 460.8 / 1600 | 54.0 | 45.8 | 12.18 | 16.22 | 15.54 | 15.67 | 1.42 |
| r02 e | 1785 / 307.2 / 1331.2 (system rates) | 43.7 | 39.0 | 12.13 | 15.50 | 22.59 | 21.92 | 8.92 |
| r03 b1 | 1785 / 384 / 1600 | 49.4 | 39.4 | 11.97 | 16.31 | 18.44 | 18.37 | 4.58 |
| r04 b2 | 1785 / 307.2 / 1600 | 40.1 | 35.8 | 12.02 | 16.29 | 24.76 | 23.09 | 10.58 |
| r05 c1 | 1581 / 460.8 / 1600 | 53.2 | 43.2 | 12.59 | 17.05 | 15.74 | 14.97 | 0.89 |
| r06 c2 | 1224 / 460.8 / 1600 | 42.8 | 36.0 | 15.15 | 21.80 | 20.43 | 15.65 | 1.30 |
| r07 c3 | 1020 / 460.8 / 1600 | 38.2 | 34.2 | 16.68 | 24.56 | 21.02 | 14.78 | 0.26 |
| r08 d (all stock) | 1020 / 307.2 / 1331.2 | 37.3 | 34.2 | 17.16 | 24.60 | 23.25 | 21.71 | 1.90 |

Who gives way first:
- **GPU steps** (CPU / EMC at max): the GPU alone. Busy 15.7 -> 18.4 -> 23.1 ms/f, fps follows it; the GS thread's
  growth is its fence waits on the GPU (1.4 -> 4.6 -> 10.6 ms/f); worker and GameThread unchanged.
- **CPU steps** (GPU / EMC at max): the **GS worker**. 1581 costs almost nothing (worker 17.05); at 1224 the worker
  is 21.8 ms (cap ~46 fps), at 1020 24.6 ms (cap ~41); the GS thread's CPU side (~21) is next, GameThread (16.7)
  third; the GPU stays at ~15 ms/f.
- **All stock**: worker 24.6 first, GS thread 23.3 and GPU 21.7 right behind: all three must shrink for 50 fps.
- Run-to-run spread of the same setting is ~2-3 fps on the mean (sw-ab3's comb10 repeats 55.1 / 52.3), so single
  rows closer than that are not separated; the A/B pairs below are.

Not measured: power (the console stays on the charger, user decision 2026-12-24; the botbase `charge` read stayed
100 % in every run). The GoW1 reduced-CPU pass was not run: GoW1's bench (`tools/switch_bench.sh` in the GoW1 repo)
pushes an exefs over the installed GoW1 and deletes `switch/gow/env.txt`, which holds GoW1's default env.
