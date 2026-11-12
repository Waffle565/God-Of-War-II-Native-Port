#!/bin/bash
# gow2-nat8: every exactness check of the typed packet path in one go (WSL root): pktcheck on the three VIF streams,
# KCHECK (the typed kernels against the family kernels on copies), forced declines, reccheck all (GOW_VU1PKT_FAMILY=1).
# ARCH=arm: the aarch64 harness through qemu. Prints the summary lines; "FAIL" on any difference.
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sum() {
  awk '/^== /{print; next}
       /^runs [0-9]+:/{ if ($0 !~ /packets differ 0, carried state after differs 0/) print "FAIL " $0; else print "  ok: packets differ 0, carried state after differs 0"; next }
       /^(carried qw differing|packets differ by kind:)/{ sub(/^[^:]*\)?:/, ""); if ($0 ~ /[0-9]/) print "FAIL list:" $0; next }
       /\[vu1pkt\]/{ print "  " $0 }'
}
echo "## pktcheck"; TAILN=12 bash "$H/checkall.sh" 2>&1 | sum
echo "## pktcheck KCHECK"; TAILN=12 GOW_VU1PKT_KCHECK=1 bash "$H/checkall.sh" 2>&1 | sum
echo "## pktcheck FORCE_DECLINE"; TAILN=12 GOW_VU1PKT_FORCE_DECLINE=1 bash "$H/checkall.sh" 2>&1 | sum
echo "## reccheck all"; GOW_VU1PKT_FAMILY=1 bash "$H/reccheck.sh" all 2>&1 | grep -E 'kind' | awk '{ if ($0 !~ /packets differ 0, carried differ 0/) print "FAIL " $0; n++ } END { print "reccheck lines " n }'
