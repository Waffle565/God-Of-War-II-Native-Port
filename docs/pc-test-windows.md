# PC test runs: where the runner window goes

Every PC game run (the fullcheck suites, tees, check modes) must never reach the user's screen: no window on the main
monitor, no focus, no taskbar button, no sound. This page says how that is decided and why.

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

Usage in a run script (after `source port/hw/pc_lock.sh`, which still exports `GOW_WINDOW_DISPLAY2=1` /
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

Not yet tried: running the game on a separate hidden Windows desktop (CreateDesktop), which keeps everything off the
screen whatever the monitors. That is pending: whether the GL context works there and the tees stay identical.
