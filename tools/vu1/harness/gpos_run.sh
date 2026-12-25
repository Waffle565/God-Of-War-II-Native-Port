#!/bin/bash
# gow2-gpu4: the GPU-position harness (gpos_build.sh) on recordings, 39f38df4 only. H=<harness name> (default g2pos)
# usage: gpos_run.sh rec_g4 rec_g2 ...   ([gpos-st] self-test / [gpos-pk] packet check summaries)
D='/mnt/d/Claude Archive/GoW-Archive/gow2/port/vu1rec' # recordings moved to D: 2026-12-25 (docs/storage.md); skip.pnach stays in port/vu1rec
for r in "$@"; do
  echo "== $r"
  GOW_GPU_VU1=4 GOW_VU1N_REPLAY_FAMS=8 GOW_VU1N_REPLAY_FAMS_SHOW=0 timeout 900 /root/vu1h/${H:-g2pos} "$D/$r.rec" 2>&1 | grep -E 'gpos-st\] raw|gpos-pk\] packet|fam 3 \('
done
