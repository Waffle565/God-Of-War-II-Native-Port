#!/bin/bash
# gow2-nat21: delete the second check copy (/root/g2pk21b, harness pkx21b) and the agent's temp logs. usage (WSL root): clean.sh
rm -rf /root/g2pk21b /root/vu1h/obj_pkx21b
rm -f /root/vu1h/pkx21b /root/vu1h/pktcheck_pkx21b /root/vu1h/kself_pkx21b /root/vu1h/gen_pkx21b /root/vu1h/rt_pkx21b /root/vu1h/sync_pkx21b.log
rm -f /root/vu1h/n21_q2.log /root/vu1h/n21_sv2.log
du -sh /root/vu1h 2>/dev/null | tail -1; df -h / | tail -1
