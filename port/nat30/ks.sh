#!/bin/bash
# gow2-nat30: kself on the arm harness, the differing cases
qemu-aarch64 /root/vu1h/kself_pka30 ${1:-100000} ${2:-1} 2>&1 | grep -vE "^\[vu1pkt\]" | grep -iE "differ|bad|case|mismatch|FAIL" | head -${3:-30} | cut -c1-250
