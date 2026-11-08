#!/usr/bin/env bash
# A runner instance without the pad capture handling of tools/pad_run.sh (it never touches disc/gow_pad_test_*.ppm, so it
# can run next to a pad_run.sh capture run): window minimized without focus, log to port/<name>.log, killed after
# <seconds> or earlier once the log matches <stop regex> (optional, e.g. a replay's summary line).
# usage: tools/vu1/run_quiet.sh <seconds> <name> <runner exe> "<stop regex or empty>" [ENV=VALUE ...]
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
secs=$1; name=$2; exe=$3; stop=$4; shift 4
cd "$ROOT/disc"
env GOW_WINDOW_BACKGROUND=1 GOW_FPS_LOG=${GOW_FPS_LOG:-5} "$@" "$exe" "$(cygpath -w "$PWD/SCUS_974.81")" > "$ROOT/port/$name.log" 2>&1 &
pid=$!
for ((t = 0; t < secs; t += 2)); do
    sleep 2
    kill -0 "$pid" 2>/dev/null || break
    if [ -n "$stop" ] && grep -Eq "$stop" "$ROOT/port/$name.log"; then sleep 1; break; fi
done
kill -9 "$pid" 2>/dev/null # only this runner
wait 2>/dev/null
echo "log: port/$name.log"
