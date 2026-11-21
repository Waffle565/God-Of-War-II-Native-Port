#!/bin/bash
# gow2-gpu4 (docs/history/gpu-vu1.md "Step 4"): x86 replay harness of the gow2-gpu4 worktree (WSL root). Default with the
# GPU-position self-test (-DVU1N_GPOS_SELFTEST: GPU-path call, then the CPU path from the same start, compared);
# EXTRA=-DVU1N_NOSELF <name> builds without it (GOW_GPU_VU1=4 then leaves the markers in the packets and the replay's
# [gpos-pk] check decodes them as the GS frontend does).
# usage: gpos_build.sh [name, default g2pos]
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-gpu4'
GEN=/root/g2sw/inputs/vu1pregen/vu1n_generado
mkdir -p /root/g2gpu4
rsync -rlc --delete --exclude .git "$WT/" /root/g2gpu4/
REBUILD=1 EXTRA="${EXTRA:--DVU1N_GPOS_SELFTEST}" bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/build.sh" x86 ${1:-g2pos} /root/g2gpu4 "$GEN" 2>&1 | grep -E "error|^-rwx" | head -30
