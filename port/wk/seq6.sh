#!/usr/bin/env bash
# gpu-wk2: new6 (tclip::strip FastOpsF form, meshu::tag by shuffles): k6 KCHECK, c6 CHECK + KEYCHK + VSTATE, v6 VCHK=4,
# t8 / t9 tee (new / base, same session, full mask, RAWCPU=1), s6 samples, ab6 GSWorker A/B x3, kb6 KINDTIME A/B
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/wk/bin_new6"
P="bash port/wk/prof.sh"; M=0x3FFF35; C="GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1"
waitfree() { while tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner; do sleep 5; done; }
$P s6 samp; echo s6 done
MASK=0 $P k6 time GOW_VU1PKT_KCHECK=1; echo k6 done; grep -ac "strip differs" port/wk/runs/k6/run.log
grep -a "kernels" port/wk/runs/k6/run.log | tail -2
$P c6 time GOW_GPU_MESH_CHECK=1 GOW_GPU_MESH_KEYCHK=1 GOW_GPU_MESH_VSTATE=1; echo c6 done
python port/gen/intsum.py port/wk/runs/c6/run.log | head -40
waitfree; bash port/wk/run.sh v6 430 GOW_GPU_MESH=$M GOW_GPU_MESH_VCHK=4 $C; echo v6 done
grep -a "gs-hw-vchk4\]" port/wk/runs/v6/run.log | grep -v " key " | tail -3
waitfree; bash port/wk/tee.sh t8 $M GOW_GS_HW_RAWCPU=1; echo t8 done
waitfree; BIN="$PWD/port/wk/bin_base" bash port/wk/tee.sh t9 $M GOW_GS_HW_RAWCPU=1; echo t9 done
bash port/wk/ab.sh ab6 bin_base bin_new6 3
bash port/wk/kab.sh kb6 bin_base bin_new6 1
echo ALL_DONE
