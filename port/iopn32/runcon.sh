#!/bin/bash
# gow2-iopn32 (from nat25): one console_hw.sh invocation, output redacted (console address / FTP user never in the log).
# (card: the hw / nat19 runs' card copy; port/hw/card_console.mcd has slot 2 taken: the overwrite prompt defaults to No and the pad script never reaches the fight)
# usage: runcon.sh <out name> "<phases>" [EXTRA_ENV]   (run anywhere; cds to the GoW1 repo root for tools/switch_lib.sh)
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=gow2-iopn32 CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="$G2/port/hw/con1/hw_mig.mcd" EXTRA_ENV="${3:-}"
df -h /c | tail -1 | awk '{print "C: free " $4}'
bash "$G2/port/hw/console_hw.sh" ${UPD:?UPD} "$G2/port/iopn32/$1" "$2" 2>&1 | sed -u -E "s/$IP/<console>/g; s/[0-9]{1,3}[.][0-9]{1,3}[.][0-9]{1,3}[.][0-9]{1,3}(:[0-9]+)?/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/iopn32/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/iopn32/$1.log"
