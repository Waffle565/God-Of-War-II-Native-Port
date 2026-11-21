#!/bin/bash
# gow2-iopn40: wait (max $1 s) until free RAM >= 6 GB; prints the free GB
end=$(( $(date +%s) + ${1:-2400} ))
while :; do
  f=$(powershell.exe -NoProfile -c "[math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB,1)" | tr -d '\r' | tr , .)
  awk -v f="$f" 'BEGIN{exit !(f>=6)}' && { echo "RAM_OK $f"; exit 0; }
  [ $(date +%s) -ge $end ] && { echo "RAM_TIMEOUT $f"; exit 1; }
  sleep 30
done
