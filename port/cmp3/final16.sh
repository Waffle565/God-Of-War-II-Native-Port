#!/usr/bin/env bash
# gow2-cmp4: the rest of the full PC checks on bin15 (s1 is in checks15.out), one runner machine-wide: wait for a free
# moment + a random 10-25 s back-off, start, and if another agent's runner started within 4 s of mine, stop mine and retry.
cd "$(dirname "$0")/../.."
cnt() { powershell -NoProfile -c "@(Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\").Count" | tr -d '\r'; }
starts() { powershell -NoProfile -c "Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\" | % { [int](\$_.CreationDate - [datetime]'2026-01-01').TotalSeconds }" | tr -d '\r'; }
step() { # step <out> <cmd...>
  local out=$1; shift
  while :; do
    while [ "$(cnt)" != 0 ]; do sleep 5; done
    sleep $((10 + RANDOM % 16)); [ "$(cnt)" != 0 ] && continue
    "$@" >> "$out" 2>&1 & local job=$!
    sleep 12
    local s; s=$(starts | sort -n); local n; n=$(echo "$s" | grep -c .)
    if [ "$n" -ge 2 ] && [ $(( $(echo "$s" | tail -1) - $(echo "$s" | head -1) )) -le 4 ]; then
      echo "collision, retry: $*" >> port/cmp3/final16.log
      pkill -P $job 2>/dev/null; for p in $(ps -ef | awk -v j=$job '$3==j {print $2}'); do pkill -P $p; kill $p; done; kill $job 2>/dev/null
      sleep 3; for w in $(powershell -NoProfile -c "Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\" | ? { \$_.ExecutablePath -like '*cmp3*' } | % { \$_.ProcessId }" | tr -d '\r'); do taskkill //PID $w //T //F > /dev/null; done
      sleep 30; continue
    fi
    wait $job; return
  done
}
for n in 2 3 5 6 7; do step port/cmp3/checks16.out env BIN=port/cmp3/bin15 ONLY=$n bash port/cmp3/checks.sh; done
step port/cmp3/checks16.out env BIN="$PWD/port/cmp3/bin15" bash port/gen/tee.sh tee_c4k8 0x3FFF35 GOW_EE_PACE_STEPS=64
for r in f1 f2; do step port/cmp3/pres16.out bash port/cmp3/tee.sh port/cmp3/bin15 c4_$r; done
step port/cmp3/pres16.out bash port/cmp3/tee.sh port/cmp3/bin15 c4_f3 GOW_GPU_MESH_TEE_GPUHASH=1
python port/cmp3/hashdep.py port/gen/runs/c4_f3/run.log >> port/cmp3/pres16.out
for s in 1 2 3 4; do step port/cmp3/menu16.out bash port/pcsx2cmp/menucheck.sh bin_cmp4 $s; done
echo FINALDONE >> port/cmp3/menu16.out
