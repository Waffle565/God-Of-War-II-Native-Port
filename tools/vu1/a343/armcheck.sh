#!/bin/bash
# gow2-nat2 (WSL root): family exactness of records on the aarch64 harness under qemu-aarch64 (binfmt is not always
# registered after a WSL restart). usage: armcheck.sh <arm harness> <records>...
h=$1; shift
for r in "$@"; do
  echo "== $r (aarch64)"
  GOW_VU1N_REPLAY_FAMS=3f GOW_VU1N_REPLAY_NONFAM=1 /usr/bin/qemu-aarch64 "$h" "$r" 2>&1 | grep -E 'records,|no family|fam [0-9] \(' | grep -v ': 0 runs'
done
