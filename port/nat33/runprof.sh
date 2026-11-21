#!/bin/bash
# gow2-nat33: one port/nat33/prof.sh session (profiling on the installed default), output redacted.
# usage: runprof.sh <out name> <run>...   (runs as prof.sh: <name>:<d|m>:<env;env>)
G2="/c/Users/lovas/Claude/God Of War II"
cd "/c/Users/lovas/Claude/God Of War" || exit 1
IP=$(tr -d ' \r\n' < port/switch/bot_ip.txt | sed 's/:.*//; s/[.]/[.]/g')
export TRANSFER=ftp
o=$1; shift
df -h /c | tail -1 | awk '{print "C: free " $4}'
bash "$G2/port/nat33/prof.sh" "$G2/port/nat33/$o" "$@" 2>&1 | sed -u -E "s/$IP/<console>/g; s/(user|USER|pass|PASS)[^ ]*/<redacted>/g" > "$G2/port/nat33/$o.log"
echo "exit ${PIPESTATUS[0]}" >> "$G2/port/nat33/$o.log"
