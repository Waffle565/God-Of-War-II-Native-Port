#!/bin/bash
# histogram of field N of /root/vu1h/dbg_<rec>.txt
cut -d" " -f$2 /root/vu1h/dbg_$1.txt | sort | uniq -c | sort -rn | head -${H:-8}
