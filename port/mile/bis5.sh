#!/usr/bin/env bash
# gpu-mile2: tee bisection runs, shots 9000-11000 (41), one run at a time. usage: bis5.sh <name> <mask> [ENV=V ...]
cd "$(dirname "$0")/../.."
n=$1; m=$2; shift 2
SHOTS=$(seq -s, 9000 50 11000) bash port/gen/tee.sh "$n" "$m" "$@"
