#!/bin/bash
# cpu2-gen: sess_gen.sh with ARMS (default "on off"): one arm per console hold (8 runs took ~19 min each with the
# install / pull / restore, > the 1.5 h hold cap), e.g. ARMS=off for the second hold. sess_gen.sh itself is unchanged.
# cpu2 PGO GEN session (port/cpu2/README.md): ONE console session on update_cpu2gen (PS2X_PGO=GEN), handheld, FTP, one lock
# hold (console script port/comb10/console_hw_c10.sh = console_hw_pgo.sh + session lock: after every run the .gcda are
# pulled to <run>/pgo and deleted from the SD; the default is restored and its md5 read back; nothing is installed as the
# default). Every route runs twice: arm ON (all new flags on) and arm OFF (all off), so the merged profile trains both the
# items' code and the paths they replace (the control = the same USE package with the flags off).
# Routes: F1 = the sw-ab3 fight (phase 1x, hw_test.mcd pad-script save), F2 = the CMBT11 arena (Load + 180 s, the stay
# attacks), R = RHOD50 Load + 150 s (gameplay + the Zeus in-engine cutscene), X = BOG80 Load + 150 s (exploration).
# START ONLY ON THE COORDINATOR'S GO (after sw-clk3's queue). Waits for a free lock (QGAP s) and the GEN build's EXIT 0.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
ON="${ARM_ON:-GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1}"
OFF="${ARM_OFF:-}"
B=port/cpu2/build_update_cpu2gen.log
grep -q "^EXIT 0" $B 2>/dev/null && grep -q BUILD_DONE $B || { echo "GEN build not done"; exit 1; }
t0=$(date +%s); free0=-1
while :; do
  [ $(( $(date +%s) - t0 )) -ge "${MAXW:-36000}" ] && { echo "QUEUE TIMEOUT: not started"; exit 1; }
  if [ -f "$L" ]; then free0=-1; else [ $free0 -lt 0 ] && free0=$(date +%s); fi
  [ $free0 -ge 0 ] && [ $(( $(date +%s) - free0 )) -ge "${QGAP:-180}" ] && break
  sleep 5
done
lock_take "$L" "cpu-cut1 $(date '+%Y-%m-%d %H:%M') (cpu2 PGO GEN: F1 F2 R X x ON / OFF)" >/dev/null || { echo "lock taken by someone else"; exit 1; }
export SESS_TOKEN="$LOCK_TOKEN"
trap 'lock_release "$L"' EXIT
trap 'exit 1' TERM INT
export CONSOLE_HW="$PWD/port/comb10/console_hw_c10.sh" UPD=update_cpu2gen
C=$PWD/port/fullcheck/cards
s0=$(date +%s); echo "session lock taken $(date '+%H:%M')"
for arm in ${ARMS:-on off}; do
  [ $arm = on ] && E="$ON" || E="$OFF"
  bash port/cpu2/runcon.sh f1_$arm "1x" "" "GOW_PGO_DUMP_AT=150,300 $E"
  LOAD_STAY=180 MIG_SRC="$C/st_CMBT11.ps2" bash port/cpu2/runcon.sh f2_$arm "3" "GOW_PGO_DUMP_AT=100,250 $E"
  LOAD_STAY=150 MIG_SRC="$C/st_RHOD50.ps2" bash port/cpu2/runcon.sh r_$arm "3" "GOW_PGO_DUMP_AT=100,220 $E"
  LOAD_STAY=150 MIG_SRC="$C/st_BOG80.ps2" bash port/cpu2/runcon.sh x_$arm "3" "GOW_PGO_DUMP_AT=100,220 $E"
done
echo "GEN done $(date '+%H:%M') ($(( $(date +%s) - s0 )) s): $(grep -h '^pgo:' port/cpu2/*_on.log port/cpu2/*_off.log 2>/dev/null | sed 's/ (.*//' | tr '\n' ',')"
echo "merge: MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash '/mnt/c/Users/lovas/Claude/God Of War II/port/cpu2/merge.sh' /mnt/c/Users/lovas/Claude/God\\ Of\\ War\\ II/port/cpu2/{f1,f2,r,x}_{on,off}"
echo SESS_DONE
