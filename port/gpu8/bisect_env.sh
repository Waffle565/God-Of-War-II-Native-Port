#!/bin/bash
# gow2-gpu8: one tee run with extra env (both renderers), shots 7650..10050, summary line. usage: bisect_env.sh <name> ENV=.. ...
cd "/c/Users/lovas/Claude/God Of War II/port/gpu8" || exit 1
n=$1; shift
S=$(seq -s, 7650 150 10050)
bash run.sh bis_$n 225 GOW_GPU_MESH=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_TEE_SHOTS=$S "$@" > /dev/null 2>&1
python teediff.py runs/bis_$n shots/bis_$n > shots/bis_$n.txt 2>&1
echo "$n: $(awk '$2=="max"{n++; if($3>0){d++; s+=$5}} $2=="no"{m++} END{printf "frames %d differ %d nodisp %d mean %.2f%%", n, d, m, (n?s/n:0)}' shots/bis_$n.txt)"
rm -f runs/bis_$n/*.ppm
