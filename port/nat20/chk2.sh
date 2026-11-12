#!/bin/bash
# gow2-nat20: chk.sh plain, then with the scratch poisoned (GOW_VU1PKT_CARRYPOISON=1). usage (WSL root): chk2.sh [env...]
C='/mnt/c/Users/lovas/Claude/God Of War II/port/nat20/chk.sh'
echo '#### plain'; bash "$C" "$@"
echo '#### poison'; bash "$C" GOW_VU1PKT_CARRYPOISON=1 "$@"
