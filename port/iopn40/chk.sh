#!/bin/bash
# gow2-iopn40: the control-step checks on build $1: ctrl check (inline), lane check, ctrl check on the movie
cd "$(dirname "$0")"; B=$1
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB"; exit 1; }
timeout 230 bash run1.sh "$(pwd)/$B" ${B}_cc 150 0 GOW_IOP_THREAD=0 GOW_SND_CTRL_CHECK=1 >/dev/null 2>&1
timeout 230 bash run1.sh "$(pwd)/$B" ${B}_lc 150 0 GOW_IOP_THREAD=0 GOW_SND_LANE_CHECK=1 >/dev/null 2>&1
timeout 230 bash run1.sh "$(pwd)/$B" ${B}_cm 150 0 GOW_IOP_THREAD=0 GOW_MOVIE_NOW=1 GOW_SND_CTRL_CHECK=1 >/dev/null 2>&1
for n in ${B}_cc ${B}_lc ${B}_cm; do L=runs/$n/run.log; bash sum.sh $n
  echo "  $n: $(grep -a 'snd-ctrl\] check' $L | tail -1) ctrl_mismatch_lines=$(grep -ac 'snd-ctrl\] mismatch' $L) $(grep -a 'snd-lane\] check' $L | tail -1) $(grep -ao 'irx_reached=[0-9]*' $L | tail -1)"
  rm -f runs/$n/card.ps2; done
echo CHK_DONE
