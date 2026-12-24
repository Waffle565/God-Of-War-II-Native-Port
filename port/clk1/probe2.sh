#!/bin/bash
# sw-clk1: read-only probe 2: sys-clk / status-monitor config and logs (get + ls only), battery %.
cd "$(dirname "$0")/../.."
source port/hw/console_lock.sh
L=port/switch/console.lock
lock_take "$L" "sw-clk1 $(date '+%Y-%m-%d %H:%M') (read-only probe 2)" || exit 1
trap 'lock_release "$L"' EXIT
G1="/c/Users/lovas/Claude/God Of War"; O="$PWD/port/clk1/probe"; mkdir -p "$O"
FT() { (cd "$G1" && timeout 120 python -I "$OLDPWD/port/hw/redact_run.py" python -I tools/switch_ftp.py "$@"); }
for d in config/sys-clk config/status-monitor atmosphere/contents/00FF0000636C6BFF atmosphere/contents/00FF0000636C6BFF/flags; do echo "== $d"; FT ls $d; done
FT get config/sys-clk/config.ini "$O/sysclk_config.ini"
FT get config/status-monitor/config.ini "$O/statmon_config.ini"
FT get config/sys-clk/log.txt "$O/sysclk_log.txt"
echo "charge: $(bash port/clk1/bot.sh cmd charge)"
