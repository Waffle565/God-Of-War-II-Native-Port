#!/usr/bin/env bash
# gpu-mile3: step B (PARTB on, the PC default) after forms 1 / 2 moved to the integer VU arithmetic. j2: tee 0x10000 with a
# trace at present 17000-17001 ([tee-tfb] variant 0 must be 0 bad); j3: tee full mask; j4 / j5 VCHK=3 both input sets.
cd "$(dirname "$0")/../.."
M=0x3FFF35; R="bash port/gen/run.sh"; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"; T7=15:x,22:x,30:x
bash port/gen/tee.sh j2 0x10000 GOW_GS_HW_RAWCPU=1 GOW_GPU_MESH_TEE_TRACE=17000 GOW_GPU_MESH_TEE_TRACE_TO=17001; echo j2 done
grep "tee-tfb\] r=m" port/gen/runs/j2/run.log | awk '{print $5, $11, $12}' | sort | uniq -c | head
bash port/gen/tee.sh j3 $M GOW_GS_HW_RAWCPU=1; echo j3 done
G0=$T7 bash port/gen/tee.sh j6 $M GOW_GS_HW_RAWCPU=1; echo j6 done
$R j4 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=3 GOW_GPU_MESH_VCHK_AT=150 GOW_GPU_MESH_SETCHK=1 $C; echo j4 done
for r in j4; do echo "== $r"; python port/gen/intsum.py port/gen/runs/$r/run.log | head -12; done
echo ALL_DONE
