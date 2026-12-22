#!/usr/bin/env bash
# gow2-comb8: THE merged PC check queue of the console default candidate update_comb8 (ext gow2-comb8 = gow2-comb4
# e0079f4 + gow2-iopnat dd78ee5 + gow2-vu1vis c212cd6). It replaces port/comb4/seq3.sh + seq4.sh + tee:SPIR40 (comb4's
# three pending runs), port/iopnat/pcq.sh steps 1-5 and port/vu1vis/pcchecks.sh: every check runs once, on comb8's own
# PC exe (a superset of the three branches' code), so it judges the combination that would become the default.
# PC GAME RUNS ARE PAUSED BY THE USER (2026-12-22, desktop GPU busy): run this only after the coordinator's go.
# Rules: one PC game instance (port/hw/pc_lock.sh, taken by fullcheck / checks.sh per run), minimized,
# GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1; port/fullcheck/state.json is backed up first and restored at the end.
#
# Exes (build with port/comb8/pcbuild.sh; needs C: >= 10 GB, free RAM >= 6 GB, -m:1):
#   port/comb8/bin/ps2EntryRunner.exe        `bash port/comb8/pcbuild.sh` (PS2X_IOP_IRX=ON = the IOP oracle build,
#                                             PS2X_ORACLES=ON (PC default), fullcheck GOW_WARP / GOW_MOVIE hook)
#   port/comb8/bin_noirx/ps2EntryRunner.exe  `IRX=OFF BDIR=out/build_noirx OUTBIN=bin_noirx bash port/comb8/pcbuild.sh`
#                                             (only step 7; fresh configure = a full build)
#   Both built 2026-12-22 / 23 from ext gow2-comb8 fb1ab6b: bin md5 3200207a.., bin_noirx md5 88579fcd.. (MSVC, -m:1;
#   out/build seeded from ext/PS2Recomp-gen by port/comb8/seed.sh). Rebuild only if gow2-comb8 moves.
# Run 5 and 6 in the same invocation (state.json is restored after them; full_state.json holds both).
# If a step fails, run the same step on the branch it comes from to place the fault (comb4: port/fullcheck/bin_fix3
# = e0079f4; iopnat / vu1vis have no PC exe yet: port/iopnat/pcbuild.sh, port/vu1vis/pcbuild.sh).
#
# Steps (ONLY="1 2 ..." picks some; default all, in this order; output: port/comb8/pcq_<step>.out):
#  1. [vu1vis 1 + iopnat 3] comb4's checks one stage at a time (port/comb4/gapseq.sh + checks.sh, runs
#     port/gen/runs/c4c8*): fight tee RAWCPU=1 (3), fight tee without (6), VCHK=3 + SETCHK (2), VCHK=4 (5), menu tee (m).
#     Pass: tees 0 / 121 differing shots, menu tee 0 / 12, VCHK / SETCHK bad 0 (as comb4 on 6a786ea / 608fd31).
#  2. [vu1vis 2] level tees PEGA50 / BOG80, TEE_SECS 200 (port/comb4/lrun.py, runs port/comb4/runs/c8_tee_*).
#     Pass: 0 differing shots.
#  3. [comb4 seq4 + iopnat 1] 989snd shadow GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 (port/comb4/shchk.py, runs
#     port/comb4/runs/c8snd_*) on PEGA10 (grain 37 warp), PEGA50, RHOD50, RHOD10, ISLE10, Colossus (grain 40).
#     Pass: every `[snd989-shadow] calls/mismatches` class 0 mismatches; declines only the known 4c/7148, 68/3050; no
#     `stops:` line; note which new `reached` names ran (grain6, grain10, smpdFn16, smpdFn12, errReport).
#  4. [iopnat 5] SMPD shadow GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 on the same five items as iopnat (PEGA50, RHOD50,
#     RHOD10, ISLE10, Colossus) (runs port/comb4/runs/c8smpd_*). Pass: 0 mismatches where they ran; grep the reached
#     names smpdFn18*, smpdFn1b*, "smpdOpenByName preloaded", "smpd stream missing file", "smpdStreamByName missing
#     file", "smpdFn18 group". Not covered by these items (open, as in iopnat's queue): the pause menu (EE fn 18 sites
#     0x17d1d4 / 0x17d22c) and a cutscene level (fn 1b sites 0x1daaec / 0x268950 / 0x268a78).
#  5. [comb4 seq3 + tee:SPIR40 + vu1vis 3's extra items] fullcheck --redo on PEGA10, PEGA50, RHOD50, Colossus, Zeus,
#     ATLAS235, PEGA35, tee:SPIR40 (FCBIN port/fullcheck/bin_comb8). Pass: no IRXCODE, no VU1DECL (PEGA35 declined on
#     the 2026-11-28 suite: VU1DECL there = open item, report it); PEGA10 / PEGA50 / Colossus / ATLAS235 PASS;
#     RHOD50 / Zeus DIFF only with mad about 10-12 and the montage showing the same scene (baseline: animation phase);
#     tee:SPIR40 PASS (0 differing tee shots with and without RAWCPU).
#  6. [iopnat 2 + vu1vis 3 (--quick is a subset)] the FULL suite (every other item, --redo; step 5's items excluded so
#     nothing runs twice). Pass: every item IRX 0 (no IRXCODE), no VU1DECL, PASS or its known DIFF (RHOD10 / RHOD50 /
#     Zeus animation phase; compare with port/comb4/quick5_state.json and the 2026-11-28 report).
#     Results of 5 + 6: port/comb8/full_state.json + full_report.md.
#  7. [iopnat 4] NO_IRX PC exe (bin_noirx), forced decline GOW_NATIVE_SMPD_7958=0, Load on the RHOD50 start card
#     (port/comb4/lrun.py run mode, runs port/comb4/runs/c8_noirx_RHOD50). Pass: one "[IOP] IRX FAILSOFT" site line,
#     "game state 9 -> 11" (the console c4 run of update_iopnat1 did this on the Switch).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1
F=port/fullcheck; O=port/comb8
S=${ONLY:-1 2 3 4 5 6 7}
[ -f $O/bin/ps2EntryRunner.exe ] || { echo "no $O/bin/ps2EntryRunner.exe: bash port/comb8/pcbuild.sh first"; exit 1; }
rm -rf $F/bin_comb8; mkdir -p $F/bin_comb8; cp $O/bin/ps2EntryRunner.exe $F/bin_comb8/
export FCBIN="$PWD/$F/bin_comb8"
ITEMS5='^(level:PEGA10|level:PEGA50|level:RHOD50|boss:Colossus_of_Rhodes|boss:Zeus_Blade_of_Olympus|level:ATLAS235|level:PEGA35|tee:SPIR40)$'
has() { [[ " $S " == *" $1 "* ]]; }
[ -f $O/state_before.json ] || cp $F/state.json $O/state_before.json
has 1 && GAP_MAX=${GAP_MAX:-240} TAG=c8 PCBIN=../comb8/bin bash port/comb4/gapseq.sh "3 6 2 5 m" > $O/pcq_1.out 2>&1
if has 2; then for L in PEGA50 BOG80; do
  TEE_SECS=200 nice -n 19 python -u port/comb4/lrun.py c8_tee_$L $L tee; sleep 120
