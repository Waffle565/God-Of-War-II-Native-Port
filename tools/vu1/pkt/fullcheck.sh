#!/bin/bash
# gow2-nat8: every exactness check of the typed packet path in one go (WSL root): pktcheck on the three VIF streams,
# KCHECK (the typed kernels against the family kernels on copies), forced declines, reccheck all (GOW_VU1PKT_FAMILY=1).
# ARCH=arm: the aarch64 harness through qemu. Prints only the summary lines; "FAIL" lines on any difference.
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sum() { grep -E '^== |\[vu1pkt\]|differ' | grep -vE '^(carried qw differing|packets differ by kind:)' ; }
echo "## pktcheck"; bash "$H/checkall.sh" 2>&1 | sum
echo "## pktcheck KCHECK"; GOW_VU1PKT_KCHECK=1 bash "$H/checkall.sh" 2>&1 | sum
echo "## pktcheck FORCE_DECLINE"; GOW_VU1PKT_FORCE_DECLINE=1 bash "$H/checkall.sh" 2>&1 | sum
echo "## reccheck all"; GOW_VU1PKT_FAMILY=1 bash "$H/reccheck.sh" all 2>&1 | grep -E 'kind' | awk '{ if ($0 !~ /packets differ 0, carried differ 0/) print "FAIL " $0; n++ } END { print "reccheck lines " n }'
