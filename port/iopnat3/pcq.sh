#!/usr/bin/env bash
# gow2-iopnat3: PC checks of ext gow2-iopnat3 (port/iopnat3/bin, built by port/iopnat3/pcbuild.sh), one game run at a time
# through port/hw/pc_lock.sh (shchk.py / fullcheck's port_run take it per run), GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1, minimized.
# Runs land in port/comb4/runs/<prefix>_<item>; port/fullcheck/state.json is not touched. Output port/iopnat3/pcq_<n>.out.
#  1. PEGA10 / PEGA35 as fullcheck runs them (IRX judge + PCSX2 refs), native error paths, GOW_SMPD_LOADER_LOG=1.
#     Pass: PASS (no IRXCODE), `native error paths: 2 reports 3 other` in [smpd-loader], the three `989 ERROR` lines.
#  2. the same two with GOW_NATIVE_LOADER_ERR=0 (the IRX error paths = the oracle). Pass: the `[smpd-loader] bank` lines
#     (slot, result, hashes, st = allocator state) equal to step 1's, the same `989 ERROR` lines.
#  3. comb8 pcq step 3: 989snd shadow GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 on PEGA10 / PEGA50 / RHOD50 / RHOD10 /
#     ISLE10 / Colossus. Pass: every class 0 mismatches (IRXCODE is expected there: the shadow runs the IRX code).
#  4. comb8 pcq step 4: SMPD shadow GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 on PEGA50 / RHOD50 / RHOD10 / ISLE10 / Colossus.
#     Pass: 0 mismatches in every [smpd-shadow] line.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 PS2X_IOP_NATIVE_STATS=1
F=port/fullcheck; O=port/iopnat3
S=${ONLY:-1 2 3 4}
rm -rf $F/bin_iopnat3; mkdir -p $F/bin_iopnat3; cp $O/bin/ps2EntryRunner.exe $F/bin_iopnat3/
export FCBIN="$PWD/$F/bin_iopnat3"
has() { [[ " $S " == *" $1 "* ]]; }
P='^(level:PEGA10|level:PEGA35)$'
has 1 && python -u port/comb4/shchk.py i3nat "$P" GOW_SMPD_LOADER_LOG=1 > $O/pcq_1.out 2>&1
has 2 && python -u port/comb4/shchk.py i3irx "$P" GOW_SMPD_LOADER_LOG=1 GOW_NATIVE_LOADER_ERR=0 > $O/pcq_2.out 2>&1
has 3 && python -u port/comb4/shchk.py i3snd '^(level:PEGA10|level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 > $O/pcq_3.out 2>&1
has 4 && python -u port/comb4/shchk.py i3smpd '^(level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 > $O/pcq_4.out 2>&1
echo PCQ_DONE
