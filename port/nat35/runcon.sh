#!/bin/bash
# gow2-nat35: one console_hw.sh invocation, its output through port/hw/redact_run.py (console address / FTP login never
# in the log). UPD = the test build, UPD2 = a second test build (phase 2b). Card: port/hw/con1's card copies.
# usage: runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]  (cds to the GoW1 repo root for tools/switch_lib.sh)
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
export TRANSFER=ftp AGENT=gow2-nat35 CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="$G2/port/hw/con1/hw_mig.mcd" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}" UPD2="${UPD2:-}"
df -h /c | tail -1 | awk '{print "C: free " $4}'
bash "$G2/port/nat35/console_hw.sh" ${UPD:?UPD} "$G2/port/nat35/$1" "$2" 2>&1 | python -I "$G2/port/hw/redact_run.py" > "$G2/port/nat35/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/nat35/$1.log"
