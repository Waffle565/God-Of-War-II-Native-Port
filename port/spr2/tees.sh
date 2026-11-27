#!/usr/bin/env bash
# gpu-spr2: copy of port/spr/ (paths -> port/spr2, run names s2*, tees tee_s2*)
# gpu-spr: fight tees on a quiet PC under one PC lock: tee_s2<TAG>3 = RAWCPU=1 (sprites / lines on), tee_s2<TAG>0 = the same
# with GOW_GPU_MESH_PARTP=0, tee_s2<TAG>6 = without RAWCPU. usage: PCBIN=bin2 TAG=c tees.sh [stages, default 306]
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/spr2/${PCBIN:-bin2}"
source port/hw/pc_lock.sh; pc_lock_wait "gpu-spr2 (tees)" 14400 || exit 1; trap pc_lock_release EXIT
M=0x3FFF35; T=${TAG:-c}; S=${1:-306}
case $S in *3*) bash port/gen/tee.sh tee_s2${T}3 $M GOW_GS_HW_RAWCPU=1 GOW_EE_PACE_STEPS=64; echo t3 done;; esac
case $S in *0*) bash port/gen/tee.sh tee_s2${T}0 $M GOW_GS_HW_RAWCPU=1 GOW_GPU_MESH_PARTP=0 GOW_EE_PACE_STEPS=64; echo t0 done;; esac
case $S in *6*) bash port/gen/tee.sh tee_s2${T}6 $M GOW_EE_PACE_STEPS=64; echo t6 done;; esac
echo TEES_DONE
