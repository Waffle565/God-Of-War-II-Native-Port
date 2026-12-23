#!/usr/bin/env bash
# gow2-trim: PC exactness queue of ext gow2-trim (comb10 a09a0fe + the worker trims: env switches without guards, gsmf::
# mesh accessors, quadList) on its own exe port/trim/bin (bash port/trim/seed.sh; bash port/trim/pcbuild.sh).
# = port/comb10/pcq.sh steps 1-2 (same commands / pass criteria as port/comb8/pcq.sh) + comb4 checks stage 1 (CHECK /
# KEYCHK / VSTATE / chain-stream check: the trims touch gsmf::check / vstate / on's VSTATE-only g_suppress read):
#  1. port/comb4/gapseq.sh "1 3 6 2 5 m" (runs port/gen/runs/c4tr*): s1 check counters bad 0 / keychk 0 / vstate bad 0,
#     fight tees RAWCPU=1 (3) / without (6) 0 / 121 differing, VCHK=3 + SETCHK (2) and VCHK=4 (5) bad 0, menu tee (m) 0 / 12
#  2. level tees PEGA50 / BOG80 (TEE_SECS 200, port/comb4/lrun.py, runs port/comb4/runs/tr_tee_*): 0 differing shots
# Switch defaults set by env as comb10's queue: GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1.
# Rules: every game run through port/hw/pc_lock.sh (taken by checks.sh / lrun.py), GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
# GOW_WINDOW_BACKGROUND=1 (no focus stealing), low priority (nice 19). Outputs port/trim/pcq_<step>.out; ONLY="1 2".
cd "$(dirname "$0")/../.."
# gow2-trim2: coordinator hold (PC GPU needed elsewhere): wait while port/trim/pcq.hold exists
while [ -f port/trim/pcq.hold ]; do sleep 30; done
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1
O=port/trim
S=${ONLY:-1 2}
[ -f $O/bin/ps2EntryRunner.exe ] || { echo "no $O/bin/ps2EntryRunner.exe: bash port/trim/pcbuild.sh first"; exit 1; }
rm -rf port/fullcheck/bin_trim; mkdir -p port/fullcheck/bin_trim; cp $O/bin/ps2EntryRunner.exe port/fullcheck/bin_trim/
export FCBIN="$PWD/port/fullcheck/bin_trim" # (lrun.py's runner dir)
has() { [[ " $S " == *" $1 "* ]]; }
has 1 && GAP_MAX=${GAP_MAX:-60} TAG=tr PCBIN=../trim/bin nice -n 19 bash port/comb4/gapseq.sh "${STAGES:-1 3 6 2 5 m}" > $O/pcq_1.out 2>&1
if has 2; then for L in PEGA50 BOG80; do
  TEE_SECS=200 nice -n 19 python -u port/comb4/lrun.py tr_tee_$L $L tee; sleep 30
done > $O/pcq_2.out 2>&1; fi
echo PCQ_DONE
