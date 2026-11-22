#!/usr/bin/env bash
# gpu-wk2: tee repeats: t10 new7 with its switches off (STRIPFAST=0, UVEC=0), t11 new7 again, t12 base again
cd "$(dirname "$0")/../.."
waitfree() { while tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner; do sleep 5; done; }
waitfree; BIN="$PWD/port/wk/bin_new7" bash port/wk/tee.sh t10 0x3FFF35 GOW_GS_HW_RAWCPU=1 GOW_VU1PKT_STRIPFAST=0 GOW_GPU_MESH_UVEC=0; echo t10 done
waitfree; BIN="$PWD/port/wk/bin_new7" bash port/wk/tee.sh t11 0x3FFF35 GOW_GS_HW_RAWCPU=1; echo t11 done
waitfree; BIN="$PWD/port/wk/bin_base" bash port/wk/tee.sh t12 0x3FFF35 GOW_GS_HW_RAWCPU=1; echo t12 done
echo ALL_DONE
