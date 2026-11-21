#!/usr/bin/env bash
# gow2-gpu25: wait (max 40 min) until free RAM >= 6 GB and C: >= 10 GB, then the PC build; result in port/gpu25/pcbuild.out
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
for i in $(seq 1 240); do
  m=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB*10)")
  [ "$m" -ge 60 ] && break; sleep 10
done
[ "$m" -ge 60 ] || { echo "RAM_TIMEOUT $m" > port/gpu25/pcbuild.out; exit 1; }
timeout 5400 bash port/gpu25/pcbuild.sh > port/gpu25/pcbuild.out 2>&1; echo "EXIT $? ram=$m" >> port/gpu25/pcbuild.out
