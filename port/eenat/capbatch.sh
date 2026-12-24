#!/usr/bin/env bash
# eenat-CAP (2026-12-24): several capture runs in ONE pause of the comb10 suite (PC manager rule 2026-12-24: pause only
# at an item boundary, batch the captures, then leave the suite alone >= 30 min).
# usage: bash port/eenat/capbatch.sh <name>:<route>[:<secs>] ...    (env as capn.sh: CAPBIN, GOW_EENAT_CAPTURE_N / _MS /
#        _TAIL_N, CAP_SKIP = hex entries never captured)
# Start conditions (re-checked before every run): no larp.exe, free RAM >= 10 GB, no WSL Switch build (build.lock held
# by a "Switch" / "switch" job while wsl.exe runs). While the suite runs (port/fc10/run.on): port/fc10/hold.req, then
# wait until it holds at an item boundary (below). Each run: capn.sh with CAP_NOPAUSE=1; a stuck dry run
# (CAPTURE_HANG <entry>) is rerun with that entry added to CAP_SKIP (at most 4 times per route). hold.req removed at the end.
set -u
cd "$(dirname "$0")/../.."
P=port/fc10/progress.txt
ok_to_run() {
  local s; s=$(powershell -NoProfile -c "\$r=[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB); \$l=@(Get-Process -Name larp -ErrorAction SilentlyContinue).Count; \$w=@(Get-Process -Name wsl -ErrorAction SilentlyContinue).Count; \"\$r \$l \$w\"" | tr -d '\r')
  set -- $s
  [ "${1:-0}" -ge 10 ] && [ "${2:-1}" = 0 ] || { echo "$(date +%T) wait: RAM ${1:-?} GB, larp ${2:-?}"; return 1; }
  if [ "${3:-0}" != 0 ] && grep -qi switch port/hw/build.lock 2>/dev/null; then echo "$(date +%T) wait: WSL Switch build ($(cut -c1-60 port/hw/build.lock))"; return 1; fi
  return 0
}
runners() { powershell -NoProfile -c "@(Get-CimInstance Win32_Process | Where-Object { \$_.ExecutablePath -like '*\port\fullcheck\bin_fc10\ps2EntryRunner.exe' }).Count" | tr -dc '0-9'; }
until ok_to_run; do sleep 60; done
# hold (fc10 watcher 2026-12-24): port/fc10/hold.req makes the suite hold at its next item boundary; never pause.ps1
# (it cuts the running item). Held = the last progress line a HOLD line (fc10.py next, between items), no fc10 runner
# alive, for 30 s. hold.req is removed at the end only when this script created it.
mine=0
trap '[ $mine = 1 ] && rm -f port/fc10/hold.req' EXIT
if [ -f port/fc10/run.on ]; then
  [ -f port/fc10/hold.req ] || { touch port/fc10/hold.req; mine=1; }
  stable=0
  while [ $stable -lt 30 ]; do
    last=$(tail -1 $P | tr -d '\r')
    if echo "$last" | grep -qE 'HOLD' && [ "$(runners)" = 0 ]; then stable=$((stable + 5)); else stable=0; fi
    sleep 5
    [ "$(tail -1 $P | tr -d '\r')" = "$last" ] || stable=0
  done
  echo "$(date +%T) suite held at the boundary after: $last"
fi
for spec in "$@"; do
  name=${spec%%:*}; route=${spec#*:}; secs=240   # the route may hold ':' (boss:<slug>); a numeric last field = secs
  case ${route##*:} in *[!0-9]*) ;; *) [ "$route" != "${route%:*}" ] && { secs=${route##*:}; route=${route%:*}; } ;; esac
  skip=${CAP_SKIP:-}
  for try in 1 2 3 4 5; do
    until ok_to_run; do sleep 60; done
    out=$(CAP_NOPAUSE=1 CAP_SKIP="$skip" bash port/eenat/capn.sh "$name" "$route" "$secs" 2>&1 | tr -cd '\11\12\15\40-\176' | tee port/eenat/$name.out | grep -E '^CAP_|^CAPTURE_|^run [0-9]')
    echo "$(date +%T) $name ($route, try $try, skip ${skip:-none}): $(echo "$out" | tr '\n' ' ')"
    h=$(echo "$out" | sed -n 's/^CAPTURE_HANG //p')
    [ -n "$h" ] && [ $try -lt 5 ] && { skip="${skip:+$skip,}$h"; continue; }
    break
  done
  [ -n "$h" ] && { echo "$(date +%T) $name still stuck after 5 tries: batch stopped"; break; }
done
echo "$(date +%T) CAPBATCH_DONE"
