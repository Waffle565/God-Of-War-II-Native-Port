#!/bin/bash
# gow2-ee2: stop my own Switch build (the process tree of `build_private.sh ee2` / port/ee2/build_sw.sh), by PID
for p in $(pgrep -f "port/ee2/build_sw.sh"); do
  t=$(pstree -p $p | grep -o '([0-9]*)' | tr -d '()')
  echo "killing tree of $p: $(echo $t | wc -w) processes"
  kill $t 2>/dev/null
done
sleep 2; pgrep -fa "ee2" | head
