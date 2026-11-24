#!/usr/bin/env bash
# gow2-cmp4: the full PC checks on bin15 (ext gow2-cmp f6cc585: cmp3's fixes + the locked tee), after e9:
# checks.sh (s1 chain-stream + CHECK / KEYCHK / VSTATE, s2 VCHK=3 + SETCHK, s5 VCHK=4, s3 tee RAWCPU=1, s6 / s7 tee without
# RAWCPU) + a third tee without RAWCPU, the per-present tee 6000-12000 twice (+ once with GPUHASH), the menu route
cd "$(dirname "$0")/../.."
until grep -q "^E9DONE" port/cmp3/e9.out 2>/dev/null; do sleep 20; done
BIN=port/cmp3/bin15 ONLY=1253667 bash port/cmp3/checks.sh > port/cmp3/checks15.out 2>&1
wf() { while powershell -NoProfile -c "if (@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count) { exit 0 } else { exit 1 }"; do sleep 20; done; }
wf; BIN="$PWD/port/cmp3/bin15" bash port/gen/tee.sh tee_c4k8 0x3FFF35 GOW_EE_PACE_STEPS=64 >> port/cmp3/checks15.out 2>&1
for r in f1 f2; do bash port/cmp3/tee.sh port/cmp3/bin15 c4_$r >> port/cmp3/pres15.out 2>&1; done
bash port/cmp3/tee.sh port/cmp3/bin15 c4_f3 GOW_GPU_MESH_TEE_GPUHASH=1 >> port/cmp3/pres15.out 2>&1
python port/cmp3/hashdep.py port/gen/runs/c4_f3/run.log >> port/cmp3/pres15.out
for s in 1 2 3 4; do wf; bash port/pcsx2cmp/menucheck.sh bin_cmp4 $s >> port/cmp3/menu15.out 2>&1; done
echo FINALDONE >> port/cmp3/menu15.out
