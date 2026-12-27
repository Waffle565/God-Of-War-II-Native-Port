#!/bin/bash
# perf-comb11: PC load gate (PC manager rule 2026-12-27: ANY big game, not a fixed name): wait while a game process runs
# (name *Shipping* / BeamNG*, or an exe under steamapps / Epic Games / GOG / a \Games\ folder), or Windows free RAM < 8 GB,
# or free commit < 8 GB, checking every 10 min. usage: source port/comb11/pcgate.sh; pc_gate
pc_gate() {
  local s
  while :; do
    s=$(powershell -NoProfile -c "\$g=@(Get-Process -ErrorAction SilentlyContinue | Where-Object { \$_.Name -match 'Shipping|BeamNG' -or (\$_.Path -and \$_.Path -match 'steamapps|Epic Games|GOG Galaxy|\\\\Games\\\\') }).Count; \$o=Get-CimInstance Win32_OperatingSystem; \"\$g \$([int](\$o.FreePhysicalMemory/1MB)) \$([int](\$o.FreeVirtualMemory/1MB))\"" | tr -d '\r')
    set -- $s
    [ "${1:-1}" = 0 ] && [ "${2:-0}" -ge 8 ] && [ "${3:-0}" -ge 8 ] && return 0
    echo "pc_gate $(date +%T): games $1, free RAM ${2} GB, free commit ${3} GB: wait 10 min"; sleep 600
  done
}
