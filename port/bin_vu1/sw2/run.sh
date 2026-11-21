#!/usr/bin/env bash
cd "/c/Users/lovas/Claude/God Of War II"
R="$PWD/port/bin_vu1/sw2/ps2EntryRunner.exe"; P="$(cygpath -w "$PWD/port/vu1rec/skip.pnach")"
G="40:x,50:x,60:x,70:x,80:x,90:x,100:x,110:x,120:square,122:square,124:triangle,126:square,128:lup*3,132:square,134:square,136:triangle,138:lleft*2,141:square,143:square,145:circle,147:square,150:lup*3,154:square,156:triangle,158:square,160:lright*2,163:square,165:square,167:triangle,170:square,172:square,175:lup*3,179:square,181:triangle,184:square,186:square,190:lleft*2,194:square,196:triangle,200:square,203:lup*3,207:square"
for v in "sw2_def GOW_GS_HW_STATS=1" "sw2_m GOW_VU1_NATIVE_RUN=m"; do
  set -- $v
  bash tools/vu1/run_quiet.sh 215 $1 "$R" "" $2 GOW_SILENT=1 "GOW_PNACH=$P" "GOW_PNACH_SECTIONS=Skip Cutscenes" GOW_MOVIE_NOW=1 GOW_PAD_TEST=1 "GOW_PAD_GUION=$G" >/dev/null 2>&1
done
echo done
