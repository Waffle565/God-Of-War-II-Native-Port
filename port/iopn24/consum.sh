#!/bin/bash
# gow2-iopn24 (copy of port/nat23/sum.sh): per run dir: fps / audio error lines from log.txt
for L in "$@"; do for f in "$L"/run*/log.txt; do [ -f "$f" ] || continue
  echo "== $f"
  grep -a -c -E '989 ERROR|ERROR 55' "$f" | sed 's/^/ERROR55 /'; grep -a -c 'OUT OF DATA' "$f" | sed 's/^/OUTOFDATA /'
  grep -a -E 'native save store|direct hardware calls|missing_audible=[1-9]|interpreted=[1-9]|ended=|Save Complete' "$f" | head -5
  grep -a -E 'fps' "$f" | tail -3
done; done
