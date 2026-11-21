#!/bin/bash
# gow2-gpu4: x86 replay harness of the gow2-gpu4 worktree with the GPU-position self-test (VU1N_GPOS_SELFTEST)
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-gpu4'
GEN=/root/g2sw/inputs/vu1pregen/vu1n_generado
mkdir -p /root/g2gpu4
rsync -rlc --delete --exclude .git "$WT/" /root/g2gpu4/
REBUILD=1 EXTRA="${EXTRA:--DVU1N_GPOS_SELFTEST}" bash "/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/harness/build.sh" x86 ${1:-g2pos} /root/g2gpu4 "$GEN" 2>&1 | grep -E "error|^-rwx" | head -30
