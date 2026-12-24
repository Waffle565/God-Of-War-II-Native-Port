#!/bin/bash
# The machine-wide PC build lock (eenat-L00, 2026-12-24; docs/ee-native-plan.md s. 4.4): ONE build at a time across all
# agents, modelled on port/hw/pc_lock.sh. Slot file port/hw/build.lock of the master repo (fixed path, BUILD_LOCK_HOME), taken by one atomic noclobber create holding
# "<owner> <date> pid <bash pid> t <epoch>"; stale (removed) when that pid is gone or older than BUILD_LOCK_MAX_S
# (default 4 h). The slot is taken only while
#   - no cl.exe / link.exe / MSBuild.exe / ninja.exe runs (a build that ignores the lock still blocks us),
#   - Windows free RAM >= BUILD_LOCK_MINRAM_GB (default 6) and C: free >= BUILD_LOCK_MINC_GB (default 60),
#   - larp.exe is not running.
# While held, port/hw/build_guard.ps1 (hidden) keeps cl / link / MSBuild / cmake / ninja at BelowNormal, suspends the
# build tree while larp.exe runs or free RAM < 5 GB and resumes it after, and logs the peak build RAM in
# port/hw/build_peak_<pid>.log (printed by build_lock_release).
# Exports BUILD_JOBS=8 (max 8 threads) and BUILD_CL_MP=-MP8: MSBuild runs -m:1 with CL="... $BUILD_CL_MP", ninja / make -j$BUILD_JOBS
# (the WSL Switch recipes keep their -j1 / -j2: WSL RAM).
# No debug info: build_lock_check_dir <cmake build dir> (refuses a CMakeCache.txt whose RelWithDebInfo / general
# flags hold /Zi -Zi /Z7 /DEBUG -DEBUG) and build_lock_check_flags "<flags>" (same test on a command line); both return 1.
# usage: source port/hw/build_lock.sh
#        build_lock_wait "<agent> (<what>)" [timeout s, default 14400] || exit 1   # 0 = taken
#        trap build_lock_release EXIT
#        BUILD_LOCK_POLL=<s>: poll interval (default 30)
# Two classes (coordinator 2026-12-24, after a heavy holder seeded a 7 GB tree under the lock for 40 min):
#   heavy (default): full PC / Switch builds, one at a time machine-wide (port/hw/build.lock), as above;
#   light (`source port/hw/build_lock.sh --light`, or BUILD_LOCK_CLASS=light): harness replay builds (a few TUs, at most
#   2 threads: BUILD_JOBS=2, BUILD_CL_MP=-MP2), one at a time (port/hw/build.light.lock), may run alongside one heavy
#   build; same RAM / C: / larp.exe rules, no check for other build processes. A heavy waiter does not count the
#   build processes while the light slot is held (they are the light build's).
# While a game runner is alive (ps2EntryRunner.exe: an fc10 item or any pc_lock run; a fullcheck item went UNREACHED
# with 3 compilers at BelowNormal), builds run at Idle priority with at most 4 compile threads (heavy) / 1 (light): at
# the start BUILD_JOBS / BUILD_CL_MP drop to 4 / 1, and build_guard.ps1 sets every build process Idle and suspends the
# cl.exe beyond the cap (oldest kept; cap = threads + 1 driver per build: 5 heavy, 2 light, 7 both), resuming them when
# the runner is gone. The heavy guard owns the cap while the heavy slot is held, else the light guard.
# Copies / seeding are not builds: take the heavy lock only around the compile (configure + build), never around a copy.
# Lock files, guard markers and peak logs live in ONE fixed directory (the master repo's port/hw), whatever copy of this
# script is sourced: a worktree copy used its own dir before and so never blocked the others (L12, 2026-12-24).
BUILD_LOCK_HOME="${BUILD_LOCK_HOME:-/c/Users/lovas/Claude/God Of War II/port/hw}"
BUILD_LOCK_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"   # where build_guard.ps1 is
BUILD_LOCK_DIR="$BUILD_LOCK_HOME"
[ "${1:-}" = --light ] && BUILD_LOCK_CLASS=light
if [ "${BUILD_LOCK_CLASS:-heavy}" = light ]; then
  BUILD_LOCK_FILE="${BUILD_LOCK_FILE:-$BUILD_LOCK_DIR/build.light.lock}"
  export BUILD_JOBS=2 BUILD_CL_MP=-MP2
