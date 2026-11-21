#!/usr/bin/env bash
# gameplay sound A/B (docs/iop-native.md): Skip Cutscenes, New Game, walk + attacks; LIBSD trace + PCM
# usage: sndgp.sh <bin dir> <name> <secs> [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN=$1; NAME=$2; SECS=$3; shift 3
D="$ROOT/port/iopnat/$NAME"; rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
g="15:x,22:x,30:x,35:x,40:x"
for t in $(seq 50 3 170); do
  case $(( (t / 3) % 4 )) in 0) b=lup*2;; 1) b=square*0.2;; 2) b=lleft*1;; 3) b=triangle*0.2;; esac
  g="$g,$t:$b"
done
env GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_PAD_GUION="$g" GOW_FPS_LOG=5 GOW_SND_LIBSDLOG="$W/libsd.trace" GOW_AUDIO_STATS=1 \
    GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes" \
    GOW_AUDIO_PCM="$W/audio.pcm" GOW_MC0="$W/card.ps2" "$@" "$BIN/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
trap 'kill -9 $pid 2>/dev/null' EXIT INT TERM
sleep "$SECS"
