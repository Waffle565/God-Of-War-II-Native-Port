#!/usr/bin/env bash
# gow2-fc10b: after FC10_DONE, rerun the items of port/fc10/rerun.txt one at a time with the PC as quiet as possible:
# before each item wait until no cl / MSBuild / link (Windows), no WSL cc1plus and no larp.exe, at most 20 min, then run
# anyway (but never while a cc1plus runs with free RAM < 10 GB: PC manager rule 2026-12-24). Same env as run.sh. The
# suite-end state is kept in port/fc10/fc/state_suite_end.json. Log port/fc10/rerun_progress.txt.
cd "$(dirname "$0")/../.."
O=port/fc10; F=port/fullcheck
export PATH="$PWD/port/comb4/shim:$PATH"
export GOW_AUDIO_OUT=0 GOW_PC_NOPAD=1 GOW_WINDOW_BACKGROUND=1
export GOW_CD_NATIVE=1 GOW_VU1PKT_PARTKEYS=1 GOW_VU1PKT_PARTEEXP=1
export PC_LOCK_MINRAM_GB=5 PC_LOCK_SLOTS=1 FC_P2REUSE=1
export FC_OUT="$PWD/$O/fc" FCBIN="$PWD/$F/bin_fc10"
P=$O/rerun_progress.txt
log() { echo "$(date '+%F %T') $*" >> $P; }
busy() { tasklist //NH //FO CSV 2>/dev/null | grep -i -c -E '^"(cl|MSBuild|link|larp)\.exe"'; }
cc1() { tasklist //FI "IMAGENAME eq vmmemWSL" //NH | grep -q vmmemWSL || { echo 0; return; }; timeout 60 wsl.exe -e pgrep -c -x cc1plus 2>/dev/null | tr -dc '0-9' || echo 0; }
ram() { powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" 2>/dev/null | tr -dc '0-9'; }
for it in $(awk '{print $1}' $O/rerun.txt | sort -u); do
  t=0
  while :; do
    b=$(busy); c=$(cc1); c=${c:-0}; r=$(ram)
    [ "$b" = 0 ] && [ "$c" = 0 ] && [ "${r:-0}" -ge 8 ] && break
    if [ $t -ge 1200 ] && ! { [ "$c" != 0 ] && [ "${r:-0}" -lt 10 ]; }; then log "$it: 20 min waited, running anyway (busy $b, cc1plus $c, RAM $r GB)"; break; fi
    [ $t = 0 ] && log "$it: WAIT busy $b cc1plus $c RAM $r GB"
    sleep 60; t=$((t+60))
  done
  log "START $it (busy $(busy), cc1plus $(cc1), RAM $(ram) GB)"
  python $O/fc10.py drop "$it"
  python -u $F/fullcheck.py run --only "$(python $O/fc10.py rx "$it" | tr -d '\r')" fc10 >> $O/rerun.out 2>&1
  log "END $it $(python $O/fc10.py status "$it" | tr -d '\r')"
done
FC_OUT="$FC_OUT" python -u $F/fullcheck.py report > /dev/null 2>&1
log "RERUN_DONE"
