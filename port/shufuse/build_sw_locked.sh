#!/usr/bin/env bash
# gswb: port/shufuse/build_sw.sh under the master build lock, only with >= 10 GB free in WSL and >= 6 GB free in Windows
# usage (Git Bash): bash port/shufuse/build_sw_locked.sh update_shufuse1
set -e
source "/c/Users/lovas/Claude/God Of War II/port/hw/build_lock.sh"
build_lock_wait "perf-shufuse (Switch build $1)" 14400 || exit 1
trap build_lock_release EXIT
free=$(MSYS_NO_PATHCONV=1 wsl.exe -u root -- free -g | awk '/^Mem:/{print $7}' | tr -d '\r')
[ "${free:-0}" -ge 10 ] || { echo "WSL available ${free} GB < 10, stop"; exit 1; }
wf=$(powershell.exe -NoProfile -Command "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r')
echo "free: WSL ${free} GB, Windows ${wf} GB"
[ "${wf:-0}" -ge 6 ] || { echo "Windows free ${wf} GB < 6, stop"; exit 1; }
MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/shufuse/build_sw.sh" "$1" "${2:-gow2-shufuse}"
tail -6 "/c/Users/lovas/Claude/God Of War II/port/shufuse/build_$1.log"
