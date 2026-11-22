#!/usr/bin/env bash
# gpu-wk: one PC run (port/wk/run.sh) + tools/prof/linesamp.exe on GSWorker. usage: prof.sh <name> <mode> [ENV=V ...]
# mode samp: line-level samples over the fight (t 200-310 s); mode time: GSWorker CPU time only (no sampling) over
# gameplay (t 168-188 s) and the fight (t 200-320 s) -> ms/f with the [gow2-fps] frames (wkms.py)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
r=$1; mode=$2; shift 2
M="GOW_GPU_MESH=${MASK:-0x3FFF35} GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1"  # (the Switch runtime sets the last two)
# max 1 game instance on the PC: wait (up to 60 min) for another agent's run to end
for i in $(seq 1 720); do tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner || break; sleep 5; done
tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner && { echo "a game instance is still running, stop"; exit 1; }
rm -f "$ROOT/port/wk/runs/$r/winpid"; BIN="${BIN:-$ROOT/ext/PS2Recomp-wk/out/build/ps2xRuntime/RelWithDebInfo}" bash port/wk/run.sh "$r" ${SECS:-330} $M "$@" > /dev/null 2>&1 &
rp=$!
D="$ROOT/port/wk/runs/$r"
pid=""; for i in $(seq 1 30); do sleep 1; pid=$(cat "$D/winpid" 2>/dev/null); [ -n "$pid" ] && break; done; S="$(cygpath -w "$ROOT/tools/prof/linesamp.exe")"
if [ "$mode" = samp ]; then
  "$ROOT/tools/prof/linesamp.exe" $pid 195 110 GSWorker "$(cygpath -w "$D/samp.txt")" 70 &
else
  LINESAMP_RATE=0 "$ROOT/tools/prof/linesamp.exe" $pid 165 20 GSWorker "$(cygpath -w "$D/time_g.txt")" &
  LINESAMP_RATE=0 "$ROOT/tools/prof/linesamp.exe" $pid 197 120 GSWorker "$(cygpath -w "$D/time_f.txt")" &
fi
wait $rp; wait
python port/wk/wkms.py "$D"
