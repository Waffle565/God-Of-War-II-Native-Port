#!/bin/bash
# perf-comb11 (2026-12-27): after a run, check that the build that RAN is the one installed. A held L at launch makes
# Atmosphere skip the exefs override and the installed title's own old build runs (79 deko3d shaders, no power meter, no
# warp hook): such a run is invalid. Rule on the pulled log.txt: "[gs-dk] deko3d renderer: N shaders" must exist with
# N = EXPECT_SHADERS when set, else N >= MIN_SHADERS (default 190: packages have 193 / 195 / 196 / 253 (default
# update_comb12: 196, fallback update_comb11d: 195, update_irxfix: 193), the old
# base build 79). A failure prints "LAUNCH CHECK FAIL: build ..." (the session scripts stop on it / mark the run invalid).
# usage: source port/hw/build_check.sh; build_check <run dir>
build_check() {
  local n; n=$(grep -a -m1 -o "deko3d renderer: [0-9]* shaders" "$1/log.txt" 2>/dev/null | sed "s/.*renderer: //; s/ shaders//")
  if [ -z "$n" ]; then echo "LAUNCH CHECK FAIL: build: no deko3d renderer line in $1/log.txt (run invalid)"; return 1; fi
  if [ -n "${EXPECT_SHADERS:-}" ] && [ "$n" != "$EXPECT_SHADERS" ]; then
    echo "LAUNCH CHECK FAIL: build: $n shaders, expected $EXPECT_SHADERS (not the installed build ran; run invalid)"; return 1; fi
  if [ "$n" -lt "${MIN_SHADERS:-190}" ]; then
    echo "LAUNCH CHECK FAIL: build: $n shaders < ${MIN_SHADERS:-190} (the title's own old exefs ran: override skipped; run invalid)"; return 1; fi
  echo "build check ok: $n deko3d shaders"
}
