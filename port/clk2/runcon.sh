#!/bin/bash
# sw-clk2: copy of port/clk1/runcon.sh (output port/clk2). sw-clk1: copy of port/ab3/runcon.sh (output port/clk1). sw-ab3: copy of port/ab2/runcon.sh. sw-ab2: copy of port/ab1/runcon.sh. sw-ab1: copy of port/trim/runcon.sh, output port/ab1 (r04: OFF 0x222780->0x174E68; r05+: 0x222780 dropped) gow2-trim: copy of port/comb10/runcon.sh, output port/trim. gow2-comb9: copy of port/comb8/runcon.sh. gow2-comb8: copy of port/iopnat/runcon.sh. gow2-iopnat (copy of port/comb4/runcon.sh; output port/iopnat, console script port/ram/con..
# LOAD_STAY for phases 2 / 3; no df: Git Bash df hangs here): one console_hw invocation, output redacted (console address
# / FTP user never in the log). MIG_SRC overridable (a fullcheck level start card for phase 3).
# usage: UPD=<update> [MIG_SRC=..] [LOAD_STAY=120] runcon.sh <out name> "<phases>" [EXTRA_ENV] [EXTRA_ENV2] [EXTRA_ENV3]
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=sw-clk2 CARD_SRC="$G2/port/hw/con1/hw_test.mcd" MIG_SRC="${MIG_SRC:-$G2/port/hw/con1/hw_mig.mcd}" EXTRA_ENV="${3//,0x222780/}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5//,0x222780/}"
echo "C: free $(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r') GB"
# NOTE (sw-clk3, 2026-12-25): the powershell free-space check above can flash a console window on the PC; port/clk3/runcon.sh
# replaces it with python -I shutil.disk_usage (windowless). Copy that line when reusing this script.
bash "${CONSOLE_HW:-$G2/port/ram/console_hw_ram.sh}" ${UPD:?UPD} "$G2/port/clk2/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/clk2/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/clk2/$1.log"
