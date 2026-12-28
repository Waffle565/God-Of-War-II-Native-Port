# Performance: Switch clocks and power

Where the console's clocks are set and how they move. The speed work itself (profiles, candidates, what was built
and rejected) is in [optimize-plan.md](optimize-plan.md); this file is the clock / power side of it.

## Console default and its clocks (2026-12-25)
The console default is **update_irxfix** (main 61d8e6a8, the CURRENT_DEFAULT line of [status.md](status.md); user
approval, installed by agent sw-inst with `UPD=update_irxfix bash port/irxdef/inst.sh`). It runs at the runtime's own
default clocks **CPU 1785 / GPU 460.8 / EMC 1600 MHz**: the default leaves no `switch/gow2/env.txt` on the SD (the SD
holds only logs, users, lang and the default's exefs), and the install run's log.txt shows `cpu 1020000000 ->
1785000000, emc 1331200000 -> 1600000000, gpu 307200000 -> 460800000`. Install run i1 (handheld, card copies):
phase 1b fight ACCEPT ok, 50.0 fps (worker 17.5, GS thread 18.0 ms/f); phase 3 Load on a st_RHOD50 card copy ACCEPT /
LOADCHK ok; restore read back 61d8e6a8; montages port/irxdef/i1_run1b_montage.jpg, i1_run3_montage.jpg.
Rollback copy: port/switch/out/update_comb10 (d3e05ae0, the previous default; put the CURRENT_DEFAULT line back and
run any console script's restore). Every console script restores the CURRENT_DEFAULT build; the session scripts
(port/ab1-3, port/clk1-3 sess*.sh) take DEFN / DEFM from `port/hw/cur_default.sh` at start, so their test arms and
readback guard follow the line too. The sweep sections below were measured with update_comb10 / irxfix as named.

## Standing rule: bundle cuts, change the default only for a clear gain (coordinator, 2026-12-28)
- **Bundle cuts**: exact cuts that pass their own console A/B are not installed one by one; they are collected into one
  candidate package (flags on by default), and the default changes only when the bundle is worth it.
- **Only for a clear gain**: the candidate must beat the installed default clearly (beyond the scene-load noise of the
  crowd fight / bench, judged with VU runs per frame), with images exact and audio / saves / heat not worse.
- **60 min first**: before a candidate is installed it must run one 60 min in-game session (port/comb12/sess_walk_d.sh
  `h`, HSECS 3600, Claude's profile, post-session checks) as a test package; the install itself follows the usual
  install + rollback recipe ("comb12 install" below).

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

### Estimate: CPU 1428, GPU 384 vs the default (sw-clk3, 2026-12-25, desk only)
No power or battery test was run (user ban 2026-12-24; console on the charger, where the fuel gauge reads the charge
current, not the draw). **MEASURED**: nothing in watts on this console. The only measured inputs are the user's
**~30-35 min** on battery at the default clocks, the fps / thread loads of the sweep (fight: 1785 ~52.6 mean, 1428 49.2,
one run; GPU 384 49.4, one run; 1428 + 384 together never run), and that the console is an Erista T210 (RCM /
Lockpick_RCM, 16 Wh design battery). Everything below is **ESTIMATED** (P_dyn ~ f x V^2 plus a small leakage share).

| item (fight, handheld) | at 1785 / 460.8 / 1600 | basis (ESTIMATED) |
|---|---|---|
| whole console | **9-11 W** | stock Erista handheld in heavy games ~7 W (BotW-class, public figures), + CPU 1020 -> 1785 and GPU 307.2 -> 460.8 / EMC 1600 below |
| CPU cluster (4 x A57, 3 threads ~70-95 % busy) | 3.0-4.5 W | f x V^2 with T210 CPU DVFS ~1.10-1.23 V at 1785 |
| GPU (busy ~15.7 of ~19 ms) | 2.0-3.0 W | f x V^2 from the TX1's GPU at full clock, ~0.86-0.90 V at 460.8 |

| step | dynamic ratio (f x V^2) | saving | battery life from 30-35 min |
|---|---|---|---|
| CPU 1785 -> 1428 (V ~0.95-1.12) | 0.60-0.66 (-34..-40 %) | **~0.9-1.5 W** (8-17 % of the console) | x1.09-1.20: **~33-42 min (+3..+7)** |
| + GPU 460.8 -> 384 (V ~0.83-0.85) | 0.74-0.80 (-20..-26 %) | + ~0.35-0.65 W | |
| 1428 / 460.8 / 1600 total | | ~0.9-1.5 W | +3..+7 min |
| 1428 / 384 / 1600 total | | **~1.2-2.2 W** (11-24 %) | x1.12-1.32: **~34-46 min (+4..+11)** |
Battery life t' = t x P / (P - dP), P = 9-11 W. The low end pairs the small saving with the large total.

- 30-35 min at 9-11 W is 4.5-6.4 Wh drawn, a third of the 16 Wh design: the battery is probably worn (s.11's note).
  **Superseded by "Battery reading" below: MEASURED health 89.65 % (not worn); the minutes there are re-derived.**
  The gains in minutes scale with that capacity; the percentages do not.
- These clocks are not free in fps: 1428 cost ~3 fps in the fight (r27, one run, inside the noise but the worker is
  +2.2 ms/f), GPU 384 ~3-5 fps (r03, one run); together expect ~45-48 fps at today's code (not measured). The
  saving also includes the lower frame rate's lower work per second (~5-10 % of the GPU / CPU share).
- What would turn this into MEASURED: GOW_PWR_LOG=1 (update_pwr1) on battery, which the user ruled out.

### Battery reading (sw-bat, 2026-12-25, console, read only)
Handheld, on the wall charger the whole time (never unplugged), charge 100 %. Two reads with a throwaway NRO
(`port/bat/0swbat/source/main.c`, built by `port/bat/build.sh` in WSL at nice 19; launched from hbmenu, closed from
HOME, deleted from the SD afterwards) right before and right after one phase-1b fight on **update_pwr1** with
`GOW_PWR_LOG=1` (`port/bat/bat_con.sh fight`; steps take / put / pull / clean / md5 / release, port/comb8/console_hw_c8.sh: card copy, default restored, md5 d3e05ae0 read
back, env.txt removed). The NRO calls only psm / ts getters and **reads** MAX17050 registers over i2c (the same
command list as `fgRead` above); nothing was written to the fuel gauge or the charger. Files: `port/bat/bat_pre.txt`,
`bat_post.txt` (every register raw + decoded, 30 one-second current samples each), `f1_pwr_power.txt` (the 66
`[switch-power]` lines of the fight run), `f1_pwr_montage.jpg` (normal: menu, save, fight; 55.2 fps over 44 windows).

**MEASURED** (identical before and after the fight unless a range is given)
| value | reading | source | meaning with the cable in / reliable? |
|---|---|---|---|
| full-charge capacity | **4188 mAh** (FullCAP 0x10 = 0x20B7); FullCAPNom 4084, FullCAP0 4112 | gauge | the gauge's learned capacity; cable-independent. mAh = raw / 2 (5 mOhm sense, board CGAIN 2: the convention of the meter and of Status Monitor) |
| design capacity | **4667 mAh** (DesignCap 0x18 = 0x2476) | gauge | the value Nintendo programs into the gauge, same /2 convention (the cell's label says 4310 mAh / 16 Wh); only the ratio below is convention-free |
| health | **89.65 %** (Age 0x07 = 0x59A6 / 256), psm `GetBatteryAgePercentage` 89.648 %, psm info age 89.648 % | gauge, psm | = FullCAP / DesignCap (4188 / 4667 = 89.7 %); psm reports the gauge's register. Reliable as a *capacity* figure: **~10 % wear, not a worn battery** |
| cycle count | Cycles 0x17 = 100 = **1.00 cycle** | gauge | not a lifetime count (implausible for a used console; Horizon manages this register): **not reliable** |
| battery temperature | **29.6-30.1 C** (gauge Temp 29.8, psm info 29.8) | gauge, psm | reliable |
| SoC / PCB temperature | menu 32-33 / 36-37 C; fight up to **42.2 / 42.9 C** | ts | reliable |
| charge state | psm 100 %, raw 98.91 % (= gauge RepSOC 98.91 %); VFSOC 101.8 %; RemCap 4142 mAh | psm, gauge | full; psm rounds up |
| voltage | VCELL **4.200-4.204 V**, AvgVCELL 4.202 V all through the fight (psm info vavg 4201-4202 mV) | gauge | the float voltage of a full cell held by the charger |
| current during the fight | Current **-5 .. +3 mA**, AvgCurrent **-1 .. 0 mA** (66 samples, t 5-326 s); meter's W = 0.00, its summary 0.00 Wh | gauge | **net battery current**, not the draw: at 100 % the charger (EnoughPower, charging 0 = terminated) feeds the whole console and the cell is idle. The reading is correct but says **nothing** about the console's draw. Below 100 % it would read charger output minus draw, still not the draw |
| max / min since the gauge's last reset | MaxMinCurr +1360 / **-1400 mA**, MaxMinVolt 4.20 / 3.78 V, MaxMinTemp 33 / 21 C; unchanged by the fight | gauge | the fight added nothing (the cell never discharged). When the registers were last reset is unknown: a hint only (largest discharge seen ~1.4 A x ~3.9 V = ~5.5 W) |
| charger limits | input 1200 mA, fast charge 2048 mA, boost 500 mA | psm info | the BQ24193 settings psm applied. The info struct's later fields (charger input 1 mV / 15000 mA, fast 184) do not decode on this firmware: **not reliable** |

**ESTIMATED**
- Usable energy at full charge: 0.8965 x 16 Wh = **14.3 Wh** (health x label) to 4188 mAh x 3.7 V = **15.5 Wh**.
- At the desk estimate's 9-11 W for the fight at 1785 / 460.8 / 1600, that is **~78-103 min** on battery, not 30-35.
  The other way round, 30-35 min from 14.3-15.5 Wh would need **~25-31 W**, about three times any plausible
  handheld Erista draw. So the user's 30-35 min is not explained by capacity loss. Left open (not measurable without
  a battery run, which stays banned): (1) the 30-35 min did not start at 100 % / mixed other use, or (2) the cell's internal
  resistance is high (the Age figure measures capacity, not resistance: a high-resistance cell sags to the cut-off
  under 2-3 A load and shuts down early with charge left). A cell that sags would show as the console dying at a
  high reported %, which the user could notice.
- Third possibility: the real draw is higher than the 9-11 W **estimate**. 30-35 min would need ~25-31 W. Upper
  bounds from hardware data:
  - **Charger input path (bound derived from the MEASURED run)**: psm set the BQ24193 input current limit to
    **1200 mA** (MEASURED, psm info `in_lim`), charger type EnoughPower (the 15 V USB-PD class; the official adapter
    is 15 V / 2.6 A = 39 W, and Nintendo's dock also feeds the console 15 V / 1.2 A = 18 W, AnandTech 2017). So the
    input can supply at most ~15 V x 1.2 A = **18 W** (~16.5 W to the system after the buck's ~90 % efficiency).
    When the load is above the input limit, the BQ24193 makes up the rest from the cell (battery supplement mode,
    TI datasheet). In the fight the gauge read ~0 mA and MaxMinCurr did not move, so the cell supplied nothing:
    **the fight at 1785 / 460.8 / 1600 draws < ~18 W**. This assumes VBUS = 15 V. At 5 V the bound would be 6 W.
    Both rule out 25-31 W.
  - **BQ24193 itself**: input 3.9-17 V, input limit at most 3 A, battery discharge MOSFET rated up to 9 A (TI
    product page). On battery that allows ~9 A x 3.7 V = ~33 W, so the chip alone does not exclude 25-30 W. The
    bound comes from the input-path measurement above.
  - **Published Switch draw**: Nintendo gives ~4 W for handheld play. The original model's official 2.5-6.5 h on
    the 16 Wh cell is a **2.5-6.4 W** average (the worst case is 16 Wh / 2.5 h = 6.4 W), and Breath of the Wild
    gets ~4 h on that model. Digital Foundry (2019, quoted second-hand) measured ~6-7 W at the wall for much of
    Zelda's gameplay. An 11 W battery-discharge figure is quoted around AnandTech's 2017 article (second-hand, not
    tied to a game). This port's overclock (CPU 1.75x, GPU 1.5x, EMC 1600) fits inside the 9-11 W estimate plus
    margin, far from 25 W.
  - So the draw's upper bound is **~18 W** (measured input path), which gives at least 14.3 Wh / 18 W = **~48 min**.
    A higher draw alone cannot give 30-35 min. **Ruled out on its own.** Possibilities (1) (not from 100 % / mixed
    use) and (2) (high internal resistance, early cut-off) remain.
  - Sources: TI BQ24193 product page https://www.ti.com/product/BQ24193 ; AnandTech, "Playing With Power: A Look
    At Nintendo Switch Power Consumption" (2017) https://www.anandtech.com/show/11181 (adapter / dock ratings; site
    now offline, figures from search excerpts); Nintendo tech specs https://www.nintendo.com/us/gaming-systems/switch/tech-specs/
    (battery life, ~4 W handheld); Nintendo support, battery life by model
    https://en-americas-support.nintendo.com/app/answers/detail/a_id/28823/p/897 ; Digital Foundry 2019 "The new
    Nintendo Switch review: the updated Tegra X1 tested in depth" (not reachable from here, quoted via a mirror).
- What would turn the draw into MEASURED without unplugging: nothing on this board (the gauge only sees the battery
  branch; the charger's input current is not readable through psm on this firmware, see the last row).

Re-derived savings (the per-cent savings of "Estimate: CPU 1428, GPU 384" are unchanged; only the minutes move):
| clocks (fight) | battery life, base 30-35 min (user) | battery life, base 78-103 min (14.3-15.5 Wh at 9-11 W) |
|---|---|---|
| 1785 / 460.8 / 1600 (default) | 30-35 | 78-103 |
| 1428 / 460.8 / 1600 (x1.09-1.20) | 33-42 (+3..+7) | **85-124 (+7..+21)** |
| 1428 / 384 / 1600 (x1.12-1.32) | 34-46 (+4..+11) | **88-136 (+10..+33)** |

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

Later runs (same method, `port/clk1/sess2.sh` hold 2, `sess3.sh` hold 3, `sess4.sh` holds 6 / 7; table of every run
`port/clk1/tab_all.txt` from `port/clk1/tab.py`; Rhodes = phase 3 Load of `port/fullcheck/cards/st_RHOD50.ps2` (card
copy), LOAD_STAY 150: ~16 windows of gameplay near the 60 cap, then the Zeus / Blade of Olympus in-engine cutscene at a
steady ~30-31 fps with GameThread ~98 % busy; split at 40 fps). All 28 runs: default md5 read back, env.txt removed,
montage looked at; every 1b / 3 run ACCEPT ok, every Rhodes run LOADCHK ok. **The fight's run-to-run spread is ~±4 fps
on the mean and more on the min** (the same setting gave 49.0 / 54.0 / 55.1 / 48.6), so single fight rows are not
comparable within that; the per-thread ms move less.

| run | package, CPU / GPU / EMC | fps mean | min 5 s | GameThread | GS worker | GS thread | GPU busy | Rhodes gameplay / cutscene fps |
|---|---|---|---|---|---|---|---|---|
| r09 a2 | comb10 1785 / 460.8 / 1600 | 49.0 | 44.6 | 12.55 | 17.79 | 17.86 | 16.35 | |
| r10 B | comb10 1785 / 460.8 / 1331.2 | 52.3 | 45.4 | 12.78 | 16.78 | 16.80 | 16.07 | |
| r11 B | comb10 1785 / 460.8 / 1331.2 | 48.3 | 43.0 | 13.21 | 17.46 | 19.34 | 16.69 | |
| r12 A | comb10 1785 / 460.8 / 1600 | 55.1 | 51.2 | 12.05 | 15.90 | 14.68 | 15.28 | |
| r13 irxfix fight | irxfix, default clocks | 52.5 | 46.6 | 12.22 | 17.05 | 16.32 | 15.96 | |
| r14 irxfix Rhodes | irxfix, default clocks | 44.7 | 30.2 | 16.31 | 7.35 | 11.09 | 9.35 | 56.3 / 31.4 |
| r15 K (comb10) | comb10 1581 / 460.8 / 1331.2 | 51.8 | 43.6 | 13.30 | 17.37 | 16.95 | 15.47 | |
| r16 A (comb10) | comb10 1785 / 460.8 / 1600 | 48.6 | 39.8 | 12.99 | 16.23 | 18.13 | 15.41 | (Kratos died ~310 s) |
| r17 A | irxfix 1785 / 460.8 / 1600 | 53.1 | 46.4 | 12.30 | 16.33 | 16.21 | 15.78 | |
| r18 K | irxfix 1581 / 460.8 / 1331.2 | 52.7 | 50.0 | 13.26 | 17.34 | 16.20 | 15.16 | |
| r19 K | irxfix 1581 / 460.8 / 1331.2 | 46.5 | 38.6 | 13.88 | 18.82 | 19.81 | 16.43 | |
| r20 A | irxfix 1785 / 460.8 / 1600 | 46.9 | 43.8 | 12.84 | 19.09 | 17.83 | 16.60 | |
| r21 A Rhodes | irxfix 1785 / 460.8 / 1600 | 44.1 | 30.2 | 16.72 | 7.27 | 10.54 | 9.22 | 54.5 / 31.3 |
| r22 K Rhodes | irxfix 1581 / 460.8 / 1331.2 | 43.6 | 29.8 | 17.65 | 8.87 | 12.93 | 9.54 | 56.8 / 31.2 |
| r23 K Rhodes | irxfix 1581 / 460.8 / 1331.2 | 43.9 | 30.0 | 17.52 | 9.01 | 12.06 | 9.86 | 55.7 / 30.4 |
| r24 A Rhodes | irxfix 1785 / 460.8 / 1600 | 44.6 | 30.2 | 16.37 | 7.33 | 10.28 | 9.19 | 55.9 / 31.8 |
| r25 A | irxfix 1785 / 460.8 / 1600 | 55.1 | 51.6 | 12.00 | 15.96 | 14.45 | 15.25 | |
| r26 K | irxfix 1581 / 460.8 / 1331.2 | 51.3 | 42.2 | 13.43 | 17.74 | 16.86 | 15.53 | |
| r27 | irxfix 1428 / 460.8 / 1600 | 49.2 | 42.4 | 13.59 | 18.76 | 17.65 | 15.13 | |
| r28 | irxfix 1326 / 460.8 / 1600 | 41.9 | 37.4 | 14.96 | 22.22 | 21.22 | 16.51 | |

Pair means (ABBA, same package):
- **EMC 1331.2 alone** (comb10 fight, A B B A r09-r12): fps 52.05 -> 50.30 (-1.75), min 47.9 -> 44.2;
  GameThread +0.70, worker +0.28, GS thread +1.80, GPU +0.56 ms/f. The lower memory clock costs the CPU threads too
  (the GS thread most), not only the GPU. Not free; the third pair was not run (priorities changed).
- **K = CPU 1581 + EMC 1331.2 on update_irxfix** (the default candidate), fight 3 pairs (A K K A A K, r17-r20, r25-r26):
  fps 51.70 -> 50.17 (-1.53), min 47.27 -> 43.60 (-3.67); GameThread +1.14, worker +0.84, GS thread +1.46, GPU -0.16
  ms/f. Rhodes 2 pairs (A K K A, r21-r24): fps 44.35 -> 43.75 (-0.6), min 30.2 -> 29.9; gameplay 55.2 -> 56.25,
  cutscene 31.55 -> 30.8; GameThread +1.04, worker +1.64, GS thread +2.09 ms/f. Against the parity rule (within 1 fps
  on the mean AND the min): **Rhodes passes, the fight does not** (the means are inside the spread, but all CPU-side
  threads are ~1-2 ms/f slower, consistently in every pair). comb10 K vs A (r15 / r16, one pair, extra data): +3.2 fps
  (noise; r16 died near the end).
- **CPU steps on irxfix** (GPU / EMC at max, single runs; 1785 = the r17 / r20 / r25 mean): 1785 51.7 | 1581 53.2
  (comb10 r05) | 1428 49.2 | 1326 41.9 | 1224 42.8 (comb10 r06) | 1020 38.2 (comb10 r07). The drop starts between 1581
  and 1428 (worker 17.1 -> 18.8 ms/f) and is steep by 1326 (worker 22.2, GS thread 21.2): the GS worker gives way
  first at every CPU step, the GS thread (CPU side) second.

update_irxfix on the console (r13, r14, then r17-r28 as the test package): ACCEPT ok in all 14, LOADCHK ok in Rhodes,
smpd-loader "0 as IRX code, 0 IRX error reports, native error paths 0", audio-stats missing 0 / dropped 0.

Not measured: power (the console stays on the charger, user decision 2026-12-24; the botbase `charge` read stayed
100 % in every run). The GoW1 reduced-CPU pass was not run: GoW1's bench (`tools/switch_bench.sh` in the GoW1 repo)
pushes an exefs over the installed GoW1 and deletes `switch/gow/env.txt`, which holds GoW1's default env.

### Parity check A vs C on update_comb10 (sw-clk2, 2026-12-24/25)
Agent sw-clk2, console (handheld, on the charger), measurement only, sw-clk1's method (scripts `port/clk2/sess.sh` =
copy of `port/clk1/sess4.sh`, `runcon.sh`; tables from `port/clk1/tab.py` / `absum.py` / `gpusum.py`). Both arms run
**update_comb10** (the installed default, md5 d3e05ae0) installed as the test package, `GOW_DK_GPU_TIME=1`:
**A = 1785 / 460.8 / 1600** (runtime defaults), **C = 1581 / 460.8 / 1600** (`GOW_CPU_MHZ=1581`). Fight = phase 1b
(sw-ab3's fight, hw_test.mcd card copy), 3 ABBA pairs (A C C A A C); Rhodes = phase 3 Load of the
`port/fullcheck/cards/st_RHOD50.ps2` card copy, LOAD_STAY 150, 2 pairs (A C C A). Each run's start-up clock line
checked (rc=0, the rates asked for); after every run CURRENT_DEFAULT re-read, the default restored, md5 read back
d3e05ae0, env.txt removed; every montage looked at (correct; the Rhodes runs end on the Zeus FMV's first frame);
ACCEPT ok in all 10, LOADCHK ok in the 4 Rhodes runs. The card-copy store download after the fight (`ftp_tree.py
gettree`, a diagnostic copy) timed out / missed 3 files in some runs; the copy is removed from the SD anyway (final
listing: logs, users, lang). After hold 1 (2026-12-25 00:35, `port/clk2/hb.sh`) the after-effect of nor-gng's hbloader 2347-0003 (optimize-plan.md s.13.8) was checked: hbmenu opens normally from its home-menu tile (30 entries) and was closed again; no crash / fatal report newer than 2026-12-23 in atmosphere/crash_reports / fatal_reports / fatal_errors, no switch/0norgng left. **Parity rule, fixed before the runs: C within 1 fps of A on the mean AND on the min
(worst 5 s window).**

| run | arm | fps mean | min 5 s | GameThread | GS worker | GS thread | GPU busy | GPU fence wait | Rhodes gameplay / cutscene |
|---|---|---|---|---|---|---|---|---|---|
| r01 | A fight | 51.5 | 46.2 | 12.40 | 16.95 | 17.17 | 16.01 | 2.41 | |
| r02 | C fight | 49.3 | 43.4 | 13.13 | 18.05 | 19.02 | 16.07 | 2.62 | |
| r03 | C fight | 47.8 | 41.8 | 13.03 | 18.72 | 18.11 | 15.87 | 2.38 | |
| r04 | A fight | 53.3 | 43.0 | 12.23 | 16.40 | 16.05 | 15.77 | 1.74 | |
| r05 | A fight | 53.1 | 46.6 | 12.19 | 16.36 | 16.39 | 15.88 | 2.05 | |
| r06 | C fight | 49.8 | 42.8 | 12.92 | 18.25 | 17.09 | 15.71 | 1.68 | |
| r07 | A Rhodes | 44.9 | 30.6 | 16.27 | 7.30 | 11.03 | 9.34 | 0.14 | 56.3 / 31.8 |
| r08 | C Rhodes | 43.9 | 30.0 | 17.21 | 8.66 | 11.47 | 9.33 | 0.11 | 55.9 / 31.1 |
| r09 | C Rhodes | 44.2 | 29.8 | 16.94 | 8.68 | 12.19 | 9.66 | 0.11 | 55.9 / 31.0 |
| r10 | A Rhodes | 44.6 | 30.4 | 16.37 | 7.25 | 10.95 | 9.42 | 0.10 | 56.0 / 31.7 |
ms per frame; fight window t in (105, 330] s (44-45 windows), Rhodes the whole Load stay (29-30 windows).

| | fps mean | min 5 s | GameThread | worker | GS thread | GPU | verdict |
|---|---|---|---|---|---|---|---|
| fight A (3 runs) | 52.63 | 45.27 | 12.27 | 16.57 | 16.54 | 15.89 | |
| fight C (3 runs) | 48.97 | 42.67 | 13.03 | 18.34 | 18.07 | 15.88 | |
| fight C - A | **-3.67** | **-2.60** | +0.76 | +1.77 | +1.53 | -0.01 | **FAIL** |
| Rhodes A (2 runs) | 44.75 | 30.50 | 16.32 | 7.28 | 10.99 | 9.38 | |
| Rhodes C (2 runs) | 44.05 | 29.90 | 17.08 | 8.67 | 11.83 | 9.50 | |
| Rhodes C - A | -0.70 | -0.60 | +0.76 | +1.39 | +0.84 | +0.12 | pass |

Run-to-run spread of the same setting (range over the runs): fight **A-A mean 1.8 fps (51.5-53.3), min 3.6 fps
(43.0-46.6); C-C mean 2.0 (47.8-49.8), min 1.6 (41.8-43.4)**; Rhodes A-A 0.3 / 0.2, C-C 0.3 / 0.2. So in the fight
the 1 fps threshold is **below the noise** on both the mean and the min (the min more so); in Rhodes it is above it.
The fight result is not noise all the same: every pair goes the same way (A - C per pair: mean +2.2 / +5.5 / +3.3,
min +2.8 / +1.2 / +3.8), the C mean range lies wholly below the A range, and the CPU threads are slower in every C run
(worker +1.8, GS thread +1.5, GameThread +0.8 ms/f) with the GPU unchanged.

**Verdict: C (CPU 1581) is not at parity with A on update_comb10: Rhodes passes, the fight fails (-3.7 fps mean, -2.6
min).** This replaces sw-clk1's single comb10 r05 row (1581: 53.2 fps), which was inside the fight's noise. It agrees
with sw-clk1's K pairs on irxfix (CPU 1581 + EMC 1331: -1.5 mean / -3.7 min): at 1581 the GS worker (~18.3 ms/f) and
the GS thread (~18.1) both get close to the frame and the fight loses ~3-4 fps.

### A0 at stage A clocks: fragment vs vertex GPU time (sw-clk2, 2026-12-25)
optimize-plan.md s.12.3 A0 at **1785 / 307.2 / 1331.2** (`GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2`), same fight, same
package / method / restore as above. Only timing-only switches that do not change the picture: r11 `GOW_DK_GPU_TIME=1`,
r12 also `GOW_GS_GPU_TIME=2` (the backend's per-kind GPU spans with the fragment / vertex shader invocation counters,
pnames 0x7F01 / 0x7F02, gpu-sh7). Not used: `GOW_DK_DIAG_NOFILL=1` (mesh draws scissored to 1 px: wrong picture).

| run | fps mean | min 5 s | GameThread | worker | GS thread (fence wait) | GPU busy (draw / shuffle / scale) |
|---|---|---|---|---|---|---|
| r11 z1 | 42.5 | 35.2 | 12.26 | 16.62 | 23.27 (9.35) | 22.27 (18.61 / 2.94 / 0.44) |
| r12 z2 (+ counters) | 42.5 | 38.2 | 12.22 | 16.02 | 23.32 (9.19) | 22.36 (18.70 / 2.94 / 0.44) |
(sw-clk1 r02 at the same clocks: 43.7 fps, GPU 21.92.) Montages correct, ACCEPT ok, default restored both times.

What the shipped timers give (r11, `python -I port/clk2/fssum.py <run dir>`; r12, `python -I port/clk2/kindfit.py`):
- **Draw time by vertex stage** (r11, ms/f, M fragments/f, ns per fragment): plain GS 3b5a0c37 6.19 / 2.75 / **2.26**;
  family 8 f4f8c0f6 3.44 / 0.73 / 4.71; replay b277d635 3.17 / 0.76 / 4.18; shuffles 2.94 / 1.16 / 2.54; family 12
  8ebd988b 1.48 / 0.24 / 6.12; Skin 79502dfe 1.11 / 0.06 / 17.4; particles f41ff93c 0.54 / 0.19 / 2.92.
- **The same fragment stage costs more behind a mesh vertex stage**: fragment stage e38c6d18 (204 instructions) runs
  at 4.71 ns/fragment behind family 8 and 6.12 behind family 12, against 2.26 for the plain draws' average.
- **Time per fragment does not follow the fragment stage's static instruction count** (top-8 programs, r11): the
  252-instruction variant 658f3721 runs at 2.22 ns/fragment, below the 3.20 ns that one instruction per lane per cycle
  (256 lanes x 307.2 MHz) would need; the 1020-instruction uber stage 47152b07 at 3.09 (12.97 if it ran every
  instruction); a time-weighted fit ns/frag = a + b x instructions has a negative slope. The fragment stages are
  therefore not shown to be ALU-bound by their instruction counts: branches on uniforms skip, dual issue, or the cost
  is elsewhere (texture fetch, ROP / blending, quad efficiency of small triangles).
- **Fragment / vertex split, estimate** (r12, least squares over 45 windows x draw kinds, ms = a x fragments + b x
  vertices, no intercept; spans are end-of-pipe to end-of-pipe so they hold some queued work): mesh kinds 11.58 ms/f
  (2.39 M fragments, 180 K vertices): **3.28 ns/fragment + 26.7 ns/vertex = fragment ~7.8 + vertex ~4.8 ms/f**; the
  other draws 7.01 ms/f (2.93 M fragments, 16 K vertices): **1.88 ns/fragment = fragment ~5.5, vertex ~0.2**.
  Bracket: if a mesh fragment cost only the plain rate (1.88), the mesh vertex side would be 11.58 - 4.5 = ~7.1 ms/f.
  So at 307.2 MHz **fragment work ~10-13 ms/f, mesh vertex / primitive work ~5-7 ms/f** of the 18.6 ms draw time
  (shuffles 2.9 and scale 0.4 on top). 26.7 ns per mesh vertex is ~2100 lane-cycles for 470-640-instruction stages:
  the vertex side looks fetch- / latency-bound (the 27 storage loads per vertex, s.12.3 A5), not ALU-bound.

**Does the ~13 ms fragment estimate hold?** In size, roughly: the fit puts the fragment side at ~13 ms/f (upper end;
~10 with the plain-rate bracket). Its premise does not: the data do not show the fragment stages to be ALU-bound (time
per fragment does not scale with instructions), so A1's "fewer instructions = proportionally less time" is unproven,
and the mesh vertex side is at the top of s.12.2's 4-6 ms range (~5-7), which makes A5 as large a candidate as A1.
**An exact split needs a build** (not done, per brief): (i) `[gs-dk-gpu-fs]` = the top-10 by fragment stage key (data
already in `progs`, gs_dk.cpp ~1340, print only); (iii) `GOW_DK_VSDIAG=1` = each mesh draw issued a second time with
rasterizer discard (vertex-only time, picture unchanged if the extra draw is timing-only) - the exact vertex number;
(ii) `GOW_DK_FSDIAG=1` (inexact picture, untextured fragment stage) only if (i)+(iii) leave the question open. Ext
branch off gow2-comb10, flags off by default, one console session.
**Built (gpu-stg1, 2026-12-25): update_stg1** (ext gow2-stg1 3b1a05e, exefs/main md5 c5802527, comb10's recipe and PGO
profile, incremental over comb10's build): (i) as `GOW_DK_GPU_FS=1` = `[gs-dk-gpu-fs]` (top 12 by fragment stage, with
the share behind mesh vertex stages); (iii) as `GOW_DK_VSDIAG=1` (full barrier before each repeat: isolated) or `=2`
(overlapped: lower bound) = `[gs-dk-gpu-vsonly]` by vertex stage with vertex invocations; both timing-only, picture
unchanged (why: port/stg1/README.md). Flags, runs and `port/stg1/stgsum.py` in port/stg1/README.md. Not run yet; PC
tee check pending (PC busy; the change is deko3d-only).

### All-stock repeats, A S S A S A (sw-clk3, 2026-12-25)
Agent sw-clk3, console (handheld, on the charger), sw-clk2's method (scripts `port/clk3/sess.sh` hold 1,
`port/clk3/sess_j4.sh 4` hold 2 = copies of port/clk2/sess.sh; `runcon.sh`; tables `port/clk1/tab.py`, `absum.py`,
`gpusum.py`, `port/clk3/content.py`). **update_comb10** (md5 d3e05ae0) as the test package, phase 1b fight,
`GOW_DK_GPU_TIME=1`; **A = 1785 / 460.8 / 1600** (runtime defaults), **S = 1020 / 307.2 / 1331.2** (`GOW_CPU_MHZ=1020
GOW_GPU_MHZ=307.2 GOW_EMC_MHZ=1331.2`). Start-up clock line checked in every run (rc=0, the rates asked for); after every
run CURRENT_DEFAULT re-read, the default restored, md5 read back d3e05ae0, env.txt removed; every montage looked at
(correct); ACCEPT ok in all 6; final SD listing logs, users, lang. ms per frame, fight window t in (105, 330].

| run | arm | fps mean | min 5 s | GameThread | GS worker | GS thread (fence wait) | GPU busy | draws/f |
|---|---|---|---|---|---|---|---|---|
| r01 | A | 50.2 | 45.2 | 12.48 | 17.11 | 18.44 (3.34) | 16.49 | 585 |
| r02 | S | 33.3 | 28.2 | 18.11 | 27.30 | 26.43 (3.58) | 23.31 | 560 |
| r03 | S | 37.8 | 31.6 | 17.11 | 24.34 | 23.42 (1.94) | 21.74 | 538 |
| r04 | A | 54.6 | 49.4 | 12.12 | 16.43 | 15.39 (1.21) | 15.63 | 567 |
| r05 | S | 33.3 | 29.0 | 17.95 | 27.50 | 25.08 (2.81) | 22.87 | 555 |
| r06 | A | 51.5 | 44.8 | 12.35 | 16.59 | 17.59 (2.92) | 16.15 | 576 |
| A mean (3) | | 52.10 | 46.47 | 12.32 | 16.71 | 17.14 (2.49) | 16.09 | |
| S mean (3) | | 34.80 | 29.60 | 17.72 | 26.38 | 24.98 (2.78) | 22.64 | |
| S, with sw-clk1 r08 (4) | | 35.43 | 30.75 | 17.58 | 25.94 | 24.55 | 22.41 | |
| S - A (3 pairs) | | **-17.3** | -16.9 | +5.41 | +9.67 | +7.84 | +6.55 | |

- The stock fight is **bimodal**: r03 (37.8) matches sw-clk1's r08 (37.3), r02 / r05 sit at 33.3. Per-third windows
  show why: the slow runs have stretches of 15-75 s where the worker rises to 28-30.5 ms/f (fps ~31) and the other
  threads with it; the A runs show the same stretches at a smaller scale (r01's last two thirds: worker 17.0 / 18.5,
  fps 49 / 47). It is the fight's content (how many enemies / effects at once, set by the pad script against the AI),
  not the clocks: per unit of work the loads are flat (next section).
- Worker per 1000 VU runs: A 7.94 / 8.53 / 8.02, S 13.25 / 13.29 / 13.60 (x1.64); GS thread CPU part per draw A 25.4
  us, S 40.1 us (x1.58); GPU per draw A 27.95, S 41.10 us (x1.47).

**Effect on optimize-plan.md s.14**: the base moves up. s.14 used r08 alone (worker 24.60, GS thread 23.25, GPU 21.71);
the four stock runs average **worker 25.9, GS thread 24.6, GPU 22.4, GameThread 17.6, 35.4 fps** (33.3-37.8). Gaps to
< 20 ms grow to worker -5.9 (was -4.6), GS thread -4.6 (-3.25), GPU -2.4 (-1.7); with s.14's low-end items the
worker stays at ~23.0, the GS thread at ~20.6, the GPU at ~21.3-22.1. The verdict (no 50 fps at stock with the open
items) holds, with a wider margin; in the heavy stretches the stock fight runs at ~31 fps.

### Test protocol for console A/B (sw-clk3, 2026-12-25)
For any env / clock / package comparison in the phase 1b fight. Noise data: sw-clk1 / sw-clk2 / sw-clk3 fight runs
(`python -I port/clk3/noise.py` for raw metrics, `port/clk3/content.py` for the normalised ones).

Measured noise (fight, update_comb10 / irxfix):
| metric | single-run SD | SD of one A/B pair's difference |
|---|---|---|
| fps mean | 2.8-2.9 (quiet sessions ~1.0) | 3.1-3.6 |
| fps min 5 s | 3.5-3.8 | 4.4-5.1 |
| GameThread ms/f | 0.32-0.35 | 0.34 |
| GS worker ms/f | 0.9-1.05 | 1.1-1.3 |
| GS thread ms/f | 1.5 | 1.7-2.0 |
| GPU busy ms/f | 0.5-0.56 | 0.56-0.61 |
| worker ms per 1000 VU runs (clk2 + clk3) | 2.5 % (~0.42 ms/f) | ~3.5 % (~0.6 ms/f) |
| GS thread CPU (busy - fence wait) per draw | 1.5 % (~0.22 ms/f) | ~2.1 % (~0.32 ms/f) |
| GPU busy per draw | 1.1 % (~0.18 ms/f) | ~1.6 % (~0.26 ms/f) |
fps cannot resolve 1 fps: with a pair SD of ~3.3 fps, detecting 1 fps (5 % two-sided, 80 % power) needs ~70-100 pairs.
At ~52 fps, 1 fps is ~0.37 ms/f on the limiting thread, which the per-unit loads resolve with a few pairs.

**Rules, fixed before the runs:**
1. **Design**: A/B pairs in ABBA order (one block = 2 pairs, the next block starts with B: A B B A B A A B ...), same
   package unless the package is the variable, same card copy / phase, `GOW_DK_GPU_TIME=1` in both arms.
   **4 pairs** (8 runs, ~2 h, two holds). If any primary metric's mean difference falls in the grey zone +0.25 ..
   +0.75 ms/f, add 4 more pairs (decided now, not after looking at fps).
2. **Primary metric**: per-thread load, B - A per pair, mean over the pairs: GameThread ms/f, GS worker ms per 1000 VU
   runs, GS thread CPU (busy - fence wait) per draw, GPU busy per draw, each converted to ms/f at the A arm's mean
   runs/f or draws/f. **The per-unit forms are valid only when B does the same work**: B's runs/f and draws/f must lie
   within 6 % / 3 % of A's (per-run SD 4.5 % / 1.7 %); a change that removes work (fewer draws, fewer VU
   runs) is judged on the raw ms/f instead, with 8 pairs for the worker / GS thread.
3. **Parity threshold**: B is at parity if **every** primary metric's mean difference is <= **+0.5 ms/f** (halfway
   to a 1 ms/f effect, ~1.5 fps on the limiting thread at 52 fps). With 4 pairs the chance of a wrong verdict at a true
   0 or a true +1 ms/f is <= ~1 % for GameThread / GS thread / GPU and ~5 % for the worker (pair SD / sqrt(4) =
   0.17-0.3 ms/f against the 0.5 ms/f margin). A true 1 fps-sized effect (~0.37 ms/f) is caught with ~4-5 pairs on
   the GS thread / GPU forms, ~17 on the worker form.
4. **fps guard** (gross-loss check only): mean fps difference >= **-3.0** and min-window difference >= **-5.0** over
   the 4 pairs (at a true 0 each fails <= ~4 % of the time); a B that passes the loads but fails the guard is re-run (4
   more pairs) before any verdict.
5. **Validity per run**: ACCEPT ok, start-up clock line = the rates asked for, montage correct, >= 42 windows in the
   fight window; an invalid run is replaced by the same arm at the end of the session, never dropped silently.
6. Report per run (fps, min, the four loads raw and per unit, runs/f, draws/f) and the pair means; the verdict line
   names the metric that decided it.
Applied to the past checks: sw-clk2's C (CPU 1581) fails rule 3 on every CPU thread (+0.76 / +1.77 / +1.53 raw;
worker per 1000 runs +0.70 = +1.4 ms/f, GS thread CPU per draw +2.27 us = +1.3 ms/f) while the GPU passes (-0.2 us per
draw); the per-unit forms give the same verdict as sw-clk2's fps rule, with a third of the spread.

### update_stg1: per-stage fragment and vertex-only GPU time (sw-clk3, 2026-12-25)
Job from the coordinator, package **update_stg1** (installed md5 c5802527, read back; port/stg1/README.md) as the test
package, same fight / method / restore as above (`port/clk3/sess_j4.sh 4`, runs r07-r09 of hold 2; default
update_comb10 restored and read back d3e05ae0 after each, env.txt removed, ACCEPT ok in all 3). r07 / r08 at stage A
clocks **1785 / 307.2 / 1331.2**; `GOW_GS_GPU_TIME=2` not set. Summaries `python -I port/stg1/stgsum.py <run dir>`.

| run | env | fps mean | min | GameThread | worker | GS thread (fence wait) | GPU busy (draw / vsdiag / shuffle) |
|---|---|---|---|---|---|---|---|
| r07 g1 | `GOW_DK_GPU_TIME=1 GOW_DK_GPU_FS=1` | 41.7 | 34.8 | 12.40 | 15.99 | 23.74 (9.27) | 22.54 (18.85 / - / 2.96) |
| r08 g2 | `GOW_DK_GPU_TIME=1 GOW_DK_VSDIAG=1` | 36.1 | 30.4 | 12.43 | 15.68 | 27.52 (13.36) | 26.63 (19.09 / 3.92 / 2.90) |
| r09 g3 | none (flags off), default clocks | 50.9 | 45.8 | 12.73 | 17.20 | 17.32 | (no GPU timer) |
r07 matches sw-clk2's A0 runs at the same clocks (42.5 fps, GPU 22.3), so the FS print costs nothing visible; r08's
fps / loads are not comparable (the serialised repeats add 3.9 ms/f of GPU time, as the README says). r09 (flags off)
is inside today's comb10 A range (50.2-54.6 fps, worker 16.4-17.1, GS thread 15.4-18.4): it behaves like comb10.
Montages: r07 / r08 correct; r09 correct up to s_12, its fight_end frame is a full-screen red radial blur (looks like the
game's death transition; sw-clk1's comb10 r16 also ended on a death screen); not checked further.

**Fragment stages** (r07, top-12 per window, ms/f; "mesh" = the part drawn behind a mesh vertex stage; spans hold the
whole draw, vertex work included):
| fragment stage | ms/f | M frag/f | ns/frag | behind mesh | instr |
|---|---|---|---|---|---|
| e38c6d18 | **5.49** | 1.06 | 5.18 | 5.49 | 204 |
| 5f5948f7 (the shuffles: 2.96 ms, 1.16 M = A0's shuffle row) | 2.96 | 1.16 | 2.55 | 0 | 84 |
| 38cf861d | 2.71 | 0.72 | 3.74 | 0 | 204 |
| 47152b07 (uber) | 1.64 | 0.53 | 3.09 | 0 | 1020 |
| a07bba2b | 1.48 | 0.14 | **10.90** | 1.28 | 180 |
| 658ba1ce / 658f3721 / a5e58b3e / 159289b6 / 57fe5ca2 / b984cb0d / 2e2299cc / 00000002 | 1.16 / 1.04 / 0.66 / 0.63 / 0.51 / 0.51 / 0.45 / 0.19 | | | a5e5 0.66, 1592 0.35, 2e22 0.45 | |
Top 5 by cost: e38c6d18 5.49, shuffle 2.96, 38cf861d 2.71, 47152b07 1.64, a07bba2b 1.48. Sum of the draw stages
(shuffle excluded) 16.5 of the 18.85 ms/f draw time (the rest is outside the per-window top lists); behind mesh stages 8.24.

**Vertex-only** (r08, mode 1 = each mesh draw repeated with the rasterizer off after a full barrier: an upper-side
figure): **3.92 ms/f in total** (`vsdiag`); by vertex stage (vertex-only ms/f, K vertices/f, ns/vertex | that stage's
normal draw ms/f): f4f8c0f6 0.87, 23.3 K, 37 | 3.26; 8ebd988b 0.57, 11.5 K, 50 | 1.48; 79502dfe 0.54, 24.8 K, 22 | 1.20;
f41ff93c 0.53, 6.2 K, 85 | 0.79; 76afb2cc 0.42, 24.1 K, 18 | 0.12 (outside the normal top list); the rest <= 0.18.
Top 5 vertex stages = these five.

**What it means for A0's split** (performance.md "A0 at stage A clocks"): the mesh draws (~8.2 ms/f) split into **vertex
<= 3.9** and **fragment >= 4.3** ms/f; with the plain draws' ~8.3 ms/f (fragment, vertex negligible) the fragment side
is **~12.6 ms/f** (up to ~14.9 with the 2.3 ms outside the top lists) and the mesh vertex side **<= 3.9**, below A0's
least-squares 5-7. So A5 (mesh vertex fetch) can win at most ~3.9 ms/f at 307.2 (s.14's 0..-2 stays plausible, its top
end is near the ceiling); A1 (fragment work) is the larger pool, led by e38c6d18 behind mesh stages (5.5 ms/f,
5.2 ns/fragment against 2.3-3.7 for the same 204-instruction count elsewhere) and a07bba2b (10.9 ns/fragment).

### cpu2 A/B 2026-12-25 (agent sw-cpu2ab, console, handheld)
Uses the test protocol above. **A** = update_irxfix (61d8e6a8, the default, run as the test package), **B** = update_cpu2
(52eea99d, PGO USE on the cpu2 profile) with the flags off, **C** = update_cpu2 + `GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1
GOW_VIF_PLAN=1 GOW_GSOUT_REF=1`. `GOW_DK_GPU_TIME=1` in every arm; phase 1b fight (sw-ab3's), window t in (105, 330];
blocks A B C C B A / C B A A B C (each B serves both comparisons). Scripts are in port/cpu2ab (console_hw_ab.sh =
console_hw_c8.sh without the save-store pulls: ~10 min per run instead of ~12). Table and verdicts:
`python -I port/cpu2ab/ab.py port/cpu2ab/f17.lst`.
Every run: ACCEPT ok, clock line `cpu .. -> 1785000000, emc -> 1600000000, gpu -> 460800000` (handheld), montage looked
at (correct), >= 43 windows, default restored and read back 61d8e6a8, env.txt removed. SD at the end: log.txt,
log_prev.txt, users, lang. C's counters on the console: drawcache / vif-plan / w1-setup / gs-out-ref all `bad 0`.

**Fight at 1785 / 460.8 / 1600 (4 pairs per comparison):**

| run | arm | win | fps | min 5 s | GameThread | worker | wk/1000 runs | GS thread (wait) | GS us/draw | GPU | GPU us/draw | runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| r01_f17_A | A | 44 | 51.9 | 45.6 | 12.30 | 16.63 | 8.16 | 17.16 (2.52) | 25.4 | 16.09 | 28.0 | 2037.5 | 576 |
| r02_f17_B | B | 43 | 49.7 | 45.0 | 12.57 | 16.92 | 7.81 | 19.36 (3.79) | 26.1 | 16.54 | 27.7 | 2165.5 | 596 |
| r03_f17_C | C | 45 | 52.0 | 45.8 | 12.05 | 17.12 | 8.62 | 16.86 (1.99) | 25.9 | 15.80 | 27.5 | 1984.8 | 575 |
| r04_f17_C | C | 44 | 54.4 | 49.0 | 11.94 | 16.45 | 8.59 | 15.96 (1.37) | 25.9 | 15.48 | 27.5 | 1915.2 | 562 |
| r05_f17_B | B | 44 | 54.7 | 45.4 | 12.16 | 16.09 | 8.25 | 16.20 (1.50) | 25.9 | 15.60 | 27.5 | 1950.2 | 568 |
| r06_f17_A | A | 44 | 54.0 | 46.6 | 12.30 | 16.38 | 8.20 | 16.44 (1.83) | 25.3 | 15.94 | 27.6 | 1999.2 | 577 |
| r07_f17_C | C | 44 | 54.6 | 52.4 | 11.76 | 16.42 | 9.16 | 14.21 (0.62) | 25.8 | 15.04 | 28.5 | 1792.7 | 528 |
| r08_f17_B | B | 44 | 53.8 | 43.8 | 12.09 | 16.17 | 8.48 | 15.69 (1.49) | 25.6 | 15.53 | 28.0 | 1906.5 | 555 |
| r09_f17_A | A | 44 | 48.4 | 44.4 | 12.52 | 17.97 | 8.27 | 18.20 (3.29) | 25.8 | 16.42 | 28.4 | 2174.2 | 577 |
| r10_f17_A | A | 43 | 51.8 | 45.4 | 12.39 | 17.00 | 8.34 | 16.99 (2.30) | 25.4 | 15.94 | 27.6 | 2038.2 | 577 |
| r11_f17_B | B | 44 | 54.0 | 47.2 | 12.31 | 16.11 | 8.10 | 16.80 (1.81) | 26.0 | 15.91 | 27.6 | 1988.1 | 577 |
| r12_f17_C | C | 43 | 52.4 | 45.6 | 12.21 | 16.65 | 8.19 | 18.00 (2.51) | 26.5 | 16.01 | 27.4 | 2032.3 | 585 |
| mean A (4) | | | 51.5 | 45.5 | 12.38 | 17.00 | | 17.19 (2.48) | | 16.10 | | | |
| mean B (4) | | | 53.0 | 45.4 | 12.28 | 16.32 | | 17.01 (2.15) | | 15.90 | | | |
| mean C (4) | | | 53.4 | 48.2 | 11.99 | 16.66 | | 16.26 (1.62) | | 15.58 | | | |
C vs B: 4 pairs (r03_f17_C/r02_f17_B, r04_f17_C/r05_f17_B, r07_f17_C/r08_f17_B, r12_f17_C/r11_f17_B)
  work: runs/f -3.6 % (per-unit), draws/f -2.1 % (per-unit); ref runs/f 2002.6 draws/f 574.3
  raw ms/f diff: gt -0.29 worker +0.34 gsbusy -0.75 wait -0.53 gscpu -0.23 gpu -0.32
  primary GameThread: -0.289 ms/f (pair SD 0.17; pairs -0.51 -0.22 -0.32 -0.10)
  primary worker: +0.959 ms/f (pair SD 0.65; pairs +1.62 +0.67 +1.36 +0.19)
  primary GS thread CPU: +0.082 ms/f (pair SD 0.18; pairs -0.14 +0.05 +0.11 +0.30)
  primary GPU: +0.023 ms/f (pair SD 0.20; pairs -0.15 +0.05 +0.30 -0.11)
  fps diff mean +0.31 (pairs +2.4 -0.3 +0.7 -1.6), min-window diff +2.85: guard ok
  VERDICT C vs B: FAIL (worker +0.96); grey zone: none
B vs A: 4 pairs (r02_f17_B/r01_f17_A, r05_f17_B/r06_f17_A, r08_f17_B/r09_f17_A, r11_f17_B/r10_f17_A)
  work: runs/f -2.9 % (per-unit), draws/f -0.5 % (per-unit); ref runs/f 2062.3 draws/f 576.9
  raw ms/f diff: gt -0.10 worker -0.67 gsbusy -0.18 wait -0.33 gscpu +0.15 gpu -0.20
  primary GameThread: -0.097 ms/f (pair SD 0.29; pairs +0.27 -0.13 -0.44 -0.09)
  primary worker: -0.163 ms/f (pair SD 0.54; pairs -0.72 +0.12 +0.44 -0.49)
  primary GS thread CPU: +0.217 ms/f (pair SD 0.25; pairs +0.39 +0.33 -0.15 +0.30)
  primary GPU: -0.126 ms/f (pair SD 0.11; pairs -0.13 -0.08 -0.27 -0.02)
  fps diff mean +1.53 (pairs -2.2 +0.7 +5.4 +2.2), min-window diff -0.15: guard ok
  VERDICT B vs A: PASS (parity); grey zone: none

- **C vs B: FAIL** on the worker: +0.96 ms/f per 1000 VU runs at B's runs/f (raw +0.34 ms/f). C ran 3.6 % fewer
  runs/f, inside the 6 % rule. The per-run cost is also higher in the deterministic stretches (title / cutscene t 30-60
  and menus t 60-100, where runs/f are the same in both arms): C is +2-4 % per run in all four pairs. So the cost comes
  from the flags' worker work, not from fight content. Suspects: VIF-a records plans at a ~14 % hit rate; W1a / OREF
  bookkeeping. GameThread -0.29, GS thread fence wait -0.53, GPU and GS thread CPU at parity; fps +0.3, min window +2.9
  (guard ok). C does not qualify for the default.
- **B vs A: PASS** (parity; no metric in the grey zone: GS thread CPU +0.22, GameThread -0.10, worker -0.16, GPU -0.13
  ms/f; fps +1.5). The PGO rebuild on the new profile is neutral, and route f2's static profile caused no combat
  regression.
- **Not run (coordinator, 2026-12-25, fair on 14 Jan first):** the whole 1020 part (fight C vs B and B vs A, Rhodes at
  1020) is deferred until after the fair. One run, r13_f10_A (A at CPU 1020: 37.8 fps, worker 24.73 ms/f), ran before
  the change and has no pair. **Rhodes RHOD50 at 1785 was not run either: the coordinator rejected update_cpu2 on
  2026-12-25 after the fight result** (the default stays update_irxfix). After 14 Jan the line restarts as single-flag
  A/B runs, GOW_VIF_PLAN first (port/cpu2/README.md "Parked").
- From the next run on, the session uses a **launch check** (console_hw_ab.sh). Before each A press it compares
  screenshots: the first tile must be GoW II and the picker card must be "Claude". After launch it checks the title id
  and the boot log's test-card save path. Any mismatch closes the app and stops the session. (The fair review found that
  switch_lib.sh starts the first tile and picks the profile by position.)
  First console run (r14_f17_A): tile / profile / title passed, the boot-log read failed safe (the running game keeps
  log.txt open for writing, sys-ftpd 450). Since then (coordinator option (a)) the save-path test runs after close
  (finish(), log pulled; mismatch = run invalid + session stop), and every session ends with a read-back of the user's
  own saves against the protected backup manifests (port/cpu2ab/save_verify.sh; details in port/cpu2/README.md).

### Long runs for the fair (agent sw-cpu2ab, 2026-12-25, console, handheld on the charger)
Fair readiness (GoW1 repo docs/fair-readiness.md, "Console test order" item 4). update_irxfix (61d8e6a8) run as the
test package = the installed default, runtime default clocks 1785 / 460.8 / 1600, profile Claude, Rhodes st_RHOD50
card copy (phase 3), launch check + default read-back + user-save read-back after every session (port/cpu2ab/sess.sh).
- **Part 1** (r15_r17_A, 61 min, LOAD_STAY 3000: X / Y attacks, death screen -> A by port/cpu2ab/death_loop.sh):
  no progressive fps drop (58-60 fps per 5 min after the first 10 min), 15 death + continue loads fine, no errors.
  Counts for stability and reloads only: **not** for worst case (a light section: 58-60 fps vs 51-53 in the measured
  fights) and **not** for heat (update_irxfix has no power meter: GOW_PWR_LOG=1 prints nothing).
- **Part 2** (r18_r17_A, 65 min, one game process): `STAY_CMD=port/cpu2ab/reload_cycle.sh` replaces the stay loop of
  console_hw_ab.sh: 90 s of play (attacks, death screen -> A), then a menu reload, alternating pause menu -> Restart
  from last checkpoint and pause menu -> Quit Game -> Yes -> title -> Load slot 1 (port/cpu2ab/cycle.cfg). The pause
  menu cursor moves only with the left stick and a bot stick tap moves it 0-2 rows, so every step is checked on a
  shot (port/cpu2ab/menu_sel.py: the highlighted row is the bright one) with adaptive tap length; a failed step
  presses Back twice and play goes on. Calibration by hand first (port/cpu2ab/cal.sh, run r16, stopped after it).
  A first try (r17) was stopped after 16 min to fix the cursor steps (it overshot). Results (`python -I
  port/cpu2ab/load_report.py port/cpu2ab/r18_r17_A/run3`):
  - **21 loads in 62 min of one process**: 1 first Load, 5 quit + Load (15.1-15.6 s from the slot choice to gameplay,
    mean 15.3), 5 checkpoint restarts (0.4-0.5 s level load), 10 death + continue (0.4-0.5 s). 30 cycles were tried:
    the menu steps fail while a story scene plays (no pause there), which happens for ~5 min after every quit + Load
    (the save restarts at the opening of RHOD50). Load times did not grow.
  - **Memory** (log at each load end): the deko3d image pool grew 1 -> 2 chunks at the first level change and to 3
    chunks (16384 slots) at the second quit + Load (21 min), then stayed: used 62.9 MB at 21 min, 63.1 MB at 62 min;
    free slots 14503 -> 14428; GS texture cache 1880 -> 1955 (+15-35 per quit + Load). No growth across checkpoint
    restarts and deaths. A slow creep of the texture count only, far from the pool limit (~2 % of the slots per hour).
  - **fps**: gameplay windows 54-58 fps from start to end (10-15 min 57.7, 45-50 min 58.4, 60-65 min 57.6); the ~30 fps
    windows are the known RHOD50 in-engine sequence after each quit + Load (fair-readiness table 1 row 6), not a drop.
  - **Errors**: none (no OUT OF BUFFERS / allocation / assert lines; IOP irx_reached 0 failsoft 0; native error paths 0;
    audio missing_audible 0 dropped 0; only the known "no deko3d build of this shader (uber used)" notes, also in
    the install run). Montage port/cpu2ab/r18_r17_A_montage.jpg looked at: picture correct (menus, title, load
    screens, death screens, scenes, gameplay).
  - Session: launch check ok, ACCEPT ok, LOADCHK ok, default read back 61d8e6a8, SD = log_prev / log / users / lang,
    GoW II 2 and GoW 1 6 user files UNCHANGED against the protected manifests.
  - Not covered: real level transitions (walking from one level into the next; the scripted play never reaches one).
- **prof_fight.txt** (GoW 1 switch/gow, read only, port/cpu2ab/prof_read.sh -> port/cpu2ab/prof_read/): ours. 28629
  bytes, 1771 lines, remote mtime 2025-01-10 22:20 in the console's clock (all SD files carry 2025 dates: the
  console clock is behind; the user's saves show 2025-01-24 .. 02-10, so it predates them). Format = GoW 1's
  `GOW_VU1N_BLOCKPROF` output (`<pc> <n> <n>` lines + `k <hash> <pc> <pairs> <runs> <cycles>`, GoW1 docs/vu1-gpu.md:805),
  `python -I tools/vu1_hle/krank.py` reads it: 257 blocks, 3.46 M cycles, top block pc 38d0 31.9 %. Left in place.
- **Heat-hour package update_irxpwr1** (not installed, not a default candidate): ext gow2-irxpwr **448be2a** =
  gow2-irxfix 6947872 + merge gow2-pwr ad96bcc (disjoint files: the meter / governor runtime files vs the IOP sound
  file; no conflicts), update_irxfix's recipe over irxfix's overlay (`bash port/irxpwr/build_sw_locked.sh
  update_irxpwr1`, JOBS 2, only the three runtime files rebuilt), exefs main md5 **cc4be9d607b0981db7d611c075d093da**.
  Run with `GOW_PWR_LOG=1` only (GOW_DYNCLK off). Session: port/cpu2ab/sess_heat.sh arm P, group h17 (phase 1 New Game
  fight, kept going by checkpoint restarts: reload_cycle_heat.sh + cycle_heat.cfg); the log is readable only after the
  game closes, so the hour runs as segments (`HPH="1 1 1 1"`) and port/cpu2ab/heat_check.py checks the limits over all
  segments after each one (a FAIL stops the session; the default is restored as always).
- **Heat (coordinator's plan: 2-min trial, 15 min, then 60 min continuous only if the 15-min curve stays clear).**
  update_irxpwr1 + `GOW_PWR_LOG=1`, New Game arena fight (phase 1 of console_hw_heat.sh, checkpoint restarts every
  150 s, 51-56 fps), handheld on the charger. Trial r19 (5 min incl. boot): `[switch-power]` lines present every 5 s
  with SoC / PCB / battery temperature, charger, net battery power and clocks. 15-min run r20 (`python
  port/cpu2ab/pwr_curve.py port/cpu2ab/r20_h17_P/run1`; started warm ~10 min after the trial): SoC 42.4 -> 45.6 C,
  PCB 43.2 -> 46.6 C, battery 32.3 -> 33.4 C, charger "enough", battery 100 % with net ~0 W (the charger carries the
  load), clocks 1785 / 460.8 / 1600 in every minute (no drop), fps 49-56 per minute. Slope after minute 7: PCB +0.12,
  SoC +0.16, battery +0.07 C/min; on that slope PCB reaches the 48 C limit at about minute 27, so **the 60-min run was
  not started** (the curve predicts a limit). Montages port/cpu2ab/r19_h17_P_montage.jpg / r20_h17_P_montage.jpg
  looked at (fight active throughout). heat_check.py LIMITS ok on both (no limit reached yet). External picture watch
  for the 60-min run: port/cpu2ab/hang_watch.py (same picture for ~60 s -> stop.req). Handheld on the charger only;
  docked untested.
- **prof_fight.txt** moved to the GoW 1 repo (`port/swvu1/prof_fight_sd.txt`, size + md5 equal to a third fresh
  download) and deleted from the SD (port/cpu2ab/prof_del.sh; GoW1 docs/storage.md).
- **GS texture slots** (from the code; GoW1 docs/fair-readiness.md "GoW II long runs and heat"): 16384 deko3d image
  descriptor slots; on exhaustion a log line and the dummy texture (wrong textures, no hang).
- **Thermal stop** (test build only, 2026-12-25, coordinator): **update_irxpwr2** = ext gow2-irxpwr2 **0fe51e6**
  (= gow2-irxpwr 448be2a + 9fded66 / 2beb1cf / 0fe51e6), exefs main md5 **22184cad9081856e9204aa76056f0f96**, built
  with `bash port/irxpwr/build_sw_locked.sh update_irxpwr2 gow2-irxpwr2` (irxpwr's overlay, three objects); NOT a
  default, never installed as one. With `GOW_PWR_LOG=1`: when SoC or PCB >= `GOW_THERM_STOP_C` (default 48, 0 = off)
  or the battery >= `GOW_THERM_STOP_BAT_C` (default 38) in 3 meter readings in a row (5 s apart), `[switch-therm] STOP
  t=.. reason: soc / pcb / battery (...)` goes to the log; the keeper then waits until no memory-card change (format /
  write / create / delete / mkdir) ran for 10 s, closes the native save store (`ps2_native_mc2::closeForExit`: takes the
  store lock, so a card command in progress finishes first; later changes return busy) and the main loop leaves through
  the normal exit path (userAppExit: clocks restored, summary, log flushed). If the process still runs 20 s later the
  keeper ends it (`svcExitProcess`, store already closed). Every `[switch-power]` line also carries **tskin**: the tc
  sysmodule's skin estimate per sensor `(coef0 * T + 1000 * coef1) / 10000 + 500` mC, the higher of SoC and PCB, Erista
  coefficients (handheld SoC 5464 / 174190, PCB 5817 / 129580; docked by the operation mode), no IIR filter (GoW1
  docs/switch-thermal-limits.md). **The fair console is delidded with PTM: tskin from stock coefficients is indicative
  only; the raw sensors count.** Session tools: port/cpu2ab/sess_walk.sh (arm T = update_irxpwr2 + `GOW_PWR_LOG=1
  GOW_THERM_STOP_C=$THERM_C`; groups t = RHOD50 card + therm_stay.sh, w = level walk, h = r20's arena scene with
  reload_cycle_heat2.sh), console_hw_walk.sh (no HOME-close when the game ended itself), walk_report.py (timeline:
  fps, card-read sectors, temperatures, therm lines).
  - **r21** (THERM_C=44, RHOD50 card, X / Y presses + death_loop2.sh): **no stop**: max PCB 43.9, SoC 42.2, battery 32.4,
    tskin 41.0 C over 21.7 min; Kratos dies every ~80 s and the death screen / in-engine scene keep the load low (the
    arena scene of r20 reached 46.6). `[switch-therm] armed` present. Default restored, user saves UNCHANGED.
  - **r22 INVALID: hbmenu took over GoW II's title id at launch** (Atmosphere has no override_config.ini on this SD, so
    its defaults apply: launching any title with R held opens the Homebrew menu under that title's id). Tile, picker
    and title checks all passed; the menu keys then launched the homebrew **"90DNS Testing Utility"** by mistake (DDOWN +
    A in the hbmenu grid) and the stay pressed X (retry) / Y in it for 20 min. That tool only tests DNS resolution of
    Nintendo hosts; **that it changed no setting was NOT verified** on the console. The game never ran, so the SD still
    held r21's log.txt, which passed the save-path check and ACCEPT. Afterwards default 61d8e6a8 read back, SD = logs /
    users / lang, both games' user saves UNCHANGED. Who or what held R at 18:26 is open (the bot's virtual pad is
    detached and re-attached neutral by `switch_bot.py pad pro` right before every launch; no script holds buttons).
  - **Launch check after r22** (console_hw_walk.sh): switch/gow2/log.txt is deleted before every launch; **positive
    check before any game key**: port/cpu2ab/gamecheck.py must recognise GoW II's title-menu logo (edge correlation vs
    ref/title_gow2.jpg: 40 title-menu shots of r15-r21 >= 0.979, 223 other shots <= 0.128, hbmenu 0.0; threshold 0.7;
    polled up to 30 s), else HOME-close + `LAUNCH CHECK FAIL` (shotcheck.py hbmenu names the Homebrew menu) and the
    session stops; every env.txt carries `GOW_RUN_NONCE=<run>-<epoch>-<random>` and the pulled log must echo
    `[switch] env GOW_RUN_NONCE=<it>` (tested offline: r21's log fails, the same log with the line passes).
  - **Launch probe lp1 (2026-12-25 20:05-20:21, agent fair-heat4): cause of r22 NOT found.** 10 launches + closes of
    the installed default (port/cpu2ab/launch_probe.sh, r22's launch path: tile check, picker check on Claude, then
    gamecheck.py on shots every 3 s, no game key; env.txt = only GOW_MC0 on a test card + nonce), alternating P (`switch_bot.py
    pad pro` right before the tile shot and A, as in r22) and N (no pad step): **10 / 10 GoW II title menu after 9 s, no
    hbmenu** (port/cpu2ab/lp1/probe.txt, montage port/cpu2ab/lp1_montage.jpg looked at). So the pad re-attach does not
    reproduce it. What differed in r22: nothing in the launch itself (tile -> picker 11-12 s, picker -> first menu shot
    8 s, the same as r19-r21); r22 began 1.5 min after r21's session ended and ~7 min after r21's game was closed (the
    install ran ~35 s before the launch, as in r21). Open possibilities, none shown: an R press from outside the
    scripts (e.g. the right Joy-Con's R pressed by how the console lay; the user did not touch it), or a bot input
    glitch. The positive title check catches it either way (no key reaches hbmenu). Afterwards default 61d8e6a8 read
    back, SD = log_prev / log / users / lang, both games' user saves UNCHANGED.
  - **r23: the thermal stop FIRED (auto-stop proof, 2026-12-25 20:25-20:30).** `THERM_C=44 HSECS=1200 sess_walk.sh h T`,
    r20's arena scene (New Game fight + checkpoint restarts), console warm from the probe (boot reading t=5: SoC 33.9,
    PCB 38.4, battery 30.2 C). PCB 44.1 at t=229 / 234 / 239 (SoC 42.0-42.3, battery 30.7, tskin 41.0), then `[switch-therm]
    STOP t=239 reason: pcb (...)`, `save store closed (last card change 151.5 s ago); leaving through the normal exit
    path`, the exit summary written; the game was gone from the console (home menu) when the cycles next checked
    ("game no longer running: end, nothing pressed"), so the harness did not HOME-close. The run's debug save (slot 2
    of the test card) had completed with result ok 2.5 min earlier; the test store was not pulled. Clocks 1785 / 460.8
    / 1600 throughout, fight ~50-54 fps. Launch check incl. title-menu shot ok, nonce + save path ok, ACCEPT ok, default
    61d8e6a8 read back, SD = log / users / lang, both games' user saves UNCHANGED; montage r23_h_T_montage.jpg looked at
    (fight, save, then the home menu after the stop).
  - **r24 / r25 / r26: the save survives the auto-stop (manager's card check).** Group h with `HPH="1 2"`: phase 1 =
    the auto-stop run (ceiling 44), phase 2 = a new boot that Loads phase 1's debug save from the same test store
    (`LOAD2_PLAIN=1 LOAD2_MOVES=0 LOAD2_ENV=... GOW_THERM_STOP_C=52`, console_hw_walk.sh). r24 = a false LAUNCH CHECK FAIL
    before any key: the retry loops of B() / F() reused the caller's `k`, so game_check judged its first (black) shot
    ten times; fixed (`local k`), r23's pass was real (title already on shot 1). r25: stop at PCB 44.2 (t=219), the
    next boot's Load menu listed the save (slot 2, the console clock's time of the save) but the script moved to an
    empty slot (the menu opens on the newest save). **r26: stop at PCB 44.4 (t=158, store closed 72 s after the last
    card change), next boot: Load menu on slot 2 with the save, data01.bin read with fnv 317f6cefb1fb8e8d = the fnv
    written before the stop, game state 9 -> 11 at t=45.7 (LOADCHK ok), gameplay in the saved arena.** Default
    61d8e6a8 read back after each, SD = log / users / lang, both games' user saves UNCHANGED.
  - **Level walk r27 / r28 / r29: no level transition reached (walk closed by the manager).** r27 st_RHOD15: Kratos in
    an underwater shaft, hardly moves; r28 st_PEGA42: no move / attack input reaches Kratos (pause menu works; the
    cardlevel.py start cards of that chain have no start locator, docs/fullcheck.md); r29 group wn (New Game, driven
    after the debug save): the opening fight is not winnable by blind presses (death, checkpoint restart). All clean:
    ACCEPT ok, no errors, max PCB 45.8 (ceiling 48 not reached), default read back, user saves UNCHANGED.
  - **Cold hour r32 (2026-12-25 23:24 - 00:30, update_irxpwr2, ceilings 52 / 52 / 38, user-approved once).** Start
    after temperature probes r30 / r31 (`sess_walk.sh tp T`, boot reading t=5 PCB 39.2 then 39.1 C: < 0.5 C drop, so
    ~39 C board / ~35 C SoC is this console's idle floor on the charger). `THERM_C=52 HSECS=3600 EST=4200 sess_walk.sh
    h T` + hang_watch.py: r20's arena scene, 60 min of play CONTINUOUS (16 cycles, 11 menu reloads, 4 deaths answered,
    no hang, no stop). Per 5 min (`pwr_curve.py <run> 300`, fixed for the tskin field): start t=5 SoC 34.9 / PCB 39.1 /
    battery 31.2 C; PCB ~45 by minute 10, then a **plateau from minute ~10-15 to the end**: 5-min means SoC
    42.0-43.7, PCB 44.3-45.6, tskin 40.9-41.8; **max SoC 45.6, PCB 46.8, tskin 42.8, battery 33.7 C** (minute 45-50).
    The thermal stop never came near (52 / 38). Board - SoC gap 1.9-2.5 C throughout (3.1 at the end in the menus).
    tskin (computed by the meter as tc does) stayed in the handheld fan band 40-43 C (20 % rate), below the 43-48 ramp,
    far from holdable_tskin 47.5 (fan 100 %) and the 58 C sleep timer. Clocks 1785 / 460.8 / 1600 for all of the play
    (min over t 60-3600), charger "enough", battery 100 % throughout. fps (5-s windows of the play) mean 53.2, min
    38.2, below 25 only once (the 5-s window at boot). No SoC drop at equal load visible (the cycle load varies; SoC
    5-min means at minute 10-15 vs 50-55: 42.95 vs 43.43). No error lines (989 ERROR 0). Compared with r20 (15 min,
    started warm right after a trial, board slope pointing at 48 C by minute ~27) the cold start levels off ~1 C under
    48. Applies to this delidded (PTM) console, handheld on the charger, at this night's room temperature only.
    Default 61d8e6a8 read back, SD = log / users / lang, both games' user saves UNCHANGED, montage looked at.
  - **GPU 768 r35 (2026-12-26 01:11-01:33, update_irxpwr2 + `GOW_GPU_MHZ=768`, ceilings 48 / 48 / 38, 15 min arena).**
    Clock line gpu -> 768000000 (rc=0), CPU 1785, EMC 1600, handheld on the charger, boot PCB 39.3. PCB max 46.4 (minute
    7-8), then 44.6-46.0; SoC max 45.4, tskin 42.7, battery 32.6. At t 300-1100 s it equals r32 (460.8): SoC mean 42.82 vs
    42.85, PCB 44.66 vs 44.86, gap 1.84 vs 2.01, fps 54.1 vs 54.2 (5-s min 46.2). GPU 768 adds no heat and no fps in this
    handheld scene (GPU not the limit); prediction under 48 by ~1.5 C. No stop, no hang; saves UNCHANGED.

### cpu2 restart: combined A/B g17 (agent perf-cpu2s, 2026-12-26/27, console, handheld on the charger) - HANDOFF
Plan, desk findings and the decision rule (fixed before the runs): port/cpu2/README.md "Restart 2026-12-26". Arms in
update_cpu2 (one package): B = flags off, T = `GOW_W1_SETUP=1 GOW_GSOUT_REF=1 GOW_GS_DRAWCACHE=1` (VIF_PLAN dropped:
its 1024-slot table thrashes); `GOW_DK_GPU_TIME=1` in both; f17's fight (phase 1b) at 1785 / 460.8 / 1600; block
`RGAP=120 bash port/cpu2ab/sess.sh g17 BTTB` (23:38-00:26), manifest port/cpu2ab/g17.lst.
| run | arm | fps | min 5 s | GameThread | worker | wk / 1000 runs | GS thread (wait) | GPU | runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|---|
| r47 | B | 49.5 | 45.2 | 12.48 | 17.87 | 8.38 | 17.67 (2.48) | 16.35 | 2132 | 578 |
| r48 | T | 51.6 | 44.8 | 12.08 | 17.53 | 8.83 | 15.73 (1.31) | 15.70 | 1984 | 560 |
| r49 | T | 48.9 | 42.8 | 14.24 | 17.33 | 8.22 | 18.42 (3.13) | 16.14 | 2108 | 554 |
| r50 | B | 54.4 | 46.4 | 12.16 | 16.19 | 8.29 | 16.05 (1.45) | 15.72 | 1953 | 570 |
- Threshold (rule written before the runs): gain only if the mean primary <= -max(2 x |B1 - B2|, 0.5) ms/f; B1 - B2 on
  the worker metric = (8.38 - 8.29) x 2.04 = 0.18, so the bar was **-0.5 ms/f**.
- **ab.py T vs B (2 pairs): worker +0.40 (pairs +0.92 / -0.13), GS thread CPU +0.42 (-0.30 / +1.13), GameThread +0.85,
  GPU +0.37 (-0.15 / +0.89); fps -1.7 (pairs +2.1 / -5.4), min window -2.0. VERDICT FAIL** (no gain anywhere; ab.py's own
  rule also flags GameThread). Cross-check ab_res.py (residual vs the f17 A/B fit): worker B +0.31 / T +0.69, GS CPU
  B +0.17 / T +0.66: same sign, T not better. Pair 2 (r49) looks like a heavier fight stretch (GameThread +2.1, GS wait
  3.1), so the size is noise-inflated, but no pair shows the expected worker -0.5.
- GPU ms/f (handheld 460.8, for the docked 1080p estimate): 15.7-16.35 in all four runs, flags change nothing on it.
- Stability: 4 / 4 ACCEPT ok, launch checks ok (GoW II tile found with GoW 1 first, title menu on shot 1, nonce and
  save path after close), default **61d8e6a8 read back after every run**, GoW II user saves UNCHANGED after the session
  and GoW 1 (7 files) UNCHANGED too; console lock released. No temperature data (update_cpu2 has no meter).
- **Next (coordinator's order, not started here):** T even or worse -> one pair W (`g17 BW`) and one pair O (`g17 OB`),
  same rule; if neither shows <= -0.5 ms/f on the worker, **close the cpu2 line** (tag the branch, keep the package until
  closed). Worst-scene package update_cpu2w (ext gow2-cpu2w 4993086, recipe port/cpu2w/build_sw_locked.sh) is only worth
  building if W or O passes; it needs a build slot from the coordinator.
- Tool changes this step (master e0154ce and before): console_hw_ab.sh carries console_hw_walk.sh's launch fixes;
  sess.sh arms T / W / O / D, group g17, `RGAP` cooling gap; port/cpu2ab/ab_res.py.
- **Closed 2026-12-27 (coordinator): guadagno non dimostrato, sotto il rumore del metodo** (gain not demonstrated,
  below the method's noise; not "useless"). The two T-B pairs differ by ~1 ms/f on the worker (+0.92 / -0.13), the
  expected gains are 0.2-0.5 ms/f: the fight is not repeatable enough. W / O pairs not run, update_cpu2w not built;
  code kept on gow2-cpu2 / gow2-cpu2w for a re-judge on a bench with spread < 0.2 ms/f (next section).

### Repeatability bench (agent perf-bench, 2026-12-27, console, handheld on the charger) - HANDOFF
Question: is any heavy scene repeatable enough (launch-to-launch spread < 0.2 ms/f) to judge 0.2-0.5 ms/f worker gains?
**Answer for the crowd fight: no.** Tools port/bench1/: `bench_stay.sh` (STAY_CMD: `BENCH_KEYS=block` holds L = L1
block for the whole stay so Kratos kills nothing, `none` presses nothing), `series.py` (per-5-s series of one run, warp
arrival marked), `spread.py` (frame-weighted means over (arrival + 30, arrival + 180] s and mean / SD / range over runs),
`sess_walk_w.sh` got `USERCHK=1` (a title already running before a launch stops the session, console left as is).
Scene: update_irxp1 (temporary exefs, arm X: meter + `GOW_THERM_STOP_C=48` + `GOW_PAD_P1_ONLY=1`), Rhodes card,
`GOW_WARP=SPIR38` (crowd fight in the stained-glass hall, as r43), block held 230 s, 1785 / 460.8 / 1600.
Sessions `WARP_SEQ="SPIR38 ..." sess_walk_w.sh w XXX` 00:38-01:05 (r51-r53, identical) and 01:10-01:29 (r54-r55, +
`GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSWorker,GSThread GOW_PC_SAMPLE_CORE=3` for the profile).
| run | fps | min 5 s | GameThread | worker | wk / 1000 runs | GS thread (wait) | GPU | VU runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|
| r51 | 48.3 | 44.4 | 12.35 | 16.56 | 7.74 | 20.29 (5.07) | 17.51 | 2139 | 601 |
| r52 | 47.4 | 44.2 | 12.44 | 18.35 | 8.36 | 17.75 (3.16) | 16.68 | 2196 | 571 |
| r53 | 55.5 | 52.8 | 12.16 | 15.58 | 8.02 | 16.73 (2.17) | 16.67 | 1941 | 571 |
| r54 (sampler) | 53.5 | 51.4 | 11.86 | 16.13 | 8.80 | 15.11 (1.41) | 16.41 | 1833 | 542 |
| r55 (sampler) | 54.2 | 51.0 | 11.90 | 16.20 | 8.76 | 14.99 (1.02) | 16.12 | 1848 | 545 |
- **Spread r51-r53 (same package, same env, nothing changed): worker range 2.77 ms/f (SD 1.41), GS thread 3.57
  (wait 2.90), GPU 0.84, GameThread 0.28, worker per 1000 runs 0.61, fps 8.1, min window 8.6; VU runs/f 1941-2196
  (range 255 = 12 %), draws/f 571-601.** All five: range worker 2.77, GS thread 5.30, GPU 1.39, runs/f 363. Target was
  < 0.2: missed by 10x. The VU-run count itself moves 12 %, so the scene is not repeatable: holding block keeps the crowd
  alive but Kratos is pushed around and the camera changes framing (r52's shots: close in, then a wide view; r51 stayed
  close). r54 / r55 happen to agree (worker 0.07, GS 0.11, GPU 0.29 apart), as r42 / r43 did with play_stay (0.12):
  two launches can coincide by chance, the next one can be 2 ms away, so pairs prove nothing.
- Normalising does not rescue it: worker per 1000 runs still spans 7.74-8.36 (r51-r53), because the kind mix changes
  with the framing; within r52 / r43 the per-window cost per run anticorrelates with the GS thread CPU (-0.6).
- **What limits the frame here is not the worker**: GS thread busy ~99 % of wall time (CPU 14.6-15.2 + fence wait 1-5
  ms/f), GPU 16.1-17.5, worker 15.6-18.4 with ~2.6 ms/f idle (sampler: svcWait 2.34). In the worst windows (r43 t 320-330)
  the frame is 25-27 ms against worker 20 / GS 21.6 (wait 9.6) / GPU 19.6: GS thread and GPU serialise.
- Heat: SoC <= 45.3, PCB <= 46.1, battery <= 32.9 C over the five runs (ceilings 48 / 48 / 38), no thermal stop.
- Stability: 5 / 5 ACCEPT ok, LOADCHK ok, launch checks ok, default **61d8e6a8 read back after every run**, save_verify
  after both sessions UNCHANGED (GoW II 2 files, GoW 1 7 files vs 2026-12-26_1149), post_check below.

**Worker profile of the bench scene (r54, sampler on core 3, 8025 frames, busy 16.07 ms/f at 1833 runs/f;
port/bench1/r54_wprof.txt, stage rules of port/wprof/wprof.py):** mesh tag rest 3.96 (mesh::tag<Skin,SetA> 0.90,
<Lit,SetA> 0.46, meshu::tag 0.53, meshg::tag<Ad23T> 0.40, meshsa 0.31, finishes 0.78), runUnlit<K> bodies 2.50 (K 5 0.50,
6 0.47, 28 0.27), clip 1.57 (clipTagsT<SetA> 1.03, stripSkip0 0.28), UNPACK 1.57, set-up 1.57 (pathA 0.69, pro 0.48,
tagCheckedA 0.23), VIF walk 1.13, output copies 1.12 (memmove 0.80), tpart 1.06, glue 0.69, CPU vertex kernels 0.53, key
compact 0.22. addr2line on /root/elf_update_irxp1.elf gives no source lines (`?`), so no per-line split (keysum.py's
key-loop share could not be taken; the key loops sit inside "mesh tag rest"). **GS thread profile (r54, busy 13.92
ms/f + waits; port/bench1/r54_gsthread_prof.txt):** memmove 2.33, submitMesh 1.28, gsmesh::setupRows 1.06, draw 0.76,
gsmesh::skin 0.62, CLUT loads 0.83 (store 0.48 + backend 0.36), BeginTransfer 0.44, sendUniforms 0.44, texture-store
hashing / records ~0.8.

**Fixed-capture replay as a worker bench (desk; task 3).** What exists: `GOW_VIF1_REC` (PC recorder of the VIF1 stream
between runs, tools/vu1/vifr2rec.py) and the VU1 replay harnesses (tools/vu1/harness, x86 + aarch64 qemu with A57
instruction counts; tools/vu1/pkt reccheck: `vu1pktRunRec` runs the packet path on records). They replay single runs,
not the production worker. Proposal `GOW_GSW_CAPTURE` / `GOW_GSW_REPLAY` on the Switch build:
1. Capture (Switch or PC, one launch of the bench scene): at the worker-job queue in `PS2Memory::sendDmaChain`
   (ps2_memory.cpp, not a PGO source) write each VIF1 job as flat bytes (inline bytes + the RAM segments of an in-place
   chain, as `GOW_CHAIN_VERIFY` already copies them) with a frame marker per present, plus a snapshot of VU1 data / code
   memory and the VIF1 registers at the first frame. ~210 KB per frame (chain_kb 38 MB / 5 s): 600 frames ~ 130 MB.
2. Replay: env at boot, after the title menu: the EE thread parks, the snapshot is restored, the jobs are queued to
   the real worker frame by frame (copied, not in place) K times, `[gsw-split]` per pass + a mean / SD line. The GS
   thread and GPU consume the output as usual (the picture may be wrong without the GS memory state; the worker's work
   is not), or a null sink for worker-only numbers.
3. What it gives: identical input every pass and every launch, so the spread is clock / cache noise only (expected
   well under 0.1 ms/f over 600 frames x K); A/B of two packages = two launches on one capture. It does not include
   the EE's memory traffic (GameThread off): absolute worker ms/f will be lower than in game; fine for deltas of
   worker-local changes, not for GS-thread / GPU interplay. Content caches (KeyTab, drawcache, tpart memo) see the same
   sequence every pass: hit rates as in game after the first pass.
4. Cost: ~300-500 lines in non-PGO files (ps2_memory.cpp, the switch runtime), PC check that a replayed pass emits the
   same GS output hashes as the capture (existing tee machinery), one Switch build on a slot (no new PGO session: the
   PGO TUs stay untouched), one console hold for capture + validation (3 launches, target spread < 0.1). ~2-3 agent
   days. PC alone is not enough: x86 timings do not transfer and qemu icount ignores the memory system.

**Lever (desk, task 4).** On this scene a worker gain alone buys no fps (GS thread is the limiter); the worker items
>= 2 ms/f are only groups: the Skin / Lit SetA tag path (clipTagsT<SetA> 1.03 + mesh::tag<Skin / Lit,SetA> 1.36 +
pathA / pro / tagCheckedA 1.40 = **3.8 ms/f** for kinds 5 / 4) and runUnlit<K> + meshu::tag / finish (3.3).
- **Proposed worker lever: one fused native routine per Skin / Lit SetA tag** (clip test + record build + set-up in
  one pass, no per-group dispatch / re-reads), target half of 3.8 = **-1.5 .. -2 ms/f** worker. Evidence: only the
  function split above (no source lines in this ELF; a line split needs an ELF with DWARF lines, or wprof on a build
  that keeps them). Risk medium; it is in the VU1 core TU, so a PGO GEN session comes with it. Not W1-style deferral:
  that moves set-up onto the GS thread (setupRows is already 1.06 ms/f there), the limiter of this scene.
- **For fps the GS thread has to move with it**: memmove 2.33 ms/f is its largest item (callers: `GOW_PC_SAMPLE_LR`
  on the GS thread, one profiling launch), then submitMesh 1.28 / setupRows 1.06; lot 1 (1a + 1b ring in place, built
  on gsw/lot1) was closed on the same noisy fight A/B (+0.23, pairs +1.36 / -0.32 / -0.36) as cpu2: both are
  "not demonstrated", not "no gain".
- **Order recommended**: (1) the capture / replay bench above (the only way to see < 2 ms/f); (2) re-judge the built,
  parked flags on it at no build cost (cpu2 W1 / OREF / DRAWCACHE, lot 1a / 1b: all PC-gated); (3) the fused SetA path.
- After the sessions: post_check (01:35-01:43) **POSTCHECK OK**: GoW II exefs main 61d8e6a8 = default, switch/gow2 =
  log.txt / users / lang (no env.txt, no test card), G1VERIFY OK, ENVRESTORE OK (GoW 1 env.txt b9e9aa2a). Logs
  port/bench1/sess_b1.out, sess_b2.out, post_b1.out (gitignored), runs port/cpu2ab/r51-r55_w_X.
- **Handoff / next**: no package was built, nothing installed; update_irxp1 stays a test package. Next step needs a
  build slot: the GSW_CAPTURE / GSW_REPLAY hooks (spec above) on the irxfix tree.

### GS chain bench: capture / replay of the worker -> GS thread -> GPU chain (agent perf-gswb, 2026-12-27, desk + PC) - HANDOFF
Code written, **not built yet** (WSL / Switch build waits for a slot from the coordinator; no console session). Ext branch
**gow2-gswb** (ext/PS2Recomp-gswb, on gow2-irxwarp-p1 ef35a63 = update_irxp1's source), commit e4e745d; recipe
port/gswb/build_sw.sh (+ build_sw_locked.sh) -> test package **update_gswb1**, never a default, never installed as one.
**Design** (ps2xRuntime/src/lib/gow_gsw_bench.h / .inl; everything returns at once unless an env below is set):
- **Capture** `GOW_GSW_CAPTURE=<file>` (`GOW_GSW_CAPTURE_AT=<s>` after the first DMA chain, default 60;
  `GOW_GSW_CAPTURE_FRAMES`, default 300 full frames; `GOW_GSW_CAPTURE_MB` cap, default 400): at the three places the EE
  queues a GS worker job (deliverDma, the end of a streamed in-place chain, the end of a streamed byte chain) each job is
  written as it was queued: its kind (flat VIF1 / in-place segments / streamed in-place segments / PATH3), inline bytes,
  segment list and the RAM bytes of the in-place segments (read at the queue time: GOW_CHAIN_VERIFY showed the game does
  not rewrite them before the worker reads them). Every host present (GS::latchHostPresentationFrame) is an event with
  the display registers. Snapshot at the start (EE, worker + stage + GS thread drained): VU1 code / data, VIF1 and GS
  privileged registers, PATH3 mask, gsmesh ring position / quarter, the 4 MB GS memory image (refreshDisplaySnapshot =
  the texture store's Snapshot). ~210 KB per frame (r54-class fight): 300 frames ~65 MB, 600 ~130 MB.
- **Replay** `GOW_GSW_REPLAY=<file>` (`GOW_GSW_REPLAY_AT=<s>`, default 40 = title menu, no warp; `GOW_GSW_REPLAY_K`,
  default 5; `GOW_GSW_REPLAY_AHEAD` presents in flight, default 2): the game thread stops running the game inside
  sendDmaChain and feeds the real worker. Jobs are rebuilt with the same kind (a streamed chain as a fully published
  GsChainStream, so runVif1SegStream / runVif1Segments / processVIF1Data run as in the game); in-place segment bytes are
  written back to guest RAM at their addresses (only where they differ; a 4 KB page a queued job still reads is rewritten
  only after that job is done: worker done counter + page table). A present is a marker job (no items): the worker spins
  the fake slowdown, pushes a marker packet into the GS stage queue; the stage's process function (ps2_runtime.cpp)
  restores the captured display registers and latches the frame, so the Present op reaches the GS thread right after
  that frame's draws, in order. Host latches are suppressed while replaying. **So the worker, the GS stage, the GS thread
  (draw / submitMesh / setupRows / texture store / Present) and the GPU all do the game's work; only the EE (GameThread)
  is out.** A pass ends when the GS thread has executed its last present.
- **Same state every pass**: before each pass: drain (worker, stage, GS thread round trip, mesh consumers), restore VU1
  code (+ markVU1CodeModified) / data, VIF1 registers (+ the parser's pending state), GS privileged registers, mesh ring
  position, then the 4 MB image is uploaded again through PATH3 (one 1024 x 1024 PSMCT32 transfer, not timed) and the
  PATH3 mask restored. Not restorable from outside (private / PGO TU): GS frontend registers, content-keyed caches
  (KeyTab, tpart memo, mesh pool, texture records, render targets): a pass starts from the previous pass's end, identical
  from pass 2 on. **Pass 1 is printed as `cold`, passes 2..K as `warm` + mean / SD / range over the warm passes.**
- **Output** `[gsw-rep] cold|warm pass=N frames presents jobs wall_mspf worker_mspf gs_mspf gswait_mspf gpu_mspf
  cpu_worker_mspf cpu_stage_mspf cpu_gs_mspf runs_pf draws_pf ram_writes ram_waits hash_checked hash_bad`, then
  `[gsw-rep] warm passes=... mean/sd/range`, then `[gsw-rep] done` (game thread parked: close the title). Frames = the
  capture's full frames (presents with a job since the previous one); presents (incl. collect-only) are replayed as
  captured. GPU ms needs `GOW_DK_GPU_TIME=1` (timestamps collected at fence waits: the last 1-2 frames of a pass land
  in the next; equal for every warm pass). CPU = svcGetInfo ThreadTickCount (Switch only).
- **Validation knobs**: `GOW_GSW_FAKE_WORKER_US=n` (busy-wait n us per present on the worker, at the marker),
  `GOW_GSW_FAKE_GST_US=n` (n us per executed Present on the GS thread). Expected shift = n x presents / frames.
  `GOW_GSW_HASH=1`: FNV hash of every job's GIF output at the GS stage input (job-end markers through the stage),
  stored per job in the capture and compared per pass (`hash_bad` must be 0: the worker produced the game's GS input).
- Files: gow_gsw_bench.h / .inl (new), ps2_memory.cpp (hooks + include), ps2_runtime.cpp (GS / memory pointers, stage
  marker / hash, VU runs), gs_stage.cpp / gs_threaded_backend.cpp (thread handles, GS busy, presents, GS fake),
  gs_frontend.cpp (present capture / suppression), gs_dk.cpp (fence wait, GPU ns, draws). **No PGO source**
  (ps2_vu1_core.cpp, ps2_vif1_interpreter.cpp) and no widely included header touched: no PGO session, no runner rebuild.
- Checks done: MSVC /Zs (syntax + semantics) of ps2_memory.cpp (+ .inl), ps2_runtime.cpp, gs_stage.cpp,
  gs_threaded_backend.cpp, gs_frontend.cpp clean (cl 14.51, the cpu2 PC build's include paths; script in the agent's
  scratchpad). Not checked by a compiler: the Switch-only lines (svcGetInfo / threadGetCurHandle, gs_dk.cpp).
- **Not done yet: the PC hash check** (needs a PC exe: a fresh worktree build is heavy; light alternative = the bench
  commit on a temp branch in an existing PC build tree, ~5 TUs + link). PC run: `PS2X_GS_WORKER=1` (+ the fullcheck env),
  capture with `GOW_WARP=SPIR38 GOW_GSW_CAPTURE=port/gswb/cap/spir38.gswb GOW_GSW_HASH=1`, replay with
  `GOW_GSW_REPLAY=... GOW_GSW_HASH=1 GOW_GSW_REPLAY_K=3`; pass rule: hash_bad 0 in every pass, runs / draws per pass equal.
- **Console plan** (needs the build slot + a console go; captures in sdmc:/switch/gow2/gswb/, deleted after the test,
  gitignored port/gswb/cap/ on the PC): (1) capture: update_gswb1, `GOW_WARP=SPIR38`, block held, `GOW_GSW_CAPTURE_AT` =
  arrival + 40 s, 300 frames, `GOW_DK_GPU_TIME=1`; (2) 5 replay launches K=5 (no warp): warm spread < 0.1-0.2 ms/f on
  wall / worker / GS / GPU across passes and launches; (3) `GOW_GSW_FAKE_WORKER_US=500` and `GOW_GSW_FAKE_GST_US=500`
  launches: the bench must show +0.5 x presents / frames ms/f on that thread (and on wall where it is the limiter);
  (4) only then re-judge the parked flags (cpu2 W1 / OREF / DRAWCACHE, lot 1a / 1b) as A/B on one capture.
- Expected WSL build (estimate): the 6 objects + link on irxp1's overlay, ~15-30 min at -j2, peak RAM ~3-4 GB; needs the
  irxpwr / irxwarp layers untarred from D: first (docs/storage.md "irx test-package cleanup"), ~0.3 GB new overlay.

**Desk: the GS thread items of r54 (14 ms/f busy).**
- **memmove 2.33 ms/f is every memcpy on the GS thread**: in update_irxp1's ELF `memcpy` and `memmove` are one function
  (both 0x3cc6c00, port/bench1/syms_update_irxp1.txt.gz: newlib's aarch64 memcpy.S enters memmove), so the sampler
  names all copies memmove. GS-thread copies by code: submitMesh per batch (gs_hw_backend.cpp ~5460-5545) copies (a) new
  pool vertices into the GPU storage buffer (meshWrite of S.pool), (b) per tag 400 B of constants from the ring Cmd into
  meshSlotStage (+ k0, set-up record) which is then written to the GPU slots, (c) the batch's indices rebased one by one
  into pendingIdx, later uploaded; Execute copies Kicks / VerticesRun payloads only when misaligned; UBO pushes are
  ~31 KB/f and texture uploads ~1 KB/f (r54 [gs-dk] lines): negligible. So the bulk is the mesh path's double handling
  (worker writes ring / pool / idx on the CPU, the GS thread copies them again into GPU memory). **Avoidable**: the ring
  and pool in GPU-visible (CPU-cached) memory written by the worker in place, the vertex stage reading the Cmd constants
  there (= lot 1a / 1b "ring in place", built on gsw/lot1, parked as not demonstrated), and the per-index rebase moved
  into the vertex stage (a per-draw base). Exact split by caller still needs one `GOW_PC_SAMPLE_LR` launch (or the bench).
- **submitMesh 1.28 ms/f (self)**: per-batch gates / slot and ring bookkeeping plus the index rebase loop
  (`dst[i] = src[i] + add`, every index of every batch) and the slot fill loop; the rebase is the per-element part.
- **setupRows 1.06 ms/f**: the deferred Skin / Lit tags' stage-2 set-up, computed on the GS thread once per tag at
  submitMesh (gpu-fam, instead of per vertex on the GPU). The worker has ~2.6 ms/f idle in this scene: computing it
  there (at the tag's finish) moves 1.06 ms/f off the limiter; judge on the bench.
- **GPU once the GS thread drops** (r54 handheld 460.8: GPU 16.1-17.5 ms/f = at the 16.7 ms 60 fps budget): the next
  wall is the GPU at ~57-60 fps handheld; at 384 MHz (clock-lowering goal) the same work is ~19.8 ms/f (~50 fps) unless
  ~3.2 ms/f (~20 %) comes off. Split (A0 / update_stg1 at 307.2, scaled): fragment ~60-70 % (mesh-kind fragments 3.3
  ns vs 1.9 ns plain), mesh vertex / primitive ~22-31 % (27 storage loads per vertex, fetch-bound), shuffles ~13 %,
  present scale ~2 %. **Per-pixel work is per render-target pixel**: the Switch renders the PS2's own 640 x 448 targets
  (PS2X_GS_HW_SCALE=1 handheld and docked) and only the present scale pass works per screen pixel. Docked 1080p at 768
  MHz: render work / 1.67 -> ~10 ms/f, the scale pass x 2.25 / 1.67 (~+0.1 ms): the GPU is not the docked wall. Only a
  higher internal scale docked (1.6 = 2.56x pixels) would make the per-pixel ~60-70 % grow: ~20 ms/f, no 60 fps.
- Handoff / next: (1) coordinator: build slot for update_gswb1; (2) PC hash check (light build, ask first);
  (3) console validation (steps 2-3 above) before any A/B; (4) GS-thread levers in order: setupRows to the worker,
  ring / pool in place (lot 1a / 1b re-judge), index rebase in the vertex stage.

### GS chain bench: PC hash check, Switch build, console validation (agent perf-gswb2, 2026-12-27) - HANDOFF
**PC hash check (slot 1): clean.** Light PC build: ext/PS2Recomp-cpu2 on the temp branch `tmp-gswb-pc` (gow2-cpu2 1d6b2d0 +
cherry-pick of gow2-gswb e4e745d, merged without conflict; the tree is back on gow2-cpu2 after the build), recipe
port/gswb/pcbuild.sh (light build lock, MSVC -m:1: gs_frontend / gs_stage / gs_threaded_backend / ps2_memory / ps2_runtime +
link, ~3 min, peak build RAM 1.69 GB), exe port/gswb/bin (md5 4fdf94ac). Runs port/gswb/pchash.py (hidden desktop, watcher
visible 0, audio off, GS worker on): **cap** Rhodes card, `GOW_WARP=SPIR38` (arrived 61.1 s), L1 held, capture at 90 s:
300 full frames, 604 jobs, 22.8 MB (76 KB/f), 604 hashed; **rep** at the title, K=3: **hash_checked 604 / hash_bad 0 in
all 3 passes**, jobs / presents equal (604 / 300), warm wall 0.201 / worker 0.098 / GS 0.224 ms/f (SD 0.001).
- The PC scene was light (the game's own [vu1-decl] counter: ~150 VU1 runs/f after the warp vs ~1200 at the title; the
  console crowd fight had 1800-2200), so the PC check proves the worker reproduces the GS input, not timing.
- **Bench defect found: `runs_pf` is always 0.** The counter sits in runVu1Native (ps2_runtime.cpp), but the game's VU1 runs
  go through the packet path (ps2_vu1_pkt.inl, inside the PGO TU, `[vu1pkt] game VU1 path: packet path`), which does not
  call it. Not fixed (would touch a PGO TU); use draws_pf (gs_dk, Switch) and hash_checked as the "same work" check.

**What the bench cannot see (its limit; manager 2026-12-27).** A replay pass runs the worker, GS stage, GS thread and GPU
on recorded jobs with the EE (GameThread) parked, and passes 2..K start from the previous pass's caches. So (1) **warm
passes do not include cache-fill (load) costs**: KeyTab / tpart memo / mesh-pool key hits, texture records, render
targets and deko3d variants are all warm, while in game a level load, a new enemy wave or a camera cut fills them (the
cold pass shows part of it, once); a change that shifts work into or out of those fills is judged wrongly on warm
passes; (2) **without the EE there is no EE memory traffic**: GameThread's ~12 ms/f of loads / stores on core 1 compete
with the worker and the GS thread for the same L2 / EMC bandwidth in game, not in the bench, so absolute ms/f are lower
and memory-bound changes (copies, ring / pool writes) gain more on the bench than in game. **Any bench gain must
therefore be confirmed in game, on the combined set of changes** (one package with all the kept levers, the usual
console A/B against the default), never per lever from the bench alone; the bench ranks and rejects, the game decides.

**Capture size on the console (g01, 02:38): the crowd fight is ~3.4 MB per frame, not ~210 KB.** update_gswb1's capture
(`GOW_GSW_CAPTURE_MB=128`) stopped at 41 full frames (84 jobs, 141 MB): each job carries the RAM bytes of its in-place REF
segments, and the game's chains reference ~930 MB of segments per 5 s (`[gsw-chain-seg]` lt1k 92 MB + lt16k 344 MB +
ge16k 497 MB per 5 s window), mostly the same static mesh data every frame (the earlier estimate used chain_kb, the
chain bytes without the referenced data). 300 frames would be ~1 GB. RAM check: the 128 MB capture (+ the 160 MB
reservation, 4 MB GS image, 8 MB hash table) fitted, the game ran on (ACCEPT ok, LOADCHK ok), fps before the capture
55-60 as r51-r55 (game behaviour unchanged until the capture starts); the SD write of 141 MB blocked the game ~10 s
(`[gow-perf]` t=100 window ee_ms 0), expected and outside every measured window. **Fix for longer captures (not built)**:
page-delta segments (a 32 MB RAM image at the start, then per job only the 4 KB pages that differ from the last copy
written), expected well under 0.5 MB/f. Until then the validation runs on 40-frame captures (~136 MB).

**Replay hang on the console (g03 / g04, update_gswb1) and its fix (update_gswb2, gow2-gswb 53b0220 + f069c4a + d1549a3).**
Both console replays stopped right after `[gsw-rep] loaded` (no pass line, worker idle). Cause: the RAM write-back. Before
queuing job N the replay writes its in-place segments' captured bytes back into guest RAM, and a 4 KB page an earlier
queued job still reads is rewritten only after that job is done. The page table held the page's last reader, so a page
that an earlier segment of job N had already named had last reader = N itself: the replay waited for job N, not queued
yet, forever. The PC check did not show it (the PC fight capture has 0 RAM writes: 76-97 KB/f, the in-place data there
equal to the parked game's RAM); the console capture replayed on PC hung the same way. Fix: the table also keeps the
page's previous reader (gow_gsw_pages.h, a pure header), and a job waits only for earlier jobs. Every replay wait (RAM
page, present throttle, serial check) is now bounded at 10 s: an `[gsw-rep] ERROR ... timed out` line and the replay
stops instead of hanging. Unit test tools/gswb/pages_test.cpp (g++ -std=c++17, PAGES TEST OK): two segments of one job
on one page, overlapping equal segments, three readers on a page, a page straddle, the old rule flagged as a self wait;
each simulated job reads exactly its captured bytes at the moment it runs (the game's order). **PC check of the console
capture** (124.7 MB, 40 frames, 74 jobs, K=3, all passes complete): hash_checked 74 / **hash_bad 0** in every pass,
ram_writes 2532-2739 and ram_waits 23-26 per pass (the shared-page case exercised with the worker running). The PC replay
must use the Switch's settings: `GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1` (PC defaults are a
64 MB mesh ring and part keys off); without them 33 of 74 jobs differ (all streamed in-place jobs, kind 3), the same 33
with `GOW_GSW_REPLAY_SERIAL=1` (each job run alone, 0 waits): a settings difference, not an ordering one. New check aids:
`GOW_GSW_REPLAY_SERIAL=1`, and the first 12 differing jobs printed (`[gsw-rep] hash differs: job N kind K ram R`).

**Console validation (update_gswb2, 2026-12-27 03:40-04:36, handheld on the charger, profile claude, heat <= 36.8 / 40.1 /
29.5 C, default restored + read back 61d8e6a8 after every run, user saves unchanged).** The 40-frame crowd-fight capture
(g02, update_gswb1; the capture code is unchanged in gswb2) put back on the SD; replay at the title (port/gswb/sess_gswb.sh,
summaries port/gswb/repsum.py). Every launch: all passes complete, hash_checked 74 / **hash_bad 0**, draws_pf 484.1 in every
pass, ram_waits 35-36.
| launches | warm wall | worker | GS thread | GS wait | GPU | per-launch warm range (wall / worker / GS / GPU) |
|---|---|---|---|---|---|---|
| g05-g09, K=5 | 15.90-16.00 | 15.48-15.51 | 14.77-14.97 | 1.42-1.60 | 14.43-14.64 | 0.10-0.20 / 0.07-0.18 / 0.27-0.64 / 0.14-0.77 |
| g12-g13, K=15 | 15.94-16.00 | 15.49-15.56 | 14.87-14.89 | 1.50-1.53 | 14.57-14.60 | 0.24-0.31 / 0.16-0.30 / 0.77-0.81 / 0.29-0.90 |
- **Repeatability: met on launch means, not on single passes.** The warm means of the 7 launches agree within wall 0.10,
  worker 0.08, GS thread 0.20, GPU 0.21 ms/f (K=5: GS 0.195; the two K=15 launches: 0.015 / 0.015 / 0.06 / 0.03).
  Single warm passes spread more on the GS thread (up to 0.8 ms/f) and the GPU (up to 0.9): the GS thread's spread is
  its GPU fence wait (GS minus GS wait: 13.2-13.5, range 0.12-0.31), i.e. GPU timing jitter of a 40-frame pass. **Use K=15
  and compare launch means** (one pass is ~0.7 s of play); a lever below ~0.2 ms/f on the GS thread needs more launches.
- **Fake slowdown recovered within 0.1 ms/f on both threads.** g10 `GOW_GSW_FAKE_WORKER_US=500` (one spin per present: 42
  per 40 frames, expected +0.525 ms/f): worker **+0.529**, GS thread -0.08, wall +0.31 (the worker is not the whole
  critical path). g11 `GOW_GSW_FAKE_GST_US=500`: GS thread **+0.586** (+0.518 without its GPU wait, +0.068), worker -0.008.
- Absolute level: the replay runs worker ~15.5, GS thread ~14.9 (13.4 busy), GPU ~14.6 ms/f with the EE parked (the clocks are the
  sys-clk profile's at the title, not pinned: `[switch-power]` shows cpu 1785 MHz at t=5 s and 1020 at t=135 s): not the game's ms/f (see the
  limit above), the bench is for differences.
- Not done: no A/B (none was asked for tonight); the bench is ready for one: a candidate package built on gswb2, one
  capture shared, K=15, launches alternated with the base.

**What 40 frames measure.** A 40-frame capture is under one second of play (40 presents at ~55-60 fps = ~0.7 s): the bench
says whether a change gains at that point of the crowd fight, not over the whole scene or the whole game. Repeatability
is judged on the passes (warm spread <= 0.2 ms/f); when the spread is above that, raise K (10-20 passes), not the frame
count (the capture is RAM-bound at ~3.4 MB/f until page-delta segments exist). Several captures at different points
are the way to cover a scene.

**Desk plans (no build; after / between the sessions).**
- **Lever 1: remove submitMesh's copies** (gs_hw_backend.cpp submitMesh ~5436-5547; GS-thread memmove 2.33 + submitMesh
  self 1.28 ms/f in r54). Today per GPU batch the GS thread copies (a) the new pool vertices (32 B each) from
  `gsmesh::store().pool` (a std::vector the worker fills) into the GPU storage buffer (meshWrite), (b) per tag 448 B
  of slot: the 20 set-up rows + the stage-2 record from the ring Cmd (`cmd.consts()`), plus 16 draw-time words, built in
  `meshSlotStage` and written to the GPU slot ring, (c) every index, rebased one by one (`dst[i] = src[i] + add`) into
  `pendingIdx`, later uploaded. Plan: (1) **pool, idx and ring storage in one deko3d memblock** (CpuCached | GpuCached)
  on the Switch: Store's three vectors become views into it (PC: std::vector + today's upload path, unchanged); the
  vertex stage reads the pool at its GPU address, the GS thread only flushes the CPU cache of [uploaded, need)
  (dkMemBlockFlushCpuCache, ~1 dc op per 64 B line instead of a 32 B/vertex copy) and keeps meshUploaded as "flushed";
  (2) **slot = pointer, not copy**: the vertex stage reads rows / stage-2 record from the Cmd in the ring (its offset in
  a 16-byte slot tail with the 16 draw-time words, written by the GS thread: 64 B per tag instead of 448); (3) **index
  rebase in the vertex stage**: one draw per command with `vertexOffset = add` and `firstIndex = cmd.idxOff` straight
  from the idx block (deko3d dkCmdBufDrawIndexed's vertex offset adds to every index), or, where per-command draws cost
  more than the rebase (many small commands), the add stored in the slot tail and applied in the shader from the tag
  field of the index. (4) **Back-pressure moves to GPU completion**: the worker may reuse a pool segment / ring quarter
  only when the GPU (not only the GS thread) is done with it: the GS thread publishes the last completed fence serial
  (it already waits on them in meshReuse), the worker's waitConsumed checks that. Risks: the CPU fallbacks
  (expandMeshRz, VCHK, CPU batches) read the pool from cached memory (fine), the flush must cover every range a draw
  reads (a missed flush = stale vertices: a tee / VCHK on the PC cannot see it, the console GOW_GPU_MESH_VCHK=3 can).
  This is lot 1a / 1b's "ring in place" plus the pool and index copies lot 1 kept; lot 1 was closed on the noisy fight
  ("not demonstrated"): **judge it on the bench first** (lot 1 rebased on gswb, one bench A/B, same capture), and take
  one `GOW_PC_SAMPLE_LR` bench replay of the GS thread to split memmove by caller (a/b/c) before writing code.
  Expected: GS thread -1.5 .. -3 ms/f in the crowd fight (most of memmove 2.33 + the rebase share of 1.28), worker
  +0..+0.3 (cache flush is on the GS thread; the worker's writes go to the same cached memory as today).
- **Lever 2: setupRows on the worker** (GS thread 1.06 ms/f): Skin / Lit tags with kSetDefer get their 20 rows computed
  on the GS thread at submitMesh (`gsmesh::setupRows` under `gsfp::RzScope`, ~5501-5513). Plan: compute them where the
  worker finishes the tag (ps2_vu1_pkt_mesh.inl, where the CPU model already calls setupRows: ~575 / 773 / 819), under
  the same RzScope, write the final rows into the Cmd's consts in the ring and clear kSetDefer there; submitMesh's
  branch then never fires (keep it as the fallback for a tag that arrives still deferred). Exactness: the same function
  in the same FP mode, so bit-equal by construction; checks GOW_GPU_MESH_VCHK on the PC and `[gs-hw-vchk]`, tees 0 /
  121, console GOW_GPU_MESH_VCHK=3 window. Cost: worker +~1.1 ms/f (A57: the same work, other core), worker idle in the
  scene ~2.6 ms/f, GS thread -1.06. ps2_vu1_pkt_mesh.inl is in the VU1 core TU: **a PGO GEN session comes with it**.
  Order: lever 2 first (small, exact by construction), then lever 1 (larger, needs the GPU-completion back-pressure);
  both judged on the bench, then together in game (see the limit above).
- **GPU: where the fragment work comes from, and what can be cut without changing the image** (desk, from sw-clk2's A0
  r11 / r12 and sw-clk3's update_stg1 r07 / r08 at 307.2 MHz, arena fight; the crowd fight's GPU 16.1-17.5 ms/f at 460.8
  has not been split by stage). Goal at 384 MHz: ~3.2 ms/f off ~19.8 (16 %). At 307.2 the 22.3 ms/f are: draws 18.85
  (fragment ~12.6, mesh vertex <= 3.9, rest outside the per-window top lists ~2.3), shuffles 2.96, present scale 0.44.
  **Fragments per frame ~6.5 M on a 640 x 448 target (287 K pixels): ~22 shaded fragments per pixel** (mesh 2.39 M,
  other draws 2.93 M, shuffles 1.16 M). The per-pixel count, not the shader length, is the lever (A0: time per fragment
  does not follow instruction counts). Sources by stage (r07): e38c6d18 behind mesh vertex stages 5.49 ms (1.06 M frags,
  5.18 ns), 38cf861d plain 2.71 (0.72 M, 3.74), shuffles 2.96 (1.16 M, 2.55), uber 47152b07 1.64 (0.53 M, 3.09),
  a07bba2b 1.48 (0.14 M, **10.9 ns**, 1.28 behind mesh), eight more 0.2-1.2 each.
  What each source most likely is and the exact cut it allows:
  1. **Self-reading barrier runs** (a07bba2b's 10.9 ns/fragment = 3-4x the plain rate; DATE / shader blend / Z-alias
     batches drawn as runs with a full fragment barrier between them): `DkBarrier_Tiles` for own-pixel runs (A2,
     optimize-plan 11.2 #3): -0.7 .. -1.5 ms/f at 460.8. Exact (same order of the same fragments); console compare only.
  2. **Mesh fragments cost 1.4-2.9 ns more than the same stage behind plain draws** (e38c6d18 5.18 vs 3.74): the span
     holds the vertex work (r08 vertex-only 3.92 ms/f for all mesh stages) and the fragment side pays for small
     triangles (2 x 2 quads half empty on character meshes). The exact cut is on the vertex side: the 27 storage loads per
     vertex from a constant buffer (A5). Lever 1 above makes that cheap: once slot rows live in the ring in GPU memory,
     a draw's slots can be bound as a uniform-buffer range at their address (no copy) and read through the constant
     cache: up to -2.6 ms/f at 460.8 (A5's ceiling), likely half.
  3. **Shuffles 1.16 M fragments = ~4 full-target passes per frame** (`A <- Z[15:8]`, `A <- G` over the whole frame):
     limit each to the rectangle its consumer reads (A3; needs the census of the fog / bloom consumers): 0 .. -1.0.
  4. **Uber stage 0.53 M fragments**: draws whose key has no specialised variant; add their keys from a crowd-fight
     census (dk_variant_keys.txt; A1's exact part): ~-0.3 (3.09 -> ~2.3 ns).
  5. **Passes that write nothing** (colour mask off and no Z write, or a blend that returns the destination: A = B with
     D = Cd, alpha FIX 0 with Cd): skippable exactly; their share is unknown. Census, not guess.
  6. The alpha-test fail passes (AFAIL: the bodies drawn twice, pass + RGB-only fail draw) cannot be merged into one
     draw without a destination read (per-fragment Z / A write masks do not exist in fixed function): not exact, skip.
  Sum of the exact items: **-1.5 .. -5 ms/f at 460.8** (-1.8 .. -6 at 384): the 3.2 needed is reachable only with (1)
  and (2) both landing near mid-range. **Next measurement (no new code beyond a print)**: a per-draw census on the PC
  replay of one bench capture (fragment invocations, target, draw state, variant key per draw; the same GLSL on GL), so
  (3) / (4) / (5) get real numbers, then the crowd-fight split on the console with update_stg1's `GOW_DK_GPU_FS=1` /
  `GOW_DK_VSDIAG=1` prints carried into the bench build. Docked is not the wall (render work / 1.67 at 768 MHz).

### GPU census: per-draw counts on the PC replay of the crowd-fight capture (agent perf-census, 2026-12-27, desk + PC) - HANDOFF
**Tool.** ext branch **gow2-census** (worktree ext/PS2Recomp-census, on tmp-gswb-pc = gow2-cpu2 + the GS chain bench),
`GOW_GPU_CENSUS=1` (PC GL only, measurement only, default off; the Switch build gets inline no-op stubs):
gs_census.h / gs_census_impl.inl wrap the GL draw / clear / barrier / FBO-bind calls of the context (gs_gl.cpp) and, while
the bench replays (`gsw_bench::g_replaying`), record per GL draw: target, colour / depth / stencil masks, blend, depth
test, scissor, program + draw-variant key, textures on units 0..7, the renderer's GPU-span kind bits, the batch's GS TEST /
ALPHA / FBMSK, fragment-shader invocations and samples passed (one query pool per target), and the pixels of colour / depth
it changed (GPU copy of the target before the draw, compute compare after it). Per present: rows in `gpu_census.csv`,
`[gpu-census] frame` and `[gpu-census-img] frame N ... hash` (FNV-64 of the composed image; `GOW_GPU_CENSUS_PPM=a:b`
writes those frames). `GOW_GPU_CENSUS_SKIP=<mask>` drops the draws a candidate rule selects, so the image check of a cut is
two replays compared frame by frame (port/gpucensus/imgcmp.py). Recipes: port/gpucensus/pcbuild.sh (light build lock, the
seeded tree ext/PS2Recomp-cpu2 put on the census commit and back; ~3 TUs), census.py (replay with the Switch settings
`PS2X_GS_HW_SCALE=1 GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1`, K=3, hidden desktop, audio off),
analyze.py (the summary below). Capture con_spir38.gswb (console crowd fight, 40 frames, 42 presents), every run
hash_bad 0, draws 486 / frame (the console bench's draws_pf 484.1), warm passes image-identical run to run.
**Counts per frame** (pass 3; target 512 x 448): fragments **7.20 M** (PC invocations; the console counters gave ~6.5 M on
the arena fight: PC / Switch ~1.1, so Switch ms below use counts x 0.9): mesh 3.28 M (196 draws), plain 1.11 M (34),
barrier-run batches 1.52 M (229), shuffles 1.06 M (24), present 0.24 M. Texture barriers **241** (own-pixel reads 74.9,
texSelf 157.2, shuffle of its own target 9.2), FBO changes 37 (on deko3d each is a Fragments barrier), memory / storage
barriers 71. Switch ms from the per-fragment costs above (r07 at 307.2: plain 3.74 ns, uber 3.09 vs ~2.3 specialised;
x 0.667 at 460.8, x 0.8 at 384) and ~6.7 us per barrier at 460.8 (sh8: 2.2-2.9 ms/f for 340-410 barriers).
| item | per frame | Switch ms/f at 460.8 / 384 (est.) | image check (PC replay, flag on vs off) |
|---|---|---|---|
| (1) draws that change no pixel, all | 174 draws (36 %), 1.38 M frags (19 %) | - | - |
| (1a) **pass draws of batches whose alpha test never passes** (ATE, ATST NEVER, key pass field 1: texSelf barrier runs of the glow passes, keys 2c61 / 22c61 / 22c21) | **62.9 draws, 0.227 M frags, 62.9 texture barriers** | **0.5-0.9 / 0.6-1.1** (frags ~0.5 + barriers <= 0.4) | **identical, 126 / 126 frames** (`GOW_GPU_CENSUS_SKIP=4`) |
| (1b) the rest: every fragment killed by alpha / depth / DATE at run time (mesh pass draws storing for the fail draw 0.61 M, mesh fail draws 0.50 M, plain 0.27 M) | 111 draws, 1.15 M frags | no exact state rule (content-dependent) | rules 1 (blend keeps the destination) and 2 (fail set As == 0) match **0** draws here (images identical, nothing skipped) |
| (2) own-pixel barriers for `DkBarrier_Tiles` (DATE 14.8, shader blend 29.6, Z alias 29.6: they read the target only through uDest at gl_FragCoord; no sampler in use holds the target) | 74.9 of 241 (31 %; 42 % once (1a) is in) | 0.15-0.35 / 0.18-0.42 (30-70 % of 0.50 ms of barrier cost) | not testable on PC (GL has no tile barrier): console compare mode |
| (3) shuffles limited to the consumer rectangle | 24.1 draws, 1.06 M frags (full A <- G, 8 x 3 column chain, full A <- Z) | **0**: the consumers (Z-alias strips into target 22, reinterpret strips 200c03) read the whole 512 x 448 frame | - |
| (4) generic-shader fallbacks: keys absent from switch/dk_variant_keys.txt | 0.485 M frags: **020000** (0.424 M, untextured Z alias, the glow strips into target 22) and **00cc21** (0.061 M) | 0.23 / 0.28 | `GOW_GS_HW_UBER=1` vs specialised: identical in the warm passes (84 / 84); one cold-pass frame differs (cold frames also differed once between two identical base runs) |
**Ranked cuts**: (1a) skip the pass draw when ATST is NEVER in every path (alphaPlanFor's FailOnly already does it for
eligible batches; texSelf barrier runs and Z-alias batches are not eligible, so they still draw a pass run that discards
every fragment, each behind its own barrier; a mesh fail-reuse store draw must keep its vertex stage) -> (2) Tiles barrier
for the 74.9 own-pixel barriers -> (4) the two keys in dk_variant_keys.txt (+ DKSH regeneration) -> (3) nothing. Sum
**~0.9-1.5 ms/f at 460.8 (~1.1-1.8 at 384)**: about half of the 3.2 ms the 384 MHz goal needs; the rest has to come from
the mesh vertex side (slot rows as a uniform range, after lever 1). Needs a Switch build: all three for the ms
(1a is plain CPU-side renderer code, exact on the PC image; (2) also needs the console compare mode; (4) a WSL DKSH build).

### Lever 1, step 1: lot 1a / 1b re-judged on the GS chain bench (agent perf-gswl1, 2026-12-27, PC + console) - HANDOFF
**Code**: ext branch **gow2-gswl1** (worktree ext/PS2Recomp-gswl1, head **0900f42**, checked by perf-gpucut before the WSL
cleanup) = gow2-gswb d1549a3 + the five lot-1 commits of gsw/lot1
cherry-picked without conflict (gow2-c3 c3bcacb / bdd54c5 / ee22ed5 = lot 1a, d9dfbf0 = lot 1b, cbc6d54 = the mode map in
gs_setstage.h; net change gs_frontend.cpp, gs_hw_backend.cpp, new gs_setstage.h, gs_mesh.h unchanged). No new code: the
first step was to re-judge the parked lots on the bench. Flags (both off by default): `GOW_GS_SETUP_STAGE=1` (1a: the
deferred Skin / Lit set-up rows resolved on GSStage in GS::meshDraw instead of on the GS thread; =2 check),
`GOW_GS_LOT1_RING=1` (1b: submitMesh writes each tag's 448 B slot record straight into the mapped storage ring, ascending,
every word once, never read back, instead of meshSlotStage + one memcpy; =2 check). Lot 1b's writer only writes the
uncached ring (rows 320 B, k0 16 B, draw words 48 B, set-up record 64 B per tag, in that order) and reads only the ring
Cmd in cached memory: the "write in order, never read back" rule holds.
- **PC check** (port/gswl1/pcbuild.sh: ext/PS2Recomp-cpu2 on the temp branch tmp-gswl1-pc = tmp-gswb-pc + the five
  commits, light lock, exe port/gswl1/bin md5 4b86b9a1; the tree is back on gow2-cpu2. Note: the cherry-picks rewrote
  gs_mesh.h (same bytes, new time), so the PCH and all 206 runner unity files rebuilt: ~20 min instead of ~3).
  port/gswl1/pchash_all.sh: the console capture con_spir38 replayed K=3 with the Switch settings (`GOW_GPU_MESH_RING_MB=8
  GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1`), hidden desktop (watcher visible 0), audio off: flags off, on (=1) and check
  (=2): **hash_checked 74 / hash_bad 0 in every pass of all three runs**; check mode `[gs-lot1-ring]` 524 288 batches /
  1.11 M tags **0 differing words**, `[gs-setstage-chk]` 65 536 tags **0 differing**: the uploaded slot bytes are the
  default path's, so the image is unchanged by construction (the bench has no image hash).
- **Switch build** port/gswl1/build_sw.sh (+ _locked): overlay with gswb's upper (/root/gswb-ov) as the top lower layer,
  only gs_frontend / gs_hw_backend recompiled + link (PGO USE as gswb, no PGO source touched), package **update_gswl1**
  (port/switch/out/update_gswl1, main **cda80f8ff87df348144d80ac05ed7f9c**, ELF /root/elf_update_gswl1.elf), test only,
  never a default.
- **Console A/B on the bench** (2026-12-27 05:31-06:36, handheld on the charger, profile claude, two sessions
  port/gswl1/sess_gswl1.sh `BTSSTB` and sess_gswl1p.sh `BAABP`, K=15 per launch, the 40-frame crowd-fight capture, same
  package for every letter: B = flags off, T = 1b, S = 1a + 1b, A = 1a alone, P = B + GS-thread sampler; heat <= 36.6 /
  38.3 / 28.3 C, default update_irxfix restored + read back 61d8e6a8 after every run, capture removed from the SD, user
  saves unchanged after both sessions (GoW II 2 files, GoW 1 7 files vs 2026-12-26_1149); post_check 06:40-06:50
  **POSTCHECK OK**: exefs main 61d8e6a8 = default, switch/gow2 = log.txt / users / lang (no env.txt, no capture, no
  sampler file), G1VERIFY OK, GoW 1 env.txt b9e9aa2a). Every launch: 14 warm passes,
  hash_checked 1110 / hash_bad 0, draws_pf 484.1. Means of launch means (`python -I port/gswl1/absum.py ...`,
  port/gswl1/absum.txt), ms/f, GS busy = GS thread minus its GPU fence wait:

  | variant | launches | wall | worker | GS thread | GS busy | GS wait | GPU | delta vs B (wall / worker / GS / GS busy / GPU) |
  |---|---|---|---|---|---|---|---|---|
  | B (off) | 4 (g01 g06 g07 g10) | 15.975 | 15.481 | 14.985 | 13.438 | 1.547 | 14.653 | - (launch wall 15.961-15.999) |
  | T (1b) | 2 (g02 g05) | 16.312 | 15.821 | 15.484 | 14.066 | 1.418 | 14.748 | +0.34 / +0.34 / **+0.50** / **+0.63** / +0.10 |
  | S (1a + 1b) | 2 (g03 g04) | 16.269 | 15.777 | 14.894 | 13.487 | 1.407 | 14.769 | +0.29 / +0.30 / -0.09 / +0.05 / +0.12 |
  | A (1a) | 2 (g08 g09) | 15.927 | 15.496 | 14.304 | 12.789 | 1.516 | 14.644 | -0.05 / +0.01 / **-0.68** / **-0.65** / -0.01 |

  Threshold 0.4 ms/f. **Lot 1b is worse**: GS busy +0.63 (both launches +0.58 / +0.68), and the wall and the worker
  +0.34 (below the threshold, but both launches agree within 0.01 and the four B launches span 0.04). The worker's code is
  the same in T and B, so the worker loses through the memory system: per-tag small stores into the uncached ring while
  the GS thread computes in between, instead of one sequential memcpy of the whole batch's slots (which write-combines
  full lines), cost the GS thread more and slow the other core's memory traffic. "Written in order, never read" is not
  enough for uncached GPU memory: the stores must be long bursts. **Lot 1a** takes 0.65 ms/f off the GS thread (the
  set-up rows on GSStage) and moves nothing visible elsewhere, but the wall stays (-0.05): in the bench the worker
  (15.5) is the limiter, wall ~ worker + 0.45, and the GS thread (15.0, 13.4 busy) is behind it. A GS-thread-only gain
  shows in the wall only after the worker drops (in game the two are within ~0.5 ms/f, r54). Verdict on the bench: **1b
  rejected** (and 1a + 1b), **1a kept as a candidate** for the combined in-game package later (no wall change on its
  own here; lever 2 on the worker would instead load the limiter, so 1a's GSStage placement is the better one while the
  worker limits). No installed-version change.
- **memmove on the GS thread by caller** (g11_P, flags off, `GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSThread
  GOW_PC_SAMPLE_LR=3ccea40-3ccec80` = memcpy / memmove in update_gswl1's ELF; the sampler cost GS +0.17 ms/f, wall
  +0.02; file port/gswl1/g11_P.pcs from the run dir, `python -I port/gswl1/pcsum.py port/gswl1/g11_P.pcs
  /root/elf_update_gswl1.elf --from 50000 --to 60100`, callers by addr2line -i on the ELF). In the replay window memmove
  is 1026 of 14 781 GS-thread samples (~7642 busy): **~1.8 ms/f of the 13.6 busy**. Split by caller: **pool upload**
  (submitMesh line 5467, meshWrite of S.pool into the uncached ring) 28.8 %; **slot build** (5535, the rows copied from the
  ring Cmd into the cached meshSlotStage) 15.9 % + its **upload** (5635, meshWrite) 10.3 % + the deferred rows copy (5552)
  1.2 %; **dkBufferSubData** (streamVertices: the stream vertex / index buffers, pendingIdx among them) 10.0 %; **texture
  store** (UploadAligned 14.5 %, readRect 6.2 %, ClutHash / LoadClut 2.5 %); tryShuffle's vertex insert 3.2 %, setupRows
  1.9 %, submitKicksBulk 1.6 %, dk command buffer 1.1 %. So the mesh path's copies are ~66 % of memmove (~1.2 ms/f):
  pool ~0.5, slots ~0.5, indices / stream ~0.2.
- **What this means for lever 1 (desk; no code yet).** The bytes that cross into uncached GPU memory, not the number of
  copies, are the cost, and a pattern of small stores costs more than one burst (1b). So: (1) the worker writing the pool
  / ring straight into the uncached ring would put 1b's pattern on the limiter thread (worker vertex finishes write 32 B
  per vertex between kernels): **likely a loss**, not tried; (2) CPU-cached GPU memory + a cache clean instead of the copy
  was already slower in game (`GOW_DK_CACHED_SSBO=1`, c3: GS thread +1.5 ms/f); (3) what can still gain: **fewer bytes**:
  the slot rows (320 of 448 B per tag) duplicate the ring Cmd, so a GPU-visible ring read by the vertex stage would drop
  the slot build and ~70 % of the slot upload (~0.4-0.5 ms/f GS thread), but the ring must then be GPU-visible, i.e.
  written by the worker into uncached memory (the same risk as (1)) or cleaned from the cache (the risk of (2));
  measure one cache clean of the pool range per batch on the bench before choosing (a small flag: S.pool's pages mapped
  as a CpuCached memblock, the GS thread cleans [uploaded, need) instead of copying; needs a vertex-stage binding for the
  pool and the GPU-completion back-pressure of the plan above). The index rebase (submitMesh self) was not split here.
  Next in order: the worker is the bench's limiter, so worker levers come first for the wall; lot 1a is the GS-thread
  item to carry into the combined in-game package.
- Files: port/gswl1/ (pcbuild.sh, pchash.py, pchash_all.sh, build_sw.sh, build_sw_locked.sh, sess_gswl1.sh,
  sess_gswl1p.sh (+ letters A / P), absum.py, pcsum.py, absum.txt; run dirs g01-g11 and .gsw / .pcs local).
  Cleanup when done: /root/gswl1-ov (1.2 GB), /root/elf_update_gswl1.elf; rmdir /root/src-gswl1 /root/gswl1-switch-build.
  **Done 2026-12-27 (perf-gpucut)**: /root/gswl1-ov and /root/elf_update_gswl1.elf deleted, the two empty dirs removed;
  the package port/switch/out/update_gswl1 stays (its source is ext gow2-gswl1; lot 1a is carried on in gow2-gpucut).
  Lesson: editing a session script while bash runs it corrupts the rest of the run (bash reads the file as it goes):
  session 1 ended with a syntax error after its last run (the EXIT trap still ran: capture removed, saves verified).

### GPU census cuts on the Switch: cuts 1a / 2 / 4 (agent perf-gpucut, 2026-12-27, PC + console) - HANDOFF
**Code**: ext branch **gow2-gpucut** (worktree ext/PS2Recomp-gpucut) = gow2-gswb d1549a3 + lot 1a (the four gow2-c3 / gsw/lot1
commits of gow2-gswl1 without lot 1b's 5b63b2d: GOW_GS_SETUP_STAGE) + 5f652cb (the cuts) + 0b8750e (keys + deko3d table).
Every cut has its own flag, all off by default (the package behaves as update_gswb2 + lot 1a's flag):
- `GOW_GPU_CUT_ATNEVER=1` (cut 1a, gs_hw_backend.cpp `cutAtNeverOn`): a batch with TEST ATE and ATST NEVER draws no pass
  draw in any path (barrier runs, wrap groups, plain, fail split) and no barrier for it: the barrier runs are not drawn at
  all, and the fail draw's own-target barrier is dropped when the pass draw was skipped (the batch's start barrier
  barDest / barSelf, unconditional for DATE / shader blend / Z alias / texSelf, already orders the earlier writes; nothing
  was drawn since). Kept: the fail-reuse store draw (its vertex stage stores what the fail draw replays), stencil volumes,
  traced batches. The fail draw (AFAIL) is unchanged.
- `GOW_GPU_CUT_TILEBAR=1|2` (cut 2): own-pixel barriers (not texSelf) as `DkBarrier_Tiles` + image invalidate (gs_dk.cpp
  `dkTileBarrier`, new `GSGL::Api::TileBarrier`, null on GL = the texture barrier as before): 1 = the barriers between
  the batch's own draws (barrier runs, fail draw), 2 = also the batch's start barrier (barDest: earlier batches' writes).
- `GOW_GPU_CUT_KEYS=1` (cut 4): keys 020000 / 00cc21 appended to switch/dk_variant_keys.txt, deko3d table regenerated
  (tools/switch/dk_shaders.py: 195 shaders, 0 failed, the source-hash set = before + 2); without the flag gs_dk.cpp holds
  the two builds back (`[gpu-cut] key=... held back`, uber as before), with it `[gpu-cut] key=... deko3d build used`.
- Check mode `GOW_GPU_IMGHASH=1` (PC and console): while the bench replays, FNV-64 of the displayed target at every
  present (`[gpu-img] n=...`), compared run against run by port/gpucut/imgcmp_con.py. `[gpu-cut]` counters every 600 presents.
**PC proof of cut 1a** (light build port/gpucut/pcbuild.sh: ext tmp-gpucut-pc = gow2-census + the cut commit (697d377), in the
seeded tree ext/PS2Recomp-cpu2, back on gow2-cpu2 after; exe port/gpucut/bin): port/gpucut/pcrun.py replays con_spir38 K=3
with the Switch settings, census on, hidden desktop (watcher visible 0), audio off. base vs `GOW_GPU_CUT_ATNEVER=1`:
**images identical 126 / 126** (census image hash, every pass; the GOW_GPU_IMGHASH lines agree: 126 / 126), bench
hash_bad 0 in both. Last pass per frame: draws 463.1 -> 403.3 (-59.8), fragments 6.860 M -> 6.644 M (-0.216 M), draws that
change nothing 165.9 -> 106.0, texture barriers 229.9 -> 169.1 (-60.8): the census estimate (62.9 draws, 0.227 M, 62.9 barriers).
**Switch build** port/gpucut/build_sw.sh (+ _locked; overlay on /root/gswb-ov as gswl1 did; gs_frontend / gs_dk /
gs_dk_shaders_gen / gs_hw_backend + link) -> **update_gpucut1** (port/switch/out/update_gpucut1, main
**fb1fafc2be99cc23af1413f8d69cd5b8**, ELF /root/elf_update_gpucut1.elf), test only, never a default.
Console sessions: port/gpucut/sess_gpucut.sh (letters B / A / K / T / G / L / C, see its header), summaries
port/gpucut/absum.py, image check port/gpucut/imgcmp_con.py. Results below (in progress).
**Console image check (session 1, 2026-12-27 10:53-11:14, sess_gpucut.sh `BGBT`, REP_K=3, `GOW_GPU_IMGHASH=1`, handheld on
the charger, profile claude, heat <= 37.0 / 39.4 / 30.2 C, default restored + read back 61d8e6a8 after every run, capture
removed, user saves of both games unchanged vs 2026-12-26_1149)**: G = all three cuts (`GOW_GPU_CUT_ATNEVER=1
GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_TILEBAR=2`) and T = the tile barrier alone (level 2) against B: **111 / 111 frame images
identical** (`python -I port/gpucut/imgcmp_con.py g01_B.img g02_G.img 37`; G vs B, T vs B, B vs B all 111 / 111),
hash_bad 0, draws_pf 484.1 in every pass. The console prints 37 images per pass, not 42 (the PC prints 42): some presents
of a replay pass reach GSHwBackend::Present on the PC but not on the Switch's threaded path; identical in all four runs, so
the line-by-line compare holds. Counters (G): per 600 presents ~11 580 ATST-NEVER batches without a pass draw (5 486 of
them barrier runs), 6 092 fail-draw barriers dropped, 42 932 tile barriers; `[gpu-cut] key=020000 / 00cc21 deko3d build
used`. The readback makes the check runs slow (wall ~30 ms/f): their ms are not used.
Post-check after session 1: POSTCHECK OK (11:55; GoW II main 61d8e6a8, switch/gow2 = log.txt / users / lang, G1VERIFY OK,
GoW 1 env.txt b9e9aa2a).
**Console timing on the bench (session 2, 11:56-12:32, sess_gpucut2.sh `BGGBXXB`, K=15, TILE=2, same conditions; heat <= 37.6 /
39.8 / 30.5 C; every launch 14 warm passes, hash_checked 1110 / hash_bad 0)**: means of launch means (port/gpucut/absum.txt), ms/f:

| variant | launches | wall | worker | GS thread | GS busy | GS wait | GPU | draws_pf | delta vs B (wall / worker / GS / GS busy / GPU) |
|---|---|---|---|---|---|---|---|---|---|
| B (off) | 3 (g05 g08 g11) | 15.905 | 15.443 | 14.839 | 13.286 | 1.553 | 14.637 | 484.1 | - (launch GPU 14.629-14.651) |
| G (3 GPU cuts) | 2 (g06 g07) | 15.839 | 15.440 | 14.378 | 13.250 | 1.128 | 13.574 | 421.2 | -0.07 / -0.00 / -0.46 / -0.04 / **-1.06** |
| X (G + lot 1a) | 2 (g09 g10) | 15.873 | 15.507 | 13.721 | 12.617 | 1.104 | 13.553 | 421.2 | -0.03 / +0.06 / -1.12 / **-0.67** / **-1.09** |

The GPU cuts take **1.06 ms/f off the GPU** at 460.8 MHz (both G launches -1.03 / -1.09; the census estimate was 0.9-1.5);
the GS thread's fence wait drops with it (-0.43). Lot 1a adds its GS-busy -0.65 (as in gswl1) and costs the GPU nothing.
The wall does not move: on the bench the worker (15.4-15.5) is the limiter (wall ~ worker + 0.45). Next: per-cut split
(A / T / K) and the in-game A/B (b / x, crowd fight).
**Per cut (session 3, 12:43-13:03, `ATKB`, K=15, one launch each, same conditions; hash_bad 0)**, delta vs the 4 B launches
(GPU 14.627): **A (ATST NEVER) GPU -0.43**, **K (keys) GPU -0.68** (more than the census's 0.23: the uber stage costs more
than the per-fragment estimate), **T (tile barrier level 2) GPU +0.03 = nothing**; A + K = -1.11 ~ G -1.05. So on the
Maxwell / deko3d the `DkBarrier_Tiles` own-pixel barrier costs what the Fragments barrier costs: cut 2 gains nothing here
(exact, but no reason to ship it; keep `GOW_GPU_CUT_TILEBAR` off). Kept cuts: **1a + 4 (-1.1 ms/f GPU at 460.8)**.
**In game (session 4, 13:12-14:25, sess_gpucut2.sh `bxxbbxxb`, update_gpucut1, Rhodes card copy in claude's folder,
`GOW_WARP=SPIR38` crowd fight, block held 230 s, runtime clocks 1785 / 460.8 / 1600 handheld on the charger; heat <= 44.6 /
45.4 / 32.6 C; default restored + read back 61d8e6a8 after every run; user saves of both games unchanged)**. b = flags off,
x = `GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_TILEBAR=2 GOW_GS_SETUP_STAGE=1` (tile barrier still in: queued
before the split showed it gains nothing; it is image-exact on the bench). Windows (arrival + 30, + 180] s
(port/bench1/spread.py; port/gpucut/ingame_b.txt / ingame_x.txt), ms/f:

| arm | launches | fps | min 5 s | GameThread | worker | GS thread (wait) | GPU | VU runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|
| b | g16 g19 g20 g23 | 54.78 | 50.5 | 12.03 | 15.84 | 15.96 (1.87) | **16.55** (range 0.34) | 1910 | 558 |
| x | g17 g18 g21 g22 | 53.90 | 50.6 | 12.09 | 16.30 | 14.24 (1.41) | **15.61** (range 1.16) | 1940 | 486 |
| x without g22 | g17 g18 g21 | 55.03 | 51.8 | 11.93 | 15.93 | 13.31 (0.85) | 15.35 | 1861 | 476 |

- **GPU -0.94 ms/f in game** (-1.20 without g22), the same as the bench's -1.07; draws/f -72 (the skipped pass draws).
  g22 is the scene's own noise (Repeatability bench): 2178 VU runs/f, 14 % above the others, worker 17.4, and its GPU
  16.38 is still below every b launch. **GS thread -1.7 ms/f** (-2.6 without g22): lot 1a's -0.65 plus the shorter
  fence wait.
- **fps does not move** (b 53.3-55.7, x 50.5-55.3; without g22 55.0 vs 54.8): in this fight the worker (15.8-16.3) and
  the GameThread + GS thread chain hold the frame at ~18 ms, so 1 ms/f of GPU and 2 ms/f of GS thread do not show in fps
  at 460.8 MHz. They are headroom for the clock-lowering goal (GPU 384 MHz: ~19.8 -> ~18.6 ms/f) and for the next worker
  lever.
**Verdict / handoff**: keep cut 1a (`GOW_GPU_CUT_ATNEVER`) and cut 4 (`GOW_GPU_CUT_KEYS`, i.e. the two keys in the table;
the flag only exists to A/B it) for the combined package; drop cut 2 (`GOW_GPU_CUT_TILEBAR`: exact, no gain); lot 1a
(`GOW_GS_SETUP_STAGE=1`) stays a GS-thread candidate. No default change (installed default stays update_irxfix).
Post-checks after sessions 1-4: POSTCHECK OK each time. Cleanup done: PC exe and run dirs of the PC proof, the card
copies in the in-game run dirs. Kept: WSL /root/gpucut-ov (1.2 GB) + /root/elf_update_gpucut1.elf (for a follow-up build
on this overlay; delete with `rm -rf /root/gpucut-ov /root/elf_update_gpucut1.elf; rmdir /root/src-gpucut
/root/gpucut-switch-build` when the combined package exists), package port/switch/out/update_gpucut1, ext temp branch
tmp-gpucut-pc (PC proof only).

### Worker levers on the GS chain bench, step 1: real worker CPU and the bench worker profile (agent perf-gswwk, 2026-12-27, console) - HANDOFF
**Bench CPU field fixed.** The old `cpu_*_mspf` read -1 / frames (-0.025) because the kernel refuses `svcGetInfo
ThreadTickCount` for every handle (docs/vu1.md GOW_GSW_FINE). Ext branch **gow2-gswwk** (worktree ext/PS2Recomp-gswwk, on
gow2-gswb d1549a3), commit 1a25cb7: each busy span reads its own core's `IdleTickCount` (which works) at both ends, so
`cpu_X_mspf` = busy minus the time the core was idle inside the span (on-core time: the thread or a preempting one).
Worker: always while the bench is on (2 svc per job, 74 jobs per pass). GS thread: only with **`GOW_GSW_CPU=1`** (2 svc per
chunk). Core changes inside a span are counted (`[gsw-rep] cpu: ... core changes inside a span N`; 0 in every run).
Package **update_gswwk1** (main 19e25a6eab9ad0cdb2fa2c4f0a4444ae, ELF /root/elf_update_gswwk1.elf, overlay /root/gswwk-ov on
gswb's /root/gswb-ov, 6 objects + link, no PGO source; recipe port/gswwk/build_sw_locked.sh), test only.
Console session BXXB (10:21-10:45, handheld on the charger, profile claude, K=15, the 40-frame crowd-fight capture, X =
`GOW_GSW_CPU=1`; every launch hash_checked 1110 / hash_bad 0, draws_pf 484.1; heat <= 37.5 / 39.4 / 30.0 C):

| run | wall | worker | **worker on-core** | GS thread | GS wait | **GS on-core** | GPU |
|---|---|---|---|---|---|---|---|
| g02 B | 15.818 | 15.366 | 15.336 | 14.895 | 1.560 | - | 14.643 |
| g03 X | 15.868 | 15.404 | 15.359 | 14.989 | 1.608 | 11.750 | 14.646 |
| g04 X | 15.871 | 15.375 | 15.345 | 15.004 | 1.600 | 11.779 | 14.622 |
| g05 B | 15.828 | 15.369 | 15.337 | 15.004 | 1.660 | - | 14.639 |

- **The worker is CPU-bound inside its jobs: on-core 15.34 of 15.37 ms/f (99.8 %).** No hidden wait (stage queue full,
  mesh ring back-pressure, VU1 async) costs it anything on the bench: only less work lowers the wall.
- The GS thread is on-core 11.77 of 15.0 ms/f: 1.6 ms/f fence wait plus **~1.6 ms/f of other off-core time** (driver mutex,
  deko3d submit svcs, waits) inside its spans. `GOW_GSW_CPU=1` costs <= 0.05 ms/f (wall +0.05, GS +0.05: noise level).
- update_gswwk1's base (B) reads wall 15.82 / worker 15.37, vs gswb2's 15.98 / 15.48 (gswl1 B): package-to-package
  offset ~0.1-0.15 ms/f, so **A/B only inside one package** (flags), never across packages.

**Bench worker profile** (g01_W, update_gswb2, `GOW_PC_SAMPLE=1000 GOW_PC_SAMPLE_THREADS=GSWorker GOW_PC_SAMPLE_LR=3ccd3c0-3ccd5ec`
(memcpy in gswb2's ELF), blocks 46-56 s of the replay; port/gswwk/g01_W_wprof.txt, `MSYS_NO_PATHCONV=1 python -I
port/wprof/wprof.py ... --elf /root/elf_update_gswb2.elf`; the sampler costs wall +0.2). In the window the worker is busy
for the whole pass time (the svcWait samples are the inter-pass restore), so % of busy x 15.5 = ms/f: mesh tag rest 23.7 %
(3.7 ms/f), set-up 13.1 % (2.0), clip 11.7 % (1.8), UNPACK 9.1 % (1.4), mesh key 8.8 % (1.4), GIF emit / copies 7.1 % (1.1),
runUnlit bodies 6.1 % (1.0), VIF walk 5.7 % (0.9), tpart 4.9 % (0.8), CPU vertex kernels 4.7 % (0.7), glue 3.8 % (0.6).
(The gswb2 ELF has DWARF lines, irxp1's had none: the stage split is not comparable to r54's line by line, only in total.)
- **The SetA Skin / Lit group is ~3.5 ms/f on the bench** (clipTagsT<SetA>, mesh::tag<Skin / Lit,SetA>, pathA, proChecked,
  stripSkip0<SetA>: 3.09 of the 14.01 sampled busy units = 22 %): the same size as in game (3.8). Still the only worker item
  that can give >= 1 ms/f.
- **memcpy on the worker ~0.78 ms/f**, by caller: `ps2_gs_stage::push` (gs_stage.cpp:298, the vector insert of each
  submitted GIF packet: GifArbiter::submit from meshu / meshw finish and others) 38 % (~0.3), `KeyTab::rehome` (the
  intended copy of an expired mesh key's records, cheaper than its miss) 25 % (~0.2), `Undo::put` (runUnlit<33>) 9 %,
  meshp::flush / tpart, others. The stage-push copy could go through the existing zero-copy `directBuffer()` /
  `commitDirect()` in the producers, but <= 0.3 ms/f is below the 0.4 threshold and the producers are in the PGO TU:
  not built.
- **setupRows onto the worker (lever 2) is ruled out while the worker limits**: the worker has no idle time on the bench
  (99.8 % on-core), so 1.06 ms/f moved there would raise the wall by about that much. Lot 1a (rows on GSStage) stays the
  placement for the combined package.
- No env knob already in the tree moves worker work elsewhere without a cost (checked: REHOME, FPLAZY, CBMEMO, STRIPFAST,
  FASTPOS, SEGSUBMIT, EARLYLAP, KEEPLIVE, GENFLUSH, FREUSE: all already at their measured best default).
- Session checks: default update_irxfix read back 61d8e6a8 after every run (5 launches in 2 sessions: W 10:07-10:14, BXXB
  10:21-10:45), capture removed from the SD, user saves UNCHANGED after both sessions (GoW II 2 files, GoW 1 7 files vs
  2026-12-26_1149), post_check 10:47-10:56 **POSTCHECK OK** (exefs main 61d8e6a8, switch/gow2 = log.txt / users / lang,
  G1VERIFY OK, GoW 1 env.txt b9e9aa2a). Logs port/gswwk/sess_w1.out / sess_w2.out / post_check.out (run dirs g01-g05 local).

**Next (for a fresh agent).** The wall on the bench is the worker, CPU-bound, with work spread over ~12 groups; only
the fused SetA Skin / Lit routine (~3.5 ms/f, target -1.5 .. -2) is large enough for one lever. It is in the VU1 core TU,
so: (1) exploratory builds of it need `-Wno-error=coverage-mismatch` on the PGO sources (GCC treats a changed function's
profile mismatch as an error; with -fprofile-partial-training the changed functions are built without profile, which biases
the A/B against the change, so a bench gain there is a lower bound); (2) **a PGO GEN profile can be trained on the bench
replay itself** (a GEN build of the bench package, one replay launch K=15: the worker runs exactly the game's crowd-fight
jobs, no gameplay needed), but it covers only that scene: merge it with the existing /root/pgo-data profile rather than
replace it, and confirm in game on another scene too. Build on /root/gswwk-ov (or gswb-ov), session port/gswwk/sess_gswwk.sh
(`U=<package> XENV="<flags>" bash port/gswwk/sess_gswwk.sh BXXB`, B-X-X-B, K=15, A/B inside one package).
Kept on disk: /root/gswb-ov (my overlay's lower layer: needed by gswwk builds), /root/gswwk-ov (1.2 GB),
/root/elf_update_gswb2.elf (the profile's symbols), /root/elf_update_gswwk1.elf; delete with the line when it ends.

### Fused SetA Skin / Lit routine, step 0: where the group's time is, and the clip skips on the bench (agent perf-gswfu, 2026-12-27, console) - HANDOFF
**No fused routine built yet; nothing changed in the tree.** This step measured what a fused routine would have to beat.
**Line split of the group** (the g01_W samples, update_gswb2 ELF with DWARF lines, `port/wprof/linesplit.py ... 46000
56000 400 <regex>`; port/gswwk/g01_W_setA_lines.txt; sampled ms/f, real ~x1.1). The group is not one pipeline with
re-reads to remove but six separate stages, each already tuned:
- `clipTagsT<SetA>` 0.78: **90 % inside `cull::runSkip`** (the clip path's per-vertex cull_clip strip + the chunk box
  classify, ps2_vu1_pkt_vtx.inl:2764); the per-tag set-up around it is ~10 %.
- `tclip::stripSkip0<SetA>` 0.40 (kind 6's strip clip test): sClassify (the chunk boxes) 62 %, sSkipBody 35 %; plus
  `tclip::strip<>` 0.10 for the passes that still run.
- `tset::proChecked` 0.44: 94 % `tset::pro` (every run's prologue + sphere test: a pure function of ProIn, but ProIn holds
  the batch's own sphere, so consecutive runs never repeat it); `tset::pathA` 0.57 and `tagCheckedA` 0.22 (tagT): the
  per-run / per-tag set-up FMAC chains.
- `mesh::tag<Skin,SetA>` 0.49 / `<Lit,SetA>` 0.41: kSetup 0.07 / 0.03, the vertex loads + key 0.1-0.15, and **the
  particle-quad vertices (ps2_vu1_pkt_mesh.inl:773, `coversQuad`) 0.09 / 0.07**: a CPU `gsmesh::vertex` per covering
  vertex, with `gsmesh::setupRows(c, rows)` recomputed for each one although `c` is the tag's (hoisting it out of the
  loop is exact and trivial, ~0.03-0.05 ms/f: too small to measure alone).
- `tagT<Skin28,SetA>` 0.37: the kind 6 vertex kernel on the CPU (strip-clip runs stay off the mesh path).

**Bench A/B of the existing clip skips (update_gswwk1, no build; X = `GOW_VU1_CULLSKIP=0 GOW_VU1_STRIPSKIP=0`, K=15,
B-X-X-B, 11:19-11:40, handheld on the charger, every launch hash_checked 74 / hash_bad 0, draws_pf 484.1, heat <= 37.8 /
39.8 / 30.4 C; port/gswwk/g06-g09 .gsw / .log, sess_sk1.out):**

| run | wall | worker | worker on-core | GS thread | GS wait | GPU |
|---|---|---|---|---|---|---|
| g06 B | 15.817 | 15.341 | 15.316 | 15.052 | 1.641 | 14.652 |
| g07 X | 16.087 | 15.645 | 15.619 | 14.896 | 1.527 | 14.608 |
| g08 X | 16.132 | 15.716 | 15.677 | 14.817 | 1.493 | 14.657 |
| g09 B | 15.809 | 15.334 | 15.292 | 14.906 | 1.620 | 14.697 |

- Skips off cost **worker +0.34, wall +0.30 ms/f** (B 15.338 / 15.813, X 15.681 / 16.110; B-B 0.01, X-X 0.07): below the
  0.4 rule, but both X above both B. So on the A57 the skips pay (the m1 in-game A/B of 2026-11 could not see it), and the
  cull / strip passes themselves are expensive: skipping 65-80 % of them saves ~0.3 net of the chunk classify. Defaults
  stay (1 / 1).
- **The wall ceiling of any worker lever on this bench is ~0.9 ms/f**: GS thread 14.8-15.05 and GPU 14.6-14.7 ms/f sit just
  under the worker, so below ~14.9 ms/f of worker the GS thread limits again.

**Design for the fused routine (next agent): exact clip codes in SoA, one pass, for both the clip path and the strip
clip test** (the part of the group that is per-vertex: ~1.4 ms/f real = clipTagsT 0.85 + stripSkip0 0.44 + strip 0.11):
- In the fast case (constOk, every bound test of strip<true> passing) a vertex's view / clip positions / outcodes depend
  only on its own XYZ and the tag's constants (posA / posB / negA / negB = ACC +- view * scale with ACC.xy / z constant per
  strip, code = (outcode A << 6 | B) or 3055 - (outcode -A << 6 | -B), the clip register's low 12 bits fresh every pass).
  The build has `-ffp-contract=off`, so the same _mm_mul_ps / _mm_add_ps in SoA (4 vertices per op) give the same bits.
- One strip: (1) the first 2 passes through the existing run() (entry pipe, first-pass specials, lean B1); (2) SoA for
  passes [2, n - 3): view, depth, behind, positions, the 4 outcodes, the bound tests ORed (view vs M, front sum vs F) and
  the exact-path trigger of the third FMAC (behind vertices use maddcM: if its fast test fails for any vertex, or any bound
  fails, run the whole strip as today, nothing stored yet); (3) the triangle logic serially on the int codes with the
  stores through the undo hook (reject 0x8001, partial: flags - 16384 and 929.z |= 2, read back from memory as now);
  (4) resume the existing strip<true> for the last 3 passes with view, code, codeP of the resume vertex set (clip 0: the
  three passes refresh all 24 bits; posB1 / posB2 are rewritten before the end, as skipBody's resume argues).
  Decline (today's path) if any vertex qword aliases 929 or the strip wraps the 1 KB ring. This replaces both the chunk
  classify and the remaining passes: ~18 SIMD ops per vertex for the codes + ~10 scalar for the triangle logic, against
  today's ~100-op serial pass or the box test + skip bookkeeping.
- The same for `tclip::strip` (its positions are already clip units: no view FMACs).
- Proof: a mode-2-style check (`GOW_VU1_CULLSOA=2`: every strip also run the old way on copies, memory + pipe compared,
  as GOW_VU1_CULLSKIP=2), then the PC replay hash check (Switch settings, hash_bad 0 every pass), then the bench.
  Flag `GOW_VU1_CULLSOA` default 0. Target -0.4 .. -0.7 ms/f worker (of the 1.4); the bench can show at most ~0.9 of wall.
- PGO: the code is in the VU1 core TU (ps2_vu1_core.cpp includes ps2_vu1_pkt*.inl): exploratory builds with
  `-Wno-error=coverage-mismatch` (the changed functions then build without profile: the bench gain is a lower bound);
  if it is real, one GEN build of the bench package + one replay launch (K=15) gives a profile of exactly these jobs,
  merged with /root/pgo-data (gcov-tool merge), then an in-game A/B on another scene.
- Not worth a lever: memo of `pro` (its input has the batch's sphere, no repeats between consecutive runs); a memo of
  pathA / tagT would need the exact set of SetA fields each reads (not mapped yet; hit rate unknown: count first with a
  PC counter of "same H + same matrix rows as the previous run").

Session checks: default update_irxfix read back 61d8e6a8 after every run (4 launches), capture removed from the SD, GoW II
user saves UNCHANGED (2 files vs 2026-12-26_1149), post_check (after 11:41) **POSTCHECK OK** (exefs main 61d8e6a8, switch/gow2 =
log.txt / users / lang, G1VERIFY OK incl. both games' user saves, GoW 1 env.txt b9e9aa2a; port/gswwk/post_sk1.out). No package built, nothing installed; /root overlays and
ELFs of perf-gswwk kept for the next agent (/root/gswb-ov, /root/gswwk-ov, /root/elf_update_gswb2.elf, elf_update_gswwk1.elf).

### Clip codes in SoA (GOW_VU1_CULLSOA), step 1: code, PC proof, bench A/B (agent perf-cullsoa, 2026-12-27, PC + console) - HANDOFF
**Code**: ext branch **gow2-cullsoa** (worktree ext/PS2Recomp-cullsoa, on gow2-gswwk 1a25cb7): commits 8ba13e6 (the two
paths), e057661 (CMake: env `PS2X_PGO_NOMISMATCH=1` adds `-Wno-error=coverage-mismatch` to ps2_vu1_core.cpp under PGO USE,
for exploratory Switch builds), 6cb0b24 (strips that wrap the 1 KB ring taken too). PC branch tmp-cullsoa-pc = tmp-gswb-pc +
the same commits (the VU1 .inl files are identical on both bases). Flags, default off: `GOW_VU1_CULLSOA=1` on, `=2` on +
check (every SoA strip also run in full on copies: memory and pipe / registers / mac compared, `[cullsoa-chk]` /
`[stripsoa-chk]` lines, `[cullsoa]` / `[stripsoa]` counts per 10 s), `=3` on + the count lines; `GOW_VU1_CULLSOA_SEL` 1 =
clip path only, 2 = strip clip test only, 3 = both (default).
- **cull::soaBody** (ps2_vu1_pkt_vtx.inl, the clip path's strips, called from cull::runSkip before the chunk classify):
  passes [0, 2) and [n - 3, n) through cull::run (entry pipe, first-pass specials; the last three passes refresh all of the
  pipe and the clip register), passes [2, n - 3) as SoA codes: per 4 vertices view = (((trans + 0) + row0 X) + row1 Y) +
  row2 Z, depth = nrm(negB).w + view.z, posA / posB / negA / negB, the outcodes against |clampv(depth)|, the bound tests
  of those passes (view vs M, the front sum vs F) ORed: any fails = declined before any store; then the triangle closings
  serially on the int codes (flags read live, 0x8001 / partial stores through the undo hook in pass order), resume with
  code / codeP / view / clip register exact. Taken when constOk, vf0.x = +0, cull30 and vu1hle::g_ab (the lean pass), n in
  [12, 256], V > 0, n V < 0x400 and no strip qword = 929.
- **tclip::soaStrip** (ps2_vu1_pkt_clip.inl, from tclip::stripSkip0 before the chunk classify): a stripT pass has no first
  pass special, so passes [0, P1) are all SoA (FastOpsF's tracking on the SoA lanes: results <= 2^126, factors 0 or
  >= 2^-32), the closings scanned on the codes from the entry vi10 / vi11 (rejections stored after the scan, vi6 = 0 if an
  inside closing ran), P1 = min(n - 3, j - 2) with j the first closing that needs the clipper, then strip() from P1.
- **PC proof** (port/cullsoa/pcbuild.sh: heavy lock, the shared ext/PS2Recomp-cpu2 switched to tmp-cullsoa-pc for the
  build and back to gow2-cpu2; exe port/cullsoa/bin md5 see pcbuild2.out; port/cullsoa/pchash_all.sh: con_spir38 replayed
  K=3 with the Switch settings, heavy build lock held, no other runner alive): chk / off / on **hash_checked 74 /
  hash_bad 0 in every pass**; check mode over the replay (incl. boot): clip path 233 758 of 246 981 strips in SoA (13 223
  declined by layout), strip clip test 74 881 of 75 483 (601 declined: the clipper within the first 6 passes or a bound),
  **chk bad 0** in both. PC warm worker off 3.141 / on 3.116 ms/f (x86: small, as expected).
- **Switch build** port/cullsoa/build_sw.sh (+ _locked): overlay /root/cullsoa-ov over gswwk's and gswb's uppers,
  `PS2X_PGO_NOMISMATCH=1`; package **update_cullsoa1** (main 7d412f1d2ecc527d22ce2872058f33af, ELF
  /root/elf_update_cullsoa1.elf), test only. The profile mismatch dropped PGO for clipTagsT<SetA / VU1State>,
  cull::runSkip, tclip::stripSkip0<SetA> (and a static init): both arms lose it there (B reads worker 15.54 here vs
  15.34-15.37 in update_gswwk1, a different package). Functions only shifted in line keep their profile (GCC warns
  "source locations changed" and still uses the counts).
- **Console A/B, session s1** (14:29-14:56, handheld on the charger, profile claude, `sess_cullsoa.sh BXXB`, K=15, the
  40-frame crowd fight, X = `GOW_VU1_CULLSOA=1`; every launch hash_checked 1110 / hash_bad 0, draws_pf 484.1; heat <= 39.9
  / 41.2 / 31.7 C; `python -I port/cullsoa/absum.py g01_B g02_X g03_X g04_B`):

  | run | wall | worker | worker on-core | GS thread | GS wait | GS busy | GPU |
  |---|---|---|---|---|---|---|---|
  | g01 B | 15.993 | 15.557 | 15.514 | 14.912 | 1.517 | 13.395 | 14.647 |
  | g02 X | 15.672 | 15.188 | 15.165 | 15.176 | 1.821 | 13.355 | 14.631 |
  | g03 X | 15.707 | 15.226 | 15.185 | 15.155 | 1.776 | 13.379 | 14.637 |
  | g04 B | 15.962 | 15.524 | 15.490 | 14.929 | 1.545 | 13.385 | 14.630 |

  X - B: **worker -0.33, worker on-core -0.33, wall -0.29**, GS busy -0.02, GPU -0.01 (B-B 0.03, X-X 0.04 apart): below the
  0.4 rule, both X under both B. The GS thread now waits on the GPU fence +0.27 and sits at the worker (15.17 vs 15.21):
  the wall ceiling of a worker lever on this bench is reached at about this point. Session checks: default update_irxfix
  read back 61d8e6a8 after every run, capture removed from the SD, USER SAVES UNCHANGED (GoW II 2 files, GoW 1 7 files vs
  2026-12-26_1149), post_check 14:56-15:00 **POSTCHECK OK** (port/cullsoa/sess_s1.out, post_s1.out).

### Slot rows as a uniform window: the mesh vertex side (agent perf-slotubo, 2026-12-27, PC + console) - HANDOFF
**Code**: ext branch **gow2-slotubo** (made in worktree ext/PS2Recomp-gpucut, which is back on gow2-gpucut) = gow2-gpucut 0b8750e + bdf1593
(code) + 346836c (deko3d table). Flag `GOW_GPU_MESH_SLOTUBO=1` (default off, PC and Switch): the mesh vertex stages read a
tag's set-up rows (kVsMeshHead's `C()`, qwords 0..27 of its slot; every `C(cb, k)` call of the kinds) from a uniform
buffer at binding 1 bound over the slot ring's own storage (no copy: a 64 KB window from the 256-byte boundary at or below
slot `uMeshSlot0 + uSlotWin`), i.e. constant-cache reads (LDC / constant operands) instead of storage loads. Text change
only in the flag's texts (meshSlotUboText replaces the one `C()` line: the default texts and their DKSH are unchanged; the
check stages and the replay stage keep storage reads). A window holds 145-146 slots (meshSlotUboCap); draw()'s family
runs (meshRuns) also split where a triangle's slots leave the current window (MeshRun::win, a new window at its lowest
slot; a batch whose slots fit the window at its first slot is not scanned), drawRange binds each run's window
(meshSlotUboBind: glBindBufferRange(GL_UNIFORM_BUFFER, 1, meshBuf, base, 64 KB) + uSlotWin, sent by useDrawProgram).
Same triangles, same order, same state: the image is the default path's by construction. gs_dk.cpp: glBindBufferRange for
uniform buffer 1 (state vtxUbo1, bound in flushProgram for the vertex stage, rebound after a resource reset).
tools/switch/dk_shaders.py builds the same texts (mesh_slot_ubo_texts: every family / store / all-kinds / native stage;
uSlotWin sorted after uRnOne in the draw family's GSU block, no other uniform moved): **253 shaders, 0 failed** (58 new);
the native UBO stages get the same RZ ops / tags / RN counts from dksh_rz as their storage twins, with fewer instructions
(family 0: 708 -> 612, 11: 1380 -> 1284, 13: 780 -> 684: rows become constant operands). `[gs-slotubo]` counts (draws,
scanned, runs, windows, binds) in the 10 s mesh print.
**PC proof** (port/slotubo/pcbuild.sh: tmp-slotubo-pc = tmp-gpucut-pc + bdf1593 in the seeded tree ext/PS2Recomp-cpu2, back on
gow2-cpu2; port/slotubo/pcproof.sh = pcrun.py under the heavy build lock, no runner alive): con_spir38 K=3 with the Switch
settings, `GOW_GPU_IMGHASH=1`: base vs `GOW_GPU_MESH_SLOTUBO=1` **images identical 126 / 126** (port/gpucut/imgcmp_con.py,
42 per pass), hash_bad 0 (74 / 74) in every pass of both. U: 32 060 mesh draws, 2 074 scanned (6.5 %), 3 116 windows, 34 136
runs (so ~6 % more draw calls than runs today). (The PC GL prints one "too many instructions" vertex-stage compile error in
both runs: pre-existing, a stage that falls back.)
**Switch build** port/slotubo/build_sw.sh (+ _locked; overlay on /root/gpucut-ov + gswb's layers; gs_hw_backend / gs_dk /
gs_dk_shaders_gen + link) -> **update_slotubo1** (port/switch/out/update_slotubo1, main **3d37b094d2a09f52038a5abb01435f20**,
ELF /root/elf_update_slotubo1.elf, overlay /root/slotubo-ov 1.2 GB), test only, never a default.
Console: port/slotubo/sess_slotubo.sh (B / T bench, b / t / c in game; the kept cuts ATNEVER + KEYS on in every letter),
chain1.sh (image check, then BTTB K=15).
**Console image check (session 1, 15:03-15:18, `BT`, REP_K=3, `GOW_GPU_IMGHASH=1`, handheld on the charger, profile claude, heat
<= 37.4 / 39.8 / 30.6 C, default restored + read back 61d8e6a8 after every run, capture removed, user saves of both games
unchanged vs 2026-12-26_1149, POSTCHECK OK 15:23)**: T (`GOW_GPU_MESH_SLOTUBO=1`) vs B: **111 / 111 frame images identical**,
hash_bad 0; `[gs-slotubo]` 68 096 mesh draws, 4 400 scanned, 6 605 windows, 72 498 runs; no "uniform buffer 1 range refused".
**Console timing on the bench (session 2, 15:25-15:45, `BTTB`, K=15, same conditions; every launch 14 warm passes,
hash_checked 1110 / hash_bad 0; port/slotubo/absum.txt)**, both arms with the kept cuts (ATNEVER + KEYS), ms/f:

| variant | launches | wall | worker | GS thread | GS busy | GS wait | GPU | draws_pf |
|---|---|---|---|---|---|---|---|---|
| B (cuts) | 2 (g03 g06) | 16.018 | 15.620 | 14.482 | 13.388 | 1.094 | **13.551** | 421.2 |
| T (cuts + SLOTUBO) | 2 (g04 g05) | 16.019 | 15.549 | 15.294 | 13.526 | 1.768 | **14.975** | 432.3 |
| delta | | +0.00 | -0.07 | +0.81 | +0.14 | +0.67 | **+1.43** | +11.1 |

**The uniform window is slower: GPU +1.43 ms/f** (both T launches +1.42 / +1.44, both B within 0.02 of each other; the
image-check runs gave the same +1.43), the GS thread's fence wait grows with it, the wall stays (worker-limited). The
extra draw calls (+11 per frame from the window splits) cannot explain 1.4 ms; the reads themselves are slower: the
indexed constant loads (LDC with a per-vertex register index: the slot comes from the vertex's tag) serialize over the
distinct addresses within a warp, where the storage loads went through the L1 / texture path at full rate. The A5 estimate
("up to -2.6 ms/f") assumed warp-uniform constants; the mesh slots are not.
**Split by family (session 3, 16:27-16:59, sess_slotubo2.sh `BFOOFB`, K=15, package update_slotubo2 = + cdba0d3: `GOW_GPU_MESH_SLOTUBO=2`
family 0's stages only (Skin / Lit / Skin28), `=3` every stage but family 0's; same conditions, heat <= 40.2 / 41.4 / 31.6 C;
every launch hash_bad 0; port/slotubo/absum3.txt)**: B GPU 13.552 (launches 13.563 / 13.542); **F (family 0 only) +0.40**
(13.957 / 13.943); **O (the other families) +1.01** (14.557 / 14.573); F + O = +1.41 ~ T +1.43. Every family loses, the kinds
(particles / sprites / unlit, family 0 excluded) most. GS thread follows the fence wait; worker and wall unchanged.
**Verdict: rejected** (exact, but slower on the Maxwell for every family: the slot rows are per-vertex indexed, which the
constant path serializes; storage loads stay). Not taken to the in-game A/B (the bench loss is 3.5 x the credible threshold
in both launches of every arm, and no subset gains), no 384 MHz run (GPU totals not close). `GOW_GPU_MESH_SLOTUBO` stays in
gow2-slotubo, off, not for the combined package. Post-checks after sessions 1-3: POSTCHECK OK each time (GoW II main
61d8e6a8, switch/gow2 = log.txt / users / lang, G1VERIFY OK, GoW 1 env.txt b9e9aa2a); user saves of both games unchanged
after every session; capture removed from the SD each time.
**What this leaves for the 384 MHz goal (~2 ms/f still needed)**: the vertex side's lever is not the load path but the load
count / divergence: (a) warp-uniform data only through constants (per-draw values: the backend's qwords 20-23 / uniforms
are already), (b) fewer per-vertex row loads (the 27 qword loads per vertex: share a tag's rows across its vertices, e.g.
a per-tag transform done once in a compute pre-pass into a small per-tag record, or the rows packed to half precision
where exact: not exact for the RZ arithmetic, so (a) / pre-pass only), (c) the fragment side (~60-70 % of the GPU) is
still the larger pool: the remaining census items were (1b) content-dependent killed fragments (no exact state rule) and
(3) shuffles (no rectangle cut). Next measurement before code: `GOW_DK_VSDIAG`-style vertex-only split on the bench capture
(update_stg1's mode 1 carried into the bench build) to know the mesh vertex ms per family at 460.8 now, after the cuts.
Cleanup done: WSL /root/slotubo-ov, /root/elf_update_slotubo1.elf / 2.elf, the empty mount dirs; packages
port/switch/out/update_slotubo1 / 2; PC exe and run dirs of the PC proof. Kept: ext gow2-slotubo (source), ext temp branch
tmp-slotubo-pc (PC proof only), /root/gpucut-ov (gpucut's overlay, still the base for follow-up builds), console run dirs
port/slotubo/g01-g12 (local, not in git).
- **v2** (ext 69a7d66): the closings as a vector test (per 4 passes the AND / OR of three neighbouring codes and the
  flags >= 0 mask from the transposed w lane: a vertex's w word is written only by its own closing pass), so only the
  storing passes (cull) / the rejections and the first clipper pass (strip test) reach scalar code; groups whose four
  vertices are all on the normal (behind) path skip the front codes and the F test (exact: ACC.xy = +0 is checked, so
  -A / -B.xy have A / B's magnitudes for FastOpsF). PC: chk bad 0 (cull 234 340 strips, strip test 74 881), hash_bad 0
  (port/cullsoa/pchash3.out). Package **update_cullsoa2** (main 0897154c908e0a7d7be1d82c93fc3d7a, ELF
  /root/elf_update_cullsoa2.elf; update_cullsoa1 and its ELF deleted).
- **Console A/B, session s2** (15:55-16:22, same conditions, update_cullsoa2, BXXB, every launch hash_bad 0 / 1110 checked,
  draws_pf 484.1, heat <= 39.4 / 41.0 / 31.4 C):

  | run | wall | worker | worker on-core | GS thread | GS wait | GS busy | GPU |
  |---|---|---|---|---|---|---|---|
  | g05 B | 16.044 | 15.584 | 15.560 | 14.927 | 1.512 | 13.414 | 14.658 |
  | g06 X | 15.712 | 15.194 | 15.158 | 15.271 | 1.755 | 13.516 | 14.659 |
  | g07 X | 15.716 | 15.194 | 15.148 | 15.377 | 1.865 | 13.512 | 14.655 |
  | g08 B | 16.038 | 15.598 | 15.558 | 14.974 | 1.500 | 13.474 | 14.637 |

  X - B: **worker -0.40, worker on-core -0.41, wall -0.33**, GS busy +0.07, GPU +0.01 (B-B 0.01, X-X 0.00 apart): at the 0.4
  rule on the worker (v1 was -0.33). The wall gains less than the worker because the GS thread is now the limiter (15.3
  vs worker 15.19; its fence wait +0.30): wall ~ max(worker, GS) + ~0.4. Session checks as s1: default 61d8e6a8 read back
  after every run, capture removed, USER SAVES UNCHANGED (both games), post_check: see the line below.
- **Remaining SoA declines** (PC count): cull ~5 % of strips by layout (n V >= 0x400, a strip qword = 929, or V <= 0: not
  split further), strip test 0.8 % (the clipper within the first 6 passes). Not done: the setupRows hoist in the particle
  quads (in mesh::tag, a PGO function: left for a PGO-trained build).
- **Next (fresh agent)**: (1) the PC pause of 16:00 (the user's PC game) blocked the PGO step: when the PC is free, a GEN
  build of the bench package (update_cullsoa2's source, PS2X_PGO=GEN as port/cpu2/build_bg.sh) + one replay launch per arm
  (K=15, B and X so both paths are trained) with the .gcda pulled (console_hw_pgo.sh's pull), gcov-tool merge with
  /root/pgo-data (port/cpu2/merge.sh pattern, OUT to a new folder), a USE build without PS2X_PGO_NOMISMATCH, BXXB again;
  (2) the GS thread now limits the bench, so pair CULLSOA with lot 1a (GOW_GS_SETUP_STAGE=1, GS thread -0.65 ms/f, ext
  gow2-gswl1, carried in gow2-gpucut) in one package: the wall should then follow the worker; (3) in-game A/B on the
  same scene and clocks plus the worst scene (min fps, audio, temperature). Flag stays default 0; nothing installed.
  Kept on disk: /root/cullsoa-ov (overlay on gswwk-ov / gswb-ov), /root/elf_update_cullsoa2.elf,
  port/switch/out/update_cullsoa2, port/cullsoa/bin (PC exe). Files: port/cullsoa/ (pcbuild.sh, pchash.py, pchash_all.sh,
  build_sw.sh, build_sw_locked.sh, sess_cullsoa.sh, chain1.sh, absum.py; logs pchash1-3.out, sess_s1/s2.out,
  post_s1/s2.out; run dirs g01-g08 and .gsw local).
- Session s2 post_check 16:22-16:27 **POSTCHECK OK** (exefs main 61d8e6a8, switch/gow2 = log.txt / users / lang, G1VERIFY OK, GoW 1
  env.txt b9e9aa2a; port/cullsoa/post_s2.out).

### Combined package comb11: CULLSOA + lot 1a + GPU cuts, fresh PGO (agent perf-comb11, 2026-12-27, PC + console) - HANDOFF
**Code**: ext branch **gow2-comb11** (worktree ext/PS2Recomp-comb11) = gow2-gpucut 0b8750e (lot 1a `GOW_GS_SETUP_STAGE`, cuts
`GOW_GPU_CUT_ATNEVER` / `GOW_GPU_CUT_KEYS` / `GOW_GPU_CUT_TILEBAR`) merged with gow2-cullsoa 69a7d66 (`GOW_VU1_CULLSOA`, gswwk's
bench CPU) without conflict (disjoint files), merge 363a79f, + 30081ff: the particle-quad `gsmesh::setupRows` hoisted out of
mesh::tag's covering-vertex loop (computed once per tag at the first covering vertex; `c` is the tag's record, unchanged
in the loop: exact). All flags off by default. "ON" below = `GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1 GOW_GPU_CUT_ATNEVER=1
GOW_GPU_CUT_KEYS=1` (TILEBAR dropped). PC branch tmp-comb11-pc = tmp-gpucut-pc + lot 1a's four commits (one include
conflict in gs_hw_backend.cpp: both kept) + the keys commit + the three cullsoa PC commits + the hoist.
**Step 1, PC replay exactness** (port/comb11/pcbuild.sh: heavy lock, seeded tree ext/PS2Recomp-cpu2 on tmp-comb11-pc and
back on gow2-cpu2, 8 TUs rebuilt, exe port/comb11/bin md5 bcd847de; port/comb11/pchash_all.sh: con_spir38 replayed K=3
with the Switch settings `GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1` + `GOW_GSW_HASH=1
GOW_GPU_IMGHASH=1`, heavy build lock held, hidden desktop (watcher visible 0), audio off; run dirs port/comb11/runs):
off / ON / check (`GOW_VU1_CULLSOA=2 GOW_GS_SETUP_STAGE=2` + the two cuts): **hash_checked 74 / hash_bad 0 in every pass
of all three**; **images off vs ON identical 126 / 126, off vs check 126 / 126** (port/gpucut/imgcmp_con.py, 42 per pass);
check mode: `[cullsoa]` 233 965 SoA strips **bad 0** (12 605 declined by layout), `[stripsoa]` 74 756 **bad 0** (600
declined by a bound), `[gs-setstage-chk]` 65 536 tags **differing 0**. ON counters `[gpu-cut]` per 600 presents ~10 466
ATST-NEVER batches without a pass draw, 5 506 fail-draw barriers dropped.
**Step 2, PGO.** GEN build (port/comb11/build_sw_locked.sh `MODE=GEN`: the whole ps2_runtime instrumented, overlay
/root/comb11g-ov over cullsoa's / gswwk's / gswb's uppers, ~15 min at -j2) -> **update_comb11g** (main dd003aff, test
only). Training session s1 (17:13-18:44, port/comb11/sess_comb11.sh `PQp`, handheld on the charger, profile claude):
P = ON bench replay K=40, Q = flags-off bench K=40 (dumps at 120 / 170 s; every pass hash_bad 0; GEN worker ~23 ms/f), p =
ON in game, st_RHOD50 Load + 150 s (ACCEPT / LOADCHK ok; dumps at 150 / 200 / 240 s). Heat <= 42.1 / 43.9 / 31.9 C.
57 .gcda per run (P: 51, six non-PGO runtime files lost to a pull-path bug, fixed in the script; both PGO sources
pulled). Default 61d8e6a8 read back after every run, capture + pgo folder removed from the SD, user saves of both games
unchanged (2 + 7 files vs 2026-12-26_1149), **POSTCHECK OK** 19:05 (port/comb11/post_s1.out).
**Merge** (port/comb11/merge2.sh -> /root/pgo-data-comb11, log port/comb11/merge.txt; /root/pgo-data = comb10's profile,
untouched): a first USE build on a plain gcov-tool merge failed with `-Werror=coverage-mismatch` (stripSkip0 / runSkip /
outl::setup "profile data may be out of date"): **gcov-tool merge does not merge an object whose function count differs
("mismatched profiles (4621 functions vs 4631 functions)"): it keeps the SECOND directory's file whole** (checked with
gcov-dump: per-function counter sums of the result = the second input's). So merge2.sh merges OLD first, NEW second (a
changed object then keeps NEW's file: right checksums), and replaces ps2_vu1_core.gcda by port/comb11/gcda_merge.py: NEW's
function list, OLD's counters added where (ident, lineno_checksum, cfg_checksum) and the counter sizes match, summary
runs / sum_max summed as gcov-tool does (parser round trip byte-identical; gcov-dump check: 4554 common functions = new +
old, 77 changed / new-only = new). ps2_vif1_interpreter.gcda merges normally (same function set). Lesson for later PGO
merges after a source change: a plain gcov-tool merge with an older profile silently drops one side for every changed object.

### GPU split on the GS chain bench: vertex vs fragment, per mesh family (agent perf-gpuvs, 2026-12-27, console) - HANDOFF
**Code**: ext branch **gow2-gpuvs** (made in worktree ext/PS2Recomp-gpucut, which is back on gow2-gpucut; the build
recipe archives the branch by name) = gow2-gpucut 0b8750e + ee569ef (gow2-stg1's `GOW_DK_GPU_FS=1` /
`GOW_DK_VSDIAG=1|2` cherry-picked; one conflict: the bench draw counter kept) + 650faac / e3062fc / 31f3149:
`GOW_DK_DIAG_NOFILL=2` = every draw gets a 1x1 scissor (the GPU time left without fragment work), `=3` every draw without a
mesh vertex stage, `=1` (gpu-sh7's) the mesh draws; with the bench on, every mode acts only while the replay runs (the
title menu must draw for the launch check). All diagnostics, wrong picture with NOFILL, off by default, deko3d only (gs_dk.cpp).
Package **update_gpuvs4** (port/switch/out/update_gpuvs4, main 30f7774ae3feeef94cd5edb62b368284, ELF
/root/elf_update_gpuvs4.elf; overlay /root/gpuvs-ov 1.2 GB on /root/gpucut-ov; recipe port/gpuvs/build_sw.sh + _locked),
test only. Session script port/gpuvs/sess_gpuvs.sh (letters B / V / W / N / M / P, the kept cuts ATNEVER + KEYS and
`GOW_DK_GPU_FS=1` in every letter), chain.sh (session + post_check), summaries absum.py (bench lines) and **dksum.py** (the
`[gs-dk-gpu*]` 5 s windows **of the replay only**: draws / present >= 350; the title screen around the replay has ~200 and
must not be counted: an earlier dksum that took every window measured the title screen). Console: handheld on the charger,
profile claude, K=10 (sessions 2-4) / 15 (session 5), heat <= 40.2 / 42.4 / 32.2 C, every launch hash_bad 0 / 740 checked
(K=10), draws_pf 421.2; default restored + read back 61d8e6a8 after every run, capture removed, user saves of both games
unchanged, POSTCHECK OK after every session. (Session 1: the script still named update_slotubo1, nothing launched;
session 3 / 4: NOFILL from boot blanked the title, launch check failed and stopped cleanly: fixed by the replay gate.)
**Bench GPU** (bench gpu_mspf, ms/f; the replay draws ~0.93 presents per bench frame, so dk ms/present x 0.93 = ms/f):

| run | variant | GPU ms/f | delta vs B | reading |
|---|---|---|---|---|
| g01 / g04 / g05 / g06 B | cuts | 13.530 / 13.550 / 13.560 / 13.557 | - | |
| g02 V | + `GOW_DK_VSDIAG=1` | 16.439 | +2.90 | each mesh draw again, rasterizer off, after a full barrier: vertex-only spans 2.59 ms/present (incl. the drain per repeat) |
| g03 W | + `GOW_DK_VSDIAG=2` | 14.508 | **+0.97** | the same repeat overlapped: the mesh vertex work as it costs inside the frame |
| g07 N | + `GOW_DK_DIAG_NOFILL=2` | **3.684** | **-9.87** | no fragment anywhere: vertex stages + per-draw cost + barriers + present scale |

**Split**: of the 13.55 ms/f, **fragment work ~9.9 ms/f (73 %)**, the rest 3.7 ms/f (mesh vertex ~1.0 overlapped / <= 2.4
isolated, the other ~1.3-2.7 per-draw cost, barrier drains, the 0.3 ms present scale). The mesh vertex side cannot give
2 ms/f even if it were free; the fragment side is where the 384 MHz goal's time is.
**Mesh vertex-only by family** (V, isolated, ms/present | K vertices / present | ns/vertex): family 8 store 0.54 | 20.8 | 26;
family 16 (particles) 0.34 | 5.1 | 66 (+ 16 store 0.10 | 0.7 | 141); family 12 store 0.33 | 8.3 | 39; family 0 store
(Skin / Lit) 0.31 | 19.5 | 16; family 11 0.27 | 21.8 | 12; family 9 0.13 | 0.4 | 375; family 13 0.12 + 13 store 0.08;
family 14 store 0.11; total 2.59 ms for 99.5 K vertices (~32 mesh draws / present). Overlapped (W) total 0.91 ms/present.
**Fragment side by fragment stage** (B g06, replay windows, ms/present | M fragments | ns/fragment; spans of mesh draws hold
their vertex work): e38c6d18 (mesh pass draws, TME linear pass 1 tfx 0) **3.21** | 0.98 | 3.3; the replay stage's fail
draws (vertex stage b277d635: 2.74 | 1.36 M); shuffles 5f5948f7 **1.90** | 1.12 | 1.7; 38cf861d (TME linear pass 2 = plain
fail draws) 1.66 | 0.68 | 2.4; a07bba2b (mesh, tfx 3) 0.99 | 0.16 | 6.0; 470c6d28 0.87; bf98ceed (mesh) 0.87; 658ba1ce 0.74;
658f3721 0.67; a5e58b3e 0.46; 159289b6 0.38; 57fe5ca2 0.35 (8.6 ns/frag); b984cb0d 0.34. The alpha-tested mesh batches'
two passes (pass draw e38c6d18 + its fail draw on the replay stage) are **~6 ms/present (~40 % of the GPU)**.
**USE build** (port/comb11/build_sw_locked.sh `MODE=USE`, PGO on the two sources with /root/pgo-data-comb11, **no
`-Wno-error=coverage-mismatch`**, no coverage warning; overlay /root/comb11-ov over cullsoa's / gswwk's / gswb's uppers)
-> **update_comb11** (port/switch/out/update_comb11, main **39e3150690c0686698f2488d1cbcacb6**, ELF
/root/elf_update_comb11.elf), test only, never a default.
**Step 3, console bench** (port/comb11/chain.sh, handheld on the charger, profile claude, one package for every letter).
Session s2 (20:23-20:38, `BX`, REP_K=3, `GOW_GPU_IMGHASH=1`): **111 / 111 frame images identical** (X vs B,
port/comb11/imgcmp_s2.txt), hash_bad 0; X: `[gpu-cut] key=020000 / 00cc21 deko3d build used`, B: held back. POSTCHECK OK
20:44. Session s3 (20:45-21:06, `BXXB`, K=15; every launch 14 warm passes, hash_checked 1110 / hash_bad 0; heat <= 40.4 /
42.6 / 32.3 C; default 61d8e6a8 read back after every run, capture removed, user saves of both games unchanged;
`python -I port/comb11/absum.py g06_B g07_X g08_X g09_B`, port/comb11/absum_s3.txt), ms/f:

| run | wall | worker | worker on-core | GS thread | GS wait | GS busy | GPU | draws_pf |
|---|---|---|---|---|---|---|---|---|
| g06 B | 15.776 | 15.313 | 15.296 | 14.912 | 1.614 | 13.298 | 14.659 | 484.1 |
| g07 X | 15.315 | 14.894 | 14.870 | 13.881 | 1.177 | 12.704 | 13.546 | 421.2 |
| g08 X | 15.333 | 14.928 | 14.896 | 13.885 | 1.185 | 12.700 | 13.539 | 421.2 |
| g09 B | 15.810 | 15.331 | 15.296 | 14.942 | 1.631 | 13.311 | 14.663 | 484.1 |

X - B: **wall -0.47, worker -0.41, worker on-core -0.41, GS thread -1.04, GS busy -0.60, GPU -1.12 ms/f**: every metric
past the 0.4 ms/f threshold (B-B 0.03, X-X 0.02 apart). With the fresh profile B's worker is 15.32 (update_cullsoa2's B
15.58 had lost PGO on the edited functions); the worker limits the bench again (X: worker 14.91 vs GS 13.88).
**Not measured yet (session 5 `MPNB`, K=15, queued but not run: the console was held by perf-comb11's long in-game session;
the queue was stopped before it took the lock)**: M (`NOFILL=1`, the mesh draws' fragments off) and P (`NOFILL=3`, the
other draws' fragments off), i.e. how the 9.9 ms of fragment work splits between mesh and other draws. Run it first:
`REP_K=15 MAXW=10800 bash port/gpuvs/chain.sh MPNB 5` (then `python -I port/gpuvs/absum.py g06_B g07_N gNN_M gNN_P gNN_B`
and dksum.py on each). Also worth one letter: the existing `GOW_DK_NOBARRIER=3` (texture + render-target-change barriers
skipped, wrong picture; gpu-mesh.md s. 20 sized them at ~2.2-2.9 ms/f with ~415 barriers, now ~170 per frame) to size the
barrier drains inside the 3.7 ms floor (not replay-gated: check the title still passes the launch check).
**Verdict for the 384 MHz goal (~2 ms/f more)**: the vertex side is too small to carry it (all mesh vertex work ~1.0 ms/f
in the frame, <= 2.4 isolated; a per-tag pre-pass of the slot rows could take a part of that, not 2 ms). Step 2 (a lever)
was not started: the measurement says it has to be a fragment-side cut. Ranked by the pool they act on (exactness still to
be designed, none built):
1. **The alpha-tested mesh batches' two passes, ~6 ms/present**: every fragment is shaded twice (the pass draw keeps the
   passing ones, the fail draw on the replay stage the failing ones). Where AFAIL / ZMSK allow one draw (the dual-source
   `uPass 3` form) the fail draw goes; a census of these batches' AFAIL / ZMSK / FBMSK on the PC replay (gow2-census,
   port/gpucensus/) says how much of the ~2.7 ms/present of fail draws is eligible. Per-pixel stencil marking is not exact
   (triangles of one batch overlap).
2. **Shuffles, 1.90 ms/present** (1.12 M fragments, ~5 full-frame passes): fuse the chain (full A <- G, the 8 x 3 column
   chain, A <- Z) into fewer passes where a later pass reads only what an earlier one wrote.
3. **Fixed floor 3.7 ms/f** (N): mesh vertex ~1.0, the rest per-draw cost / barrier drains / the 0.3 ms present scale.
4. The mesh vertex families (family 8 store, 16, 12 store, 0 store, 11: ~1.8 of the 2.6 ms/present isolated).
Kept for the follow-up: package port/switch/out/update_gpuvs4 + /root/elf_update_gpuvs4.elf, overlay /root/gpuvs-ov
(1.2 GB, upper on /root/gpucut-ov; delete with `rm -rf /root/gpuvs-ov /root/elf_update_gpuvs4.elf; rmdir /root/src-gpuvs
/root/gpuvs-switch-build` when done); /root/gpucut-ov untouched. Deleted: update_gpuvs1-3 and their ELFs. Console run dirs
port/gpuvs/g01-g08 local (not in git; the .dk / .gsw summaries are). No default change, nothing installed.

### Alpha-tested batches in one draw: census of the two-draw batches, GOW_GPU_CUT_MESHSEL (agent perf-gpualpha, 2026-12-27, PC + console) - HANDOFF
**Step 1, census** (no new instrumentation: the GPU census rows of the base run port/gpucensus/runs/cen_base3, last pass,
already hold per draw the GS TEST / ALPHA / FBMSK / misc (ZMSK, TCC, ABE), the fail-draw bit and the pixels each draw
changed; port/gpualpha/classify.py groups each batch's pass draw + fail draw by that state, port/gpualpha/classify_base3.txt).
Every batch drawn as two draws, per frame (PC fragments; Switch ~0.9 x):

| batches/f | pass draws: frags / samples | fail draws: frags / samples / pixels changed | class |
|---|---|---|---|
| 67.9 | 0.984 M / 0.681 M | 0.668 M / 0.067 M / **5 015** | mesh, AFAIL RGB_ONLY, ATST GEQUAL 0x60, **Z written** (ZMSK 0, ZTST GEQUAL), blend (Cs-Cd)As+Cd, texture alpha (TCC 1) |
| 2.8 | 0.604 M / **0** | 0.604 M / 0.604 M / 16 800 | mesh, AFAIL RGB_ONLY, ATST GEQUAL 0x60, **no Z write** (ZMSK 1, ZTST ALWAYS), blend **Cs*As + Cd**, **vertex alpha** (TCC 0), alpha written |
| 8.3 + 9.2 | (the ATST NEVER batches: cut 1a already drops their pass draws) | 0.81 M | plain, FB_ONLY, ATST NEVER |
| 1.9 | 0.023 M | 0.002 M | plain, as the first class |

Exactness against the reference (pass draw, then fail draw): one draw in the batch's own fragment order gives the same pixels
only where the order does not matter. Where Z is written it does: a failing fragment in front of a passing one drawn later
keeps its colour in the two passes (the passing one wrote Z first) but is overwritten in one draw (it wrote no Z). So the
**first class (~1.65 M fragments, the ~6 ms/present pool's bulk) has no exact one-draw form** (nor a cheaper exact fail draw:
GREATER for the fail draw / stencil marking differ where fragments of the batch are coplanar or overlap). The **second class
is exact in one draw**: no Z write, and the colour blend Cs*As + Cd is a saturating UNORM addition, which commutes; the
alpha (written by passing fragments only, kept by the fail draw) is the batch's last passing As in both forms (the Select
form: second output's alpha = pass ? 1 : 0 selects As / Ad, nat-vu1o). The renderer had that plan but never gave it to GPU
mesh batches with vertex alpha (`vertexAlphaUnknown` made them ineligible because the per-triangle CPU classification needs
the vertices; the state-only rules do not). Its pass draw is 0.604 M fragments that are all discarded (the vertex alpha never
reaches 0x60 here) + a mesh vertex stage with store: estimate **~0.5-1.5 ms/f at 460.8** (Switch ~0.54 M fragments at the
mesh draws' 1-3 ns), the only exact class found.
**Step 2, code**: ext branch **gow2-gpualpha** (worktree ext/PS2Recomp-gpucut, from gow2-gpucut 0b8750e) fa93833 +
ffee165: `GOW_GPU_CUT_MESHSEL=1` (test flag, default off; gs_hw_backend.cpp `meshStatePlan`): a GPU mesh batch with
vertex-stage alpha (no wrap groups / barrier runs / counting) takes only the state plans exact in any order: ATST ALWAYS or
ZB_ONLY without Z write -> PassOnly (the fail draw writes nothing); RGB / FB_ONLY without Z write, alpha not written, blend
Cs*C + Cd -> AllPass; RGB_ONLY without Z write, alpha written, Cs*C + Cd -> Select. Not ATST NEVER (cut 1a), Z writes,
DATE, shader blend, ordered blends. Counters in the `[gpu-cut]` line (meshsel always / zbonly / allpass / select / kept).
Key 206825 (the Select form) added to switch/dk_variant_keys.txt; gs_dk.cpp holds its deko3d build back without the flag.
PC proof branch ext tmp-gpualpha-pc (= tmp-gpucut-pc + fa93833; recipes port/gpualpha/pcbuild.sh, pcrun.py, pcrun_all.sh);
Switch recipe port/gpualpha/build_sw.sh (+ _locked, overlay /root/gpualpha-ov on /root/gpucut-ov); console session
port/gpualpha/sess_gpualpha.sh (letters B / S / N / Q) + chain.sh.
**PC proof** (2026-12-27 23:22-23:30, exe port/gpualpha/bin from tmp-gpualpha-pc 5a7157e, port/gpualpha/pcrun_all.sh under the
heavy build lock: con_spir38 K=3, Switch settings `GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1`,
`GOW_GSW_HASH=1`, census on, `GOW_GPU_IMGHASH=1`, hidden desktop, audio off; both arms with ATNEVER + KEYS): base vs
`GOW_GPU_CUT_MESHSEL=1`: **images identical 126 / 126** (GOW_GPU_IMGHASH lines, port/gpucut/imgcmp_con.py, and the census
image hashes 126 / 126), hash_bad 0 in every pass of both. Last pass per frame: the 2.8 vertex-alpha additive batches go
to one draw: fragments 6.976 M -> 6.372 M (**-0.604 M**, all mesh), draws 423 -> 421, memory barriers 71 -> 68 (the
store / replay pair); the Z-writing class unchanged. (The `too many instructions` line of the NV assembler is the
all-kinds mesh stage, present in the earlier base runs too.)
**deko3d table** (port/gpualpha/dkgen.sh): the one new source is the 206825 fragment stage (13d2c302cc0d0737). Two traps:
(1) dk_shaders.py had started to build slotubo's slot-window stages for every branch, which adds uSlotWin to the draw
family's uniform block (384 -> 400 B) and changes every draw-family binary: now only when the backend has uSlotWin (main
27dae4a); (2) a fresh uam run gives 81 of the large mesh vertex stages a few different bytes for the same source and
layout (not reproducible run to run here), so the committed table is gow2-gpucut's 195 binaries + the new one (ext 6ab930e).
**Console**: 2026-12-27 ~23:35 the coordinator stopped all console use (the other agent found the console running an old
build instead of the installed exefs override); session 1 (N / Q: the barrier share of the no-fragment floor) was still
queued behind the lock and was stopped before it took it: nothing launched.
**Switch build** port/gpualpha/build_sw_locked.sh -> **update_gpualpha1** (port/switch/out/update_gpualpha1, main
**ad7f90eaf76a589ff48259f29adea7b4**, ELF /root/elf_update_gpualpha1.elf, overlay /root/gpualpha-ov 1.2 GB on
/root/gpucut-ov; 196 deko3d shaders), test only, never a default.
**Console** (after the held-L fix 99b1117; port/gpualpha/chain2.sh; every launch: all bot buttons released first, run
INVALID unless the log's deko3d shader count is the expected build's (196 / update_gpuvs4 195): all passed; handheld on
the charger, profile claude, default restored + read back 61d8e6a8 after every run, capture removed, user saves of both
games unchanged (2 + 7 files), **POSTCHECK OK** after both sessions (02:07, 02:48)):
- s2 image check (01:48-01:59, `BS`, REP_K=3, `GOW_GPU_IMGHASH=1`): **111 / 111 frame images identical**
  (port/gpualpha/imgcmp_s2.txt), hash_bad 0, `[gpu-cut] key=206825 deko3d build used` in S.
- s3 timing (02:08-02:43, `BSSBNQ`, K=15, one package; every launch 14 warm passes, hash_checked 1110 / hash_bad 0, heat
  <= 38.9 / 40.9 / 31.2 C; port/gpualpha/absum_s3.txt, absum_nq.txt), ms/f, all arms with ATNEVER + KEYS:

  | arm | launches | wall | worker | GS thread | GS wait | GS busy | GPU | draws_pf |
  |---|---|---|---|---|---|---|---|---|
  | B | g03 g06 | 15.954 | 15.575 | 14.289 | 1.104 | 13.185 | 13.551 (13.559 / 13.543) | 421.2 |
  | S (MESHSEL) | g04 g05 | 15.942 | 15.552 | 14.128 | 0.969 | 13.159 | **12.714** (12.697 / 12.731) | 418.4 |
  | delta | | -0.01 | -0.02 | -0.16 | -0.14 | -0.03 | **-0.84** | -2.8 |
  | N (NOFILL=2, update_gpuvs4) | g07 | 15.533 | 15.196 | 12.777 | 0.008 | 12.769 | 3.601 | 421.2 |
  | Q (N + NOBARRIER=3) | g08 | 15.547 | 15.218 | 12.739 | 0.004 | 12.735 | 3.480 | 421.2 |

  **MESHSEL takes 0.84 ms/f off the GPU at 460.8 MHz, exact** (~1.0 at 384); the wall does not move (the bench worker,
  15.5, is the limiter, as before). **Barriers in the no-fragment floor: Q - N = 0.12 ms/f** of 3.6: once the fragments
  are gone the texture / render-target barriers cost almost nothing, i.e. their 2-3 ms in the full frame (gpu-mesh.md
  s. 20) is the fragment work they serialise, not the barrier itself; the floor is per-draw / vertex cost.
**Verdict / handoff**: cut `GOW_GPU_CUT_MESHSEL` (ext gow2-gpualpha 6ab930e) is exact (PC 126 / 126, console 111 / 111) and
worth -0.84 ms/f GPU on the bench: carry it into the combined package with ATNEVER + KEYS (GPU 13.55 -> 12.71, i.e. ~2 ms/f
below gpucut's base 14.65 together). It is the only exact one-draw class in this capture: the big pool (67.9 Z-writing
mesh batches/f, ~1.65 M fragments) has no exact one-draw or cheaper-fail form, because with Z writes the result depends on
the fragment order within the batch. Still to reach 384 MHz: ~1.2 ms/f more; candidates: the shuffles (1.9 ms/present,
fusing the chain), fewer per-draw costs in the 3.6 ms floor (barriers are not it). Not done: the in-game A/B (the GPU-only
cut cannot move fps at 460.8 in the crowd fight, gpucut s4; the combined package's in-game A/B measures it). Kept:
/root/gpualpha-ov + /root/elf_update_gpualpha1.elf (delete with `rm -rf /root/gpualpha-ov /root/elf_update_gpualpha1.elf;
rmdir /root/src-gpualpha /root/gpualpha-switch-build` once the combined package carries the cut), package
port/switch/out/update_gpualpha1, PC exe port/gpualpha/bin, ext temp branch tmp-gpualpha-pc (PC proof only). Deleted:
/root/gpuvs-ov and /root/elf_update_gpuvs4.elf (the N / Q diagnostics are done; the package update_gpuvs4 stays), the
census CSVs of the PC proof runs. No default change (installed default stays update_irxfix).
**Step 4, in game (session s4, 21:16-22:49, cut by the PC blue screen at 22:49 during g21_x; run dirs kept locally in
port/comb11/runs/s4_cut; every finished run: default 61d8e6a8 read back, launch check ok).** Crowd fight (Rhodes card copy,
`GOW_WARP=SPIR38`, block held 230 s, runtime clocks 1785 / 460.8 / 1600, handheld on the charger), window (arrival + 30,
+ 180] s (port/bench1/spread.py), ms/f:

| arm | launches | fps | min 5 s | GameThread | worker | GS thread (wait) | GPU | runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|
| b (off) | g10 g13 g20 | 52.93 | 49.3 | 12.18 | 15.89 | 17.44 (2.89) | 16.86 | 1990 | 575 |
| b without g10 | g13 g20 | 55.57 | 51.7 | 12.07 | 15.61 | 15.85 (1.69) | 16.50 | 1904 | 561 |
| x (ON) | g11 g12 | 56.03 | 52.9 | 12.00 | 15.45 | 13.50 (0.81) | 15.24 | 1879 | 483 |
| c (ON, GPU 384) | g17 | 47.04 | 42.4 | 12.31 | 15.90 | 20.99 (7.17) | 19.03 | 2117 | 532 |

g10_b is a heavy stretch of the fight (2162 VU runs/f, GS wait 5.3: the scene's own noise, as g22 in perf-gpucut). x vs b
without g10: fps +0.5, min +1.2, worker -0.16, GS thread -2.35, GPU -1.26 ms/f. At GPU 384 MHz (env.txt `GOW_GPU_MHZ=384`,
test-launch line, sys-clk untouched) the frame is GPU-bound: 47 fps, GPU 19.0 ms/f, GS thread waits 7.2 ms/f.
Worst scene (st_RHOD50 Load + 150 s: gameplay, then the in-engine cutscene at ~30 fps; port/cpu2ab/aud_sum.py, *.aud):
r (off) g14 g19, s (ON) g15 g16 g18. Cutscene minute (3): mean 33.2 / 32.8 (r) vs 30.9 / 33.0 / 31.7 (s), worst 5-s window
30.6 / 30.8 vs 29.4 / 27.0 / 30.6; audio: 989 ERROR none, IRX err 0, dropped 0, missing max 31-33 k (r) vs 31-36 k (s);
heat soc / pcb max 42.8 / 45.1 (r) vs 42.6 / 44.8 (s). The cutscene minute of s is not better and its minimum is lower in 2
of 3 launches (the scene is GameThread-bound, which no lever touches; the dips may be noise): **"worst scene not worse"
is not shown yet** (needs more r / s pairs, ideally with per-window GameThread).
**Restart after the crash (23:16) and the console fault it found.** The fresh s4 (port/comb11/chain_s4.sh, RGAP cooling gap)
ran g10_b with update_comb11 installed (main read back 39e31506) but the game that ran was an OLD build: 79 deko3d shaders
(comb11: 195), no power meter, no warp hook, no mc2 native store, clocks not raised, blue block corruption in the sky
(runs/g10_b/run3/load_5.jpg). The session stopped itself (meter missing); default restored + read back, user saves of
both games unchanged, POSTCHECK OK 23:3x (port/comb11/post_s4.out). Read-only diagnosis (port/comb11/diag_ro.sh, out
diag_ro.out): exefs override folder correct (main 61d8e6a8 + main.npdm f5ea5ffb = update_irxfix's, nothing else in it),
no override_config.ini (Atmosphere defaults: holding L at launch disables the content override), no new crash report /
fatal error. **Cause**: bench_stay.sh holds L (block) through the bot for the fight and releases it in an EXIT trap; the PC
blue screen at 22:49 killed g21_x's bench_stay while L was held, so L stayed pressed on the bot's virtual pad and the
next launch (23:16) skipped the override and ran the installed title's own (old) exefs. g10_b's own bench_stay released L
at 23:22, so the state is probably clear now (unverified: no launch made). Guard added: sess_comb11.sh sends `release L`
before every launch.
**Handoff / verdict**: bench (BXXB, one package, fresh merged PGO) passes every threshold (wall -0.47, worker -0.41, GS
-1.04, GPU -1.12 ms/f) and the images are exact (PC 126 / 126, console 111 / 111). Default-change rule so far: crowd-fight
A/B has 3 b / 2 x launches (x side short of a clean 2 + 2 after dropping the outlier: g21_x was lost to the crash), and the
worst scene is not shown "not worse". Still missing: 2 more x (and b) crowd-fight launches, 2-3 more r / s pairs, a 20-30
min and a 60 min session, the full rollback test. Not installed; default stays update_irxfix. Kept: /root/comb11-ov,
/root/elf_update_comb11.elf, /root/pgo-data-comb11, port/switch/out/update_comb11, port/comb11/bin (PC exe). Deleted:
update_comb11g (package, overlay, ELF), update_cullsoa2 (package + ELF), port/cullsoa/bin. Kept for others: /root/gpucut-ov,
/root/cullsoa-ov (lower layer of comb11-ov), update_gpucut1. Next session: `S4=xbxbsrsr bash port/comb11/chain_s4.sh`
only after the console launches the override again (first launch must show 195 shaders / the power meter).
**After the held-L fault (user's yes, 2026-12-27 23:4x)**: every bot button released, one launch of the installed default
as it is (port/comb11/verify_default.sh, phase K, no install, test card in claude's folder): **193 deko3d shaders, mc2
native store, direct hardware calls on = update_irxfix runs again**; default 61d8e6a8 read back, user saves of both games
unchanged, POSTCHECK OK 23:58. Guards now shared: `tools/switch_bot.py release` (GoW 1 repo) and `sw_ready` releases every
button before every launch; `port/hw/build_check.sh` (called by console_hw_ab / heat / walk after each run) marks a run
whose log has < 190 shaders (or != EXPECT_SHADERS) "LAUNCH CHECK FAIL: build" = invalid. Recheck of every console log since
2026-12-26 12:00 (cpu2ab, gswb, gswl1, gswwk, cullsoa, gpucut, slotubo, gpuvs, comb11): shader counts 193 (gswb-based
branches and cpu2ab's fair runs), 195 (gpucut / gpuvs / comb11), 253 (slotubo) as expected per package; **the only
wrong-build run is comb11's g10_b of 23:16** (already excluded). Proposal for the cause itself: docs/atmosphere-override.md.
**Session s5 (23:58-01:43, update_comb11, `xbbxsrrssr`, RGAP 150 s; build check 195 shaders on all 10 runs; heat <= 45.1 /
46.7 / 32.8 C; default read back after every run; user saves of both games unchanged; POSTCHECK OK 01:48).** Crowd fight,
pooled with s4's valid runs (b: s4 g13 g20 + s5 g12 g13, g10 dropped as the heavy outlier; x: s4 g11 g12 + s5 g11 g14):

| arm | launches | fps | min 5 s | worker | GS thread | GPU |
|---|---|---|---|---|---|---|
| b (off) | 4 | 54.96 | 50.3 | 15.70 | 15.84 | 16.51 |
| x (ON) | 4 | 56.00 | 52.65 | 15.49 | 13.62 | 15.32 |
| x - b | | **+1.0** | **+2.3** | -0.21 | **-2.22** | **-1.19** |

Worst scene, s5 (3 + 3): cutscene minutes 2 / 3 worst 5-s window r 30.6 / 30.4, 31.2 / 31.0, 30.8 / 30.6 vs s 30.6 / 30.8,
30.2 / 30.4, 30.8 / 30.8; audio dropped 0, missing max 31-35 k both, 989 / IRX errors none; heat equal. **The lower minima
of s4 (29.4 / 27.0) do not repeat: noise** (s4 g16_s's 10 fps minute 4 is the end-of-scene load / FMV landing in a
different minute). Worst scene not worse: shown (s4 + s5: 5 r, 6 s).
**HANDOFF perf-comb11 (2026-12-28 01:55, context limit; fresh agent continues).**
- Done: A (held-L fault cleared, default verified running, saves / POSTCHECK OK), B (release-all in the shared bot
  helpers, build_check.sh in console_hw_ab / heat / walk, recheck: only comb11 g10_b of 23:16 ran the wrong build), C
  (docs/atmosphere-override.md: per-title `config.ini` `override_key=!SR` proposal + rollback, NOT written; syntax to
  verify first), D part 1 (s5: crowd fight 4 b + 4 x, worst scene 5 r + 6 s; table above).
- **Running at handoff (unattended, safe)**: `port/comb11/chain_s6.sh` (started 01:51, queued behind perf-gpualpha's
  console lock, MAXW 3600 s per session): update_comb11 + all four flags (sess_walk_w.sh arm Z, group h = New Game arena
  fight with checkpoint restarts, power meter, thermal stop 48), first HSECS 1500 (25 min), post-check, then HSECS 3600
  (60 min), post-check; test card in claude's folder. Results: port/comb11/chain_s6.out, sess_s6_1500.out /
  sess_s6_3600.out, run dirs port/cpu2ab/rNN_h_Z (sess_walk_w.sh numbering), post_s6_*.out. Check there: ACCEPT, build check
  195 shaders, heat maxima, fps per 5 min (no progressive drop), restarts ok, default read back, USER SAVES UNCHANGED.
  If the queue timed out (QUEUE TIMEOUT in sess_s6_*.out), rerun `bash port/comb11/chain_s6.sh` (or `HLIST=3600`).
- Default-change rule status: A/B >= 2 per side **met** (bench BXXB + crowd fight 4 + 4: fps +1.0, min +2.3, GS -2.2, GPU
  -1.2 ms/f); worst scene not worse **met** (s5). **Still missing**: the 25 min and 60 min sessions (s6, see above),
  a save / quit / reopen / load check on update_comb11 with the flags (as fair-readiness r46 on the default: GoW 1 repo
  docs/fair-readiness.md), and the full rollback test (install comb11 as default -> play -> restore update_irxfix ->
  read back, saves intact) which needs the coordinator's / user's go because it installs a default. Not installed;
  default stays update_irxfix 61d8e6a8. Flags for a future default: `GOW_VU1_CULLSOA=1 GOW_GS_SETUP_STAGE=1
  GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1` (as env.txt lines or flipped defaults in a new build of gow2-comb11).
**s6, 25 min session (r56_h_Z, 02:49-03:21, 1934 s, perf-comb11 continued 2026-12-28)**: build check 195 shaders, ACCEPT
ok, 53.4 fps, min 5 s 47.6 (after the boot window), 8 reload cycles (6 menu reloads, 2 menu steps dropped and play went
on, 1 death answered); per 5 min 53.2 / 54.0 / 53.7 / 53.1 / 54.2 / 54.6 fps (no progressive drop); heat max soc 44.3 /
pcb 46.4 / battery 31.9 C (cap 48 / 48 / 38: no `[switch-therm] STOP`); default 61d8e6a8 read back, user saves of both
games UNCHANGED, POSTCHECK OK 03:32. **The chain's "session 1500 reported a stop: no further session" was a script
artefact**: its `grep "STOP\|stopping"` matched the run description line (env `... GOW_THERM_STOP_C=48 ...`). Fixed in
chain_s6.sh (499a1e7): that line is skipped, and the game log is read for a real `[switch-therm] STOP`. The 60 min
session was then run as `HLIST=3600 bash port/comb11/chain_s6.sh` (port/comb11/chain_s6b.out).
**s6, 60 min session (r57_h_Z, 06:35-07:40, 3888 s)**: installed test main 39e31506, build check 195 shaders, ACCEPT ok,
54.5 fps, min 5 s 49.6 (after the boot window), 18 reload cycles (17 menu reloads, 0 deaths); per 5 min 54.2 / 55.3 /
52.6 / 53.9 / 52.8 / 55.4 / 54.8 / 55.2 / 54.1 / 55.4 / 55.1 / 55.3 / 53.6 fps (no progressive drop); heat max soc 44.1 /
pcb 45.7 / battery 31.3 C (no thermal stop); default 61d8e6a8 read back, switch/gow2 = log / users / lang, user saves of
both games UNCHANGED, POSTCHECK OK 07:49, CHAIN_DONE. **The 25 min and 60 min sessions of the default-change rule: met.**
**Save / quit / reopen / load x3 on update_comb11 + flags (r58_sv_Z, 07:51-08:16, port/comb11/sess_sv11.sh, claude's
test card): 3 / 3 saves loaded on a fresh boot with the bytes written** (fnv d7da4dce.. / bba20cc5.. / 86fc059c..), 6 / 6
launches 195 shaders + ACCEPT ok, heat <= 42.4 / 44.0 C; default read back, saves UNCHANGED, POSTCHECK (docs/fullcheck.md
r58).
**HANDOFF perf-comb11 (2026-12-28 08:2x).** Default-change rule for update_comb11 + the four flags: A/B **met**, worst
scene **met**, 25 min **met** (r56), 60 min **met** (r57), save / load x3 **met** (r58). **Only the full rollback test is
left, and it needs the user's go** (it installs a default). Not installed; default stays update_irxfix 61d8e6a8.
Exact steps for the rollback test (none done):
1. A default runs with NO env.txt on the SD, so the four flags must be on in the build: commit on gow2-comb11 flipping
   `GOW_VU1_CULLSOA` / `GOW_GS_SETUP_STAGE` / `GOW_GPU_CUT_ATNEVER` / `GOW_GPU_CUT_KEYS` to default 1 on Switch (as
   comb10 did for GOW_CD_NATIVE etc.), build `update_comb11d` with port/comb11/build_sw_locked.sh `MODE=USE` on the same
   merged profile (/root/pgo-data-comb11); PC: port/comb11/pchash_all.sh without env = comb11 with env (identical
   hashes). Console: one bench pair (comb11 + env vs comb11d without env, sess_comb11.sh), images equal, 195 shaders.
2. With the user's go: CURRENT_DEFAULT in docs/status.md -> `update_comb11d main_md5=<md5>` (previous update_irxfix
   61d8e6a8, rollback copy port/switch/out/update_irxfix), then `UPD=update_comb11d bash port/irxdef/inst.sh c11i1`
   (1b + Rhodes 3: ACCEPT, LOADCHK; its restore installs CURRENT_DEFAULT and reads the md5 back). Add the build check:
   `EXPECT_SHADERS=195` and `CONSOLE_HW=port/cpu2ab/console_hw_walk.sh` (console_hw_c10.sh has no build_check).
3. Play on the installed default: r46-style save / load x3 (`UPD=update_comb11d ON_DEFAULT=1 ... "Pb 2 Pb 2 Pb 2"`,
   card claude's play.mcd), save_verify both games, POSTCHECK.
4. Rollback: CURRENT_DEFAULT back to `update_irxfix main_md5=61d8e6a8b52b548b1a7a4ed4e1b94b2c`, `UPD=update_irxfix bash
   port/irxdef/inst.sh c11rb` -> readback 61d8e6a8, port/comb11/verify_default.sh (one launch: 193 shaders), save_verify
   both games UNCHANGED, POSTCHECK OK. Then re-install update_comb11d only if the user keeps it.

### Shuffle column chain in one pass: GOW_GPU_CUT_SHUFFUSE (agent perf-shufuse, 2026-12-28, PC + console) - exact, GPU -0.25 / -0.30 ms/f (below the 0.4 threshold), not a default
**Step 1, map** (GPU census base run port/gpucensus/runs/cen_base3, last pass; no new instrumentation: rows of kind
shuffle in order, GL target / texture names, colour masks, changed pixels). Per frame (111 of the 126 replay frames; the
other 15 have no shuffles) the shuffles are, in GL order:
1. **A <- G in place, full frame** (target 11 = the 512 x 448 frame, own pixel, cm A, 229 376 fragments). A plain draw
   writing G over the whole frame (229 376 frags) follows, then other draws: not fusable with the next shuffles.
2. **The shadow pass's column chain: 24 consecutive shuffle passes, no GL draw between them**: for each of 8 columns of
   64 x 448 px: (a) temp target 586 (64 x 512, fbp 344).A <- frame column.G; (b) frame column.G <- its own A (in
   place, own-target barrier); (c) frame column.A <- temp.A. 8 x 3 x 28 672 = **688 128 fragments, 24 draws, 8 texture
   barriers, 16 target changes** (temp -> frame -> temp ...; each a fragment barrier on deko3d). The temp target is read
   after the chain (a draw samples it): its final content is column 7's (a). Between the steps the GS stream has only
   things the renderer draws nothing for (a CT16-view sprite onto the CT32 frame, skipped as `view`; TEXFLUSH; CLUT loads
   from memory): docs/gs.md "Native shuffle chains" read them as a chain break ("a real draw between the steps"), but no
   draw reaches the GPU there.
3. **A <- Z[15:8], full frame** (229 376 fragments; fog alpha), separate.
Every intermediate of the chain (temp.A of columns 0-6, the frame column between (b) and (c)) is read only by the next
step of the same column; each step reads only its own pixel (b) or the matching pixel of the other target ((a), (c):
temp(x, y) <-> frame(64 k + x, y)). **Exact fused form**: per frame pixel p of column k, with t = frame(p) before the chain
and m = temp(p - 64 k): m' = put(m, conv(t, hs_a)) (only A's bytes); r = put(t, conv(t, hs_b)); r = put(r, conv(m', hs_c));
write r's G / A bytes. conv / put are kShuffleFs's halfword move with its TEXA bit-7 map (and AEM) per step, so the
arithmetic is the same integers. The temp target's final bytes are column 7's (a) pass, drawn first as it is (it reads the
frame before the fused pass changes it; the fused pass reads only temp's bytes that (a) does not write).
Fused: 28 672 (temp) + 229 376 (frame) = 258 048 fragments, 2 draws, 1 barrier, 2 target changes instead of 688 128 /
24 / 8 / 16. **Estimate**: -430 K fragments at the shuffle's 1.7 ns (perf-gpuvs: 1.90 ms for 1.12 M) = ~-0.7 ms/present,
the fused shader a few ALU ops more per fragment, the 14 saved target changes / 7 barriers drain the pipe in a frame full of
fragment work (~0.05-0.1 ms each in the full frame, gpualpha's floor says they are cheap only without fragments):
**~0.6-1.0 ms/f at 460.8 MHz**. The other two shuffles are single passes (nothing to fuse; a cut would need the
consumer draws to read G / Z directly, a draw-pipeline change).
**Step 2, code**: ext branch **gow2-shufuse** (worktree ext/PS2Recomp-gpucut, from gow2-gpualpha 6ab930e) ec20475:
`GOW_GPU_CUT_SHUFFUSE=1` (test flag, default off; gs_hw_backend.cpp). With the flag, a shuffle pass that ends because the
next sprite is another shuffle (or a TEXFLUSH / CLUT load from memory / skipped view sprite with nothing pending) is kept
(sealShuffle) instead of drawn; any other flush (flushShuffle: every draw, upload, clear, CLUT load from a target,
present) draws the kept passes: runs of >= 2 column triplets fused (matchColumnChain checks: one rectangle per pass, no Z
source, (a)'s offset = -(c)'s, (b) / (c) the same column, (b) in place, the same temp rectangle and the same halfwords /
bytes / TEXA per step in every column, columns disjoint), everything else pass by pass as before. Bookkeeping (target
versions, write serials, batch count) as the page path. New program kShufFuseVs / kShufFuseFs (deko3d family `shuffuse`,
tools/switch/dk_shaders.py; built only with the flag; without a deko3d build the chain is drawn pass by pass).
Counters: `[gpu-cut] presents=N shuffuse chains / triplets / raw passes / seals / program`. PC proof branch ext
tmp-shufuse-pc (= tmp-gpualpha-pc + b855073); recipes port/shufuse/ (pcbuild.sh, pcrun.py, pcrun_all.sh, dkgen.sh +
dkmerge.py, build_sw.sh, sess_shufuse.sh letters B / F, chain.sh).
Follow-up commits (ext gow2-shufuse): the column passes are ~56 rectangles each (the game's sprites are mapped one by
one), so the match works on 8x8 block maps (cached by the passes' map-key signatures; the fused pass draws C's own quads);
diagnostics `[gpu-cut] shuffuse emits by <what flushed>` and `GOW_GPU_CUT_SHUFFUSE_LOG=<n>` (replay only); the first PC
run fused nothing: every frame's chain was cut after column 0's (b) by a **TEX0 write without a CLUT load (CLD 0, CBP 0
inside the bloom target at fbp 0)**, which LoadClut flushed conservatively: it now keeps the chain (GSTextureStore reads
nothing for CLD 0 / 6 / 7; a real CLUT load from a target still draws the chain first).
**PC proof** (2026-12-28 04:35-04:44, exe from ext tmp-shufuse-pc a24f8b5, port/shufuse/pcrun_all.sh under the heavy build
lock after a wait for a game on the PC to close: con_spir38 K=3, Switch settings, `GOW_GSW_HASH=1`, census on,
`GOW_GPU_IMGHASH=1`, hidden desktop, audio off; both arms ATNEVER + KEYS + MESHSEL): base vs `GOW_GPU_CUT_SHUFFUSE=1`:
**images identical 126 / 126** (port/gpucut/imgcmp_con.py on the two run.log), hash_bad 0 (74 / 74 every pass, both),
census images equal pass to pass. Every replay frame's chain (24 passes) fused (match = 8 triplets). Per frame (last
pass, analyze.py): shuffle draws 24.1 -> 3.7, shuffle fragments 1.061 M -> 0.663 M (**-0.398 M**), draws 421 -> 400,
FBO changes 38 -> 25, own-target shuffle barriers 9.2 -> 2.8; everything else unchanged.
**Console** (update_shufuse1 = ext gow2-shufuse acd72f4, main md5 6ef7ddd7; update_shufuse2 = 328fa28, + test flag
`GOW_GPU_CUT_SHUFFUSE_FULLMASK=1`: the fused pass writes all four bytes, the others are T's own; PC 126 / 126 identical too;
md5 fad389f5; both 198 deko3d shaders = gow2-gpualpha's 196 kept binaries + the shuffuse pair, build_check ok every run;
handheld 460.8 MHz, con_spir38 replay, cuts ATNEVER + KEYS + MESHSEL + GOW_DK_GPU_FS in every arm; port/shufuse/chain.sh,
chain2.sh, 2026-12-28 04:50-06:25):
- image check (REP_K=3, `GOW_GPU_IMGHASH=1`): F and M vs B **111 / 111 identical** (all [gpu-img] lines; imgcmp_con.py
  84 / 84 over the two warm passes); hash_bad 0.
- timing B F F B (K=15, g03-g06): F - B: **gpu -0.251**, wall +0.014, worker +0.002, GS thread +0.249, GS busy +0.293 ms/f.
- timing B M M B (K=15, g08-g11): M - B: **gpu -0.303**, wall -0.006, worker +0.008, GS thread +0.081, GS busy +0.143 ms/f.
  hash_bad 0 / 1110 every run, draws/frame 418.4 -> 398.1.
- deko3d spans (dksum.py): shuffle 1.926 ms / 1.136 Mfrag per present -> plain shuffles 0.873 / 0.484 + the fused pass
  0.760 / 0.226 (shuffuse family): the fused pass costs 3.4 ns per fragment, twice the plain shuffle's 1.7, so most of the
  shuffle time is not per-fragment work (the span opens with an own-target barrier that drains the frame's earlier
  fragment work; the fused pass keeps one such barrier). Removing 594 K fragments, 20 draws, 7 barriers and 13 target
  changes saved ~0.3 ms, not the estimated 0.6-1.0.
- GS thread: the F arm's +0.29 ms/f GS busy (M +0.14; not credible at 0.4, the GS thread is ~2.6 ms under the wall) is not
  explained (one cached match per frame, 24 small pass copies); a check would need a CPU profile of the GS thread.
Verdict: exact and safe behind the flag (default off), worth ~0.3 ms/f of the 1.2 ms needed for 384 MHz; FULLMASK makes
no credible difference. Not a default by itself. Further shuffle gain would need the remaining full-frame shuffles
(A <- G, A <- Z: 0.46 Mfrag, single passes) folded into their consumer draws, a draw-pipeline change, or fewer own-target
barriers in the frame. Session note: chain.sh's s2 ended without its SESS_DONE line because the agent edited
sess_shufuse.sh while that session ran (bash reads scripts as it goes): all four runs had completed, each restored the
default (read back 61d8e6a8), the exit trap removed the capture and verified both games' saves, POSTCHECK OK. Recipes
never edit a running session script now (sess_shufuse2.sh is a copy).

### comb11d: update_comb11 with its four flags on by default = THE CONSOLE DEFAULT since 2026-12-28 (agent c11d)
**Code**: ext gow2-comb11 **851e067** (= 30081ff + the flip): `GOW_VU1_CULLSOA` and `GOW_GS_SETUP_STAGE` default 1,
`GOW_GPU_CUT_ATNEVER` and `GOW_GPU_CUT_KEYS` default on; `=0` in env.txt turns each off (PC proof below). The edits inside
the PGO unit's files (ps2_vu1_pkt_vtx.inl's g_soa initializer) are same-line edits, so no function of ps2_vu1_core.cpp moves
and the profile's line checksums stay valid; `int vu1CullSoaMode()` is appended at the very end of ps2_vu1_core.cpp, and
gs_frontend.cpp prints once `[comb11d] effective GOW_GS_SETUP_STAGE=<n> GOW_VU1_CULLSOA=<n>` (the two flags have no log
line of their own in mode 1). On-markers of the other two: `[gpu-cut] presents=...` lines (ATNEVER) and `[gpu-cut]
key=00cc21 / 020000 deko3d build used` (KEYS). PC branch ext tmp-comb11d-pc 4eb6f6f (= tmp-comb11-pc + the same commit).
**Build**: `MODE=USE bash port/comb11/build_sw_locked.sh update_comb11d` (same overlay /root/comb11-ov, same profile
/root/pgo-data-comb11, no coverage mismatch, 4 TUs rebuilt: gs_frontend, gs_dk, gs_hw_backend, ps2_vu1_core) ->
**update_comb11d main b6136cfe8e40f0ee8e93358a01a28e66** (main.npdm f5ea5ffb, as comb11 / irxfix), log
port/c11d/build_update_comb11d.log.
**PC replay** (port/c11d/pcbuild.sh + pchash_all.sh, exe port/c11d/bin e45bd48d, con_spir38 K=3, Switch settings
`GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1` + `GOW_GSW_HASH=1 GOW_GPU_IMGHASH=1`, port/c11d/pc_result.txt):
no flag env vs comb11 with the four flags (port/comb11/runs/comb11_rep_on): **126 / 126 identical, hash_bad 0** (74 / 74
every pass), `[comb11d] effective ... =1 ... =1`, ATNEVER counters on; all four `=0` vs comb11 off: 126 / 126 identical,
effective 0 / 0, no ATNEVER lines.
**Console bench** (port/c11d/sess_c11d.sh `XDDXN`, 08:54-09:20, handheld on the charger, profile Claude; X = update_comb11 +
flags in env.txt, D = update_comb11d, no flag in env.txt; K=15, port/c11d/absum_s3.txt), ms/f:

| run | wall | worker | GS thread | GS busy | GPU |
|---|---|---|---|---|---|
| g01 X | 15.320 | 14.889 | 13.804 | 12.628 | 13.550 |
| g02 D | 15.279 | 14.865 | 13.918 | 12.716 | 13.547 |
| g03 D | 15.308 | 14.886 | 13.763 | 12.576 | 13.557 |
| g04 X | 15.293 | 14.861 | 13.863 | 12.662 | 13.499 |

D - X: wall -0.01, worker 0.00, GS 0.00, GPU +0.03: **equal** (same as comb11 X in s3: 15.32 / 14.89 / 13.88 / 13.55).
hash_bad 0 / 1110, draws_pf 421.2 every run, 195 deko3d shaders every run, heat <= 36.8 / 39.2 / 29.9 C. D's logs show all
four on-markers. **Phase N** (g05: NO env.txt on the SD at launch, checked by a listing; card = a copy of hw_test.mcd as
claude's own per-account `users/<claude>/play.mcd`, removed after): log has no `[switch] env` line, `[switch] saves:
.../users/<claude>/play.mcd (existing card)`, 195 shaders, title menu recognised, `[comb11d] effective ...=1 ...=1`,
`[gpu-cut] presents` lines, `key=00cc21 deko3d build used`, mc2 native store + direct hardware on. Default 61d8e6a8 read
back, saves unchanged, POSTCHECK OK.
**Install + full rollback test** (port/c11d/chain_inst.sh, 09:32-10:17; every step: exefs main + main.npdm read from the SD
to port/c11d/exefs_bak/<stamp> first and its md5 checked, one phase-N launch (no env.txt, title menu, Claude), the restore
installs CURRENT_DEFAULT and reads it back, save_verify both games (all profiles), POSTCHECK):
- i1: CURRENT_DEFAULT -> update_comb11d (committed first); installed before: 61d8e6a8; launch 195 shaders, markers on;
  **read back b6136cfe**; saves unchanged; POSTCHECK OK 09:46.
- i2 (rollback): CURRENT_DEFAULT -> update_irxfix; installed before: b6136cfe; launch 193 shaders; **read back 61d8e6a8**;
  saves unchanged; POSTCHECK OK 10:01.
- i3 (reinstall): CURRENT_DEFAULT -> update_comb11d; installed before: 61d8e6a8; launch 195; **read back b6136cfe**; saves
  unchanged; POSTCHECK OK 10:17.
**Session on the installed default** (i4, r59_h_D, 10:18-10:50, port/c11d/sess_walk_d.sh h D, HSECS 1500: New Game arena
fight kept going by checkpoint restarts, power meter + thermal stop 48, no flag env): 1938 s, build check 195, ACCEPT ok,
**54.4 fps, min 5 s 48.0** (r56 on comb11 + flags: 53.4 / 47.6), 8 loads (9 -> 11), heat max soc 45.0 / pcb 46.6 /
battery 32.7 C (no thermal stop), audio 351 stats lines missing_audible 0 / dropped 0, IRX 0 / failsoft 0 (352 lines),
one `[gs-hw] shader error: no deko3d build` (uber fallback of variant 000c61 at a game-state 11 -> 14 change: also in
comb11's r56 and earlier runs, not new); default b6136cfe read back, saves unchanged, POSTCHECK OK 10:59.
**Save / quit / reopen / load x3 on the installed default** (i5, r60_sv_Z, 11:00-11:2x, port/c11d/sess_sv_d.sh = sess_sv11.sh on
update_comb11d without flag env, claude's test card hw_test.mcd + its store; check port/comb11/svcheck.py): all 6 launches
195 shaders + ACCEPT ok; 3 / 3 saves loaded on a fresh boot with the bytes written (fnv 48c8d61f.. / 6aefce12.. /
5812bed9..), heat <= 42.4 / 44.1 C; test card and store removed, default b6136cfe read back, saves unchanged, POSTCHECK.
**Numbers behind the change** (comb11 + flags = comb11d, perf-comb11, above): crowd fight 4 + 4 **55.0 -> 56.0 fps, min 5 s
50.3 -> 52.7**; r56 25 min 53.4 / 47.6; r57 60 min 54.5 / 49.6 (heat <= 44.1 / 45.7 / 31.3 C); r58 save / load x3 ok;
worst scene not worse; c11d's r59 25 min 54.4 / 48.0.
**md5s**: new default update_comb11d main **b6136cfe8e40f0ee8e93358a01a28e66**; old default / fallback update_irxfix main
**61d8e6a8b52b548b1a7a4ed4e1b94b2c** (both main.npdm f5ea5ffbe7ab9945d71c766be288024d); packages in port/switch/out and in
`D:\Claude Archive\GoW-Archive\gow2\port\switch\out\` (docs/storage.md "c11d").
**Not tested**: docked / TV output (every run here and in perf-comb11 handheld on the charger); GoW 1 untouched (its exefs /
env.txt only read back by the POSTCHECK); no full-game walk or fullcheck suite on comb11d (the fullcheck ran on comb10 /
irxfix); other profiles only read back (save_verify), never launched.
**Rollback** (tested as i2): put the irxfix line back (`port/c11d/line_irxfix.txt`) as CURRENT_DEFAULT, commit, then
`EXPECT_INSTALLED=b6136cfe8e40f0ee8e93358a01a28e66 NPK=update_irxfix NSH=193 bash port/c11d/sess_c11d.sh N` + POSTCHECK.
Session scripts restore CURRENT_DEFAULT by themselves (port/hw/cur_default.sh, console_hw*.sh restore, GoW 1
port/g1long/post_check.sh), so nothing else hard-codes the md5.

### comb12: update_comb11d + GOW_GPU_CUT_MESHSEL on by default (agent comb12, 2026-12-28) - test package, NOT installed
**Why**: comb11d gives 47.0 fps in the crowd fight with the GPU at 384 MHz (GPU-bound); about 1.2 ms/f of GPU is missing
for 50 / 60 fps there. MESHSEL (perf-gpualpha, above) is exact and worth -0.84 ms/f GPU on the bench. Already excluded:
SLOTUBO (+1.43 GPU), TILEBAR, lever 1b; SHUFFUSE below the 0.4 threshold.
**Code**: ext branch **gow2-comb12** (worktree ext/PS2Recomp-comb12) = gow2-comb11 851e067 + merge of gow2-gpualpha
(fa93833 / ffee165 / 6ab930e, no conflict: 4c6d34f) + **ccd69e8**: `GOW_GPU_CUT_MESHSEL` default on (=0 off) in
gs_hw_backend.cpp (cutMeshSelOn) and gs_dk.cpp (key 206825 hold-back). With comb11d's four defaults: **five flags on**
(GOW_VU1_CULLSOA, GOW_GS_SETUP_STAGE, GOW_GPU_CUT_ATNEVER, GOW_GPU_CUT_KEYS, GOW_GPU_CUT_MESHSEL), env `=0` turns each
off. deko3d table = gow2-gpualpha's (gow2-gpucut's 195 + the 206825 fragment stage) = **196 shaders**; dk_shaders.py
fix 27dae4a is in main. On-marker of MESHSEL: `[gpu-cut] key=206825 deko3d build used` (absent with =0). The `meshsel
always / zbonly / ...` fields of the `[gpu-cut] presents=` line read 0 everywhere (also in gpualpha's S runs): those
lines come every 600 presents, which falls before the replay frames, so they are no on / off sign.
PC branch ext tmp-comb12-pc a71b70b (= tmp-comb11d-pc + fa93833 / ffee165 cherry-picked + the flip).
**Build**: `bash port/comb12/build_sw_locked.sh update_comb12` (overlay /root/comb12-ov on comb11d's upper
/root/comb11-ov, **PGO profile /root/pgo-data-comb11 reused**: no PGO TU changed, only gs_dk_shaders_gen / gs_dk /
gs_hw_backend recompiled, no coverage mismatch, no re-profile) -> **update_comb12 main a1b7785a4175ed3639305cb5bca8ebef**,
main.npdm f5ea5ffb (port/switch/out/update_comb12, ELF /root/elf_update_comb12.elf; port/comb12/update_comb12.md5).
**PC replay** (port/comb12/pcbuild.sh + pchash_all.sh, exe port/comb12/bin, con_spir38 K=3, Switch settings
`GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1` + `GOW_GSW_HASH=1 GOW_GPU_IMGHASH=1`,
port/comb12/pc_result.txt): no flag env (MESHSEL on) vs comb11d no env (c11d_rep_d0): **126 / 126 identical**;
MESHSEL=0 vs c11d_rep_d0: 126 / 126; all five `=0` vs comb11d's four `=0` (c11d_rep_d00): **126 / 126**; hash_bad 0 in
every pass of every arm. Census arms (GOW_GPU_CENSUS=1): default vs MESHSEL=0 images 126 / 126 identical, draws/f 400.6
vs 403.3, fragments/f -8.7 % (frame 125: draws 452 vs 455, as gpualpha's alp_sel / alp_base): the cut is active on PC.
**Console s1, image check** (port/comb12/sess_comb12.sh `BT`, REP_K=3, GOW_GPU_IMGHASH=1; B = update_comb12 +
`GOW_GPU_CUT_MESHSEL=0` in env.txt, T = update_comb12 without flag env, one package; 12:02-12:22): **111 / 111 [gpu-img]
lines identical** (imgcmp_con.py 84 / 84 over the warm passes, port/comb12/imgcmp_s1.txt), hash_bad 0, 196 shaders both
runs, 206825 deko3d build used in T only. Default b6136cfe read back after each run, capture and env.txt removed, user
saves of both games unchanged, POSTCHECK OK 12:22.
**Console s2, bench** (`BTTB`, K=15, 12:24-12:56, handheld on the charger, 460.8 MHz, profile claude; build check 196
every run; heat <= 37.5 / 39.8 / 30.5 C; port/comb12/absum_s2.txt), ms/f:

| run | wall | worker | GS thread | GS wait | GS busy | GPU | draws_pf |
|---|---|---|---|---|---|---|---|
| g03 B (MESHSEL=0) | 15.183 | 14.752 | 13.878 | 1.207 | 12.671 | 13.570 | 421.2 |
| g04 T (default) | 15.158 | 14.756 | 13.681 | 1.007 | 12.675 | 12.756 | 418.4 |
| g05 T (default) | 15.141 | 14.748 | 13.713 | 1.021 | 12.692 | 12.728 | 418.4 |
| g06 B (MESHSEL=0) | 15.161 | 14.742 | 13.844 | 1.201 | 12.643 | 13.557 | 421.2 |
| T - B | -0.02 | +0.01 | -0.16 | -0.19 | +0.03 | **-0.82** | -2.8 |

B equals comb11d's own bench (c11d D: GPU 13.55), so B is comb11d's behaviour; **GPU -0.82 ms/f at 460.8** (threshold
0.4), hash_bad 0 / 1110 every run; wall unchanged (the bench worker, 14.75, is the limiter). Default b6136cfe read back
after every run; switch/gow2 = log.txt / users / lang after the session; POSTCHECK OK 12:55; user saves of both games
unchanged (save_verify re-run standalone 12:56-13:01, see the note). **Note**: s2's session summary file
(port/comb12/sess_s2.out) is empty: a monitor of this agent removed and recreated it after the session had opened it, so
the session wrote into the removed file (its checks still ran: every per-run log port/comb12/runs/g0N_*.log has the
build check, the md5 read back and the heat line). Lesson: never `rm` a file a running session writes to.
**Console s3, crowd fight** (`bxxbdccd`, RGAP 120 s, 13:02-14:29; Rhodes card copy in claude's folder, `GOW_WARP=SPIR38`,
block held 230 s, window (arrival + 30, + 180] s, port/bench1/spread.py, port/comb12/fight_s3.txt; one package
update_comb12, b / d = `GOW_GPU_CUT_MESHSEL=0` (= comb11d), x / c = default; d / c with env.txt `GOW_GPU_MHZ=384` (the
runtime's test-launch clock line, log: gpu 307.2 -> 384 MHz; sys-clk config untouched); build check 196 on all 8 runs,
default b6136cfe read back after every run; heat <= 44.2 / 45.3 / 32.1 C), means of 2 launches, ms/f:

| arm | launches | fps | min 5 s | GameThread | worker | GS thread (wait) | GPU | runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|
| b (MESHSEL=0, 460.8) | g07 g10 | 52.45 | 48.0 | 12.45 | 16.88 | 15.55 (1.84) | 15.61 | 2104 | 518 |
| x (default, 460.8) | g08 g09 | 55.30 | 51.4 | 12.04 | 15.85 | 13.84 (0.82) | 14.67 | 1923 | 492 |
| d (MESHSEL=0, GPU 384) | g11 g14 | 49.38 | 44.5 | 12.10 | 15.38 | 20.01 (6.58) | 18.77 | 2056 | 526 |
| c (default, GPU 384) | g12 g13 | **50.69** | 45.5 | 12.23 | 15.58 | 18.61 (5.29) | **17.95** | 2027 | 514 |

x - b: fps +2.85, min +3.4, GPU -0.94, but b's launches had the heavier stretches of the fight (2104 vs 1923 VU runs/f,
the scene's own noise; g07 / g10 are 2105 / 2103): the 460.8 gain is overstated. c - d at 384 (similar load, 2027 vs
2056 runs/f): **fps +1.3, min +1.0, GPU -0.82, GS wait -1.3 ms/f**. At 384 the frame is still GPU-bound (GS thread waits
5.3 ms/f on the GPU; GPU 17.95 ms/f): **~50.7 fps at 384 with comb12** vs 49.4 for comb11d's behaviour in the same
session (comb11's single 384 launch g17 in perf-comb11 s4 gave 47.0: a heavier stretch). For 60 fps at 384 the GPU
still needs ~1.3 ms/f off (17.95 -> 16.7), for a 50 fps floor the min 5 s (45.5) needs ~2 ms/f in the heavy stretches.
s3 end: capture and env.txt removed (switch/gow2 = log.txt / users / lang, claude's folder = user.txt only), user saves of
both games unchanged, POSTCHECK OK 14:33 (GoW II main b6136cfe = CURRENT_DEFAULT, GoW 1 exefs / env.txt verified).
**Verdict / handoff (comb12, 2026-12-28 14:3x)**: update_comb12 is exact (PC 126 / 126 vs comb11d with and without the
flags, console 111 / 111 MESHSEL=0 vs default) and takes **0.82 ms/f off the GPU** on the bench at 460.8 MHz (0.82 also
in the crowd fight at 384), wall unchanged where the CPU limits. At GPU 384 the crowd fight goes 49.4 -> 50.7 fps (min 5 s
44.5 -> 45.5), still GPU-bound. **Not installed** (default stays update_comb11d b6136cfe); the default steps (install +
rollback test, 25 / 60 min session, save / load x3, as c11d's chain_inst.sh / sess_walk_d.sh / sess_sv_d.sh with
`EXPECT_SHADERS=196`) are the coordinator's decision. Not tested: docked / TV, worst scene (st_RHOD50 cutscene), long
sessions, save / load, a no-env.txt launch of update_comb12 (phase N), GPU 384 bench (only the crowd fight at 384).
Kept: /root/comb12-ov (1.2 GB, upper over /root/comb11-ov: keep comb11-ov while comb12-ov exists),
/root/elf_update_comb12.elf, port/switch/out/update_comb12, port/comb12/bin (PC exe), ext tmp-comb12-pc (PC proof only);
cleanup `rm -rf /root/comb12-ov /root/elf_update_comb12.elf; rmdir /root/src-comb12 /root/comb12-switch-build`.
/root/gpualpha-ov + /root/elf_update_gpualpha1.elf are now carried by comb12 (perf-gpualpha's note: delete them once the
combined package carries the cut; left to the coordinator, nothing deleted here).

### comb12 install: update_comb12 = THE CONSOLE DEFAULT since 2026-12-28 evening (agent comb12-inst)
Same procedure as comb11d (above), recipes in port/comb12: `chain_inst.sh` (steps n1 w1 i1-i5), `sess_comb12.sh` (new
letters N = phase N of console_hw_c11d.sh, r / s = worst scene), `sess_walk_d.sh` / `sess_sv_d.sh` (c11d's with
update_comb12 / EXPECT_SHADERS 196), `line_comb12.txt` / `line_comb11d.txt` (the two CURRENT_DEFAULT lines). Every
phase-N / worst-scene session backed the SD exefs (main + main.npdm) up to port/comb12/exefs_bak/<stamp> and checked its md5
before writing; every session ended with the default restored + read back, env.txt / capture / test cards gone
(switch/gow2 = log.txt / users / lang, claude's folder = user.txt), save_verify of both games (all profiles: unchanged) and
POSTCHECK OK. Handheld on the charger, profile Claude, console unused at every start (title check).
- **n1** (14:39-14:55, port/comb12/sess_n1.txt): update_comb12 as a test package with NO env.txt (checked by a listing), title
  menu: 196 shaders, `[comb11d] effective GOW_GS_SETUP_STAGE=1 GOW_VU1_CULLSOA=1` (CULLSOA + SETUP_STAGE), 8 `[gpu-cut]
  presents` lines (ATNEVER), `key=00cc21 deko3d build used` (KEYS). **The MESHSEL marker `key=206825` cannot show at the
  title menu**: no GPU mesh batch there takes a state-only alpha plan (`meshsel ... select=0 kept=0` over 4800 presents; as
  KEYS' second key 020000, which comb11d's phase N did not show either). It shows in every in-game run without flag env:
  the three w1 `s` runs and the i4 session (env.txt with only GOW_DK_GPU_TIME / GOW_PWR_LOG / GOW_THERM_STOP_C: the flag
  reads "unset = on", the same with or without an env.txt), never in the `r` (=0) runs. Default b6136cfe read back.
- **w1, worst scene** (14:56-15:53, `rssrrs`, RGAP 120; st_RHOD50 card copy, Load + 150 s: gameplay then the in-engine
  cutscene; r = `GOW_GPU_CUT_MESHSEL=0` = comb11d's behaviour, s = default; port/comb12/worst_w1.txt), fps per minute,
  mean / worst 5-s window:

| run | min 2 | min 3 (cutscene) | audio missing max / dropped | heat soc / pcb / bat C |
|---|---|---|---|---|
| g16 r | 48.0 / 30.8 | 35.1 / 29.2 | 35072 / 0 | 41.3 / 42.9 / 31.1 |
| g19 r | 48.0 / 30.8 | 35.4 / 30.2 | 30720 / 0 | 42.2 / 44.6 / 31.9 |
| g20 r | 48.5 / 31.2 | 35.0 / 30.2 | 30720 / 0 | 42.3 / 44.2 / 32.0 |
| g17 s | 47.9 / 30.4 | 35.3 / 30.4 | 33792 / 0 | 42.2 / 44.4 / 31.4 |
| g18 s | 48.2 / 31.0 | 35.6 / 30.6 | 34816 / 0 | 42.2 / 43.9 / 31.6 |
| g21 s | 48.4 / 30.8 | 35.6 / 28.6 | 30976 / 0 | 42.2 / 44.2 / 31.9 |

  Means r / s: minute 2 48.17 / 48.17, cutscene minute 35.17 / 35.50; 989 ERROR none, IRX err 0, native error paths 0 in all
  six; 196 shaders every run. **Not worse** (the one 28.6 window of g21 is inside the scene's spread: comb11's s4 had 27.0,
  r here 29.2). Default b6136cfe read back after every run, POSTCHECK OK 16:01.
- **Install + full rollback test** (chain_inst.sh i1-i3, 16:02-16:55; each step: CURRENT_DEFAULT line committed first, SD
  exefs backed up + md5 checked, one phase-N launch, restore + read back, save_verify, POSTCHECK):

| step | CURRENT_DEFAULT | installed before (backup) | launch shaders | read back | POSTCHECK |
|---|---|---|---|---|---|
| i1 install | update_comb12 | b6136cfe (exefs_bak/20261228_160329) | 196 | **a1b7785a** | OK 16:19 |
| i2 rollback | update_comb11d | a1b7785a (exefs_bak/20261228_162020) | 195 | **b6136cfe** | OK 16:37 |
| i3 reinstall | update_comb12 | b6136cfe (exefs_bak/20261228_163755) | 196 | **a1b7785a** | OK 16:55 |

  main.npdm f5ea5ffb in every backup; user saves of both games unchanged after each step.
- **i4, 25 min on the installed default** (r61_h_D, 16:56-17:27, sess_walk_d.sh h D, HSECS 1500: New Game arena fight kept
  going by checkpoint restarts, power meter + thermal stop 48, no flag env): run 1864 s, 196 shaders, ACCEPT ok, clocks
  1785 / 1600 / 460.8, **52.9 fps, min 5 s 48.8** (comb11d's r59: 54.4 / 48.0), GameThread 12.32, worker 15.79, GS thread
  15.85 (wait 2.15), GPU 14.38 ms/f, **2059 VU runs/f, 488 draws/f** (r59: 1869 / 471: a heavier stretch of the fight; the
  worker, which MESHSEL does not touch, is +0.87 ms/f with it), 8 loads, heat soc 45.8 / pcb 47.4 / battery 33.2 C max (no
  thermal stop), audio 329 stats windows missing max 30720 / dropped 0, 989 ERROR none, IRX 0 / native error paths 0,
  `key=206825 deko3d build used`, one `[gs-hw] shader error: no deko3d build` (the uber fallback also in comb11d's r59 and
  comb11's r56, not new). Default a1b7785a read back, saves unchanged, POSTCHECK OK 17:37.
- **i5, save / quit / reopen / load x3 on the installed default** (r62_sv_Z, 17:38-18:0x, sess_sv_d.sh: claude's test card
  hw_test.mcd + its store, no flag env, check port/comb11/svcheck.py): all 6 launches 196 shaders + ACCEPT ok, LOADCHK ok x3;
  3 / 3 saves loaded on a fresh boot with the bytes written (fnv de09adb3.. / e0ca012b.. / efcdfa9e..), heat <= 43.1 / 45.4
  C; test card and store removed (switch/gow2/users = the two user.txt), default a1b7785a read back, saves unchanged,
  POSTCHECK OK 18:13.
**md5s**: new default update_comb12 main **a1b7785a4175ed3639305cb5bca8ebef**; fallback update_comb11d main
**b6136cfe8e40f0ee8e93358a01a28e66**; older fallback update_irxfix 61d8e6a8b52b548b1a7a4ed4e1b94b2c (all main.npdm
f5ea5ffbe7ab9945d71c766be288024d); the three packages in port/switch/out and in
`D:\Claude Archive\GoW-Archive\gow2\port\switch\out\` (update_comb12 copied 2026-12-28, md5 checked).
**Rollback** (tested as i2): put `port/comb12/line_comb11d.txt` back as CURRENT_DEFAULT, commit, then
`EXPECT_INSTALLED=a1b7785a4175ed3639305cb5bca8ebef NPK=update_comb11d NSH_N=195 N_INSTALL=1 bash port/comb12/sess_comb12.sh N`
+ POSTCHECK (port/comb11/pcheck.sh). Session scripts restore CURRENT_DEFAULT by themselves (port/hw/cur_default.sh).
**Not tested**: docked / TV output (every run handheld on the charger); the MESHSEL marker in a no-env.txt launch (title
menu only: see n1; in game it shows without any flag env); i4 / i5 do not back the exefs up themselves (installed md5
a1b7785a read back by i3's restore and the POSTCHECK before them; the content = port/switch/out/update_comb12); no 60 min
session, no full-game walk or fullcheck suite on comb12; GPU 384 bench; other profiles only read back (save_verify), never
launched; GoW 1 untouched (exefs / env.txt only read back by the POSTCHECK).
**Cleanup after the pass** (docs/storage.md "comb12-inst"): deleted `/root/elf_update_gpualpha1.elf`,
`/root/elf_update_gpucut1.elf`, `/root/elf_update_gswwk1.elf` (2.43 GB). Kept: `/root/gpualpha-ov` + `/root/gpucut-ov`
(lower layers of /root/shufuse-ov, an open flag-off line), `/root/gswwk-ov` (a lower layer of comb11-ov / comb12-ov, the
default's own stack), comb12-ov, comb11-ov + cullsoa-ov, the comb11d / irxfix packages.

### GPU census of comb12 and the run-edge cut: GOW_GPU_CUT_RUNEDGE (agent perf-gpunext, 2026-12-28, PC only) - test package, NOT installed
**Why**: comb12 gives 50.7 fps at GPU 384 MHz in the crowd fight, still GPU-bound; 60 fps there needs ~1.3 ms/f more off the
GPU (~2 ms/f in the heavy stretches). Excluded before: SLOTUBO, TILEBAR, lever 1b; done: ATNEVER, KEYS, MESHSEL, CULLSOA,
GS_SETUP_STAGE.
**Census** (port/gpunext/census_run.sh: port/gpucensus/census.py with exe port/comb12/bin, con_spir38 K=3, Switch settings
incl. `PS2X_GS_HW_SCALE=1`, hidden desktop, audio off; run port/gpucensus/runs/cen_c12base, summary
port/gpunext/census_c12base.txt; warm passes image-identical, hash_bad 0). Per frame (last pass): **421 draws, 6.37 M
fragments, 177.5 texture barriers (own-pixel 74.9, texSelf 93.4, shuffle 9.2), 38 FBO changes, 68 memory barriers**.
Ranked by the GPU time they hold (per-stage ms from perf-gpuvs' deko3d spans at 460.8, before MESHSEL):
| # | pool | per frame | GPU (est.) | exact lever left |
|---|---|---|---|---|
| 1 | alpha-tested mesh batches, pass + fail draw (mesh draws) | 193.5 draws, 2.67 M frags; 68 draws / 0.50 M frags shade with no sample passing | ~5.2 ms/present (6.0 before MESHSEL) | none: with Z writes the result depends on the fragment order (gpualpha) |
| 2 | **barrier-run strip passes** (plain+run: DATE / shader blend / Z alias / texSelf strips, 16 x 32 px sprites per batch) | **166.5 draws, 1.29 M frags, ~168 barriers** | a07bba2b-class 10.9 ns/frag (3-4x plain): the runs serialise | **RUNEDGE (below): -96 barriers, -97 draws** |
| 3 | shuffles | 24.1 draws, 1.06 M frags | 1.9 ms/present | SHUFFUSE -0.3 (measured); the A <- G / A <- Z full-frame folds (a): ~0.1-0.3 each, draw-pipeline work |
| 4 | plain draws | 33.5 draws, 1.11 M frags | ~1.7 (38cf861d) | - |
| 5 | fixed floor (NOFILL=2) | 3.6 ms/f: mesh vertex ~1.0 (overlapped), barriers 0.12, present 0.3 | the rest ~1.3-2.2 over ~420 draws | (b) per-draw state: drawn state is already filtered (gs_dk.cpp flushFixedState / bindProgramResources / flushVertices bind only changes); RUNEDGE cuts 23 % of the draws as a side effect |
The surprise in the census: in every strip batch (16 sprites of 32 px, one batch) each sprite is its own GL draw behind its own
barrier (`port/gpunext/runs.py`: same-state groups 20000 / 8000 / 300000 / 24c61 / 24c21 own-pixel, 200c03 / 4c61 texSelf).
drawRuns' exact rule (gpu-sh8) puts a barrier where two triangles' sample-centre boxes meet; at 1x the sprites sit at
x = 32 k + 0.5, so the sample column 32 k lies exactly on the shared edge and both boxes hold it.
**Tried first, kept as a record**: ext **gow2-barchain** (d531509 + ab72bcb, PC tmp-barchain-pc, `GOW_GPU_CUT_BARCHAIN=1`):
drop a batch's *start* barrier when the only GPU work since the last barrier is earlier own-pixel batches into the same target
with disjoint boxes. PC: exact, but **0 barriers skipped** (`GOW_GPU_CUT_BARCHAIN_LOG`: the strip passes are one batch each;
the barriers are inside drawRuns, and consecutive strip batches cover the same pixels). Not carried on.
**The cut**: ext branch **gow2-runedge** (worktree ext/PS2Recomp-barchain, from gow2-comb12 ccd69e8): **93df514**
`GOW_GPU_CUT_RUNEDGE=1` (test flag, default off; gs_hw_backend.cpp drawRuns, exact mode only = own-pixel reads, not texSelf):
a triangle never covers a sample centre on its largest x (that x lies on a right edge or a rightmost vertex, and the
rasterizer's top-left rule leaves such samples out: every non-horizontal edge through the rightmost point is a right edge);
when that x is on the rasterizer's 1/256 sub-pixel grid (no snapping can move it), the box's last column is x - 1. y and the
left side keep the conservative closed box. Then side-by-side sprites have disjoint boxes and share one run. Counter line
`[gpu-cut] presents=N runedge edges=... run barriers=...` (every 600 presents, every 42nd during a replay).
Then **8af6c90 = merge of gow2-shufuse 328fa28** (`GOW_GPU_CUT_SHUFFUSE` / `_FULLMASK`, default off, deko3d table 198 =
gpualpha's 196 + the shuffuse pair): one package carries both test flags for the console A/B.
**PC proof** (port/gpunext/pcbuild.sh + pchash_all.sh, heavy lock, below-normal priority, hidden desktop, audio off;
con_spir38 K=3, `GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_GSW_HASH=1 GOW_GPU_IMGHASH=1`;
port/gpunext/pc_result.txt): exe of tmp-runedge-pc e638267: off vs RUNEDGE=1 **126 / 126 identical** at the PC's default
scale and **126 / 126 at `PS2X_GS_HW_SCALE=1`** (the Switch's 1x); both equal comb12's own no-env run (comb12_rep_d0) 126 / 126;
hash_bad 0 in every pass of every arm. Package-branch exe (tmp-runshuf-pc 35cfa36: the same PC-only delta as comb12's, line for
line): no flag vs RUNEDGE=1 + SHUFFUSE=1 126 / 126 at 1x and at the default scale, no flag = the runedge exe's no flag 126 / 126,
hash_bad 0. (One cold-pass frame of an earlier flag-off run differed from comb12_rep_d0 with identical code: cold frames are not
deterministic run to run, as the census noted before; every comparison above is 126 / 126.)
**Census with the cut** (port/gpunext/census_re_on.txt, census_rs_on.txt; `imgcmp.py` vs cen_c12base 3 x 42 / 42 identical
for both): RUNEDGE: draws 421 -> **324**, own-pixel barriers 74.9 -> **5.5**, texSelf-class 93.4 -> 66.6 (the own-pixel
Z-alias batches that also read another target), total barriers 177.5 -> **81.3 (-96.2)**, fragments unchanged.
RUNEDGE + SHUFFUSE: draws **304**, fragments 5.97 M (-0.40 M), FBO changes 25, barriers **74.9**.
**Expected GPU** (to be measured on the console): a barrier in a full frame costs ~2-6.7 us at 460.8 (sh8's 2.2-2.9 ms/f for
340-410 barriers is the top; these follow small 14 K-fragment strip draws), so RUNEDGE **~0.2-0.65 ms/f at 460.8,
~0.25-0.8 at 384**; with SHUFFUSE (-0.25 / -0.30 measured at 460.8) **~0.5-1.1 ms/f at 384**. Probably not the whole 1.3 ms
for 60 fps alone. The remaining strip barriers are texSelf (200c03 T8H strips 28.7, 4c61 bloom strips 28.6 per frame): the
next exact extension is a texel read box for point-sampled FST strips (uv is clamped to the sprite's own range before the
floor in the draw fragment shader), not built. SHUFFUSE should be combined (independent and exact together; the package carries both).
**Switch build** port/gpunext/build_sw.sh (+ _locked; overlay /root/runedge-ov over comb12's upper /root/comb12-ov, PGO
profile /root/pgo-data-comb11 reused: no PGO TU touched; gs_hw_backend + gs_dk_shaders_gen + link) -> see the package line below.
**Package**: **update_runedge1** (port/switch/out/update_runedge1, main **b43a094b3b6601b23ac2e5a4e16addee**, main.npdm
f5ea5ffb as comb12; ELF /root/elf_update_runedge1.elf; log port/gpunext/build_update_runedge1.log: only gs_dk_shaders_gen /
gs_hw_backend rebuilt + link, no coverage warning) = comb12's five default flags + RUNEDGE / SHUFFUSE / SHUFFUSE_FULLMASK test
flags (all three off by default), **198 deko3d shaders** (comb12: 196). Test only, never a default; **not run on the console**
(the console was another agent's).
**Console A/B to schedule** (one package, env.txt letters; session recipe = a copy of port/comb12/sess_comb12.sh with
`U=update_runedge1 NSH=198` and these letters; never edit a session script while it runs): B = no flag env (comb12's behaviour), R = `GOW_GPU_CUT_RUNEDGE=1`, S = R +
`GOW_GPU_CUT_SHUFFUSE=1`. (1) image check REP_K=3 `GOW_GPU_IMGHASH=1`: R and S vs B 111 / 111 (port/gpucut/imgcmp_con.py);
(2) bench K=15 `BRRB` + `BSSB` at 460.8 (GPU ms/f, threshold 0.4); (3) crowd fight at `GOW_GPU_MHZ=384` b / r / s pairs (fps, min
5 s, GPU). Marker: the `[gpu-cut] ... runedge edges=` line (absent without the flag).
Kept: /root/runedge-ov (1.2 GB, upper over /root/comb12-ov: keep comb12-ov while it exists), /root/elf_update_runedge1.elf,
port/gpunext/bin (PC exe of tmp-runshuf-pc), census runs port/gpucensus/runs/cen_c12base / cen_re_on / cen_rs_on (CSV, local).
Cleanup when done: `rm -rf /root/runedge-ov /root/elf_update_runedge1.elf; rmdir /root/src-runedge /root/runedge-switch-build`.
ext branches: gow2-runedge 8af6c90 (package), gow2-barchain ab72bcb (tried, not used), PC proof only: tmp-runedge-pc e638267,
tmp-runshuf-pc 35cfa36, tmp-barchain-pc.

### texSelf own-texel cut: GOW_GPU_CUT_TEXSELF (agent perf-texself, 2026-12-28, PC only) - test package, NOT installed
**Why**: after RUNEDGE the census's strip barriers left were texSelf: 200c03 (T8H strips, 28.7 per frame) and 4c61 (bloom
strips, 28.6). drawRuns' texSelf rule barriers wherever two triangles' vertex boxes touch, so every 32 px strip and each
half of it got its own barrier.
**What the two batches read** (`GOW_GS_HW_TEXSELFLOG` on the con_spir38 replay at 1x, port/texself/runs/texself_rep_diag2):
- 200c03 = selfKind 2 (the CT32 frame at FBP 8 read back as PSMT8H at TBP 0x100, TBW 8 = FBW, point sampled): 16 sprites
  of 32 x 448, u = x and v = y (FST). Every fragment reads exactly the texel it writes.
- 4c61 = selfKind 1 (the 256 x 256 CT24 bloom target read as itself, **bilinear**), ping-pong 32 px strips at u = x - 0.5 /
  u = x + 0.5: strip k's taps reach column 32 k - 1 (written by strip k - 1 just before: a real read-after-write) or
  32 k + 32 (written by strip k + 1 just after: write-after-read), and its two halves read each other's pixels. Every
  barrier there is needed: **no exact cut** for 4c61 (a reorder would change what the GS reads).
**The cut**: ext branch **gow2-texself** (worktree ext/PS2Recomp-barchain, from gow2-runedge 8af6c90): **7bacdbd**
`GOW_GPU_CUT_TEXSELF=1` (test flag, default off; gs_hw_backend.cpp texSelfOwnTexel + drawRuns): a texSelf barrier-run
batch whose every fragment provably reads only the texel it writes is an own-pixel batch (as DATE / shader blend: the
ARB_texture_barrier exception "one read and one write of a texel, by the same fragment") and takes drawRuns' exact rule
(barrier only where two triangles may share a sample; with RUNEDGE the side-by-side strips and the two halves of a strip
share one run). Barriers stay texture barriers, the batch's start barrier stays. The proof (comment at texSelfOwnTexel),
per triangle, else the batch keeps the old texSelf rule:
- scale 1 (host pixel = GS pixel: glW = pxW, glH = pxH), FST, point sampled, kind 1 (own colour) or 2 (reinterpreted);
- u - x and v - y the same on all three vertices, |du|, |dv| <= 1/4: the noperspective vUV is the plane u = x + du, so the
  fragment of sample column c has u in [c + 1/4, c + 3/4] (interpolation error far below 1/8);
- the flat UV clamp (every vertex's, cu0 <= cu1) satisfies cu0 <= ix0 + 7/8 and cu1 >= ix1 + 1/8 over the triangle's
  sample box clipped to the GL scissor and the viewport (the only place fragments exist): u stays in [c + 1/8, c + 7/8],
  the shader's 1/16 truncation moves it by < 1/16: texel c; same for v / rows;
- kind 1: host texel floor(u * glW / pxW + 0.001) = c, inside the texture (no wrap); kind 2: ip = c inside [0, TW - 1]
  and [0, TH - 1] (the shader's clamp is a no-op), the texture format has the target's page layout (same table content,
  page shifts, 32-bit slots), TBP = FBP * 32, TBW = FBW, x < FBW * 64, y < the target height: reinterpretTexel's address
  is the identity, read with nearest filtering at (c + gRtSub) / pxW = host pixel c.
At the PC's default scale 2 the test fails at the first condition (the flag changes nothing there).
Counter line `[gpu-cut] presents=N texself batches=... own=... owntris=... run barriers=...` (every 600 presents, every 42nd
during a replay).
**Census** (port/texself/census_run.sh: port/gpucensus/census.py with the exe of tmp-texself-pc, con_spir38 K=3, Switch
settings incl. `PS2X_GS_HW_SCALE=1`; summaries port/texself/census_ts_on.txt, census_rst_on.txt; warm passes
image-identical, hash_bad 0). Per frame (last pass):
| arm | draws | texture barriers (own-pixel / shuffle / texSelf) | fragments |
|---|---|---|---|
| comb12 (cen_c12base) | 421 | 177.5 (74.9 / 9.2 / 93.4) | 6.37 M |
| RUNEDGE (cen_re_on) | 324 | 81.3 (5.5 / 9.2 / 66.6) | 6.37 M |
| RUNEDGE + TEXSELF (cen_ts_on) | **296** | **52.6** (5.5 / 9.2 / **37.9**) | 6.37 M |
| RUNEDGE + SHUFFUSE (cen_rs_on) | 304 | 74.9 | 5.97 M |
| RUNEDGE + SHUFFUSE + TEXSELF (cen_rst_on) | **275** | **46.2** (5.5 / 2.8 / 37.9) | 5.97 M |
The 200c03 group goes from 29.6 draws / 28.7 barriers to one draw, no barrier inside (`port/gpunext/runs.py`: the group
is gone from the list); `imgcmp.py`: cen_ts_on vs cen_re_on and cen_rst_on vs cen_rs_on / cen_c12base 3 x 42 / 42
identical. The 37.9 texSelf barriers left: 4c61 (28.6, see above) and single-triangle batches' start barriers.
**Expected GPU** (to be measured on the console): -28.7 barriers at ~2-6.7 us each (perf-gpunext's range at 460.8) =
**~0.07-0.23 ms/f at 384**; the 200c03 pass (212 K fragments per frame) also stops serialising: if it reached the plain
fragment rate (3.74 vs 10.9 ns/frag at 307.2, census NS307) up to ~1.2 ms/f at 384, an upper bound. Together with
RUNEDGE + SHUFFUSE (~0.5-1.1 ms/f at 384): ~0.6-1.3 ms/f at 384, about the 1.3 ms/f 60 fps needs in the crowd fight.
**PC proof** (port/texself/pcbuild.sh + pchash_all.sh, heavy lock, below-normal priority, hidden desktop, audio off;
con_spir38 K=3, `GOW_GPU_MESH_RING_MB=8 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 GOW_GSW_HASH=1 GOW_GPU_IMGHASH=1`;
port/texself/pc_result.txt): exe of tmp-texself-pc e885d54 (= tmp-runshuf-pc 35cfa36 + 7bacdbd). At 1x: off vs TEXSELF,
RUNEDGE vs RUNEDGE + TEXSELF, comb12's own exe (no flag) vs off / TEXSELF / RUNEDGE + TEXSELF / all three (R + S + T)
**126 / 126** each; at the default scale 2: off vs TEXSELF vs all three vs comb12_rep_d0 126 / 126 (the test always
fails at scale 2: inert); hash_bad 0 in every pass of every arm. One all-three arm had one cold-pass frame (pass 1, frame
24) unlike comb12; two repeats of the same arm and a RUNEDGE + SHUFFUSE repeat were 126 / 126 against comb12: the known
cold-pass nondeterminism, not the cut (a missing barrier would show in the warm passes, which replay the same frames).
**Switch build** port/texself/build_sw.sh (+ _locked; overlay /root/texself-ov over runedge's upper /root/runedge-ov (over
/root/comb12-ov ...), PGO profile /root/pgo-data-comb11 reused: no PGO TU touched; only gs_hw_backend rebuilt + link, no
coverage warning; log port/texself/build_update_runedge2.log).
**Package**: **update_runedge2** (port/switch/out/update_runedge2, main **6863e0e1d7898346c37aea2585889505**, main.npdm
f5ea5ffb as comb12; ELF /root/elf_update_runedge2.elf) = comb12's five default flags + RUNEDGE / SHUFFUSE /
SHUFFUSE_FULLMASK / TEXSELF test flags (all four off by default), **198 deko3d shaders** (as update_runedge1: no shader
change). Test only, never a default; **not run on the console** (the console was another agent's). It supersedes
update_runedge1 for the console A/B (same B / R / S arms plus TEXSELF).
**Console A/B to schedule** (one package, env.txt letters; session = a copy of port/comb12/sess_comb12.sh with
`U=update_runedge2 NSH=198` and these letters; never edit a session script while it runs): B = no flag env (comb12),
S = `GOW_GPU_CUT_RUNEDGE=1 GOW_GPU_CUT_SHUFFUSE=1`, T = S + `GOW_GPU_CUT_TEXSELF=1`. (1) image check REP_K=3
`GOW_GPU_IMGHASH=1`: S and T vs B 111 / 111 (port/gpucut/imgcmp_con.py); (2) bench K=15 `BSTB` at 460.8 (GPU ms/f; T - S
isolates TEXSELF, T - B is the whole set; threshold 0.4); (3) crowd fight at `GOW_GPU_MHZ=384`, b / s / t pairs (fps, min
5 s, GPU). Marker: `[gpu-cut] ... texself batches=N own=M` with M > 0 (absent without the flag; own = 0 would mean the test
failed on the console, e.g. not at 1x).
Kept: /root/texself-ov (1.2 GB, upper over /root/runedge-ov: keep runedge-ov and comb12-ov while it exists),
/root/elf_update_runedge2.elf, port/texself/bin (PC exe of tmp-texself-pc), census runs port/gpucensus/runs/cen_ts_on /
cen_rst_on and replay runs port/texself/runs (local, gitignored).
Cleanup when done: `rm -rf /root/texself-ov /root/elf_update_runedge2.elf; rmdir /root/src-texself /root/texself-switch-build`
(update_runedge1 / runedge-ov become removable once the console A/B uses update_runedge2).
ext branches: gow2-texself 7bacdbd (package, = gow2-runedge 8af6c90 + the cut), PC proof only: tmp-texself-pc e885d54.

### runedge2 console A/B: RUNEDGE / SHUFFUSE / TEXSELF on the console (agent perf-re2con, 2026-12-28 evening) - test package, NOT installed
**Package** update_runedge2 (main 6863e0e1, 198 deko3d shaders, all four test flags off by default) as the test package of
every run; the installed default update_comb12 (a1b7785a) restored and read back after every run. Recipe
port/runedge2/ (`sess_re2.sh` = a copy of port/comb12/sess_comb12.sh with `U=update_runedge2 NSH=198`, letters below;
`runcon_re2.sh`; `chain_re2.sh` steps s1 / s2 / s3 / h60, each one console lock + its own end checks + POSTCHECK).
Letters: B = no flag (= comb12), R = `GOW_GPU_CUT_RUNEDGE=1`, S = R + `GOW_GPU_CUT_SHUFFUSE=1`, T = S +
`GOW_GPU_CUT_TEXSELF=1`; lower case = the same sets in the crowd fight at `GOW_GPU_MHZ=384` (env.txt). Handheld on the
charger, profile claude, build check 198 on every run, console unused at every start (title check).
**s1, image check** (`BST`, REP_K=3, `GOW_GPU_IMGHASH=1`, 18:18-18:34, port/runedge2/imgcmp_s1.txt): S and T vs B **111 /
111 [gpu-img] lines identical** each (imgcmp_con.py 84 / 84 over the warm passes), hash_bad 0 every pass. T's counter
`[gpu-cut] presents=2268 texself batches=4726 own=101 owntris=3232` (**own > 0: the own-texel test passes on the
console**), S / T `runedge edges=...` present, absent in B. Heat <= 38.8 / 40.9 / 31.2 C. POSTCHECK OK.
**s2, bench** (`BSRTB`, K=15, 460.8 MHz, 18:46-19:13, port/runedge2/absum_s2.txt; hash_bad 0 / 1110 every run; heat
<= 40.1 / 41.5 / 31.7 C), warm-pass means, ms/f:

| run | wall | worker | GS thread | GS wait | GS busy | GPU | draws_pf |
|---|---|---|---|---|---|---|---|
| g04 B | 15.341 | 14.962 | 13.747 | 1.001 | 12.746 | 12.760 | 418.4 |
| g05 S (R + SHUFFUSE) | 15.444 | 15.036 | 13.665 | 0.912 | 12.753 | 12.227 | 301.9 |
| g06 R (RUNEDGE) | 15.432 | 15.044 | 13.464 | 0.972 | 12.492 | 12.515 | 322.2 |
| g07 T (R + S + TEXSELF) | 15.446 | 15.036 | 13.646 | 0.885 | 12.761 | 12.089 | 273.2 |
| g08 B | 15.373 | 14.979 | 13.776 | 1.007 | 12.769 | 12.780 | 418.4 |
| R - B | +0.08 | +0.07 | -0.30 | -0.03 | -0.27 | -0.26 | -96 |
| S - B | +0.09 | +0.07 | -0.10 | -0.09 | -0.00 | **-0.54** | -116 |
| T - B | +0.09 | +0.07 | -0.12 | -0.12 | +0.00 | **-0.68** | -145 |

B = comb12's own bench (s2 of comb12: GPU 12.74), so B is the default's behaviour. At 460.8: RUNEDGE -0.26, SHUFFUSE
another -0.29 (= its own earlier -0.25 / -0.30), TEXSELF another -0.14 (alone below the 0.4 threshold, on top of S it
crosses it): **T - B = -0.68 ms/f GPU**. Wall +0.09 (the bench is worker-bound: worker 14.97 -> 15.04, +0.07, inside the
launch range 0.12-0.23; GS thread / GPU not the limiter there). POSTCHECK OK 19:22.
**s3, crowd fight at GPU 384** (`bsttsb`, RGAP 120, 19:22-20:35; Rhodes card copy, `GOW_WARP=SPIR38`, block held 230 s,
window (arrival + 30, + 180] s, port/bench1/spread.py, port/runedge2/fight_s3.txt; log `gpu 307200000 -> 384000000`;
heat <= 44.9 / 46.8 / 33.2 C), per launch and means of 2 launches, ms/f:

| arm | launch | fps | min 5 s | GameThread | worker | GS thread (wait) | GPU | VU runs/f | draws/f |
|---|---|---|---|---|---|---|---|---|---|
| b (comb12) | g09 | 52.83 | 46.0 | 12.12 | 15.54 | 18.40 (4.96) | 17.57 | 2007 | 514 |
| b | g14 | 55.02 | 50.6 | 11.99 | 15.55 | 15.15 (2.51) | 17.01 | 1851 | 473 |
| s (R + S) | g10 | 50.05 | 45.2 | 12.35 | 16.12 | 19.38 (5.10) | 17.64 | 2112 | 401 |
| s | g13 | 53.11 | 44.2 | 12.24 | 15.78 | 17.94 (4.08) | 17.27 | 2040 | 388 |
| t (R + S + T) | g11 | 55.53 | 53.0 | 11.90 | 15.71 | 13.60 (1.06) | 16.12 | 1839 | 304 |
| t | g12 | 54.61 | 49.4 | 12.04 | 15.47 | 17.58 (4.03) | 17.01 | 2003 | 365 |
| **b mean** | | 53.93 | 48.3 | 12.06 | 15.55 | 16.78 (3.74) | 17.29 | 1929 | 493 |
| **s mean** | | 51.58 | 44.7 | 12.30 | 15.95 | 18.66 (4.59) | 17.46 | **2076** | 395 |
| **t mean** | | **55.07** | **51.2** | 11.97 | 15.59 | 15.59 (2.55) | **16.57** | 1921 | 335 |

Scene load: **s drew the heaviest stretches** (2076 VU runs/f vs 1929 / 1921), so s - b (fps -2.4) is the scene, not the
cut: against b's own load line (g09 / g14: +0.0036 ms/f GPU per VU run/f) b at 2076 runs would be ~17.8 ms/f GPU, s is
17.46 (~-0.35). **t and b ran the same load (1921 vs 1929)**: t - b **fps +1.1, min 5 s +2.9, GPU -0.72, GS wait -1.2
ms/f**; load-matched launch pairs: g12 t vs g09 b (2003 / 2007 runs) fps +1.8, GPU -0.56; g11 t vs g14 b (1839 / 1851)
fps +0.5, GPU -0.89. comb12's own 384 arm (comb12 s3 c: 50.7 fps, GPU 17.95 at 2027 runs) fits b's load line. Still
GPU-bound at 384 (GS thread waits on the GPU in every heavy launch). POSTCHECK OK 20:35.
**h60, 60 min on the installed default update_comb12** (coordinator's addition; r63_h_D, 20:36-21:43, 3990 s,
port/comb12/sess_walk_d.sh `h D` with HSECS 3600 = comb12-inst's i4 recipe, New Game arena fight kept going by checkpoint
restarts, power meter + thermal stop 48, no flag env; port/runedge2/h60_r63_vs_r57.txt): 196 shaders, ACCEPT ok, 18
reload cycles (18 menu reloads, 0 deaths), no thermal stop. Against comb11's r57 (60 min, same recipe):

| run | fps (ab.py window) | min 5 s (window) | fps all minutes 1-62 | worst 5 s window, whole run | VU runs/f | draws/f | GPU | heat max soc / pcb / bat | heat at start | audio missing max / dropped |
|---|---|---|---|---|---|---|---|---|---|---|
| r57 comb11 | 54.5 | 49.6 | 54.53 | 47.6 | 1628 | 415 | 12.48 | 44.1 / 45.7 / 31.3 | 31.0 / 35.4 / 27.6 | 31744 / 0 |
| r63 comb12 | **55.6** | **52.6** | **54.78** | 44.8 (minute 34, the reload at t 2093 s) | **1769** | 444 | 12.90 | 46.1 / 47.8 / 34.4 | 35.9 / 40.6 / 32.3 | 34048 / 0 |

Per 5 min r63: 54.9 / 55.3 / 54.8 / 54.7 / 55.1 / 55.5 / 54.5 / 55.2 / 53.5 / 54.4 / 53.8 / 54.6 / 55.5 (no progressive
drop). fps not worse on a heavier stretch (+141 VU runs/f); the one 44.8 window falls in a reload minute (loads are in the
per-minute series). Heat peaks +2.0 / +2.1 / +3.1 C over r57, but r63 started +4.9 / +5.2 / +4.7 C warmer (after 2.3 h
of A/B runs, room warmer), so the rise is smaller; pcb 47.8 stayed under the 3-readings stop. Audio within the range
of the other sessions (30720-35072, dropped 0); 989 ERROR none, IRX 0, native error paths 0. **Not worse: comb12 stays the
default** (no reinstall of comb11d). Default a1b7785a read back; switch/gow2 = log.txt / users / lang. GoW II user saves
UNCHANGED.
**Save read-back after h60: GoW 1 reported CHANGED (stop.req set, no further console work, POSTCHECK of h60 not run).**
Cause found locally: the GoW 1 reference manifest (GoW 1 repo port/g1long/manifests/gow1_users_play_2026-12-26_1149.txt)
was rewritten at 20:37 with the account folder ids replaced by `<uid>` (another agent's public-history clean-up, GoW 1
repo 16e1d4f "account ids removed from the whole public history"), so save_verify saw every user path as "missing" /
"new". The manifest otherwise equals the protected backup (D:\Claude Archive\GoW-Saves-Backup\GoW1\2026-12-26_1149,
rows / sizes / mtimes / md5 identical after the same redaction); the console listing after h60 showed the same 7 paths and
sizes as s3's at 20:35 (UNCHANGED against the old manifest). save_verify needs a manifest with the real ids (local only,
never committed) before the next console session; stop.req left for the coordinator.
**Verdict (perf-re2con)**: all three cuts exact on the console (111 / 111), TEXSELF's own-texel test fires at 1x (own >
0). GPU: RUNEDGE -0.26, + SHUFFUSE -0.54, + TEXSELF **-0.68 ms/f at 460.8**; crowd fight at 384, same load: t vs b
**+1.1 fps, min 5 s +2.9, GPU -0.72 ms/f**. Wall unchanged where the CPU limits (bench). Recommendation: bundle all three
(RUNEDGE + SHUFFUSE + TEXSELF on by default; SHUFFUSE_FULLMASK stays off) into the next candidate (comb13), then the
default steps of the bundle rule (60 min first, install + rollback). Not tested: docked / TV, worst scene, save / load, a
no-env.txt launch, the R letter in the crowd fight.
