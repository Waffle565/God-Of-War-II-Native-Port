#!/bin/bash
# gow2-comb10: while the PGO USE build runs (until EXIT in pgo_use.out): every 5 s the peak resident memory of the WSL
# build processes (cc1plus / ld / ninja / cmake, summed RSS) -> port/comb10/wsl_peak.txt; Windows free RAM < 5 GB ->
# SIGSTOP of cc1plus / ld, SIGCONT when >= 5 GB again.
cd "$(dirname "$0")/../.."
peak=0; stopped=0
while ! grep -q "^EXIT" port/comb10/pgo_use.out 2>/dev/null; do
  r=$(wsl.exe -u root -e sh -c "ps -eo rss,comm | awk '\$2 ~ /cc1plus|ld|ninja|cmake|collect2|as/ {s+=\$1} END {print s+0}'" 2>/dev/null | tr -d '\r')
  [ -n "$r" ] && [ "$r" -gt "$peak" ] && { peak=$r; echo "peak WSL build RSS $((peak / 1024)) MB at $(date +%T)" > port/comb10/wsl_peak.txt; }
  fr=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r')
  if [ -n "$fr" ] && [ "$fr" -lt 5 ] && [ $stopped = 0 ]; then wsl.exe -u root -e sh -c "pkill -STOP -x cc1plus; pkill -STOP -x ld"; stopped=1; echo "$(date +%T) paused (free ${fr} GB)" >> port/comb10/wsl_peak.txt
  elif [ $stopped = 1 ] && [ -n "$fr" ] && [ "$fr" -ge 5 ]; then wsl.exe -u root -e sh -c "pkill -CONT -x cc1plus; pkill -CONT -x ld"; stopped=0; echo "$(date +%T) resumed (free ${fr} GB)" >> port/comb10/wsl_peak.txt; fi
  sleep 5
done
