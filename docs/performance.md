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
  (fullcheck / tees in fullcheck.md). The PC exe build `port/pwr/pcbuild.sh` (after `port/pwr/seed.sh`, not run yet: a seed cut short is redone, its marker is `out/.seeded`) and one tee (port/gen/tee.sh with
  `BIN=port/pwr/bin`, as port/gsl1/checks.sh stage d) wait for the coordinator (second deploy window of 2026-12-24). Resume: `rm port/pwr/hold` (pcbuild.sh refuses while it
  exists), `bash port/pwr/seed.sh` (no-op once `out/.seeded` exists), `bash port/pwr/pcbuild.sh`, `bash port/pwr/tee.sh`
  (pass = `shots 121 nonzero 0` in port/pwr/tee.out-style output).
- Open for the console run: the [switch-dynclk] lines (trials kept in menus and fights, set latency, no stutter at
  the changes), the guard threads' u values (GameThread as a guard too: `GOW_DYNCLK_GUARD=GSWorker,GSStage,GSThread,GameThread`),
  movie sync at the floor rates, HOME-close with the switch on (process ends within ~1 s, log has the summary).
