#!/bin/bash
# gow2-partgpu: copy of port/mipmesh/runcon.sh (out port/partgpu); gow2-mipmesh: gow2-meshcpu: copy of port/comb/runcon.sh. gow2-comb (copy of port/spr3/runcon.sh; earlier: copy of port/spr2/runcon.sh; earlier: copy of port/spr/runcon.sh; earlier: copy of port/sh24/runcon.sh, output port/spr; BURST_AT / BURST_RUNS passed through to console_hw.sh): one console_hw.sh invocation, output redacted (console address / FTP user never in the log).
# (card: the hw / nat19 runs' card copy; port/hw/card_console.mcd has slot 2 taken: the overwrite prompt defaults to No and the pad script never reaches the fight)
# usage: runcon.sh <out name> "<phases>" [EXTRA_ENV]   (run anywhere; cds to the GoW1 repo root for tools/switch_lib.sh)
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp AGENT=gow2-partgpu CARD_SRC="${CARD_SRC:-$G2/port/hw/con1/hw_test.mcd}" MIG_SRC="$G2/port/hw/con1/hw_mig.mcd" EXTRA_ENV="${3:-}" EXTRA_ENV2="${4:-}" EXTRA_ENV3="${5:-}"
echo "C: free $(powershell -NoProfile -c '[int]((Get-PSDrive C).Free/1GB)' | tr -d '\r')G" & # (Cygwin df hung for minutes here; in the background: the lock take first)
bash "$G2/port/ee1/console_hw.sh" ${UPD:?UPD} "$G2/port/partgpu/$1" "$2" 2>&1 | python -u "$G2/port/hw/redact_run.py" | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/partgpu/$1.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/partgpu/$1.log"