else
  BUILD_LOCK_FILE="${BUILD_LOCK_FILE:-$BUILD_LOCK_DIR/build.lock}"
  export BUILD_JOBS=8 BUILD_CL_MP=-MP8
fi
# one powershell call per poll: "<free RAM GB> <C: free GB> <larp 0/1> <running cl+link+MSBuild+ninja> <ps2EntryRunner count>"
build_lock_probe() {
  powershell -NoProfile -c "\$r=[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB); \$c=[int]((Get-PSDrive C).Free/1GB); \$l=@(Get-Process -Name larp -ErrorAction SilentlyContinue).Count; \$b=@(Get-Process -Name cl,link,MSBuild,ninja -ErrorAction SilentlyContinue).Count; \$g=@(Get-Process -Name ps2EntryRunner -ErrorAction SilentlyContinue).Count; \"\$r \$c \$l \$b \$g\"" 2>/dev/null | tr -d '\r'
}
build_lock_stale() {
  local f="${1:-$BUILD_LOCK_FILE}" l pid t now
  l=$(cat "$f" 2>/dev/null) || return 1
  pid=$(sed -n 's/.* pid \([0-9]*\) t .*/\1/p' <<<"$l"); t=$(sed -n 's/.* t \([0-9]*\)$/\1/p' <<<"$l"); now=$(date +%s)
  [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null && return 0
  [ -n "$t" ] && [ $((now - t)) -gt "${BUILD_LOCK_MAX_S:-14400}" ] && return 0
  return 1
}
build_lock_clean() {
  local l
  [ -f "$BUILD_LOCK_FILE" ] || return 0
  l=$(cat "$BUILD_LOCK_FILE" 2>/dev/null)
  build_lock_stale "$BUILD_LOCK_FILE" && [ "$(cat "$BUILD_LOCK_FILE" 2>/dev/null)" = "$l" ] && { echo "build lock: removing stale: $l"; rm -f "$BUILD_LOCK_FILE"; }
  return 0
}
build_lock_mine() { [ -n "${BUILD_LOCK_TOKEN:-}" ] && [ "$(cat "$BUILD_LOCK_FILE" 2>/dev/null)" = "$BUILD_LOCK_TOKEN" ]; }
build_lock_wait() {
  local who="$1" tmo="${2:-14400}" t0 p r c l b g why last=""
  t0=$(date +%s)
  build_lock_mine && return 0
  while :; do
    build_lock_clean
    p=$(build_lock_probe); read -r r c l b g <<<"$p"
    why=""
    if [ -z "$b" ]; then why="probe failed"
    elif [ "$r" -lt "${BUILD_LOCK_MINRAM_GB:-6}" ]; then why="free RAM ${r} GB < ${BUILD_LOCK_MINRAM_GB:-6}"
    elif [ "$c" -lt "${BUILD_LOCK_MINC_GB:-60}" ]; then why="C: free ${c} GB < ${BUILD_LOCK_MINC_GB:-60}"
    elif [ "$l" != 0 ]; then why="larp.exe running"
    elif [ "$b" != 0 ] && [ "${BUILD_LOCK_CLASS:-heavy}" != light ] && ! [ -f "$BUILD_LOCK_DIR/build.light.lock" ]; then why="$b build processes running"
    elif [ -f "$BUILD_LOCK_FILE" ]; then why="held by $(cat "$BUILD_LOCK_FILE" 2>/dev/null)"
    else
      BUILD_LOCK_TOKEN="$who $(date '+%F %T') pid $$ t $(date +%s)"
      if ( set -o noclobber; printf '%s\n' "$BUILD_LOCK_TOKEN" > "$BUILD_LOCK_FILE" ) 2>/dev/null; then
        # a game runner (fc10 / pc_lock, ps2EntryRunner.exe) alive: fewer threads from the start (the guard also
        # caps and idles a build already running when a runner starts)
        if [ "${g:-0}" != 0 ]; then
          if [ "${BUILD_LOCK_CLASS:-heavy}" = light ]; then export BUILD_JOBS=1 BUILD_CL_MP=-MP1; else export BUILD_JOBS=4 BUILD_CL_MP=-MP4; fi
          echo "build lock: game runner alive -> $BUILD_JOBS threads, Idle priority"
        fi
        BUILD_LOCK_MARKER="$BUILD_LOCK_DIR/build.guard.${BUILD_LOCK_CLASS:-heavy}.$$"; BUILD_LOCK_PEAK="$BUILD_LOCK_DIR/build_peak_${BUILD_LOCK_CLASS:-heavy}_$$.log"
        : > "$BUILD_LOCK_MARKER"; rm -f "$BUILD_LOCK_PEAK" "$BUILD_LOCK_PEAK.susp"
        powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "$(cygpath -w "$BUILD_LOCK_SRC/build_guard.ps1")" \
          -Marker "$(cygpath -w "$BUILD_LOCK_MARKER")" -PeakLog "$(cygpath -w "$BUILD_LOCK_PEAK")" -Class "${BUILD_LOCK_CLASS:-heavy}" -LockDir "$(cygpath -w "$BUILD_LOCK_DIR")" </dev/null >/dev/null 2>&1 &
        BUILD_LOCK_GUARD_PID=$!
        echo "build lock (${BUILD_LOCK_CLASS:-heavy}): taken by $who (RAM ${r} GB free, C: ${c} GB free)"
        return 0
      fi
      unset BUILD_LOCK_TOKEN; why="lost the race"
    fi
    [ "$why" != "$last" ] && { echo "build lock: waiting ($why)"; last="$why"; }
    [ $(( $(date +%s) - t0 )) -ge "$tmo" ] && { echo "build lock: timeout after ${tmo} s ($why)"; return 1; }
    sleep "${BUILD_LOCK_POLL:-30}"
  done
}
build_lock_release() {
  if build_lock_mine; then
    rm -f "${BUILD_LOCK_MARKER:-/nonexistent}"
    [ -n "${BUILD_LOCK_GUARD_PID:-}" ] && { wait "$BUILD_LOCK_GUARD_PID" 2>/dev/null || true; }
    [ -f "${BUILD_LOCK_PEAK:-}" ] && echo "build lock: $(tr -d '\r\357\273\277' < "$BUILD_LOCK_PEAK")"
    [ -f "${BUILD_LOCK_PEAK:-}.susp" ] && echo "build lock: $(wc -l < "$BUILD_LOCK_PEAK.susp") suspend/resume lines in $BUILD_LOCK_PEAK.susp"
    rm -f "$BUILD_LOCK_FILE"
    echo "build lock: released"
  fi
  unset BUILD_LOCK_TOKEN BUILD_LOCK_MARKER BUILD_LOCK_GUARD_PID
  return 0
}
build_lock_check_flags() {
  if grep -qiE '(^|[[:space:]"])[/-](Zi|Z7|ZI|DEBUG)([[:space:]":,]|$)' <<<"$1"; then echo "build lock: refused, debug info flag in: $1"; return 1; fi
  return 0
}
build_lock_check_dir() {
  local cc="$1/CMakeCache.txt" l
  [ -f "$cc" ] || return 0
  l=$(grep -E '^CMAKE_(C|CXX|EXE_LINKER|SHARED_LINKER|MODULE_LINKER)_FLAGS(_RELWITHDEBINFO)?:' "$cc" | sed 's/^[^=]*=//' | tr '\n' ' ')
  build_lock_check_flags "$l" || { echo "build lock: in $cc"; return 1; }
  return 0
}
