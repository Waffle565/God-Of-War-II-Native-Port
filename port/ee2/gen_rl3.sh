#!/bin/bash
# gow2-ee2: the generated code of update_ee2b: register locals + direct calls; skipped: the hand-written 0x27CB48 /
# 0x27CC00 (check mode needs their plain files) and the functions that lost with register locals in the sampler
# comparisons (port/ee2/ab_s2.txt, ab_s3.txt: > +4 % self time against the plain function)
bash "/mnt/c/Users/lovas/Claude/God Of War II/port/ee2/gen_out.sh" rl3 "register_locals = true" "direct_calls = true" \
  "register_locals_skip = [0x27CB48, 0x27CC00, 0x1034C8, 0x179C50, 0x18B010, 0x16B1D8, 0x13C010, 0x144E48, 0x103C30]"
