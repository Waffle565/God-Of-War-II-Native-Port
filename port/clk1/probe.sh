#!/bin/bash
# sw-clk1: read-only console probe under the console lock: battery % (botbase charge), running title, sysmodules /
# overlays present on the SD (listing only). Output redacted (port/hw/redact_run.py).
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
lock_take "$L" "sw-clk1 $(date '+%Y-%m-%d %H:%M') (read-only probe)" || exit 1
trap 'lock_release "$L"' EXIT
G1="/c/Users/lovas/Claude/God Of War"
FT() { (cd "$G1" && timeout 120 python -I "$OLDPWD/port/hw/redact_run.py" python -I tools/switch_ftp.py "$@"); }
echo "charge: $(bash port/clk1/bot.sh cmd charge)"
echo "title: $(bash port/clk1/bot.sh title)"
for d in atmosphere/contents switch/.overlays config switch; do echo "== $d"; FT ls $d; done
echo "charge: $(bash port/clk1/bot.sh cmd charge)"
