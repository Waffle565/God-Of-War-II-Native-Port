#!/usr/bin/env bash
# gpu-wk: interleaved GSWorker time runs of two builds. usage: ab.sh <tag> <binA dir> <binB dir> <pairs> [ENV=V ...]
cd "$(dirname "$0")/../.."
t=$1; A=$2; B=$3; N=$4; shift 4
for i in $(seq 1 $N); do
  BIN="$PWD/port/wk/$A" bash port/wk/prof.sh ${t}A$i time "$@" | sed "s/^/${t}A$i /"
  BIN="$PWD/port/wk/$B" bash port/wk/prof.sh ${t}B$i time "$@" | sed "s/^/${t}B$i /"
done
echo AB_DONE
