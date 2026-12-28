#!/bin/bash
# comb12 (2026-12-28): port/c11d/runcon_c11d.sh with output port/comb12/<out> (same console script port/c11d/console_hw_c11d.sh). c11d: Was: sw-cpu2ab heat hour: runcon.sh with console_hw_heat.sh; copy of port/clk3/runcon.sh (output port/cpu2ab, console script port/cpu2ab/console_hw_heat.sh = c8 without
# the save-store pulls). One console_hw invocation, output redacted (console address / FTP user never in the log).
# usage: UPD=<update> [MIG_SRC=..] [LOAD_STAY=120] runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=comb12 CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="${MIG_SRC:-$G2/port/hw/con1/hw_mig.mcd}" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}"
echo "C: free $(python -I -c "import shutil; print(shutil.disk_usage('C:/').free >> 30)") GB"
bash "$G2/port/c11d/console_hw_c11d.sh" ${UPD:?UPD} "$G2/port/comb12/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/comb12/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/comb12/$1.log"
