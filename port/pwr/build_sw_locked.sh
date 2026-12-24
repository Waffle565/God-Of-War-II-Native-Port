#!/usr/bin/env bash
# gow2-pwr: port/pwr/build_sw.sh under the master build lock (heavy), only with >= 10 GB free in WSL (JOBS 1 there);
# build_sw.sh drops the page cache after. usage (Git Bash): bash port/pwr/build_sw_locked.sh update_pwr1
set -e
source "/c/Users/lovas/Claude/God Of War II/port/hw/build_lock.sh"
build_lock_wait "pwr-dyn (Switch build $1)" 14400 || exit 1
trap build_lock_release EXIT
free=$(MSYS_NO_PATHCONV=1 wsl.exe -u root -- free -g | awk '/^Mem:/{print $7}' | tr -d '\r')
[ "${free:-0}" -ge 10 ] || { echo "WSL available ${free} GB < 10, stop"; exit 1; }
MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/pwr/build_sw.sh" "$1"
tail -6 "/c/Users/lovas/Claude/God Of War II/port/pwr/build_$1.log"
