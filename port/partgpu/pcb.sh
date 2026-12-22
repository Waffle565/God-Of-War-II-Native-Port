#!/bin/bash
# gow2-partgpu (copy of port/mipmesh/pcb.sh): PC build (pcbuild.sh, nice 19) with a RAM guard: free RAM < 4 GB -> the build is killed (BUILD_KILLED_RAM)
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
nice -n 19 bash "$ROOT/port/partgpu/pcbuild.sh" & B=$!
while kill -0 $B 2>/dev/null; do
  f=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)" | tr -d '\r')
  if [ "${f:-9999}" -lt 4096 ]; then
    echo "BUILD_KILLED_RAM free=${f}MB"; powershell -NoProfile -c "Get-Process MSBuild,cl,link -ErrorAction SilentlyContinue | Where-Object { \$_.Path -like '*Visual Studio*' } | Stop-Process -Force" ; kill $B; break
  fi
  sleep 30
done
wait $B; echo "PCB_EXIT $?"
