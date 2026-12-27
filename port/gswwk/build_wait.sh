#!/bin/bash
# perf-gswwk: wait until no ps2EntryRunner (PC replay) runs and >= 6 GB Windows RAM is free, then the locked build.
for i in $(seq 1 360); do
  n=$(powershell.exe -NoProfile -Command "(Get-Process ps2EntryRunner -ErrorAction SilentlyContinue | Measure-Object).Count" | tr -d '\r')
  wf=$(powershell.exe -NoProfile -Command "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r')
  [ "${n:-1}" = 0 ] && [ "${wf:-0}" -ge 6 ] && break
  sleep 20
done
echo "$(date +%T) runners ${n} free ${wf} GB: building"
bash "/c/Users/lovas/Claude/God Of War II/port/gswwk/build_sw_locked.sh" "$@"
