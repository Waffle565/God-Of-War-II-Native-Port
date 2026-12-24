#!/usr/bin/env bash
# eenat-CAP (2026-12-24): several capture runs in ONE pause of the comb10 suite (PC manager rule 2026-12-24: pause only
# at an item boundary, batch the captures, then leave the suite alone >= 30 min).
# usage: bash port/eenat/capbatch.sh <name>:<route>[:<secs>] ...    (env as capn.sh: CAPBIN, GOW_EENAT_CAPTURE_N / _MS /
#        _TAIL_N, CAP_SKIP = hex entries never captured)
# Start conditions (re-checked before every run): no larp.exe, free RAM >= 10 GB, no WSL Switch build (build.lock held
# by a "Switch" / "switch" job while wsl.exe runs). Boundary: while the suite runs (port/fc10/run.on), wait until the
# last progress.txt line is an END / REDO line and no fc10 runner is alive, pause.ps1 at once, then check that no START
# slipped in (else resume at once and wait for the next boundary). Each run: capn.sh with CAP_NOPAUSE=1; a stuck dry
# run (CAPTURE_HANG <entry>) is rerun with that entry added to CAP_SKIP (at most 4 times per route). resume.ps1 at the end.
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
paused=0
trap '[ $paused = 1 ] && powershell -NoProfile -File port/fc10/resume.ps1' EXIT
if [ -f port/fc10/run.on ]; then
  while :; do
    last=$(tail -1 $P | tr -d '\r')
    if echo "$last" | grep -qE ' (END|REDO) ' && [ "$(runners)" = 0 ]; then
      powershell -NoProfile -File port/fc10/pause.ps1 >/dev/null && paused=1
      if [ "$(tail -1 $P | tr -d '\r')" = "$last" ]; then echo "$(date +%T) suite paused at the boundary after: $last"; break; fi
      echo "$(date +%T) a START slipped in: resume, wait for the next boundary"; powershell -NoProfile -File port/fc10/resume.ps1 >/dev/null; paused=0
    fi
    sleep 0.5
  done
fi
for spec in "$@"; do
  IFS=: read -r name route secs <<< "$spec"
  skip=${CAP_SKIP:-}
  for try in 1 2 3 4 5; do
    until ok_to_run; do sleep 60; done
    out=$(CAP_NOPAUSE=1 CAP_SKIP="$skip" bash port/eenat/capn.sh "$name" "$route" "${secs:-240}" 2>&1 | tr -cd '\11\12\15\40-\176' | tee port/eenat/$name.out | grep -E '^CAP_|^CAPTURE_|^run [0-9]')
    echo "$(date +%T) $name ($route, try $try, skip ${skip:-none}): $(echo "$out" | tr '\n' ' ')"
    h=$(echo "$out" | sed -n 's/^CAPTURE_HANG //p')
    [ -n "$h" ] && [ $try -lt 5 ] && { skip="${skip:+$skip,}$h"; continue; }
    break
  done
done
echo "$(date +%T) CAPBATCH_DONE"
