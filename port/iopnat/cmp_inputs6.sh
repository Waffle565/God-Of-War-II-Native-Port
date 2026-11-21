#!/bin/bash
# gow2-iopn6: md5 of each input folder of /root/g2sw/inputs vs inputs-iopn6
cd /root/g2sw || exit 1
for d in include runner vu1pregen iopn; do
  for i in inputs inputs-iopn6; do
    [ -d "$i/$d" ] || { echo "$d $i missing"; continue; }
    printf '%s %s %s\n' "$d" "$i" "$(cd "$i/$d" && find . -type f -exec md5sum {} + | sort -k2 | md5sum | cut -c1-8)"
  done
done
