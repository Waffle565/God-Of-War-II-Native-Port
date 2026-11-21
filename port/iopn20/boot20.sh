#!/usr/bin/env bash
# gow2-iopn20: a short boot run with the SMPD boot dump + IOP trace; usage: boot18.sh <bin dir> <tag> [secs] [ENV=VALUE ...]
set -u
D="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$D/../.." && pwd)"
BIN="$D/$1"; TAG=$2; SECS=${3:-45}; shift 3
R="$D/runs/$TAG"; rm -rf "$R"; mkdir -p "$R"; cd "$R"; W="$(cygpath -w "$R")"
env GOW_AUDIO_OUT=0 GOW_WINDOW_BACKGROUND=1 GOW_SMPD_BOOT_DUMP="$W/boot.dump" PS2X_IOP_NATIVE_STATS=1 GOW_MC0="$W/card.ps2" "$@" \
    "$BIN/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$R/run.log" 2>&1 &
pid=$!
trap 'kill -9 $pid 2>/dev/null' EXIT INT TERM
sleep "$SECS"
