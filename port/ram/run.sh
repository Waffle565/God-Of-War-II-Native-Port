#!/usr/bin/env bash
# gow2-ram: one PC run under the PC lock (port/fullcheck/run_port.sh, runner FCBIN default port/fullcheck/bin_ram2).
# usage: port/ram/run.sh <run name> <card .ps2 | -> <secs> <pad script | load|play> <caps> [ENV=VALUE ...] -> port/ram/runs/<name>
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
N=$1; C=$2; S=$3; G=$4; P=$5; shift 5
LOAD='48:ldown,50:x,54:x'
PLAY='78:lup*3,82:square*0.2,83:square*0.2,84:square*0.2,85:triangle*0.4,87:lleft*2,90:square*0.2,91:square*0.2,92:triangle*0.4,94:x*0.2,95:lright*2,98:square*0.2,99:square*0.2,100:triangle*0.4'
[ "$G" = load ] && G=$LOAD; [ "$G" = play ] && G="$LOAD,$PLAY"
[ "$C" = - ] && C=port/pcsx2cmp/cards/rhodes.ps2
PC_LOCK_POLL=${PC_LOCK_POLL:-5} pc_lock_wait "gow2-ram ($N)" 14400 || exit 9
trap 'pc_lock_release' EXIT
export FCBIN="${FCBIN:-$PWD/port/fullcheck/bin_ram2}"
CARD_FROM=$C timeout $((S+90)) bash port/fullcheck/run_port.sh "$PWD/port/ram/runs/$N" "$S" "$G" "$P" "$@" | tail -1
