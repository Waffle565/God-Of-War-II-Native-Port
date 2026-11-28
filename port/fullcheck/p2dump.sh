#!/usr/bin/env bash
# gow2-fullcheck4: PCSX2 GS dump of one frame of a level start (the fullcheck load flow, F6 = GSDumpSingleFrame) and its
# per-draw replay (docs/pcsx2-compare.md "Draw-level comparison"), under the PC lock.
# usage: port/fullcheck/p2dump.sh <LEVEL>  -> port/pcsx2cmp/runs/D_<LEVEL>/ (g_*.png, d.gs, draws.txt, rep/)
cd "$(dirname "$0")/../.."
source port/hw/pc_lock.sh
L=$1; R=port/pcsx2cmp/runs/D_$L
t0=$(date +%s); until pc_lock_wait "gow2-fullcheck4 (p2dump $L)" 0 >/dev/null; do [ $(( $(date +%s) - t0 )) -gt 14400 ] && exit 9; sleep 2; done
trap 'pc_lock_release' EXIT
S=port/pcsx2cmp/pcsx2/snaps; before=$(ls -t $S/*.gs 2>/dev/null | head -1)
timeout 600 python -I port/pcsx2cmp/pcsx2seq.py "D_$L" "port/fullcheck/cards/st_$L.ps2" 'st=3:120;w=4.5;k=ldown;k=x;st=5:40;w=2.5;k=x;st=6:40;k=x;st=b/f/10:120;w=4;b=g:2:2;k=F6*0.1;w=15;s=b' | tail -2
gs=$(ls -t $S/*.gs 2>/dev/null | head -1); [ -z "$gs" ] || [ "$gs" = "$before" ] && { echo "no new dump"; exit 1; }
mv "$gs" $R/d.gs
python -I port/pcsx2cmp/gsdump.py $R/d.gs --merge > $R/draws.txt 2>&1
timeout 300 python -I port/pcsx2cmp/gsreplay.py $R/d.gs $R/rep 25 0 400 | tail -1
echo "P2DUMP_DONE $(ls $R/rep | wc -l) files"
