#!/bin/bash
# gow2-gpu2: dbg.sh over records + a field histogram of the debug lines. usage: m.sh "<recs>" <pattern> [VAR=val ...]
recs=$1; pat=$2; shift 2
for r in $recs; do
  echo "== $r"
  bash "/mnt/c/Users/lovas/Claude/God Of War II/port/gpu2/dbg.sh" $r "$pat" "$@"
  cut -d" " -f5,7,11 /root/vu1h/dbg_$r.txt | sort | uniq -c | sort -rn | head -${H:-5}
done
