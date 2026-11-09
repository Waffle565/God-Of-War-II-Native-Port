#!/bin/bash
# gow2-vu1sw: copy the gow2-switch worktree into /root/g2vu (rsync -c) and rebuild the named harnesses from it.
# usage: sync_build.sh <x86 name|-> <arm name|-> [vu1n_generado dir]
set -e
WT='/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-switch'
GEN=${3:-/root/g2sw/inputs/vu1pregen/vu1n_generado}
rsync -rlc --delete --exclude .git "$WT/" /root/g2vu/
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "$1" != - ] && REBUILD=1 bash "$HERE/build.sh" x86 "$1" /root/g2vu "$GEN" 2>&1 | grep -E "error|^-rwx" | head -20
[ "$2" != - ] && REBUILD=1 bash "$HERE/build.sh" arm "$2" /root/g2vu "$GEN" 2>&1 | grep -E "error|^-rwx" | head -20
true
