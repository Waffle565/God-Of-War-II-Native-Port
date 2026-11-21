#!/usr/bin/env bash
# gow2-gpu21 (copy of gpu18, copy of gpu16, copy of gpu15, copy of gpu13, copy of gpu8, copy of port/gpu7/run.sh): one PC run (silent, background window): title -> New Game -> scenes / intro movie -> combat tutorial
# -> arena fights (blind pad script, no Skip Cutscenes). usage: run.sh <name> <secs> [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NAME=$1; SECS=$2; shift 2
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
D="$ROOT/port/gpu21/runs/$NAME"; rm -rf "$D"; mkdir -p "$D"; cd "$D"
W="$(cygpath -w "$D")"
g="15:x,22:x,30:x,35:x,40:x"
END=${PAUSE_AT:-$((SECS - 10))}  # PAUSE_AT=<s>: Start at that time (pause menu: a still scene), no more inputs
for t in $(seq 50 3 $((END - 3))); do
  case $(( (t / 3) % 4 )) in 0) b=lup*2;; 1) b=square*0.2;; 2) b=lleft*1;; 3) b=triangle*0.2;; esac
  g="$g,$t:$b"
done
[ -n "${PAUSE_AT:-}" ] && g="$g,$PAUSE_AT:start*0.2"
env GOW_PC_NOPAD=1 GOW_AUDIO_OUT=0 GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_PAD_GUION="$g" GOW_FPS_LOG=5 \
    GOW_MC0="$W\card.ps2" "$@" "${BIN:-$ROOT/port/gpu21/bin}/ps2EntryRunner.exe" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$D/run.log" 2>&1 &
pid=$!
sleep 2; wp=$(cat /proc/$pid/winpid 2>/dev/null)
trap '[ -n "$wp" ] && taskkill //PID $wp //F >/dev/null 2>&1; kill -9 $pid 2>/dev/null' EXIT INT TERM
sleep "$SECS"
