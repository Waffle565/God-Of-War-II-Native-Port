#!/bin/bash
# sw-clk1 (copy of port/ab3/bot.sh): one switch_bot.py call through port/hw/redact_run.py (console address / credentials never printed), from the
# GoW1 repo root like console_hw_c8.sh's B(). usage: bash port/ab3/bot.sh <switch_bot args...>
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
timeout 60 python -I "$G2/port/hw/redact_run.py" python -I tools/switch_bot.py "$@"
