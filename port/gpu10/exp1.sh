#!/bin/bash
# gow2-gpu10: tee runs over presents 10000-12000 with plan switches (which batches still differ)
cd "/c/Users/lovas/Claude/God Of War II/port/gpu10" || exit 1
S=9000,9500,10000,11000,11500,12000,13000
for v in "ext2 GOW_GPU_MESH_EXTENT=1"; do
  set -- $v; n=$1; shift
  free=$(powershell -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r'); [ "$free" -lt 4 ] && { echo "RAM low"; exit 1; }
  bash run.sh e_$n 300 GOW_GPU_MESH=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_AFAIL=1 GOW_GPU_MESH_TEE_SHOTS=$S "$@" > /dev/null 2>&1
  echo "$n: $(python teediff.py runs/e_$n shots/e_$n 2>&1 | awk '{print $1,$3,$5}' | tr '\n' ';')"
  rm -f runs/e_$n/*.ppm
done
echo EXP1_DONE
