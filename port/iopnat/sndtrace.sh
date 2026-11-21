#!/usr/bin/env bash
# LIBSD call trace of one build (docs/iop-native.md): title -> New Game -> scenes for <secs>, minimized, killed by PID.
# usage: port/iopnat/sndtrace.sh <bin dir> <name> <secs> [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN=$1; NAME=$2; SECS=$3; shift 3
D="$ROOT/port/iopnat/$NAME"; rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
env GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_PAD_GUION="15:x,22:x" GOW_SND_LIBSDLOG="$W\libsd.trace" \
    GOW_AUDIO_PCM="$W\audio.pcm" GOW_MC0="$W\card.ps2" "$@" "$BIN/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
trap 'kill -9 $pid 2>/dev/null' EXIT INT TERM
sleep "$SECS"
