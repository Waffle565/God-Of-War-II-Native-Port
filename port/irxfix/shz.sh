#!/usr/bin/env bash
# gow2-irxfix: boss:Zeus_Blade_of_Olympus under the 989snd shadow, up to N (default 3) times until a run hits 0x5584's
# eviction (STREAMER KILL / OUT OF BUFFERS in run.log), on port/irxfix/bin. Output port/irxfix/shz.out (hold.req kept by the caller)
cd "$(dirname "$0")/../.."
O=port/irxfix/shz.out; : > $O
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1 GOW_WINDOW_DISPLAY2=1 PS2X_IOP_NATIVE_STATS=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=6
F=port/fullcheck; B=$F/bin_irxfix
rm -rf $B; mkdir -p $B; cp port/irxfix/bin/ps2EntryRunner.exe $B/; export FCBIN="$PWD/$B"
for i in $(seq 1 ${N:-3}); do
  tasklist | grep -qi larp.exe && { echo "larp.exe running: stop" >> $O; break; }
  python -u port/irxfix/chk.py shz$i '^boss:Zeus_Blade_of_Olympus$' GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 >> $O 2>&1
  n=$(grep -c "OUT OF BUFFERS\|STREAMER KILL" port/irxfix/runs/shz${i}_boss_Zeus_Blade_of_Olympus/run.log)
  echo "run $i: $n eviction lines" >> $O
  [ "$n" -gt 0 ] && break
done
rm -rf $B; echo SHZ_DONE >> $O
