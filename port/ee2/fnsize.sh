#!/bin/bash
# gow2-ee2: host instructions / stack accesses of some generated functions in two ELFs (static view of register locals)
# usage: fnsize.sh <elf A> <elf B> <function>...   (ee1b's register-locals versions are ee1Xf_<fn>)
OD=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-objdump
for f in "${@:3}"; do
  for e in "$1" "$2"; do
    s=$(/opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm $e | grep -E "${f}_0x" | grep -o "[^ ]*$" | grep -v "Dry|xfWrap" | sort | head -1)
    $OD -d --no-show-raw-insn --disassemble=$s $e > /tmp/fs.txt 2>/dev/null
    printf "%-26s %-40s instr %6d  sp %5d\n" $f "$(basename $e)" $(grep -cE "^ +[0-9a-f]+:" /tmp/fs.txt) $(grep -c "\[sp" /tmp/fs.txt)
  done
done
