#!/usr/bin/env bash
# gow2-shuf: one PC fight run (port/gen/run.sh: title -> arena fights, silent, background window) of port/shuf/bin under
# the PC lock. usage: pcrun.sh <name> <secs> [ENV=V ...]   (run dir port/gen/runs/<name>)
#        TEE=1 pcrun.sh <name> - [ENV=V ...]               (port/gen/tee.sh <name> 0x3FFF35 ...: same-frame tee + teediff)
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/shuf/bin" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
source port/hw/pc_lock.sh; pc_lock_wait "gow2-shuf (${1})" 14400 || exit 1; trap pc_lock_release EXIT
n=$1; s=$2; shift 2
if [ -n "${TEE:-}" ]; then bash port/gen/tee.sh "$n" 0x3FFF35 GOW_EE_PACE_STEPS=64 "$@"
else bash port/gen/run.sh "$n" "$s" "$@"; fi
echo "PCRUN_DONE $n"
