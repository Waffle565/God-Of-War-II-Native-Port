#!/bin/bash
# gow2-nat12 (copy of gow2-nat11 / gow2-clip's build_sw.sh): private Switch build (tools/switch/build_private.sh, copies /root/src-clip + /root/clip-switch-build, JOBS=2) of
# branch gow2-switch + the code-only update package. usage (WSL root): build_sw.sh <update name>
set -euo pipefail
G2="/mnt/c/Users/lovas/Claude/God Of War II"
free -g | sed -n 2p
JOBS=2 bash "$G2/tools/switch/build_private.sh" clip ${BRANCH:-gow2-switch}
ELF=/root/elf_clip.elf bash "$G2/port/switch/nsp/make_update.sh" "$1"
cp /root/elf_clip.elf /root/elf_g2$1.elf
md5sum "$G2/port/switch/out/$1/atmosphere/contents/0100D0D0600C0000/exefs/main"
bash "$G2/tools/switch/prune_elf.sh" || true # (coordinator 2026-11-12: keep the newest 4 /root/elf_*.elf)
echo BUILD_DONE
