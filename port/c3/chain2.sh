#!/usr/bin/env bash
# gow2-c3: after chain1 (seq1 on bin), the check-mode stages 2 / 5 again on bin2 (aeedcd2: setstage check keyed by seq).
cd "$(dirname "$0")/../.."
t=0; until grep -q "SEQ1_DONE\|FAILED" port/c3/chain1.out 2>/dev/null; do sleep 30; t=$((t+30)); [ $t -gt 43200 ] && exit 1; done
PCBIN=bin2 TAG=b S2="2 5" S1=" " QUICK=0 bash port/c3/seq1.sh
