#!/bin/bash
# perf-shufuse: PC proof of GOW_GPU_CUT_SHUFFUSE on the bench capture con_spir38 (K=3, Switch settings, GOW_GSW_HASH=1,
# census on + GOW_GPU_IMGHASH=1): arm "base" = the kept cuts (ATNEVER), arm "sel" = + MESHSEL. Holds the heavy build lock
# (no WSL / PC build meanwhile), waits while any ps2EntryRunner.exe is alive, while a big game process runs, or with
# < 8 GB free RAM / commit. usage: bash port/shufuse/pcrun_all.sh   (VARS to override the arms)
cd "$(dirname "$0")/../.."
source port/hw/build_lock.sh
build_lock_wait "perf-shufuse (PC replay proof)" 14400 || exit 1
trap build_lock_release EXIT
CUTS="GOW_GPU_CUT_ATNEVER=1 GOW_GPU_CUT_KEYS=1 GOW_GPU_CUT_MESHSEL=1 GOW_GPU_IMGHASH=1"
pcfree() { powershell -NoProfile -c '$o=Get-CimInstance Win32_OperatingSystem; $g=Get-Process | Where-Object { $_.WorkingSet64 -gt 1.5GB -and $_.Name -notmatch "^(Memory Compression|vmmem|vmmemWSL|MsMpEng|chrome|claude.*|node|Code|ps2EntryRunner)$" } | Select-Object -First 1 -ExpandProperty Name; "{0} {1} {2}" -f [int]($o.FreePhysicalMemory/1MB), [int]($o.FreeVirtualMemory/1MB), $g' | tr -d '\r'; }
IFS=';' read -ra ARMS <<< "${VARS:-base:$CUTS;fuse:$CUTS GOW_GPU_CUT_SHUFFUSE=1}"  # VARS: arms "tag:env words", separated by ;
for v in "${ARMS[@]}"; do
  t=${v%%:*}; e=${v#*:}
  while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do sleep 20; done
  while :; do
    read ram com game <<< "$(pcfree)"
    [ -z "$game" ] && [ "$ram" -ge 8 ] && [ "$com" -ge 8 ] && break
    echo "$(date +%T) wait: RAM $ram GB commit $com GB game '${game}'"; sleep 600
  done
  echo "=== $t ($e) $(date +%T) RAM $ram commit $com"
  python -I -u port/shufuse/pcrun.py $t $e || { echo "STOP rc $?"; exit 1; }
done
echo PCRUN_DONE
