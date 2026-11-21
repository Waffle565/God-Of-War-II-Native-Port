#!/bin/bash
# gow2-nat35: per function (mangled name regex): size, instructions, sp loads / stores, calls (WSL). usage: fnstat.sh <elf> <regex>...
B=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-
E=$1; shift
for rx in "$@"; do
  $B"nm" -S --defined-only $E | grep -E " [tTwW] " | grep -E "$rx" | while read a sz t name; do
    s=$((16#$a)); e=$((s + 16#$sz))
    $B"objdump" -d --no-show-raw-insn --start-address=$s --stop-address=$e $E | awk -v n="$name" -v sz=$((16#$sz)) '/^ +[0-9a-f]+:/{i++; if ($0 ~ /\[sp/) { if ($2 ~ /^st/) st++; else ld++ } if ($2=="bl") bl++} END{printf "%6d B %5d ins sp-ld %4d sp-st %4d bl %3d %s\n", sz, i, ld, st, bl, substr(n,1,90)}'
  done
done
