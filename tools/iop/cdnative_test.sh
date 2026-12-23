#!/bin/sh
# gow2-snd: build + run the native IOP CD read test (tools/iop/cdnative_test.cpp) on WSL / Linux with g++.
# usage: sh tools/iop/cdnative_test.sh <ext worktree> <disc root> <ops> <seed> [out dir]
# Pass: the outputs of GOW_CD_NATIVE=0 / 1 / 2 are identical, "oracle bad 0" in all three, no [cd-native-chk] DIFF.
set -e
EXT=$1; DISC=$2; OPS=${3:-3000}; SEED=${4:-1}; OUT=${5:-/tmp/cdnative}
mkdir -p "$OUT"
I="$EXT/ps2xIOP"
if [ ! -x "$OUT/cdnative_test" ] || [ "$I/src/emulator/imports/iop_cdvd.cpp" -nt "$OUT/cdnative_test" ]; then
  g++ -std=c++20 -O2 -pthread -DPS2X_IOP_NO_IRX=1 -I"$I/include" -I"$I/src" -I"$I/src/emulator" \
    "$(dirname "$0")/cdnative_test.cpp" "$I/src/emulator/imports/iop_cdvd.cpp" "$I/src/emulator/core/iop_memory.cpp" \
    "$I/src/emulator/core/sound_engine.cpp" "$I/src/emulator/core/memory_card.cpp" "$I/src/disc_source.cpp" \
    "$I/src/ps2_path.cpp" -o "$OUT/cdnative_test"
fi
for m in 0 1 2; do
  GOW_CD_NATIVE=$m "$OUT/cdnative_test" "$DISC" "$OPS" "$SEED" > "$OUT/m$m.txt" 2> "$OUT/m$m.err" || echo "mode $m: exit $?"
  echo "mode $m: $(tail -1 "$OUT/m$m.err") | $(grep -c 'cd-native-chk' "$OUT/m$m.err") check diffs | $(grep '\[cd-native\] window' "$OUT/m$m.err" | tail -1)"
done
cmp "$OUT/m0.txt" "$OUT/m1.txt" && cmp "$OUT/m0.txt" "$OUT/m2.txt" && echo "outputs identical ($(wc -l < "$OUT/m0.txt") calls, $(grep -c 'ret=0' "$OUT/m0.txt") failed reads)"