done > $O/pcq_2.out 2>&1; fi
has 3 && python -u port/comb4/shchk.py c8snd '^(level:PEGA10|level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 > $O/pcq_3.out 2>&1
has 4 && python -u port/comb4/shchk.py c8smpd '^(level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' \
  GOW_NATIVE_SMPD=0 GOW_SMPD_SHADOW=1 > $O/pcq_4.out 2>&1
has 5 && nice -n 19 python -u $F/fullcheck.py run --redo --only "$ITEMS5" > $O/pcq_5.out 2>&1
has 6 && nice -n 19 python -u $F/fullcheck.py run --redo --only "^(?!${ITEMS5#^})" > $O/pcq_6.out 2>&1
if has 5 || has 6; then
  python -u $F/fullcheck.py report > /dev/null
  cp $F/state.json $O/full_state.json; cp $F/report.md $O/full_report.md
  cp $O/state_before.json $F/state.json; python -u $F/fullcheck.py report > /dev/null
fi
if has 7; then
  if [ -f $O/bin_noirx/ps2EntryRunner.exe ]; then
    rm -rf $F/bin_comb8n; mkdir -p $F/bin_comb8n; cp $O/bin_noirx/ps2EntryRunner.exe $F/bin_comb8n/
    FCBIN="$PWD/$F/bin_comb8n" nice -n 19 python -u port/comb4/lrun.py c8_noirx_RHOD50 RHOD50 run GOW_NATIVE_SMPD_7958=0 > $O/pcq_7.out 2>&1
    grep -a "IRX FAILSOFT\|game state 9 -> 11" port/comb4/runs/c8_noirx_RHOD50/run.log >> $O/pcq_7.out
  else echo "step 7: no $O/bin_noirx (IRX=OFF BDIR=out/build_noirx OUTBIN=bin_noirx bash port/comb8/pcbuild.sh)" > $O/pcq_7.out; fi
fi
echo PCQ_DONE
