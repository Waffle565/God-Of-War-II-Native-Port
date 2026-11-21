#!/usr/bin/env bash
# WSL (root): keep only the newest KEEP (default 4) /root/elf_*.elf. Each Switch build leaves a ~1 GB ELF there; they
# piled up to 211 GB on 2026-11-12 and filled C: (the WSL disk image lives there). Run after every Switch build.
# gow2-nat34 (2026-11-15): never the CURRENT_DEFAULT's ELF (elf_<CURRENT_DEFAULT>.elf, docs/status.md) and empty ELFs do
# not take a slot: with a 0-byte elf_update_iopn34a.elf among the newest four, a build's prune removed
# elf_update_iopn35b.elf, the default's.
KEEP="${KEEP:-4}"
G2="/mnt/c/Users/lovas/Claude/God Of War II"
DEF=$(grep -m1 '^CURRENT_DEFAULT:' "$G2/docs/status.md" 2>/dev/null | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')
cd /root || exit 1
[ -n "$DEF" ] || { echo "prune_elf: no CURRENT_DEFAULT line readable: nothing pruned"; exit 0; }
ls -t elf_*.elf 2>/dev/null | grep -v -x "elf_$DEF.elf" | while read -r f; do [ -s "$f" ] && echo "$f"; done |
  tail -n +$((KEEP + 1)) | xargs -r echo WOULD_DELETE
