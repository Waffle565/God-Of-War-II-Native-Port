#!/bin/bash
# gow2-nat34: sizes of the symbols matching pat.txt in the given ELFs / objects (syms.sh). usage (WSL root): symsz.sh <elf|obj>...
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAT=$(cat "$D/pat.txt") bash "$D/syms.sh" "$@"
