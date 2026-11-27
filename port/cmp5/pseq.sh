#!/usr/bin/env bash
# gow2-cmp5: PCSX2 reference sequences under the machine-wide PC run lock, one after the other.
# usage: port/cmp5/pseq.sh <run> <card> "<steps>" [<run> <card> "<steps>" ...]   (pcsx2seq.py steps)
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
pc_lock_wait "gow2-cmp5 (pcsx2 seq)" 3600 || exit 1
trap 'pc_lock_release' EXIT INT TERM
while [ $# -ge 3 ]; do
  timeout 400 python -I port/pcsx2cmp/pcsx2seq.py "$1" "$2" "$3" | tail -4
  shift 3
done
echo PSEQ_DONE
