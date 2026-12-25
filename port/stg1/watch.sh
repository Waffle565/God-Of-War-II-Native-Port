#!/usr/bin/env bash
# gow2-stg1: during the WSL build, every 10 s: WSL used memory (max), Windows free RAM / commit (min); stops the build if
# larp.exe starts. Output port/stg1/peak.txt. Ends when port/stg1/build_<name>.log has an EXIT line.
cd "$(dirname "$0")/../.."
LOG=port/stg1/build_$1.log; maxu=0; minf=999; minc=999
while ! grep -q '^EXIT' "$LOG" 2>/dev/null; do
  u=$(wsl.exe -u root -e bash -c "free -m | awk 'NR==2{print \$3}'" 2>/dev/null | tr -dc 0-9)
  read f c < <(powershell.exe -NoProfile -c "\$o=Get-CimInstance Win32_OperatingSystem; '{0:N1} {1:N1}' -f (\$o.FreePhysicalMemory/1MB), (\$o.FreeVirtualMemory/1MB)" | tr -d '\r' | tr ',' '.')
  [ -n "$u" ] && [ "$u" -gt "$maxu" ] && maxu=$u
  awk -v a="$f" -v b="$minf" 'BEGIN{exit !(a<b)}' && minf=$f
  awk -v a="$c" -v b="$minc" 'BEGIN{exit !(a<b)}' && minc=$c
  echo "wsl_used_max_mb=$maxu win_free_min_gb=$minf win_commit_min_gb=$minc last=$(date +%T)" > port/stg1/peak.txt
  if tasklist //FI "IMAGENAME eq larp.exe" 2>/dev/null | grep -qi larp.exe; then
    echo "larp.exe started $(date +%T): build stopped" >> port/stg1/peak.txt
    wsl.exe -u root -e bash -c 'k(){ for c in $(pgrep -P $1); do k $c; done; kill -TERM $1; }; k $(cat /root/stg1_build.pid)'; exit 1
  fi
  sleep 10
done
