#!/usr/bin/env bash
# gow2-meshcpu: wait for the given pid, then run seq.sh with the args
cd "$(dirname "$0")/../.."
while kill -0 $1 2>/dev/null; do sleep 30; done
shift; bash port/meshcpu/seq.sh "$@"
