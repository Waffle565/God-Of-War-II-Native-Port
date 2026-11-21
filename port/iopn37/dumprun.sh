#!/bin/bash
# gow2-iopn37: one 45 s run of <bin dir> dumping IOP RAM at cmd 0x00's return and the first 8 cmd 0x0a returns
# usage: dumprun.sh <bin dir> <name>
cd "$(dirname "$0")"
mkdir -p dumps; W="$(cygpath -m "$(pwd)/dumps")"
timeout 120 bash run1.sh "$(pwd)/$1" dump_$2 45 0 GOW_IOP_THREAD=0 "PS2X_IOP_CMD0_DUMP=$W/${2}_cmd0.bin" "PS2X_IOP_CMD_DUMP=0a:$W/${2}_c0a" >/dev/null 2>&1
ls dumps | grep -c "^$2_"
