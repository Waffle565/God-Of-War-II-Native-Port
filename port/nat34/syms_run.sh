#!/bin/bash
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAT=$(cat "$D/pat.txt") bash "$D/syms.sh" /root/elf_update_nat34b.elf
