#!/bin/bash
# gow2-tex (copy of port/rz/runcon.sh; output port/tex, console script port/comb4/console_hw_clk.sh: CLOCK_ENV): one console_hw invocation,
# output redacted (console address / FTP user never in the log; every console tool already runs via port/hw/redact_run.py).
# usage: UPD=<update> runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=gow2-tex CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="${MIG_SRC:-$G2/port/hw/con1/hw_mig.mcd}" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}"
echo "C: free $(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r') GB"
bash "${CONSOLE_HW:-$G2/port/tex/console_hw_sess.sh}" ${UPD:?UPD} "$G2/port/tex/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/tex/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/tex/$1.log"
