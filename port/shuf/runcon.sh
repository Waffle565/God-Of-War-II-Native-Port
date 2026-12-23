#!/bin/bash
# gow2-shuf: copy of port/comb9/runcon.sh, output port/shuf. gow2-comb9: copy of port/comb8/runcon.sh, output port/comb9. gow2-comb8: copy of port/iopnat/runcon.sh. gow2-iopnat (copy of port/comb4/runcon.sh; output port/iopnat, console script port/ram/console_hw_ram.sh = console_hw.sh +
# LOAD_STAY for phases 2 / 3; no df: Git Bash df hangs here): one console_hw invocation, output redacted (console address
# / FTP user never in the log). MIG_SRC overridable (a fullcheck level start card for phase 3).
# usage: UPD=<update> [MIG_SRC=..] [LOAD_STAY=120] runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=gow2-shuf CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="${MIG_SRC:-$G2/port/hw/con1/hw_mig.mcd}" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}"
echo "C: free $(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r') GB"
bash "${CONSOLE_HW:-$G2/port/ram/console_hw_ram.sh}" ${UPD:?UPD} "$G2/port/shuf/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/shuf/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/shuf/$1.log"
