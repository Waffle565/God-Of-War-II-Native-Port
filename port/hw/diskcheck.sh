#!/bin/bash
# exits 1 (and says so) when C: has less than 10 GB free
f=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d '\r')
echo "C: free ${f} GB"; [ "$f" -ge 10 ] || { echo "C: BELOW 10 GB: stop"; exit 1; }
