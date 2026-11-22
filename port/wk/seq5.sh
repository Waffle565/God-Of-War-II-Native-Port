#!/usr/bin/env bash
# gpu-wk2: new5 (tclip::strip FastOps form, meshu::tag by shuffles): k5 KCHECK, c5 CHECK + KEYCHK + VSTATE, v5 VCHK=4,
# t6 / t7 tee (new / base, same session, full mask, RAWCPU=1), s5 samples, ab5 GSWorker A/B x3, kb5 KINDTIME A/B
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/wk/bin_new5"
P="bash port/wk/prof.sh"; M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
waitfree() { while tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner; do sleep 5; done; }
$P s5 samp; echo s5 done
$P k5 time GOW_VU1PKT_KCHECK=1; echo k5 done
grep -a "kernels" port/wk/runs/k5/run.log | tail -2
$P c5 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c5 done
python port/gen/intsum.py port/wk/runs/c5/run.log | head -40
waitfree; bash port/wk/run.sh v5 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo v5 done
grep -a "gs-hw-vchk4\]" port/wk/runs/v5/run.log | grep -v " key " | tail -3
waitfree; bash port/wk/tee.sh t6 $M GOW_GS_HW_RAWCPU=1; echo t6 done
waitfree; BIN="$PWD/port/wk/bin_base" bash port/wk/tee.sh t7 $M GOW_GS_HW_RAWCPU=1; echo t7 done
bash port/wk/ab.sh ab5 bin_base bin_new5 3
bash port/wk/kab.sh kb5 bin_base bin_new5 1
echo ALL_DONE
