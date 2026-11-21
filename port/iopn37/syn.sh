#!/bin/bash
# gow2-iopn37: g++ -fsyntax-only of every ps2xIOP TU (WSL), DEF = extra define (e.g. -DPS2X_IOP_NO_IRX=1)
cd "/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-iop/ps2xIOP" || exit 1
fails=0
for f in $(ls src/*.cpp src/modules/*.cpp src/emulator/*.cpp src/emulator/core/*.cpp src/emulator/services/*.cpp src/emulator/imports/*.cpp src/native/iop_native*.cpp); do
  [ "$f" = src/emulator/core/iop_cpu.cpp ] && [ -n "$DEF" ] && continue
  out=$(g++ -std=c++20 -fsyntax-only $DEF -Isrc -Iinclude "$f" 2>&1 | grep -E "error" | head -3)
  [ -n "$out" ] && { echo "== $f"; echo "$out"; fails=$((fails+1)); }
done
echo "FAILS=$fails DEF=$DEF"
