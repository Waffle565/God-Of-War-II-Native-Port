#!/bin/bash
# perf-comb11: PC load gate (PC manager rule): wait while BeamNG.drive.x64 (the user's heavy game) runs or Windows free RAM
# < 8 GB, checking every 10 min. usage: source port/comb11/pcgate.sh; pc_gate
pc_gate() {
  while :; do
    local bn ram
    bn=$(tasklist 2>/dev/null | grep -ci "BeamNG")
    ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
    [ "$bn" = 0 ] && [ "${ram:-0}" -ge 8 ] && return 0
    echo "pc_gate $(date +%T): BeamNG $bn, free RAM ${ram} GB: wait 10 min"; sleep 600
  done
}
