#!/bin/bash
# perf-texself (2026-12-28): copy of port/gpunext/census_run.sh (CENSUS_BIN default ../texself/bin). usage: bash port/texself/census_run.sh <tag> [env words]
# on con_spir38 K=3, Switch settings (port/gpucensus/census.py). Heavy build lock + PC gate + gradle wait + RAM >= 6 GB.
# usage: bash port/gpunext/census_run.sh <tag> [extra env words...]   (env CENSUS_BIN relative to port/gpucensus)
cd "$(dirname "$0")/../.."
powershell -NoProfile -c "(Get-Process -Id $(cat /proc/$$/winpid)).PriorityClass = 'BelowNormal'" || true   # children inherit below-normal
source port/hw/build_lock.sh; source port/comb11/pcgate.sh; source port/comb12/gradle_wait.sh
build_lock_wait "perf-texself (PC census replay)" 14400 || exit 1
trap build_lock_release EXIT
while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do sleep 20; done
pc_gate; gradle_wait
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r")
[ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
tag=$1; shift
echo "=== $tag ($*) $(date +%T)"
CENSUS_BIN=${CENSUS_BIN:-../texself/bin} GOW_GPU_IMGHASH=1 python -I -u port/gpucensus/census.py "$tag" GOW_GPU_IMGHASH=1 "$@" || { echo "STOP rc $?"; exit 1; }
echo CENSUS_DONE
