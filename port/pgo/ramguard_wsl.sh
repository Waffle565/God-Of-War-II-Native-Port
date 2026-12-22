#!/bin/bash
# gow2-pgo (copy of port/c3/ramguard_wsl.sh, copy of port/ram/ramguard_wsl.sh, copy of port/meshcpu/ramguard.sh) (Git Bash): every 60 s read Windows free RAM; < 4 GB -> kill -STOP the WSL build session, >= 6 GB -> kill -CONT.
# Stops when the build log has BUILD_DONE or EXIT. Prints only state changes.
LOG="/c/Users/lovas/Claude/God Of War II/port/pgo/build_$1.log"
st=run
while ! grep -q "BUILD_DONE\|^EXIT" "$LOG" 2>/dev/null; do
  f=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)" | tr -d '\r')
  if [ "$st" = run ] && [ "${f:-9999}" -lt 4096 ]; then
    MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash -c 'kill -STOP -$(cat /root/pgo_build.pgid)'; st=stop; echo "$(date +%T) PAUSE free=${f}MB"
  elif [ "$st" = stop ] && [ "${f:-0}" -ge 6144 ]; then
    MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash -c 'kill -CONT -$(cat /root/pgo_build.pgid)'; st=run; echo "$(date +%T) RESUME free=${f}MB"
  fi
  sleep 60
done
[ "$st" = stop ] && MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash -c 'kill -CONT -$(cat /root/pgo_build.pgid)'
grep -E "BUILD_DONE|^EXIT|error" "$LOG" | tail -3
