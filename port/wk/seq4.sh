#!/usr/bin/env bash
# gpu-wk: tee reference on the base build (t4) and a repeat on new3 (t5), full mask, RAWCPU=1
cd "$(dirname "$0")/../.."
waitfree() { while tasklist //FI "IMAGENAME eq ps2EntryRunner.exe" | grep -q ps2EntryRunner; do sleep 5; done; }
waitfree; BIN="$PWD/port/wk/bin_base" bash port/wk/tee.sh t4 0x3FFF35 GOW_GS_HW_RAWCPU=1; echo t4 done
waitfree; BIN="$PWD/port/wk/bin_new3" bash port/wk/tee.sh t5 0x3FFF35 GOW_GS_HW_RAWCPU=1; echo t5 done
echo ALL_DONE
