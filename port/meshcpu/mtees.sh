#!/usr/bin/env bash
# gow2-meshcpu (copy of port/spr2/mtees.sh, exe port/meshcpu/bin): fight tees under one PC lock, one per spec "<tee name> ENV=.. ENV=.." (mesh mask = the Switch default's).
# usage: PCBIN=bin3 mtees.sh "tee_s2m1 GOW_GS_HW_MIP=1" "tee_s2m0 GOW_GS_HW_MIP=0" ...
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/meshcpu/${PCBIN:-bin}"
source port/hw/pc_lock.sh; pc_lock_wait "gow2-meshcpu (mtees)" 14400 || exit 1; trap pc_lock_release EXIT
for spec in "$@"; do set -- $spec; N=$1; shift; bash port/gen/tee.sh $N 0x3FFF35 GOW_EE_PACE_STEPS=64 "$@"; echo "$N done"; done
echo MTEES_DONE
