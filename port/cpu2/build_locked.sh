#!/usr/bin/env bash
# cpu2-gen: port/cpu2/build_bg.sh under the master build lock (heavy), only with >= 6 GB free in WSL and Windows.
# usage (Git Bash): PGO=GEN|1 bash port/cpu2/build_locked.sh <update name>
set -e
source "/c/Users/lovas/Claude/God Of War II/port/hw/build_lock.sh"
build_lock_wait "cpu2-gen (Switch build $1 PGO=${PGO:-1})" 14400 || exit 1
trap build_lock_release EXIT
free=$(MSYS_NO_PATHCONV=1 wsl.exe -u root -- free -g | awk '/^Mem:/{print $7}' | tr -d '\r')
[ "${free:-0}" -ge 6 ] || { echo "WSL available ${free} GB < 6, stop"; exit 1; }
MSYS_NO_PATHCONV=1 wsl.exe -u root -- env PGO=${PGO:-1} JOBS=${JOBS:-4} bash "/mnt/c/Users/lovas/Claude/God Of War II/port/cpu2/build_bg.sh" "$1"
tail -8 "/c/Users/lovas/Claude/God Of War II/port/cpu2/build_$1.log"
