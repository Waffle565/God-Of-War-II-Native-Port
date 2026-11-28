#!/usr/bin/env bash
# gow2-meshcpu: htee variants in sequence (hretry.sh: route-flake retry). usage: hseq.sh <bin> "<name> ENV=V ..." ...
cd "$(dirname "$0")/../.."
B=$1; shift
for spec in "$@"; do set -- $spec; n=$1; shift; bash port/meshcpu/hretry.sh $B $n "$@"; done
echo HSEQ_DONE
