#!/bin/bash
# gow2-gpu8: GOW_GPU_MESH_TEE runs with GOW_GPU_MESH_CPUIF=<mask> (mesh batches with those properties on the CPU in the
# first renderer): which property makes the GPU mesh draws differ from the CPU expansion. usage: bisect.sh <mask> ...
cd "/c/Users/lovas/Claude/God Of War II/port/gpu8" || exit 1
S=$(seq -s, 7650 150 10050)
for m in "$@"; do
  free=$(powershell -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r')
  [ "$free" -lt 4 ] && { echo "RAM $free GB < 4, stop"; exit 1; }
  bash run.sh bis_$m 225 GOW_GPU_MESH=1 GOW_GPU_MESH_TEE=1 GOW_GPU_MESH_CPUIF=$m GOW_GPU_MESH_TEE_SHOTS=$S > /dev/null 2>&1
  python teediff.py runs/bis_$m shots/bis_$m > shots/bis_$m.txt 2>&1
  echo "mask $m: $(awk '$3>0{n++; s+=$5} END{printf "%d of %d frames differ, mean %.2f %%", n, NR, (NR? s/NR:0)}' shots/bis_$m.txt)"
  rm -f runs/bis_$m/*.ppm
done
echo BISECT_DONE
