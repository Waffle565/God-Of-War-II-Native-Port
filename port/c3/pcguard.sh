#!/usr/bin/env bash
# gow2-c3 (copy of port/ram/pcguard.sh): gow2-ram: while <log> has no EXIT line, every 30 s: Windows free RAM < 4 GB -> suspend every descendant process of the
# build (msys pid <bpid>) (port/ram/pcguard.ps1, the build's compiler / linker), >= 6 GB -> resume. Logs state changes to <log>.
LOG=$1; BPID=$2; st=run
ROOTW=$(cat /proc/$BPID/winpid)
PS1=$(cygpath -w "$(dirname "$0")/pcguard.ps1")
while ! grep -q "^EXIT" "$LOG" 2>/dev/null; do
  f=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)" | tr -d '\r')
  if [ $st = run ] && [ "${f:-9999}" -lt 4096 ]; then
    r=$(powershell -NoProfile -ExecutionPolicy Bypass -File "$PS1" $ROOTW suspend | tr -d '\r'); st=stop; echo "GUARD_PAUSE free=${f}MB $r $(date +%T)" >> "$LOG"
  elif [ $st = stop ] && [ "${f:-0}" -ge 6144 ]; then
    r=$(powershell -NoProfile -ExecutionPolicy Bypass -File "$PS1" $ROOTW resume | tr -d '\r'); st=run; echo "GUARD_RESUME free=${f}MB $r $(date +%T)" >> "$LOG"
  fi
  sleep 30
done
[ $st = stop ] && powershell -NoProfile -ExecutionPolicy Bypass -File "$PS1" $ROOTW resume >/dev/null
