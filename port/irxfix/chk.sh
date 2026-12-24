#!/usr/bin/env bash
# gow2-irxfix: the 5 fc10 IRXCODE items on port/irxfix/bin (ext gow2-irxfix), one at a time as fullcheck runs them
# (port/irxfix/chk.py: same card / warp / judge, PCSX2 frames reused, pc_lock per run, DISPLAY2 window, no audio out,
# no host pad), then the 989snd shadow (IRX code run, every 0x68 / 0x4c sub-command predicted natively and compared) on
# PEGA30 and Zeus. The fc10 suite is held at its item boundary first (port/fc10/hold.req; removed at the end).
# Output port/irxfix/chk${R}.out (env R: a round suffix, e.g. 2); runs port/irxfix/runs/fx${R}_<item> / sh${R}_<item>;
# SH_ITEMS (default PEGA30 + Zeus): the shadow items.
cd "$(dirname "$0")/../.."
O=port/irxfix/chk${R:-}.out; : > $O
log() { echo "$(date '+%F %T') $*" >> $O; }
touch port/fc10/hold.req; trap 'rm -f port/fc10/hold.req; log "hold.req removed"' EXIT
t0=$(cat port/irxfix/hold_t0.txt 2>/dev/null || date '+%F %T'); log "hold.req set (since $t0)"
while [ -f port/fc10/run.on ] && kill -0 "$(cat port/fc10/run.pid 2>/dev/null)" 2>/dev/null; do
  h=$(grep 'HOLD (item boundary)' port/fc10/progress.txt | tail -1 | cut -c1-19)
  [ -n "$h" ] && [[ ! "$h" < "$t0" ]] && break
  sleep 30
done
log "suite held: $(tail -1 port/fc10/progress.txt)"
export PATH="$PWD/port/comb4/shim:$PATH" GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1 GOW_WINDOW_DISPLAY2=1 PS2X_IOP_NATIVE_STATS=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1 PC_LOCK_SLOTS=1 PC_LOCK_MINRAM_GB=6
F=port/fullcheck; B=$F/bin_irxfix
rm -rf $B; mkdir -p $B; cp port/irxfix/bin/ps2EntryRunner.exe $B/; export FCBIN="$PWD/$B"
log "runner md5 $(md5sum < $B/ps2EntryRunner.exe | cut -c1-32)"
for it in '^level:PEGA30$' '^boss:Dark_Rider_Griffin$' '^level:SPIR37$' '^level:SPIR38$' '^boss:Zeus_Blade_of_Olympus$'; do
  tasklist | grep -qi larp.exe && { log "larp.exe running: stop"; exit 1; }
  python -u port/irxfix/chk.py fx${R:-} "$it" >> $O 2>&1
done
for it in ${SH_ITEMS:-'^level:PEGA30$' '^boss:Zeus_Blade_of_Olympus$'}; do
  tasklist | grep -qi larp.exe && { log "larp.exe running: stop"; exit 1; }
  python -u port/irxfix/chk.py sh${R:-} "$it" GOW_NATIVE_SND989=0 GOW_SND989_SHADOW=1 >> $O 2>&1
done
rm -rf $B
log CHK_DONE
