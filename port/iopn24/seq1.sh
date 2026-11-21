#!/bin/bash
# gow2-iopn24: fps bisect round 1: update_iopn23 with all three new IOP natives off vs the default nat23b, order alternated
cd "/c/Users/lovas/Claude/God Of War II/port/iopn24" || exit 1
OFF="GOW_NATIVE_SND_FILLTHREAD=0 GOW_NATIVE_SND_VOICESTART=0 GOW_NATIVE_SMPD_CDCB=0"
w() { until [ ! -f ../switch/console.lock ]; do sleep 20; done; sleep $((RANDOM % 7)); [ ! -f ../switch/console.lock ] || w; }
w; bash runcon.sh off1 "Pb 1b" "$OFF"
w; bash runcon.sh off2 "1b Pb" "$OFF"
echo SEQ_DONE
