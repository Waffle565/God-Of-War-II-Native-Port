#!/usr/bin/env bash
# gow2-iopn28: alternating rounds: n<k> = default (native cmd 0x00), c<k> = GOW_NATIVE_SND_INIT=0 control, same binary. usage: soakab.sh <secs> <rounds>
cd "$(dirname "$0")"; SECS=$1; R=$2
for k in $(seq 1 $R); do
  BIN=b2 bash soak.sh $SECS n$k | grep -v SOAK_DONE
  BIN=b2 EXTRA=GOW_NATIVE_SND_INIT=0 bash soak.sh $SECS c$k | grep -v SOAK_DONE
done
echo SOAKAB_DONE
