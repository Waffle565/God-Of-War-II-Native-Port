#!/usr/bin/env bash
# gow2-cmp2: tee without RAWCPU repeated on a given runner (nondeterminism check). usage: tee17.sh <bin dir> <name prefix> <n> [ENV..]
cd "$(dirname "$0")/../.."
B=$1; P=$2; N=$3; shift 3
waitfree() { while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done; }
for i in $(seq 1 $N); do
  free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
  waitfree
  BIN="$PWD/$B" bash port/gen/tee.sh ${P}$i 0x3FFF35 GOW_EE_PACE_STEPS=64 "$@"
done
echo ALL_DONE
