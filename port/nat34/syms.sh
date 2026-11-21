#!/bin/bash
# gow2-nat34: symbol sizes matching a pattern in two ELFs. usage (WSL root): syms.sh <pattern> <elf>...
P=${PAT:-$1}; [ -n "$PAT" ] || shift
NM=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm; [ -x $NM ] || NM=aarch64-linux-gnu-nm
for e in "$@"; do echo "== $e"; $NM -S -C "$e" | grep -E "$P" | awk '{printf "%d %s ", strtonum("0x"$2), $3; for(i=4;i<=NF;i++) printf "%s ", $i; print ""}' | cut -c1-150 | sort -k3 | head -20; done
