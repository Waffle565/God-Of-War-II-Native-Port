#!/usr/bin/env bash
# gow2-comb4: the 989snd shadow (GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1) on port/fullcheck/bin_fix3 (grains 23/28/29/
# 37/40/42/43 native) for the items that reached the new grains: Colossus boss (grain 40), PEGA10 warp (37), RHOD50.
cd "$(dirname "$0")/../.."
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 FCBIN="/d/Claude Archive/GoW-Archive/gow2/port/fullcheck/bin_fix3"
python -u port/comb4/shchk.py sh3 '^(boss:Colossus_of_Rhodes|level:PEGA10|level:RHOD50)$' GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1
echo SEQ4_DONE
