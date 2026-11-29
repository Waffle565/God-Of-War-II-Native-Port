#!/usr/bin/env bash
# gow2-fullcheck5: one RHOD50 port run under the PC lock (load flow of hangrep.sh) with extra env, for the VIF1 hang.
# usage: port/fullcheck/h50dbg.sh <run name> <secs> [ENV=VALUE ...]  -> runs/<run name>/ ; FCBIN as run_port.sh
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
N=$1; S=$2; shift 2
G='48:ldown,50:x,54:x,78:lup*3,82:square*0.2,83:square*0.2,84:square*0.2,85:triangle*0.4,87:lleft*2,90:square*0.2,91:square*0.2,92:triangle*0.4,94:x*0.2,95:lright*2,98:square*0.2,99:square*0.2,100:triangle*0.4'
C='62,64,66,68,70,72,74,76,81,86,93,99,104'
PC_LOCK_POLL=${PC_LOCK_POLL:-5} pc_lock_wait "gow2-fullcheck5 (RHOD50 debug $N)" 14400 || exit 9
trap 'pc_lock_release' EXIT
D="$PWD/port/fullcheck/runs/$N"
CARD_FROM=port/fullcheck/cards/st_RHOD50.ps2 timeout $((S+60)) bash port/fullcheck/run_port.sh "$D" "$S" "$G" "$C" GOW_VIF_BADDUMP="$(cygpath -w "$D")\bad.bin" "$@" | tail -1
echo "unhandled: $(grep -c 'unhandled VIFcode' "$D/run.log")"
