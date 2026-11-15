#!/bin/bash
# gow2-ee2: compare generated files of dir $1 with dir $2 (same names); prints the count and the first differing names
cd "$1"; n=0; d=0
for f in *.cpp *.h; do
  n=$((n+1))
  if ! diff -q --strip-trailing-cr "$f" "$2/$f" >/dev/null; then d=$((d+1)); [ "$d" -le 5 ] && echo "DIFF $f"; fi
done
echo "files $n differ $d"
