#!/bin/bash
# gow2-rz console session 2 (handheld): fps of the native stages, same package both ways: 1b = GOW_GPU_MESH_NATRZ=0
# (the emulated stages, = update_comb7's mesh path), 1x = GOW_GPU_MESH_NATRZ=1. p1 at the package's clocks (max: EMC
# 1600 / GPU 460.8), p2 at GPU 307.2 MHz (EMC max): ROUNDS pairs each (alternating order).
cd "$(dirname "$0")/../.."
export CONSOLE_HW="$PWD/port/comb4/console_hw_clk.sh"
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 10; t=$((t + 10)); done; sleep 3; }
run() { for try in 1 2 3 4 5; do waitcon; UPD=${UPD:-update_rz1} bash port/rz/runcon.sh "$@"; grep -q "console locked\|game did not start" "port/rz/$1.log" || return 0; done; }
PH=${PH:-1b 1x 1x 1b 1b 1x}
[ "${MAXRUN:-1}" = 1 ] && run p1${TAG:-} "$PH" "GOW_GPU_MESH_NATRZ=0" "GOW_GPU_MESH_NATRZ=1"
export CLOCK_ENV="GOW_EMC_MHZ=max GOW_GPU_MHZ=307.2"
[ "${LOWRUN:-1}" = 1 ] && run p2${TAG:-} "$PH" "GOW_GPU_MESH_NATRZ=0" "GOW_GPU_MESH_NATRZ=1"
echo CON2_DONE
