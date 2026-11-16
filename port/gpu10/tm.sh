#!/bin/bash
# gow2-gpu10: worker ns per Skin tag / per finish, mesh path (GOW_GPU_MESH_TIME=1): tm.sh <name> <bin dir> [ENV=..]
cd "/c/Users/lovas/Claude/God Of War II/port/gpu10" || exit 1
n=$1; b=$2; shift 2
free=$(powershell -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r'); [ "$free" -lt 4 ] && { echo "RAM low"; exit 1; }
BIN=$b bash run.sh $n 230 GOW_GPU_MESH_TIME=1 "$@" > /dev/null 2>&1
grep "gpu-mesh-time" runs/$n/run.log | tail -12 | python -c "
import sys,re
for l in sys.stdin:
    out=[]
    for m in re.finditer(r'(\w+) calls (\d+) ns/call (\d+) verts (\d+) ns/vert ([\d.]+) ms/10s ([\d.]+)', l):
        out.append('%s %s/call %s/vert %sms' % (m.group(1), m.group(3), m.group(5), m.group(6)))
    print(' | '.join(out))"
