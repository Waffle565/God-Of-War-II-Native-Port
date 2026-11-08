#!/usr/bin/env bash
# Scripted test run of the PC build (docs/testing.md): the window opens minimized without focus
# (GOW_WINDOW_BACKGROUND=1), GOW_PAD_TEST=1 drives pad 1 from GOW_PAD_GUION, the frames at GOW_PAD_CAPTURAS are
# written as port/<name>/gow_pad_test_<n>.png, the log goes to port/<name>.log.
# usage: tools/pad_run.sh <seconds> <name> [ENV=VALUE ...]   e.g. GOW_PAD_GUION=40:x GOW_PAD_CAPTURAS=30,50
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
secs=$1; name=$2; shift 2
# GOW_RUNDIR=<dir>: private cwd for the run (the runner writes its captures / dumps into the cwd), so parallel agents
# runs do not mix (default disc/)
RUNDIR="${GOW_RUNDIR:-$ROOT/disc}"
mkdir -p "$RUNDIR" && cd "$RUNDIR"
rm -f gow_pad_test_*.ppm
R="${GOW_RUNNER:-$ROOT/ext/PS2Recomp/out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe}"
env GOW_WINDOW_BACKGROUND=1 GOW_PAD_TEST=1 GOW_FPS_LOG=${GOW_FPS_LOG:-5} "$@" "$R" "$(cygpath -w "$ROOT/disc/SCUS_974.81")" > "$ROOT/port/$name.log" 2>&1 &
pid=$!
sleep "$secs"
kill -9 "$pid" 2>/dev/null  # only this runner: never kill by image name (other tests may be running)
wait 2>/dev/null
mkdir -p "$ROOT/port/$name"
for f in gow_pad_test_*.ppm; do
    [ -f "$f" ] && python -I "$ROOT/tools/ppm2png.py" "$f" "$ROOT/port/$name/${f%.ppm}.png" && rm -f "$f"
done
echo "log: port/$name.log  shots: port/$name/"
