#!/bin/bash
# perf-comb11 step 1: PC build of tmp-comb11-pc, then the replay check (pchash_all.sh). usage: bash port/comb11/pc_step1.sh
cd "$(dirname "$0")/../.."
source port/comb11/pcgate.sh
pc_gate; echo "build $(date +%T)"
bash port/comb11/pcbuild.sh || { echo "PCBUILD FAILED"; exit 1; }
md5sum port/comb11/bin/ps2EntryRunner.exe
pc_gate; echo "replays $(date +%T)"
bash port/comb11/pchash_all.sh
