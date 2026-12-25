#!/usr/bin/env bash
# gow2-lock2: one fight tee under the PC lock with PC_LOCK_SLOTS=2. usage: ctee.sh <name> [ENV=V ...]
cd "/c/Users/lovas/Claude/God Of War II"
r=$1; shift
export PC_LOCK_SLOTS=2 PC_LOCK_POLL=3 BIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fix3"
source port/hw/pc_lock.sh; pc_lock_wait "gow2-lock2 (ctee $r)" 14400 || exit 1; trap pc_lock_release EXIT
echo "$r start $(date +%T) slots: $(pc_lock_holders | tr '\n' ' ')"
bash port/gen/tee.sh $r 0x3FFF35 GOW_EE_PACE_STEPS=64 "$@"
grep "gow2-fps" port/gen/runs/$r/run.log | tail -2
echo "$r end $(date +%T)"
