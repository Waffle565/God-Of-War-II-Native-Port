#!/usr/bin/env bash
# gsw-lot1: port/gsl1/build_sw.sh (WSL) under port/hw/build_lock.sh. usage (Git Bash): bash port/gsl1/sw.sh <update name>
cd "$(dirname "$0")/../.."
source port/hw/build_lock.sh
build_lock_wait "gsw-lot1 (switch $1)" 14400 || exit 1
trap build_lock_release EXIT
MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/port/gsl1/build_sw.sh" "$1"
tail -6 "port/gsl1/build_$1.log"
