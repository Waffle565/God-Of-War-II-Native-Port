#!/usr/bin/env bash
# WSL (root): delete Switch build ELFs in /root ONLY from an explicit list, given by the caller for its own work line.
#   bash tools/switch/prune_elf.sh <name>...            dry run (default): prints what WOULD be deleted, deletes nothing
#   bash tools/switch/prune_elf.sh --execute <name>...  deletes exactly the listed files that pass the checks
# <name> is a file name in /root (elf_update_cpu1.elf) or its tag (update_cpu1); no paths, no globs.
# Never deleted, even when listed: the CURRENT_DEFAULT's ELF (docs/status.md), GoW1 ELFs (elf_g1*, elf_update_g1*,
# elf_*gow1*), and every name in PROTECT (space-separated tags or file names).
# Called with no names it only lists /root/elf_*.elf and exits: the old "keep the newest 4" mode is gone, because on
# 2026-12-25 it deleted GoW1's g1base / g1pb1 ELFs during a GoW II build (docs/storage.md, disk-c audit step 2).
set -u
G2="/mnt/c/Users/lovas/Claude/God Of War II"
EXECUTE=0
[ "${1:-}" = "--execute" ] && { EXECUTE=1; shift; }
cd /root || exit 1

to_file() { case "$1" in elf_*.elf) echo "$1" ;; *) echo "elf_$1.elf" ;; esac; }

if [ $# -eq 0 ]; then
  echo "prune_elf: no names given: nothing deleted. ELFs in /root (newest first):"
  ls -lt elf_*.elf 2>/dev/null | awk '{print "  " $5, $6, $7, $8, $9}'
  exit 0
fi

DEF=$(grep -m1 '^CURRENT_DEFAULT:' "$G2/docs/status.md" 2>/dev/null | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')
[ -n "$DEF" ] || { echo "prune_elf: no CURRENT_DEFAULT line readable: nothing deleted"; exit 1; }
PROTECTED="$(to_file "$DEF")"
for p in ${PROTECT:-}; do PROTECTED="$PROTECTED $(to_file "$p")"; done

LIST=""
for n in "$@"; do
  f=$(to_file "$n")
  case "$f" in */*|*'*'*|*'?'*) echo "  refuse $n: not a plain file name"; continue ;; esac
  case "$f" in elf_g1*|elf_update_g1*|*gow1*) echo "  refuse $f: GoW1 ELF"; continue ;; esac
  case " $PROTECTED " in *" $f "*) echo "  refuse $f: protected (default or PROTECT)"; continue ;; esac
  [ -f "$f" ] || { echo "  skip $f: not present"; continue; }
  LIST="$LIST $f"
done

[ -n "$LIST" ] || { echo "prune_elf: nothing to delete"; exit 0; }
echo "prune_elf: list for deletion:"
for f in $LIST; do echo "  $(stat -c '%s %y' "$f" | cut -c1-30) $f"; done
if [ "$EXECUTE" = 1 ]; then
  for f in $LIST; do rm -f -- "$f" && echo "  deleted $f"; done
else
  echo "prune_elf: dry run, nothing deleted (add --execute)"
fi
