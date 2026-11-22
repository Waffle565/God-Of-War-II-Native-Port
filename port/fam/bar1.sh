#!/usr/bin/env bash
# gpu-fam: TextureBarrier reasons per 10 s ([gs-hw-mesh] ... barriers dest / self / runs / fail): b1 mesh batches drawn on
# the CPU (GOW_GPU_MESH_CPU=1, as the default's batching), b2 the GPU mesh path
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/fam/bin"
M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
bash port/gen/run.sh fb1 260 GOW_GPU_MESH=$M GOW_GPU_MESH_CPU=1 $C; grep "gs-hw-mesh\]" port/gen/runs/fb1/run.log | tail -4 | sed 's/.*fam draws/fam draws/'
bash port/gen/run.sh fb2 260 GOW_GPU_MESH=$M $C; grep "gs-hw-mesh\]" port/gen/runs/fb2/run.log | tail -4 | sed 's/.*fam draws/fam draws/'
echo ALL_DONE
