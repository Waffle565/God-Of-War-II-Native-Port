#!/bin/bash
# The console default for session scripts (sw-inst, 2026-12-25): DEFN / DEFM = name and main md5 of the CURRENT_DEFAULT
# line of docs/status.md, read once when a session starts (its per-run guard then stops the session if the line changes).
# The console scripts' restore (port/hw/console_hw.sh, port/comb8/console_hw_c8.sh, port/comb10/console_hw_c10.sh) reads
# the same line itself. usage (from the repo root): source port/hw/cur_default.sh
_cdl=$(grep '^CURRENT_DEFAULT:' docs/status.md | head -1)
DEFN=$(printf '%s\n' "$_cdl" | sed 's/^CURRENT_DEFAULT: *//; s/ .*//')
DEFM=$(printf '%s\n' "$_cdl" | sed 's/^[^ ]* [^ ]* main_md5=//; s/ .*//')
unset _cdl
[ -n "$DEFN" ] && [ ${#DEFM} = 32 ] || { echo "CURRENT_DEFAULT line not readable"; exit 1; }
