#!/bin/bash
# The machine-wide PC game-run lock (port/hw/pc_run.lock), shared by every script that starts ps2EntryRunner.exe on this PC
# (gpu-sh17, 2026-11-24, coordinator: several agents' PC runs collided). Rule: at most one game instance machine-wide.
# Take = one atomic create (noclobber = O_EXCL, as console_lock.sh) AND no ps2EntryRunner.exe running (a script that does
# not use the lock yet still blocks us). The file holds "<owner> <date> pid <bash pid> t <epoch>"; a lock whose bash pid
# is gone (kill -0) or that is older than PC_LOCK_MAX_S (default 4 h) is stale and removed. Release removes it only while
# it holds this session's token; take it in the outermost script of a run sequence and release with a trap.
# usage: source port/hw/pc_lock.sh
#        pc_lock_wait "<agent> (<what>)" [timeout s, default 7200] || exit 1   # waits (20 s polls), 0 = taken
#        pc_lock_release                                                        # trap 'pc_lock_release' EXIT
PC_LOCK_FILE="${PC_LOCK_FILE:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/pc_run.lock}"
pc_runner_count() {
  powershell -NoProfile -c "@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count" 2>/dev/null | tr -d '\r '
}
pc_lock_stale() {
  local l pid t now
  l=$(cat "$PC_LOCK_FILE" 2>/dev/null) || return 1
  pid=$(sed -n 's/.* pid \([0-9]*\) t .*/\1/p' <<<"$l"); t=$(sed -n 's/.* t \([0-9]*\)$/\1/p' <<<"$l"); now=$(date +%s)
  [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null && return 0
  [ -n "$t" ] && [ $((now - t)) -gt "${PC_LOCK_MAX_S:-14400}" ] && return 0
  return 1
}
pc_lock_wait() {
  local who="$1" tmo="${2:-7200}" t0 tok
  t0=$(date +%s)
  while :; do
    if pc_lock_stale; then echo "pc lock: removing stale lock: $(cat "$PC_LOCK_FILE" 2>/dev/null)"; rm -f "$PC_LOCK_FILE"; fi
    if [ "$(pc_runner_count)" = "0" ]; then
      tok="$who $(date '+%F %T') pid $$ t $(date +%s)"
      if ( set -o noclobber; printf '%s\n' "$tok" > "$PC_LOCK_FILE" ) 2>/dev/null; then
        PC_LOCK_TOKEN="$tok"
        if [ "$(pc_runner_count)" = "0" ]; then return 0; fi
        pc_lock_release # a lock-less script started a game in between: give it back, wait again
      fi
    fi
    [ $(( $(date +%s) - t0 )) -ge "$tmo" ] && { echo "pc lock: timeout after ${tmo} s, held by: $(cat "$PC_LOCK_FILE" 2>/dev/null)"; return 1; }
    sleep "${PC_LOCK_POLL:-20}" # (PC_LOCK_POLL: poll interval, s)
  done
}
pc_lock_release() {
  [ -n "${PC_LOCK_TOKEN:-}" ] && [ "$(cat "$PC_LOCK_FILE" 2>/dev/null)" = "$PC_LOCK_TOKEN" ] && rm -f "$PC_LOCK_FILE"
  unset PC_LOCK_TOKEN
  return 0
}
