#!/bin/bash
# The machine-wide PC game-run lock, shared by every script that starts ps2EntryRunner.exe on this PC
# (gpu-sh17, 2026-11-24: several agents' PC runs collided; gow2-lock2, 2026-12-22: N slots).
# N = PC_LOCK_SLOTS (default 2 since the concurrent-run validation, gow2-pcq2 2026-12-23: port/hw/ctee_pq2*.out; 1 = the old one-instance rule) concurrent game runs machine-wide. Slot 0 is
# port/hw/pc_run.lock (the old single lock file, so holders/waiters still running the old code count as slot 0),
# slot i>0 is port/hw/pc_run.lock.<i>. Take a slot = one atomic create (noclobber = O_EXCL, as console_lock.sh), lowest
# free slot first, and only while no ps2EntryRunner.exe runs beyond the other held slots (a script that does not use the
# lock still blocks us). Each slot file holds "<owner> <date> pid <bash pid> t <epoch>"; a slot whose bash pid is gone
# (kill -0) or older than PC_LOCK_MAX_S (default 4 h) is stale and removed.
# PC_LOCK_EXCLUSIVE=1: wait until every slot is free and hold them all (fps measurements, timing-sensitive routes).
# The exclusive waiter first takes the intent file port/hw/pc_run.excl, which stops new non-exclusive takes, then
# collects slots as they free; it holds the intent until release (one exclusive waiter at a time).
# Release removes only the files holding this session's token; take it in the outermost script of a run sequence and
# release with a trap.
# usage: source port/hw/pc_lock.sh
#        [PC_LOCK_EXCLUSIVE=1] pc_lock_wait "<agent> (<what>)" [timeout s, default 7200] || exit 1  # 0 = taken
#        pc_lock_release                                                    # trap 'pc_lock_release' EXIT
#        PC_LOCK_POLL=<s>: poll interval (default 20)
#        PC_LOCK_MINRAM_GB=<n>: wait (no slot taken) while Windows free RAM < n GB
# gow2-pcq3 (2026-12-23, user: game windows popped up in front of them): every script that sources this lock exports
# GOW_WINDOW_BACKGROUND=1, so each PC game run it starts opens its window hidden + unfocused, then minimized without
# activation (runner ps2_runtime.cpp; the picture is unchanged: run_port.sh / portrun.sh always set it). Never unset it.
export GOW_WINDOW_BACKGROUND=1
# gow2-fc10 (user 2026-12-24: runner windows only on the second monitor): GOW_WINDOW_DISPLAY2=1 = a runner built with ext
# gow2-comb10 3bffa1f or later creates its window hidden, moves it onto \\.\DISPLAY2 and shows it there without
# activation (stays hidden without DISPLAY2); older runners ignore it and use GOW_WINDOW_BACKGROUND. Never unset it.
export GOW_WINDOW_DISPLAY2=1
# fixed path (the master repo's port/hw) whatever copy of this script is sourced: worktree copies share the slots
PC_LOCK_FILE="${PC_LOCK_FILE:-/c/Users/lovas/Claude/God Of War II/port/hw/pc_run.lock}"
pc_runner_count() {
  powershell -NoProfile -c "@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count" 2>/dev/null | tr -d '\r '
}
pc_lock_slots() { local n="${PC_LOCK_SLOTS:-2}"; [[ "$n" =~ ^[1-9][0-9]*$ ]] || n=1; echo "$n"; }
pc_lock_slotfile() { [ "$1" = 0 ] && echo "$PC_LOCK_FILE" || echo "$PC_LOCK_FILE.$1"; }
pc_lock_exclfile() { echo "${PC_LOCK_FILE%.lock}.excl"; }
# pc_lock_stale [file]: 0 when the lock file exists and its pid is dead or it is too old
pc_lock_stale() {
  local f="${1:-$PC_LOCK_FILE}" l pid t now
  l=$(cat "$f" 2>/dev/null) || return 1
  pid=$(sed -n 's/.* pid \([0-9]*\) t .*/\1/p' <<<"$l"); t=$(sed -n 's/.* t \([0-9]*\)$/\1/p' <<<"$l"); now=$(date +%s)
  [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null && return 0
  [ -n "$t" ] && [ $((now - t)) -gt "${PC_LOCK_MAX_S:-14400}" ] && return 0
  return 1
}
pc_lock_clean() { # remove stale slot / intent files
  local f l
  for f in "$PC_LOCK_FILE" "$PC_LOCK_FILE".* "$(pc_lock_exclfile)"; do
    [ -f "$f" ] || continue
    l=$(cat "$f" 2>/dev/null)
    # re-read before removing: another waiter may have removed it and a new holder taken it meanwhile
    pc_lock_stale "$f" && [ "$(cat "$f" 2>/dev/null)" = "$l" ] && { echo "pc lock: removing stale $(basename "$f"): $l"; rm -f "$f"; }
  done
  return 0
}
pc_lock_mine() { [ -n "${PC_LOCK_TOKEN:-}" ] && [ "$(cat "$1" 2>/dev/null)" = "$PC_LOCK_TOKEN" ]; }
pc_lock_create() { ( set -o noclobber; printf '%s\n' "$PC_LOCK_TOKEN" > "$1" ) 2>/dev/null; }
pc_lock_holders() { local f; for f in "$PC_LOCK_FILE" "$PC_LOCK_FILE".* "$(pc_lock_exclfile)"; do [ -f "$f" ] && echo "[$(basename "$f")] $(cat "$f" 2>/dev/null)"; done; }
pc_lock_ram_ok() { local fr; fr=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" 2>/dev/null | tr -d '\r ')
  [ -z "$fr" ] || [ "$fr" -ge "${PC_LOCK_MINRAM_GB:-0}" ]; }
pc_lock_wait() {
  local who="$1" tmo="${2:-7200}" t0 n i f others r excl="${PC_LOCK_EXCLUSIVE:-0}"
  t0=$(date +%s); n=$(pc_lock_slots)
  while :; do
    pc_lock_clean
    # gow2-comb10 (PC manager 2026-12-23): PC_LOCK_MINRAM_GB=<n>: take no slot while Windows free RAM < n GB (unset = no gate)
    if [ -n "${PC_LOCK_MINRAM_GB:-}" ] && ! pc_lock_ram_ok; then
      [ $(( $(date +%s) - t0 )) -ge "$tmo" ] && { echo "pc lock: timeout after ${tmo} s (free RAM < ${PC_LOCK_MINRAM_GB} GB)"; return 1; }
      sleep "${PC_LOCK_POLL:-20}"; continue
    fi
    if [ "$excl" = 1 ]; then
      f=$(pc_lock_exclfile)
      pc_lock_mine "$f" || PC_LOCK_TOKEN="$who $(date '+%F %T') pid $$ t $(date +%s)"
      if pc_lock_mine "$f" || pc_lock_create "$f"; then
        for ((i = 0; i < n; i++)); do f=$(pc_lock_slotfile $i); pc_lock_mine "$f" || pc_lock_create "$f"; done
        others=0; for ((i = 0; i < n; i++)); do pc_lock_mine "$(pc_lock_slotfile $i)" || others=$((others + 1)); done
        [ "$others" = 0 ] && [ "$(pc_runner_count)" = "0" ] && return 0
      fi
    elif ! [ -f "$(pc_lock_exclfile)" ]; then
      others=0; for ((i = 0; i < n; i++)); do [ -f "$(pc_lock_slotfile $i)" ] && others=$((others + 1)); done
      r=$(pc_runner_count)
      if [ "$others" -lt "$n" ] && [ -n "$r" ] && [ "$r" -le "$others" ]; then
        PC_LOCK_TOKEN="$who $(date '+%F %T') pid $$ t $(date +%s)"
        for ((i = 0; i < n; i++)); do
          f=$(pc_lock_slotfile $i)
          if pc_lock_create "$f"; then
            r=$(pc_runner_count)
            # a lock-less script started a game in between, or an exclusive waiter appeared: give it back, wait again
            [ -n "$r" ] && [ "$r" -le "$others" ] && ! [ -f "$(pc_lock_exclfile)" ] && return 0
            rm -f "$f"; break
          fi
        done
      fi
    fi
    if [ $(( $(date +%s) - t0 )) -ge "$tmo" ]; then
      echo "pc lock: timeout after ${tmo} s, held by: $(pc_lock_holders | tr '\n' ' ')"
      pc_lock_release; return 1
    fi
    sleep "${PC_LOCK_POLL:-20}"
  done
}
pc_lock_release() {
  local f
  if [ -n "${PC_LOCK_TOKEN:-}" ]; then
    for f in "$PC_LOCK_FILE" "$PC_LOCK_FILE".* "$(pc_lock_exclfile)"; do [ -f "$f" ] && pc_lock_mine "$f" && rm -f "$f"; done
  fi
  unset PC_LOCK_TOKEN
  return 0
}
