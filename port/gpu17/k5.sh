#!/usr/bin/env bash
# gow2-gpu-kinds: Skin (K5) phase times from [vu1-phase] lines (GOW_VU1PKT_KINDTIME=1), run-weighted. usage: k5.sh <run.log>...
for L in "$@"; do
grep -a "vu1-phase\] runUnlit" "$L" | grep -o "K5 [0-9]* [0-9.]* [0-9.]* [0-9.]* (later tags [0-9.]* / run: [0-9.]* us" |
awk -v f="$L" '{n=$2; N+=n; s+=n*$3; v+=n*$4; k+=n*$5; t+=n*$8; lt+=n*$11} END{if(N) printf "%s: runs %d set-up %.3f vertices %.3f kick %.3f later tags %.2f (%.3f us)\n", f, N, s/N, v/N, k/N, t/N, lt/N}'
done
