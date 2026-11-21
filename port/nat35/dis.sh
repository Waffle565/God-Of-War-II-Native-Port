#!/bin/bash
# gow2-nat35: disassembly of one function (mangled regex, first match) (WSL). usage: dis.sh <elf> <regex>
B=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-
$B"nm" -S --defined-only $1 | grep -E " [tTwW] " | grep -E "$2" | head -1 | while read a sz t name; do
  s=$((16#$a)); e=$((s + 16#$sz)); $B"objdump" -d --no-show-raw-insn --start-address=$s --stop-address=$e $1 | awk '/^ +[0-9a-f]+:/' | sed "s/<$name/<F/"
done
