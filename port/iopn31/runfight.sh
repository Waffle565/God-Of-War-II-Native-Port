#!/usr/bin/env bash
# gow2-iopn31: the console's 1b phase (debug save + pad-script fight, r1/run1b/env.txt) on the PC, silent, with a copy
# of the test card. usage: runfight.sh <bin dir> <name> <secs> [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN=$1; NAME=$2; SECS=$3; shift 3
D="$ROOT/port/iopn31/runs/$NAME"; rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
cp "$ROOT/port/hw/con1/hw_test.mcd" "$D/card.mcd"
G=$(grep '^GOW_PAD_GUION=' "$ROOT/port/iopn31/r1/run1b/env.txt" | tr -d '\r')
env GOW_AUDIO_OUT=0 GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 "$G" GOW_DEBUG_SAVE=60 GOW_FPS_LOG=5 GOW_AUDIO_STATS=1 PS2X_IOP_NATIVE_STATS=1 \
    GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes" \
    GOW_MC0="$W\card.mcd" "$@" "$BIN/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
sleep 2; wp=$(cat /proc/$pid/winpid 2>/dev/null)
trap '[ -n "$wp" ] && taskkill //PID $wp //F >/dev/null 2>&1; kill -9 $pid 2>/dev/null; rm -f "$D/card.mcd"' EXIT INT TERM
sleep "$SECS"
