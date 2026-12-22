#!/bin/bash
# gow2-vu1vis: stop this agent's own build (the session of /root/vu1vis_build.pid, whole tree)
P=$(cat /root/vu1vis_build.pid)
SID=$(ps -o sid= -p "$P" | tr -d ' ')
[ -n "$SID" ] || { echo "not running"; exit 0; }
ps -o pid,cmd -s "$SID" | cut -c1-120
pkill -TERM -s "$SID"; sleep 3; pkill -KILL -s "$SID" 2>/dev/null
ps -o pid,cmd -s "$SID" | cut -c1-120
