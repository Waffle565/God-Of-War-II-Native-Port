#!/bin/bash
# gow2-ee2: register-locals outputs: rlall (PS2RECOMP_RL_ALL_FLUSH=1, must equal the first rl output) and rl2 (dirty only)
set -e
G="/mnt/c/Users/lovas/Claude/God Of War II/port/ee2"
PS2RECOMP_RL_ALL_FLUSH=1 bash "$G/gen_out.sh" rlall "register_locals = true" "register_locals_skip = [0x27CB48, 0x27CC00]"
bash "$G/cmpdir.sh" /root/ee2-out-rlall /root/ee2-out-rl
bash "$G/gen_out.sh" rl2 "register_locals = true" "register_locals_skip = [0x27CB48, 0x27CC00]"
echo "dirty-only fallbacks (all locals): $(grep -L 'no local to write back\|^    Ps2SetGprLow64Bits\|^    ctx->' /root/ee2-out-rl2/sub_*.cpp | xargs grep -l 'register locals (ps2xRecomp' | wc -l)"
grep -c "PS2_RL_FLUSH();" /root/ee2-out-rl2/sub_*.cpp | awk -F: '$2>0' | wc -l
