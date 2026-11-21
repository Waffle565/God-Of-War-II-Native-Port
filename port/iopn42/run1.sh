#!/usr/bin/env bash
# gow2-iopn42 (from iopn26): one sndgp gameplay run (silent), optional CPU affinity mask (hex, 0 = none), no LIBSD trace unless TRACE=1
# usage: run1.sh <bin dir> <name> <secs> <affinity> [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN=$1; NAME=$2; SECS=$3; AFF=$4; shift 4
D="$ROOT/port/iopn42/runs/$NAME"; rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
g="15:x,22:x,30:x,35:x,40:x"
for t in $(seq 50 3 170); do
  case $(( (t / 3) % 4 )) in 0) b=lup*2;; 1) b=square*0.2;; 2) b=lleft*1;; 3) b=triangle*0.2;; esac
  g="$g,$t:$b"
done
TR=(); [ "${TRACE:-0}" = 1 ] && TR=(GOW_SND_LIBSDLOG="$W/libsd.trace")
env GOW_PC_NOPAD=1 GOW_AUDIO_OUT=0 GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_PAD_GUION="$g" GOW_FPS_LOG=5 GOW_AUDIO_STATS=1 PS2X_IOP_NATIVE_STATS=1 "${TR[@]}" \
    GOW_PNACH="$(cygpath -w "$ROOT/port/vu1rec/skip.pnach")" "GOW_PNACH_SECTIONS=Skip Cutscenes" \
    GOW_MC0="$W/card.ps2" "$@" "$BIN/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
sleep 2; wp=$(cat /proc/$pid/winpid 2>/dev/null)
trap '[ -n "$wp" ] && taskkill //PID $wp //F >/dev/null 2>&1; kill -9 $pid 2>/dev/null' EXIT INT TERM
if [ "$AFF" != 0 ]; then
  [ -n "$wp" ] && powershell.exe -NoProfile -Command "(Get-Process -Id $wp).ProcessorAffinity=0x$AFF" >/dev/null 2>&1
fi
sleep "$SECS"
