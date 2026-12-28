#!/usr/bin/env bash
# perf-gpunext: copy of port/comb12/build_sw_locked.sh. comb12: port/gpunext/build_sw.sh under the master build lock, after the PC gate (no BeamNG, >= 8 GB free), no
# ps2EntryRunner alive (no PC replay during a WSL build), >= 10 GB free in WSL and >= 6 GB in Windows.
# usage (Git Bash): bash port/comb12/build_sw_locked.sh <update name>
set -e
G="/c/Users/lovas/Claude/God Of War II"
source "$G/port/comb11/pcgate.sh"; pc_gate
source "$G/port/comb12/gradle_wait.sh"; gradle_wait
source "$G/port/hw/build_lock.sh"
build_lock_wait "perf-gpunext (Switch build $1 MODE=${MODE:-USE})" 14400 || exit 1
trap build_lock_release EXIT
while tasklist 2>/dev/null | grep -qi ps2EntryRunner; do echo "$(date +%T) a ps2EntryRunner is alive: wait"; sleep 60; done
free=$(MSYS_NO_PATHCONV=1 wsl.exe -u root -- free -g | awk '/^Mem:/{print $7}' | tr -d '\r')
[ "${free:-0}" -ge 10 ] || { echo "WSL available ${free} GB < 10, stop"; exit 1; }
wf=$(powershell.exe -NoProfile -Command "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r')
echo "free: WSL ${free} GB, Windows ${wf} GB"
[ "${wf:-0}" -ge 6 ] || { echo "Windows free ${wf} GB < 6, stop"; exit 1; }
MSYS_NO_PATHCONV=1 wsl.exe -u root -- env MODE=${MODE:-USE} PGO_DIR=${PGO_DIR:-} bash "/mnt/c/Users/lovas/Claude/God Of War II/port/gpunext/build_sw.sh" "$1"
tail -6 "$G/port/gpunext/build_$1.log"
