#!/usr/bin/env bash
# eenat-L00 (2026-12-24): the CPU-only check harness of one lot (port/eenat/INTERFACE.md s. 7).
# usage: bash port/eenat/harness.sh <lot> [--lots <dir>] [replay.exe args: --replay <cap files> --fuzz N --fn ADDR --min N --resume-max N]
#   builds port/eenat/bin/replay_<lot>.exe under port/hw/build_lock.sh --light (tools/eenat/CMakeLists.txt, MSBuild -m:1, -O2, no
#   /Zi /DEBUG) from the lot file (default port/eenat/lots/<lot>.inc; --lots <dir> = another folder, e.g. tools/eenat/pilot),
#   port/eenat/dry.h and the lot's plain functions (EENAT_GEN, default port/output), then runs it with the other args.
#   The build is skipped when nothing changed (gen_all output + replay.cpp md5). Exit code = the harness verdict.
#   EXT=<ext tree> (default ext/PS2Recomp-comb10) for the runtime headers.
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
LOT="${1:?lot}"; shift; LOT="${LOT,,}"
LOTS=port/eenat/lots
if [ "${1:-}" = --lots ]; then LOTS="$2"; shift 2; fi
EXT="${EXT:-$ROOT/ext/PS2Recomp-comb10}"
G=port/eenat/build/$LOT/gen; B=port/eenat/build/$LOT/cmake; X=port/eenat/bin/replay_$LOT.exe
mkdir -p $G port/eenat/bin
python -I port/eenat/gen_all.py $G --lots "$LOTS" --only $LOT > port/eenat/build/$LOT/gen_all.out || { cat port/eenat/build/$LOT/gen_all.out; exit 1; }
KEY=$(cat $G/* tools/eenat/replay.cpp tools/eenat/CMakeLists.txt | md5sum | cut -c1-32)
if [ ! -f $X ] || [ "$(cat $X.key 2>/dev/null)" != "$KEY" ]; then
  CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
  (
    source port/hw/build_lock.sh --light  # harness builds: the light class (one at a time, alongside one heavy build)
    build_lock_wait "${BL_WHO:-eenat} (harness $LOT)" 14400 || exit 1
    trap build_lock_release EXIT
    "$CMK" -S tools/eenat -B $B -DGEN_DIR="$(cygpath -m "$ROOT/$G")" -DEXT="$(cygpath -m "$EXT")" -DCMAKE_CXX_FLAGS="-DWIN32 -D_WINDOWS -EHsc" -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-O2 -DNDEBUG" -DCMAKE_EXE_LINKER_FLAGS_RELEASE="-INCREMENTAL:NO" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > port/eenat/build/$LOT/cfg.log 2>&1 || { tail -20 port/eenat/build/$LOT/cfg.log; exit 1; }
    build_lock_check_dir $B || exit 1
    H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
    t0=$(date +%s)
    MSYS2_ENV_CONV_EXCL=CL CL="-FI$H" "$CMK" --build $B --config Release -- -m:1 -p:CL_MPCount=$BUILD_JOBS > port/eenat/build/$LOT/build.log 2>&1 || { grep -E " error |error C|error LNK" port/eenat/build/$LOT/build.log | head -30; echo HARNESS_BUILD_FAILED; exit 1; }
    echo "harness build $LOT: $(( $(date +%s) - t0 )) s"
  ) || exit 1
  cp $B/Release/replay.exe $X; echo "$KEY" > $X.key
fi
"$X" "$@"
