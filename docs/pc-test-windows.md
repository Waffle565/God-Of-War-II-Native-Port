# PC test runs: where the runner window goes

Every PC game run (the fullcheck suites, tees, check modes) must never reach the user's screen: no window on the main
monitor, no focus, no taskbar button, no sound. This page says how that is decided and why.

## Layer 1: a separate hidden desktop (default since 2026-12-25)

`port/hw/gowdesk/gowdesk.exe run <desktop> <exe> [args]` (source `gowdesk.cs`, built with the .NET Framework `csc.exe`)
creates the desktop `WinSta0\<desktop>` (CreateDesktop; it is never switched to, so nothing on it is ever on the screen)
and starts the exe there with `STARTUPINFO.lpDesktop`. The std handles, the environment and the exit code are passed
through, and the child runs in a job object with KILL_ON_JOB_CLOSE, so killing gowdesk kills the run.
`port/gen/run.sh` and `port/fullcheck/run_port.sh` use it when `PC_DESKTOP=<name>` is set (unset = the old direct
start). `pc_window_setup` (below) exports `PC_DESKTOP=gow_hidden` unless `PC_WINDOW_MODE=screen`.

The outside check: `gowdesk.exe watch <s> <log> [stopfile]` runs on the user's desktop. About every 50 ms (40 ms sleep plus
the enumeration) it enumerates the top-level windows and logs each visible window of ps2EntryRunner.exe or gowdesk.exe,
or with "PS2-Recomp" in its title (`VISIBLE <time> pid .. rect .. title ..`). It ends with
`WATCH_END .. samples <n> visible <v>`. `pc_window_watch_start <log> <s>` / `pc_window_watch_stop <log>` wrap it, and a run
passes only with `visible 0`. port/cpu2/checks.sh and levels.py start it for every run.

## Layer 2: the window itself

## The rule (port/hw/pc_window_env.sh, since 2026-12-25)

The window placement is decided **at every launch** from the monitors that are active right now, never fixed in a script:

| monitors right now | env given to the runner | result |
|---|---|---|
| a `\\.\DISPLAY2` that is **not** the primary monitor (2 or more monitors) | `GOW_WINDOW_DISPLAY2=1 GOW_WINDOW_HIDDEN=0` | created hidden, moved onto DISPLAY2, shown there without activation at the bottom of the z-order |
| anything else: one monitor, DISPLAY2 is the primary one, no DISPLAY2 | `GOW_WINDOW_DISPLAY2=1 GOW_WINDOW_HIDDEN=1` | created hidden and unfocused and never shown (no taskbar button); rendering and the GS frame captures (tees, pad-test shots) go on |

- `GOW_WINDOW_HIDDEN` needs a runner built from ext gow2-cpu2 1d6b2d0 or later (`ps2_pad_rumble_win.cpp`: the exe contains
  the string `GOW_WINDOW_HIDDEN`, which the helper greps). Such a runner also refuses DISPLAY2 by itself when DISPLAY2 is
  the primary monitor (`[gow-window] DISPLAY2 is the primary monitor: not used`).
- An older runner stays hidden only when there is no DISPLAY2 at all (`DISPLAY2 not found`). When DISPLAY2 exists and is
  the primary monitor it would put its window on the main screen, so the helper **refuses** (exit 2): such a run is not
  started.
- Minimized windows (`GOW_WINDOW_BACKGROUND=1` alone, SW_SHOWMINNOACTIVE) are never chosen: they have a taskbar button.

Usage in a run script (desktop + watcher + window rule):

```bash
source port/hw/pc_lock.sh; source port/hw/pc_window_env.sh
pc_window_setup "$BIN" || exit 1                 # exports PC_DESKTOP (hidden desktop), sets WENV
pc_window_watch_start w.log 1500
bash port/gen/run.sh <name> <secs> ... $WENV      # run.sh / run_port.sh start the exe through gowdesk
pc_window_watch_stop w.log || echo "a window was visible: stop"
```

Older form, without the desktop (after `source port/hw/pc_lock.sh`, which still exports `GOW_WINDOW_DISPLAY2=1` /
`GOW_WINDOW_BACKGROUND=1`; the helper's words go after them on the runner's env line, so they win):

```bash
source port/hw/pc_window_env.sh
WENV=$(pc_window_env "$BIN") || exit 1          # BIN = the runner's dir or exe path
gp=$(pc_window_guard "$BIN/ps2EntryRunner.exe" 900 guard.log)   # optional watchdog for the run
env ... $WENV "$BIN/ps2EntryRunner.exe" ...
kill $gp; grep -q KILLED guard.log && echo "window was visible: stop"
```

`pc_window_guard` (port/hw/pc_window_guard.ps1) polls every 0.5 s. It kills a runner started from that exe path whose
window is visible: at all when the run was meant hidden, or on the primary monitor, or minimized when DISPLAY2 was chosen.
It logs `KILLED ...`, and the caller stops. port/cpu2/checks.sh and port/cpu2/levels.py use both.

## Why (2026-12-25)

The DISPLAY2 rule (gow2-fc10, 2026-12-24) assumed that `\\.\DISPLAY2` is the user's second screen. On 2026-12-25 the only
active monitor was `\\.\DISPLAY2 0,0 2560x1440`, and it was the **primary** one. So every run with `GOW_WINDOW_DISPLAY2=1` put
its window at 0,0 on the main screen. The run.log line read `[gow-window] DISPLAY2 0,0-2560,1440: window 0,0-1936,1119
shown without activation`. The user saw the windows. The device name says nothing about which monitor is the main one,
so the helper reads the primary flag every time.

Afterwards the app group still saw PS2-Recomp windows several times. Only one of those cases was a cpu2-chk run
(04:41:04-04:41:35). The separate desktop and the outside watcher make "never visible" checkable on every run.
Hidden-desktop trial (05:02-05:09, flags-off tee tee_cpu2z): the GL context on the hidden desktop is the hardware
one (NVIDIA RTX 3080 Ti, GL 3.3, 60 fps); tee shots 121 nonzero 0; the watcher took 9660 samples and saw 0 visible windows.
The whole cpu2 gate then ran this way (26 runs, every one `visible 0`; port/cpu2/README.md "PC gate"). So the desktop is
the default path, and the hidden window is the second layer.
