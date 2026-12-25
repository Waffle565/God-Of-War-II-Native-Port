#!/bin/bash
# Shared window rule for every PC game run (cpu2-chk, coordinator 2026-12-25; docs/pc-test-windows.md).
# 1. Separate hidden desktop (default, PC_WINDOW_MODE=desktop): pc_window_setup exports PC_DESKTOP=gow_hidden, and
#    port/gen/run.sh / port/fullcheck/run_port.sh then start the exe through port/hw/gowdesk/gowdesk.exe run (CreateDesktop,
#    STARTUPINFO.lpDesktop): the desktop is never switched to, so nothing reaches the user's screen whatever the monitors.
# 2. The window itself, decided at EVERY launch from the monitors active right now (also on the hidden desktop, as a second
#    layer; the only layer with PC_WINDOW_MODE=screen):
#   - a \\.\DISPLAY2 that is NOT the primary monitor exists -> GOW_WINDOW_DISPLAY2=1 GOW_WINDOW_HIDDEN=0 (window on it,
#     shown without activation at the bottom of the z-order);
#   - otherwise (one monitor, or DISPLAY2 is the primary one, or no DISPLAY2) -> GOW_WINDOW_DISPLAY2=1 GOW_WINDOW_HIDDEN=1:
#     the window is created hidden + unfocused and never shown (no taskbar button); rendering and the GS frame captures go
#     on. Needs a runner with GOW_WINDOW_HIDDEN (ext gow2-cpu2 1d6b2d0 or later: the exe contains that string). An
#     older runner stays hidden only when there is no DISPLAY2 at all; when DISPLAY2 exists and is the primary monitor it
#     would put the window on the main screen -> REFUSED in screen mode (exit 2, nothing to run).
#   Minimized windows (GOW_WINDOW_BACKGROUND alone) are never chosen: they have a taskbar button.
# 3. The outside check: pc_window_watch_start / _stop = gowdesk.exe watch on the user's desktop, every ~50 ms, logs any
#    visible window of ps2EntryRunner.exe / gowdesk.exe or titled PS2-Recomp; a run passes only with "visible 0".
# usage: source port/hw/pc_window_env.sh
#        pc_window_setup "<dir or path of ps2EntryRunner.exe>" || exit 1   # exports PC_DESKTOP, sets WENV
#        pc_window_watch_start <log> <max seconds>; <the run, env ... $WENV>; pc_window_watch_stop <log> || exit 1
pc_window_monitors() { # one line per active monitor: "<device> <primary 0/1> <x> <y> <w> <h>"
  powershell -NoProfile -c "Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.Screen]::AllScreens | % { '{0} {1} {2} {3} {4} {5}' -f \$_.DeviceName, [int]\$_.Primary, \$_.Bounds.X, \$_.Bounds.Y, \$_.Bounds.Width, \$_.Bounds.Height }" 2>/dev/null | tr -d '\r'
}
pc_window_env() {
  local exe="$1" mons d2 n
  [ -d "$exe" ] && exe="$exe/ps2EntryRunner.exe"
  mons=$(pc_window_monitors); n=$(grep -c . <<<"$mons")
  [ "$n" -ge 1 ] || { echo "pc_window_env: no monitor list (powershell failed): refused" >&2; return 2; }
  d2=$(grep -F '\\.\DISPLAY2 ' <<<"$mons")
  if [ -n "$d2" ] && [ "$(awk '{print $2}' <<<"$d2")" = 0 ] && [ "$n" -ge 2 ]; then
    echo "pc_window_env: $n monitors, DISPLAY2 non-primary at $(awk '{print $3","$4}' <<<"$d2"): window on DISPLAY2" >&2
    echo "GOW_WINDOW_DISPLAY2=1 GOW_WINDOW_HIDDEN=0"; return 0
  fi
  if grep -qa GOW_WINDOW_HIDDEN "$exe" 2>/dev/null; then
    echo "pc_window_env: $n monitor(s), no non-primary DISPLAY2: window hidden" >&2
    echo "GOW_WINDOW_DISPLAY2=1 GOW_WINDOW_HIDDEN=1"; return 0
  fi
  if [ -z "$d2" ]; then
    echo "pc_window_env: no DISPLAY2, old runner: window hidden (DISPLAY2 not found)" >&2
    echo "GOW_WINDOW_DISPLAY2=1"; return 0
  fi
  echo "pc_window_env: DISPLAY2 is the primary monitor and $exe has no GOW_WINDOW_HIDDEN: REFUSED (it would show on the main screen)" >&2
  return 2
}
# pc_window_guard <exe path> <seconds> <log>: background watchdog for one run (start it right before the exe). Every 1 s,
# any ps2EntryRunner.exe started from that path whose window is visible on the primary monitor, or visible at all when
# the run was meant hidden (GOW_WINDOW_HIDDEN=1 in $WENV), is killed and logged ("KILLED ..."); the caller checks the log.
pc_window_guard() {
  local exe="$1" secs="$2" log="$3" hid=0
  [[ "${WENV:-}" == *GOW_WINDOW_HIDDEN=1* ]] && hid=1
  powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "/c/Users/lovas/Claude/God Of War II/port/hw/pc_window_guard.ps1")" \
    -ExePath "$(cygpath -w "$exe")" -Seconds "$secs" -Hidden $hid >> "$log" 2>&1 &
  echo $!
}
pc_window_setup() { # <exe>: PC_DESKTOP (exported) + WENV for this launch
  if [ "${PC_WINDOW_MODE:-desktop}" = desktop ]; then
    export PC_DESKTOP=${PC_DESKTOP_NAME:-gow_hidden}
    WENV=$(pc_window_env "$1") || WENV="GOW_WINDOW_DISPLAY2=1"   # an old runner on the hidden desktop: never on screen
  else
    unset PC_DESKTOP
    WENV=$(pc_window_env "$1") || return 2
  fi
  echo "pc_window_setup: desktop ${PC_DESKTOP:-none (user desktop)} window env $WENV" >&2
}
GOWDESK="/c/Users/lovas/Claude/God Of War II/port/hw/gowdesk/gowdesk.exe"
pc_window_watch_start() { # <log> <max seconds>: outside watcher on the user's desktop until pc_window_watch_stop
  rm -f "$1.stop"; : > "$1"
  "$GOWDESK" watch "$2" "$(cygpath -w "$1")" "$(cygpath -w "$1.stop")" > /dev/null 2>&1 &
  sleep 1
}
pc_window_watch_stop() { # <log>: stop the watcher; 0 only when it logged no visible window
  touch "$1.stop"; local i; for i in $(seq 1 20); do grep -q WATCH_END "$1" && break; sleep 0.5; done; rm -f "$1.stop"
  tail -1 "$1" >&2
  grep -q 'WATCH_END.* visible 0$' "$1" && ! grep -q "^VISIBLE" "$1"
}
