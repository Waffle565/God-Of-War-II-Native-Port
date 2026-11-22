#!/usr/bin/env bash
# gpu-mile2: which of gow2-gpuk's new families differ in the tee (RAWCPU=1), shots 6500-8500 (41), 340 s
cd "$(dirname "$0")/../.."
t() { n=$1; m=$2; shift 2; SECS=340 SHOTS=$(seq -s, 6500 50 8500) bash port/gen/tee.sh "$n" "$m" GOW_GS_HW_RAWCPU=1 "$@"; }
t e1 0xF7F35; t e2 0x377F35; t e3 0x7FF35
echo BIS_DONE
