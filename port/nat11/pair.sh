#!/bin/bash
# gow2-nat11 (copy of gow2-clip2 pair.sh, logs in port/nat11): fights on the console (console_clip.sh phase 1 each, same session), fps.py per run; a failed restore is
# retried with restore.sh (DEFAULT_UPDATE, required) before the next run.
# usage (Git bash): pair.sh <dir prefix> <update> [update ...]   e.g. pair.sh con_6 update_iopn5 update_clip5 update_clip5 update_iopn5
G2="/c/Users/lovas/Claude/God Of War II"; V="$G2/port/vu1clip"; O="$G2/port/nat11"; DEFU=${DEFAULT_UPDATE:?set DEFAULT_UPDATE from docs/status.md}
cd "/c/Users/lovas/Claude/God Of War" || exit 1
P=$1; shift; i=${START:-0}
# gow2-nat8: the console lock for the whole sequence (only if absent), removed on exit
LOCK="$G2/port/switch/console.lock"
[ -f "$LOCK" ] && { echo "console locked: $(cat "$LOCK")"; echo "STOP: console locked"; exit 1; }
export PAIR_LOCK="gow2-nat11-pair-$$"
echo "$PAIR_LOCK $(date '+%Y-%m-%d %H:%M') (pair $*)" > "$LOCK"
trap '[ "$(cut -d" " -f1 "$LOCK" 2>/dev/null)" = "$PAIR_LOCK" ] && rm -f "$LOCK"' EXIT INT TERM
for u in "$@"; do
  i=$((i+1)); d="$O/${P}_$i"
  # gow2-nat8: the FTP check right after a session answers late (the run then falls back to MTP and installs nothing;
  # docs/switch.md): FTP forced, a pause between sessions
  export TRANSFER=${TRANSFER:-ftp}; [ $i -gt $((${START:-0} + 1)) ] && sleep 60
  case "$u" in *:*) env_x=${u#*:}; env_x=${env_x//,/ }; u=${u%%:*} ;; *) env_x= ;; esac # gow2-nat8: <update>:<VAR=value> runs with that env line
  EXTRA_ENV=$env_x bash "$V/console_clip.sh" "$u" "$d" 1 > "$d.log" 2>&1; echo "EXIT $?" >> "$d.log"
  grep -E "readback|RESTORE FAILED|locked" "$d.log"
  [ -f "$d/run1/log.txt" ] && echo "$i $u${env_x:+ $env_x}: $(python3 "$V/fps.py" "$d/run1/log.txt" | tr '\n' ' ')"
  grep -q "locked" "$d.log" && { echo "STOP: console locked"; exit 1; }
  if grep -q "RESTORE FAILED" "$d.log"; then
    ok=0
    for t in 1 2 3; do
      sleep 20; bash "$V/restore.sh" "$DEFU" "$d/restore$t" > "$d.restore$t.log" 2>&1
      rb=$(grep -o "readback md5 [0-9a-f]* default [0-9a-f]*" "$d.restore$t.log")
      echo "restore $t: $rb"
      set -- $rb; [ -n "${3:-}" ] && [ "$3" = "${5:-x}" ] && { ok=1; break; }
    done
    [ $ok = 1 ] || { echo "STOP: restore failed after $u"; exit 1; }
  fi
done
echo PAIR_DONE
