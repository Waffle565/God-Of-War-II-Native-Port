#!/usr/bin/env bash
# gow2-c3: wait for the seed, then the PC build (pcb.sh), then the exactness sequence (seq1.sh). Max 3 h waiting for the seed.
cd "$(dirname "$0")/../.."
t=0; until grep -q "SEED_DONE" port/c3/seed.out 2>/dev/null; do sleep 20; t=$((t+20)); [ $t -gt 10800 ] && { echo SEED_TIMEOUT; exit 1; }; done
bash port/c3/pcb.sh; tail -3 port/c3/build_bin.log
grep -q BUILD_OK port/c3/build_bin.log || { echo PCBUILD_FAILED; exit 1; }
bash port/c3/seq1.sh
