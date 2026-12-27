#!/bin/bash
# perf-gpualpha: console sessions after the PC crash: s2 image check (B S, REP_K=3, GOW_GPU_IMGHASH=1), s3 timing
# (B S S B, K=15) + the floor diagnostics (N Q, K=15, update_gpuvs4); post_check after each
G2="/c/Users/lovas/Claude/God Of War II"; cd "$G2"; PC="/c/Users/lovas/Claude/God Of War/port/g1long/post_check.sh"
pcheck() { for i in 1 2 3 4 5 6 7 8; do bash "$PC" > "$1" 2>&1; grep -q "POSTCHECK OK" "$1" && return 0; grep -q "POSTCHECK FAIL" "$1" && return 3; done; return 1; }
REP_K=3 RXENV=GOW_GPU_IMGHASH=1 MAXW=${MAXW:-14400} bash port/gpualpha/sess_gpualpha.sh BS > port/gpualpha/sess2.out 2>&1
echo "sess2 done $(date +%T)"; pcheck port/gpualpha/post_check2.out; r=$?; echo "post_check2 rc $r $(date +%T)"; [ $r = 0 ] || exit 1
grep -q SESS_DONE port/gpualpha/sess2.out || exit 1
REP_K=15 MAXW=${MAXW:-14400} bash port/gpualpha/sess_gpualpha.sh BSSBNQ > port/gpualpha/sess3.out 2>&1
echo "sess3 done $(date +%T)"; pcheck port/gpualpha/post_check3.out; echo "post_check3 rc $? $(date +%T)"
