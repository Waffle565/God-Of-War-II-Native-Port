#!/usr/bin/env bash
# gpu-sh14: one PC fight run of port/sh14/<bin> (default env of the checks: mesh 0x3FFF35, worker on) + extra env. usage: pcrun.sh <name> <secs> [ENV=..]
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/sh14/${PCBIN:-bin}"
N=$1; T=$2; shift 2
bash port/gen/run.sh "$N" "$T" GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 "$@"
