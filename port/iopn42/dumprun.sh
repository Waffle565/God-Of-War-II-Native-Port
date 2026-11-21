#!/bin/bash
# gow2-iopn42 (from iopn40): one run of <bin dir> dumping IOP RAM at cmd 0x00's return and at batch (cmd 0x4d) returns
# FROM .. FROM + 7 (gameplay, fn 0b running); usage: dumprun.sh <bin dir> <name> [FROM] [secs]
cd "$(dirname "$0")"
mkdir -p dumps; W="$(cygpath -m "$(pwd)/dumps")"
timeout $(( ${4:-120} + 80 )) bash run1.sh "$1" dump_$2 ${4:-120} 0 GOW_IOP_THREAD=0 "PS2X_IOP_CMD0_DUMP=$W/${2}_cmd0.bin" "PS2X_IOP_CMD_DUMP=${CMD:-4d}:$W/${2}_c${CMD:-4d}" PS2X_IOP_CMD_DUMP_FROM=${3:-3000} >/dev/null 2>&1
ls dumps | grep -c "^$2_"
