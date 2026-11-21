#!/usr/bin/env bash
# gow2-iopn13: shadow (oracle) and native sndgp runs of one PC binary, in parallel (no PCM; runs in port/iopn13/runs)
# usage: pair13.sh <bin dir under port/iopn13> <tag> [secs]
set -u
D="$(cd "$(dirname "$0")" && pwd)"
BIN="$D/$1"; TAG=$2; SECS=${3:-195}
mkdir -p "$D/runs"
bash "$D/sndgp13.sh" "$BIN" "${TAG}_shadow" "$SECS" GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 PS2X_IOP_NATIVE_STATS=1 &
p1=$!
sleep 20
bash "$D/sndgp13.sh" "$BIN" "${TAG}_nat" "$SECS" PS2X_IOP_NATIVE_STATS=1 &
p2=$!
trap 'kill $p1 $p2 2>/dev/null' INT TERM
wait $p1 $p2
echo PAIR_DONE
