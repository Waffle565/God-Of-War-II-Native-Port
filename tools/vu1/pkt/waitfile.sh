#!/bin/bash
# gow2-pkt2: wait (at most <seconds>) until <file> is non-empty, then print its first <bytes>. usage: waitfile.sh <file> <seconds> [bytes]
f=$1; t=$2; b=${3:-2000}
for ((i = 0; i < t; i += 10)); do
  [ -s "$f" ] && break
  sleep 10
done
head -c "$b" "$f"
