#!/usr/bin/env bash
# gow2-irxfix: waits until the fc10 suite holds at its item boundary (port/fc10/hold.req set by the caller), then the PC
# build with -MP2 (no game runner alive: RAM for the 4.4 GB iopn_989nomid TU). Output port/irxfix/pcbuild.out
cd "$(dirname "$0")/../.."
t0=$(cat port/irxfix/hold_t0.txt)
while [ -f port/fc10/run.on ] && kill -0 "$(cat port/fc10/run.pid 2>/dev/null)" 2>/dev/null; do
  h=$(grep 'HOLD (item boundary)' port/fc10/progress.txt | tail -1 | cut -c1-19)
  [ -n "$h" ] && [[ ! "$h" < "$t0" ]] && break
  sleep 20
done
echo "held: $(tail -1 port/fc10/progress.txt)" > port/irxfix/pcbuild.out
bash port/irxfix/pcbuild.sh >> port/irxfix/pcbuild.out 2>&1; echo "EXIT $?" >> port/irxfix/pcbuild.out
