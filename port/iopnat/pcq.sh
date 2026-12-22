#!/usr/bin/env bash
# gow2-iopnat: the queued PC verification (PC game runs were paused by the user on 2026-12-22: run only after "go").
# PC lock port/hw/pc_lock.sh, minimized, GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1. Needs port/iopnat/bin/ps2EntryRunner.exe
# (bash port/iopnat/pcbuild.sh; IRX=ON build = the oracle, with the fullcheck warp hook).
#  1. 989snd shadow (GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1) on the items whose banks hold the new paths: grain 6
#     (PG50 / PG35 / RD30 / IS08 banks + one more), grain 10 (GEN1 = everywhere, RD45), SMPD fn 16 (GEN2 = everywhere):
#     PEGA50, RHOD50, RHOD10, ISLE10, Colossus. Pass: every [snd989-shadow] class 0 mismatches, no `stops:` line,
#     declines only the known 4c/7148, 68/3050; grep the shadow log for the new `reached` names (grain6, smpdFn16,
#     smpdFn12, errReport) to see which ran.
#  2. fullcheck FULL suite with this bin (not --quick): every item IRX 0 (no IRXCODE), PASS or its known DIFF
#     (RHOD10 / RHOD50 / Zeus animation phase); state.json backed up / restored as port/comb4/seq3.sh does.
#  3. tees: fight tee 0 / 121 with and without RAWCPU, menu tee 0 / 12 (port/comb4/checks.sh ONLY=36m with
#     PCBIN pointing at port/iopnat/bin): IOP-only change, so the frames must be unchanged.
#  4. NO_IRX PC build (PS2X_IOP_IRX=OFF) forced decline: GOW_NATIVE_SMPD_7958=0 Load on the RHOD50 card -> one
#     "[IOP] IRX FAILSOFT" line, Load 9 -> 11 (the console c4 run did this on the Switch).
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 FCBIN="$PWD/port/iopnat/bin"
python -u port/comb4/shchk.py iopnat '^(level:PEGA50|level:RHOD50|level:RHOD10|level:ISLE10|boss:Colossus_of_Rhodes)$' GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1
cp port/fullcheck/state.json port/iopnat/state_before.json
python -u port/fullcheck/fullcheck.py run --redo
cp port/fullcheck/state.json port/iopnat/full_state.json; cp port/iopnat/state_before.json port/fullcheck/state.json
python -u port/fullcheck/fullcheck.py report > /dev/null
PCBIN=../iopnat/bin ONLY=36m bash port/comb4/checks.sh
echo PCQ_DONE
