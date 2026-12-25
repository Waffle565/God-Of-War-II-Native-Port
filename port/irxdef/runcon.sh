#!/bin/bash
# sw-inst (2026-12-25): copy of port/trim/runcon.sh, output port/irxdef, no powershell (free space by python). One
# console_hw invocation, output redacted (console address / FTP user never in the log). MIG_SRC overridable.
# usage: UPD=<update> [MIG_SRC=..] [LOAD_STAY=120] runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=sw-inst CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="${MIG_SRC:-$G2/port/hw/con1/hw_mig.mcd}" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}"
echo "C: free $(python -I -c "import shutil; print(shutil.disk_usage('C:/').free >> 30)") GB"
bash "${CONSOLE_HW:-$G2/port/comb10/console_hw_c10.sh}" ${UPD:?UPD} "$G2/port/irxdef/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/irxdef/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/irxdef/$1.log"
