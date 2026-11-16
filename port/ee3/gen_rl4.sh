#!/bin/bash
# gow2-ee3: update_ee2b's generated code (port/ee2/gen_rl3.sh) + GPR-only register locals for the hot functions with
# >= 6 VU0 locals (port/ee2/check_fns.csv ranks <= 80; the per-function sampler A/B decides which keep it)
bash "/mnt/c/Users/lovas/Claude/God Of War II/port/ee3/gen_out.sh" rl4 "register_locals = true" "direct_calls = true" \
  "register_locals_skip = [0x27CB48, 0x27CC00, 0x1034C8, 0x179C50, 0x18B010, 0x16B1D8, 0x13C010, 0x144E48, 0x103C30]" \
  "register_locals_gpr_only = [0x170DB8, 0x143F28, 0x228F90, 0x146818, 0x135E48, 0x16A578, 0x1543E0, 0x144858, 0x160088, 0x143D48, 0x18C950, 0x10AB90, 0x179948, 0x1108A8, 0x237E28]"
