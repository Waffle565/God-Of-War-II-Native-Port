#!/bin/bash
# compares the Switch build input snapshots (md5 of every file per folder)
cd /root/g2sw
for d in include runner vu1pregen iopn; do
  for i in inputs inputs-snd2 inputs-iopn5; do
    printf '%s %s %s\n' "$d" "$i" "$(cd "$i/$d" && find . -type f -exec md5sum {} + | sort -k2 | md5sum | cut -c1-8)"
  done
done
