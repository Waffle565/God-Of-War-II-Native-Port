#!/bin/bash
# gow2-nat34: sizes of the set-up symbols in the arm harness objects (base vs current)
for o in /root/vu1h/obj_pka34o/ps2_vu1_core.o /root/vu1h/obj_pka34/ps2_vu1_core.o; do echo "== $o"; aarch64-linux-gnu-nm -S -C --size-sort "$o" | grep -E "tset::(tagT|pathA|pro)\b|tset::tagT|runUnlit<[456]>\(" | awk '{printf "%d %s\n", strtonum("0x"$2), substr($0, index($0,$4), 110)}'; done
