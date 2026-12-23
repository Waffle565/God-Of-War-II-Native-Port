#!/usr/bin/env bash
# gow2-snd PC check queue (PC game runs PAUSED by the user when this was written: nothing here was run).
# Needs a PC exe of ext gow2-snd (worktree ext/PS2Recomp-snd): not built, C: had 18 GB free and a seeded build folder
# (ext/PS2Recomp-comb8/out/build, same base fb1ab6b) is several GB. To build: copy port/comb8/seed.sh + pcbuild.sh with
# PS2Recomp-comb8 -> PS2Recomp-snd and port/comb8 -> port/snd (seed from ext/PS2Recomp-comb8, then pcbuild.sh; exe in
# port/snd/bin). Only iop_cdvd.cpp / iop_memory.* / disc_source.* differ from comb8.
# Steps (ONLY="1 3" picks):
#   1 fullcheck --quick --redo with env GOW_CD_NATIVE=2 on port/snd/bin (state.json backed up / restored):
#     pass = the comb8 results (bad 0, tees 0 differing) and in every item log no [cd-native-chk] DIFF, the last
#     [cd-native] line "bad 0"
#   2 the same items' movies (fullcheck movie:* items, --only '^movie:') with GOW_CD_NATIVE=2: movie streams (the
#     read-ahead + the dubs from the overlay) checked: no DIFF
#   3 989snd shadow on RHOD50 with GOW_CD_NATIVE=1 (GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1): 0 mismatches, as comb8
#     pcq step 3 (the CD read result is part of the IOP state the shadow compares)
# Not verified: that fullcheck's runs inherit GOW_CD_NATIVE from this environment; every item log must show the line
# "[cd-native] GOW_CD_NATIVE=2: ..." (else pass it the way fullcheck passes its own env list).
set -e
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
F=port/fullcheck; O=port/snd
[ -f $O/bin/ps2EntryRunner.exe ] || { echo "no $O/bin/ps2EntryRunner.exe (see the header)"; exit 1; }
rm -rf $F/bin_snd; mkdir -p $F/bin_snd; cp $O/bin/ps2EntryRunner.exe $F/bin_snd/
export FCBIN="$PWD/$F/bin_snd"
step() { [ -z "${ONLY:-}" ] || [[ " $ONLY " == *" $1 "* ]]; }
[ -f $O/state_before.json ] || cp $F/state.json $O/state_before.json
step 1 && GOW_CD_NATIVE=2 nice -n 19 python -u $F/fullcheck.py run --quick --redo > $O/pcq_1.out 2>&1
step 2 && GOW_CD_NATIVE=2 nice -n 19 python -u $F/fullcheck.py run --only '^movie:' --redo > $O/pcq_2.out 2>&1
step 3 && GOW_CD_NATIVE=1 python -u port/comb4/shchk.py snd_sh '^(level:RHOD50)$' GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 > $O/pcq_3.out 2>&1
cp $O/state_before.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
echo PCQ_DONE  # then: grep -rh "cd-native-chk\|cd-native\]" in the item logs the .out files name
