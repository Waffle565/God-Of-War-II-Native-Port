#!/usr/bin/env bash
# gow2-meshcpu: per-draw hash tee (GOW_GPU_MESH_TEE_GPUHASH, PRESCMP over 6000-12000) under the PC lock; [tee-hash] lines
# give the first draw after which the two renderers' targets differ. usage: htee.sh <bin dir> <name> [ENV=V ...]
cd "$(dirname "$0")/../.."
B=$1; r=$2; shift 2
export PC_LOCK_POLL=${PC_LOCK_POLL:-3}; source port/hw/pc_lock.sh; pc_lock_wait "gow2-meshcpu (htee $r)" 14400 || exit 1; trap pc_lock_release EXIT
BIN="$PWD/port/meshcpu/$B" bash port/gen/run.sh "$r" ${SECS:-430} GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE=1 \
  GOW_GPU_MESH_TEE_SHOTS=${RANGE:-6000-12000} GOW_GPU_MESH_TEE_PRESCMP=1 GOW_GPU_MESH_TEE_GPUHASH=1 GOW_GPU_MESH_TEE_HASHSKIP=8 GOW_EE_PACE_STEPS=64 "$@" > /dev/null 2>&1
D=port/gen/runs/$r
echo "== $r: differing presents $(grep -c '^\[tee-pres\] p=' $D/run.log), hash mismatches $(grep -c 'first mismatch' $D/run.log)"
grep '^\[tee-pres\]' $D/run.log | head -20 | cut -c1-200
python port/cmp3/hashcls.py $D/run.log | tail -15
[ -n "${KEEP:-}" ] || rm -f $D/*.ppm
