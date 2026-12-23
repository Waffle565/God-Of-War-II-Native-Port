#!/usr/bin/env bash
# gow2-comb10: PC check queue of the console candidate update_comb10 (ext gow2-comb10 = gow2-comb9 6dde917 + gow2-iopnat3
# 071a72c + gow2-snd 8a2d5ea + gow2-pgo 466b2a7 + gow2-ppart e7a1291 + a09a0fe: GOW_CD_NATIVE=1 and GOW_VU1PKT_PARTKEYS /
# PARTEEXP on by default on the Switch only). = port/comb9/pcq.sh steps 1-5 (same commands, same pass criteria: see
# port/comb8/pcq.sh) on comb10's own PC exe, with the Switch defaults set by env here (the PC defaults stay off):
# GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 on every step; step 5 (fullcheck) with GOW_CD_NATIVE=2
# (check mode: every read redone on the old path, compared; [cd-native] ... bad 0 in every item log).
# PGO is not on the PC (compiler-only change, MSVC; its evidence is the console KCHECK on the PGO build).
#  1. tees (RAWCPU / not) 121 / 0, VCHK=3 + SETCHK bad 0, VCHK=4 bad 0, menu tee 0 differing (port/comb4/gapseq.sh)
#  2. level tees PEGA50 / BOG80 0 differing
#  3. 989snd shadow (6 items) 0 mismatches; 4. SMPD shadow (5 items) 0 mismatches (iopnat3's loader error paths + snd)
#  5. fullcheck --redo 8 items: PEGA10 / PEGA35 must PASS now (iopnat3), no IRXCODE, RHOD50 / Zeus the known DIFF only.
#     Own fullcheck folder FC_OUT=port/comb10/fc (state / runs / shots / report), so it can run beside comb8's suite.
# Rules: every game run through port/hw/pc_lock.sh (the scripts below take it), GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1,
# GOW_WINDOW_BACKGROUND=1 (no focus stealing). Exe port/comb10/bin (bash port/comb10/seed.sh; bash port/comb10/pcbuild.sh).
# Outputs port/comb10/pcq_<step>.out; ONLY="1 2 ..." picks steps; runs port/comb4/runs/c10*, port/gen/runs/c4c10*.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1
# PC manager 2026-12-23: no game run starts while Windows free RAM < 5 GB (port/hw/pc_lock.sh PC_LOCK_MINRAM_GB), runs at
# BelowNormal (lowprio.ps1 on ps2EntryRunner from a comb10 folder while this queue runs)
export PC_LOCK_MINRAM_GB=5
M=port/comb10/pcq.on; touch $M; trap 'rm -f $M' EXIT
powershell -NoProfile -WindowStyle Hidden -File port/comb10/lowprio.ps1 -Marker "$(cygpath -m "$PWD/$M")" > /dev/null 2>&1 &
F=port/fullcheck; O=port/comb10
S=${ONLY:-1 2 3 4 5}
[ -f $O/bin/ps2EntryRunner.exe ] || { echo "no $O/bin/ps2EntryRunner.exe: bash port/comb10/pcbuild.sh first"; exit 1; }
rm -rf $F/bin_comb10; mkdir -p $F/bin_comb10; cp $O/bin/ps2EntryRunner.exe $F/bin_comb10/
export FCBIN="$PWD/$F/bin_comb10"
ITEMS5='^(level:PEGA10|level:PEGA50|level:RHOD50|boss:Colossus_of_Rhodes|boss:Zeus_Blade_of_Olympus|level:ATLAS235|level:PEGA35|tee:SPIR40)$'
has() { [[ " $S " == *" $1 "* ]]; }
has 1 && GAP_MAX=${GAP_MAX:-240} TAG=c10 PCBIN=../comb10/bin bash port/comb4/gapseq.sh "3 6 2 5 m" > $O/pcq_1.out 2>&1
if has 2; then for L in PEGA50 BOG80; do
  TEE_SECS=200 nice -n 19 python -u port/comb4/lrun.py c10_tee_$L $L tee; sleep 120
done > $O/pcq_2.out 2>&1; fi
has 3 && python -u port/comb4/shchk.py c10snd '^(level:PEGA10|level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 > $O/pcq_3.out 2>&1
has 4 && python -u port/comb4/shchk.py c10smpd '^(level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 > $O/pcq_4.out 2>&1
if has 5; then
  mkdir -p $O/fc
  GOW_CD_NATIVE=2 FC_OUT=$O/fc nice -n 19 python -u $F/fullcheck.py run --redo --only "$ITEMS5" > $O/pcq_5.out 2>&1
  FC_OUT=$O/fc python -u $F/fullcheck.py report > /dev/null
  grep -ah "\[cd-native" $O/fc/runs/*/run.log | sort | uniq -c | sort -rn | head -20 > $O/pcq_5cd.out
fi
echo PCQ_DONE
