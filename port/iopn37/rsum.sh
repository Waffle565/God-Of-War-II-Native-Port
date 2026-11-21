#!/bin/bash
# gow2-iopn37: per console run: ACCEPT, 989 ERROR / OUT OF DATA, missing_audible, interpreted, IRX windows / sum, movie, fps
for f in "$1"/run*/log.txt; do d=$(dirname "$f"); n=$(basename "$d")
  w=$(grep -ao 'instructions native=[0-9]*' "$f" | grep -vc '=0$'); s=$(grep -ao 'instructions native=[0-9]*' "$f" | cut -d= -f2 | awk '{s+=$1} END{print s+0}')
  e=$(grep -ac '989 ERROR' "$f"); o=$(grep -ac 'OUT OF DATA' "$f"); ma=$(grep -ao 'missing_audible=[0-9]*' "$f" | grep -vc '=0$'); it=$(grep -ao 'interpreted=[0-9]*' "$f" | grep -vc '=0$')
  mv=$(grep -ao 'ended=1' "$f" | head -1); ns=$(grep -ac 'native save store' "$f")
  vu=$(grep -ao 'VU1 [a-z]*=[0-9.]* us/run' "$f" | tail -1)
  ir=$(grep -ao "irx_reached=[0-9]*" "$f" | tail -1); lw=$(grep -a "snd989-batch] batches" "$f" | tail -1 | grep -o "lock waits.*")
  echo "$n $ir [$lw] irx_windows=$w irx_sum=$s err989=$e ood=$o miss_aud>0=$ma interp>0=$it $mv savestore=$ns"
done
