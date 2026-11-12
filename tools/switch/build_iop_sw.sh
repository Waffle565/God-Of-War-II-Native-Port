#!/bin/bash
# IOP agents' (gow2-iopn*) Switch build: ext branch $BRANCH (default gow2-switch) with this repo's own inputs, then the
# code-only update package. Replaces the per-agent port/iopnNN/build_swNN.sh, which built with
# /root/g2sw/inputs-iopn6 and so with an OLD runner/gow2_overrides.cpp (update_iopn15b shipped without gow2-hw1's
# native save store and direct-hardware overrides).
# Inputs: /root/g2sw/inputs-iop (created from inputs-hw, the runner / VU1 snapshot of port/hw/build_sw.sh), refreshed
# from the repo before every build: port/overrides/gow2_overrides.cpp -> runner/, the generated IOP files
# ext/PS2Recomp-iop/ps2xIOP/src/native/iopn_*.cpp -> iopn/. The build stops if a copied input differs from its source.
# Check the candidate's console log for "[mc2] native save store" before calling it a default.
# usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash "/mnt/c/Users/lovas/Claude/God Of War II/tools/switch/build_iop_sw.sh" <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
NAME=$1
free -g | sed -n 2p
trap 'bash "$G2/tools/switch/prune_elf.sh"' EXIT
IN=${INPUTS:-/root/g2sw/inputs-iop}
[ -d "$IN" ] || cp -a /root/g2sw/inputs-hw "$IN"
cp "$G2/port/overrides/gow2_overrides.cpp" "$IN/runner/gow2_overrides.cpp"
cmp "$G2/port/overrides/gow2_overrides.cpp" "$IN/runner/gow2_overrides.cpp" || { echo "error: overrides copy differs" >&2; exit 1; }
NAT="$G2/ext/PS2Recomp-iop/ps2xIOP/src/native"
for f in "$NAT"/iopn_*.cpp; do
  b=$(basename "$f")
  cmp -s "$f" "$IN/iopn/$b" || cp "$f" "$IN/iopn/$b"
  cmp "$f" "$IN/iopn/$b" || { echo "error: $b copy differs" >&2; exit 1; }
done
echo "inputs: $IN (overrides md5 $(md5sum "$IN/runner/gow2_overrides.cpp" | cut -c1-12), $(ls "$IN"/iopn/iopn_*.cpp | wc -l) iopn files = repo)"
BRANCH=${BRANCH:-gow2-switch} SRC=/root/src-gow2-iop BUILD_DIR=/root/gow2-iop-build INPUTS="$IN" JOBS=2 \
    bash "$G2/tools/switch/build_switch.sh"
cp /root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf /root/elf_$NAME.elf
ELF=/root/gow2-iop-build/ps2xRuntime/ps2EntryRunner.elf bash "$G2/port/switch/nsp/make_update.sh" "$NAME"
md5sum "$G2/port/switch/out/$NAME/atmosphere/contents/0100D0D0600C0000/exefs/main"
echo BUILD_DONE
