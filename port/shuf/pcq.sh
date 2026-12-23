#!/usr/bin/env bash
# gow2-shuf PC checks of the native shuffle chains (exe port/shuf/bin, `bash port/shuf/pcbuild.sh`). One PC game run at a
# time, each under port/hw/pc_lock.sh (GOW_WINDOW_BACKGROUND=1, GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1). Start only with the
# coordinator's go (PC rule 2026-12-23: one heavy job machine-wide). ONLY="c t m l" picks steps; output port/shuf/pcq_<s>.out
#  c  census: fight run, GOW_GS_SHUFNAT=1, GOW_GS_SHUFNAT_LOG=80 ([gs-shufnat] coverage / fragments, distinct chains)
#  t  fight tee (port/gen/tee.sh, shots 6000..12000 step 50): GOW_GS_SHUFNAT=2 (check mode: page path + native from the
#     same targets, bytes compared) + GOW_GS_SHUFNAT_TEE=1 (the tee's second renderer on the page path). Pass: 0 differing
#     shots, [gs-shufnat] check bad=0
#  m  menu tee (port/pcsx2cmp/menucheck.sh stage 4), same env. Pass: 0 / n differing, check bad=0
#  l  level tees PEGA50 / BOG80 (port/comb4/lrun.py tee, TEE_SECS 200), same env. Pass: 0 differing, check bad=0
cd "$(dirname "$0")/../.."
export GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1
S=${ONLY:-c t m l}
has() { [[ " $S " == *" $1 "* ]]; }
M="GOW_GPU_MESH=0x3FFF35 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64"
sum() { grep -a "gs-shufnat\] chains" "$1" | tail -1 | cut -c1-700; grep -a "gs-shufnat-chk\] BAD" "$1" | head -3; }
if has c; then bash port/shuf/pcrun.sh shuf_cen 300 $M GOW_GS_SHUFNAT=1 GOW_GS_SHUFNAT_LOG=80 > port/shuf/pcq_c.out 2>&1
  sum port/gen/runs/shuf_cen/run.log >> port/shuf/pcq_c.out; grep -a "gs-shufnat-sig" port/gen/runs/shuf_cen/run.log | tail -1 >> port/shuf/pcq_c.out; fi
if has t; then TEE=1 bash port/shuf/pcrun.sh shuf_tee - GOW_GS_SHUFNAT=2 GOW_GS_SHUFNAT_TEE=1 > port/shuf/pcq_t.out 2>&1
  sum port/gen/runs/shuf_tee/run.log >> port/shuf/pcq_t.out; fi
if has m; then
  source port/hw/pc_lock.sh; pc_lock_wait "gow2-shuf (pcq m)" 14400 || exit 1
  export GOW_GS_SHUFNAT=2 GOW_GS_SHUFNAT_TEE=1
  rm -rf port/pcsx2cmp/bin_shuf; mkdir -p port/pcsx2cmp/bin_shuf; cp port/shuf/bin/ps2EntryRunner.exe port/pcsx2cmp/bin_shuf/
  bash port/pcsx2cmp/menucheck.sh bin_shuf 4 > port/shuf/pcq_m.out 2>&1; sum port/pcsx2cmp/runs/mc_bin_shuf_4/run.log >> port/shuf/pcq_m.out
  pc_lock_release; unset GOW_GS_SHUFNAT GOW_GS_SHUFNAT_TEE; fi
if has l; then # (fullcheck's port_run takes the PC lock per run)
  rm -rf port/fullcheck/bin_shuf; mkdir -p port/fullcheck/bin_shuf; cp port/shuf/bin/ps2EntryRunner.exe port/fullcheck/bin_shuf/
  export FCBIN="$PWD/port/fullcheck/bin_shuf"
  for L in PEGA50 BOG80; do TEE_SECS=200 nice -n 19 python -u port/comb4/lrun.py shuf_tee_$L $L tee GOW_GS_SHUFNAT=2 GOW_GS_SHUFNAT_TEE=1
    sum port/comb4/runs/shuf_tee_$L/run.log; done > port/shuf/pcq_l.out 2>&1; fi
echo PCQ_DONE
