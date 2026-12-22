#!/bin/bash
# gow2-opt: does devkitA64 GCC link -fprofile-generate for the Switch (libnx, newlib)? (build only, nothing run)
cd "$(dirname "$0")"
export DEVKITPRO=/opt/devkitpro
G=/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcc
$G --version | head -1
$G -O2 -march=armv8-a+crc+crypto -mtp=soft -fPIE -specs=/opt/devkitpro/libnx/switch.specs \
  -fprofile-generate=sdmc:/switch/gow2/pgo -fprofile-update=atomic t.c -L/opt/devkitpro/libnx/lib -lnx -o /tmp/pgot.elf 2>&1 | tail -5
ls -la /tmp/pgot.elf && /opt/devkitpro/devkitA64/bin/aarch64-none-elf-nm /tmp/pgot.elf | grep -E "__gcov_(dump|exit|init|merge_add)|gcov_open" | head
