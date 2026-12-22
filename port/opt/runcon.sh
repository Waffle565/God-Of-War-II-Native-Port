#!/bin/bash
# gow2-opt (copy of port/comb/runcon.sh, output port/opt): one console_hw.sh invocation, output redacted (console
# address / FTP user never in the log). Profiling only: the test build is the CURRENT_DEFAULT package itself.
# usage: UPD=update_comb3 runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=gow2-opt CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="$G2/port/hw/con1/hw_mig.mcd" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}"
: # (df hangs on this PC at times: free space checked separately)
bash "$G2/port/ee1/console_hw.sh" ${UPD:?UPD} "$G2/port/opt/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/opt/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/opt/$1.log"
