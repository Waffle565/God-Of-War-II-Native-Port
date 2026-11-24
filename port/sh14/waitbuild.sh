#!/usr/bin/env bash
# gpu-sh14: wait (<= 90 min) for free RAM >= 6 GB and no other cl.exe, then the PC build
for i in $(seq 1 180); do
  ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
  n=$(tasklist | grep -ci "^cl.exe")
  [ "$ram" -ge 6 ] && [ "$n" -eq 0 ] && break
  sleep 30
done
echo "ram $ram cl $n"
bash "$(dirname "$0")/pcbuild.sh"
