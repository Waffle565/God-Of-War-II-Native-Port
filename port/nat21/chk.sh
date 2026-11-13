#!/bin/bash
# gow2-nat21: pktcheck (+ KCHECK) and reccheck all on the pkx21 harness (ARCH=arm: pka21). usage (WSL root): chk.sh [env...]
H='/mnt/c/Users/lovas/Claude/God Of War II/tools/vu1/pkt'
[ "${ARCH:-x86}" = arm ] && export HN=pka21 || export HN=pkx21
[ $# -gt 0 ] && export "$@"
TAILN=12 bash "$H/checkall.sh" 2>&1 | grep -E "^== |^runs [0-9]+:|carried qw differing|packets differ by|PKT_POISON|kcheck-bad" | sed -E 's/kernels .*kcheck-bad/kcheck-bad/' | cut -c1-300
GOW_VU1PKT_FAMILY=1 bash "$H/reccheck.sh" all 2>&1 | grep -E 'kind' | awk '{ if ($0 !~ /packets differ 0, carried differ 0/) print "FAIL " $0; n++ } END { print "reccheck lines " n }' | head -12
