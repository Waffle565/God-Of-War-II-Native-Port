#!/usr/bin/env bash
# gow2-c3: PC exactness of GOW_GS_SETUP_STAGE (port/c3/${PCBIN:-bin}). One stage at a time under port/hw/pc_lock.sh with
# gaps (gapseq): check mode GOW_GS_SETUP_STAGE=2 ([gs-setstage-chk]: GS thread recomputes each GSStage-resolved record) on
# gow2-c3 #4b: GOW_GS_SETLAST_STAGE=2 (check: [gs-setlast-chk]) with the =2 stages, =1 with the =1 stages.
# CHECK / KEYCHK / VSTATE (1), VCHK=3 + SETCHK (2), VCHK=4 (5); then =1 (the shipping form): fight tees RAWCPU (3) / without
# (6), menu tee (m); then fullcheck --quick (state.json backed up, results copied to port/c3/, state.json restored).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/c3/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 PCBIN=${PCBIN:-bin} TAG=${TAG:-a}
GOW_GS_SETUP_STAGE=2 GOW_GS_SETLAST_STAGE=2 GAP_MAX=${GAP_MAX:-240} bash port/c3/gapseq.sh "${S2:-1 2 5}"
GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1 GAP_MAX=${GAP_MAX:-240} bash port/c3/gapseq.sh "${S1:-3 6 m}"
[ "${QUICK:-1}" = 1 ] || { echo SEQ1_DONE; exit 0; }
F=port/fullcheck
rm -rf $F/bin_c3; mkdir -p $F/bin_c3; cp port/c3/$PCBIN/ps2EntryRunner.exe $F/bin_c3/
cp $F/state.json port/c3/state_before.json
GOW_GS_SETUP_STAGE=1 GOW_GS_SETLAST_STAGE=1 FCBIN="$PWD/$F/bin_c3" nice -n 19 python -u $F/fullcheck.py run --quick --redo
python -u $F/fullcheck.py report
cp $F/state.json port/c3/quick_state.json; cp $F/report.md port/c3/quick_report.md
cp port/c3/state_before.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo SEQ1_DONE
