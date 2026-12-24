#!/usr/bin/env bash
# eenat-L00 (2026-12-24, docs/ee-native-plan.md L00 item 6): PC exe with the native EE file + the lots, built in the ext
# gow2-comb10 tree (worktree ext/PS2Recomp-comb10, 3bffa1f; coordinator: no own eenat ext worktree for now) with
# port/comb10/pcbuild.sh's flags (-O2 -Ob1 -DNDEBUG, no /Zi /debug, -INCREMENTAL:NO, MSBuild -m:1), under
# port/hw/build_lock.sh. The runner folder (git-ignored in ext) gets:
#   gow2_overrides.cpp = port/overrides/gow2_overrides.cpp + `#include "gow2_ee_native.inc"` (as port/ee2/build_sw.sh),
#   gow2_ee_native.inc = port/ee1/gow2_ee_native.cpp, ee1xf_all.inc (port/ee2/gen_check.py, N = 0: no register-locals
#   glue on the PC, whose sub_*.cpp are the plain generated code), and port/eenat/gen_all.py's files
#   (eenat_all.inc, the lot files, the plain oracles, eenat_dry.h, eenat_glue.h).
# exe -> port/eenat/<OUTBIN, default bin>/ps2EntryRunner.exe (+ .md5); logs port/eenat/pc_<OUTBIN>_{cfg,build}.log; the
# build tree's own exe is overwritten (port/comb10/bin and port/fullcheck/bin_fc10 are copies, untouched).
# A later port/comb10/pcbuild.sh restores the plain overrides copy (cmp) and rebuilds that unity batch: no conflict.
# env: GEN_ALL_ARGS (e.g. "--capture-all" for the C0 exe, "--only l01"), OUTBIN, BL_WHO.
# CAPTURE_TAIL=1 (eenat-CAP, the C1+ exe): gen_all --capture-tail (the tail lots' plain oracles in 63 own TUs
# eenat_tail_NN.cpp); for this build only, a block appended to the ext ps2xRuntime/CMakeLists.txt keeps those TUs out
# of the unity batches (SKIP_UNITY_BUILD_INCLUSION, /bigobj); after the build (also on failure) the TUs are parked and
# the CMakeLists.txt is restored (git checkout), so the comb10 suite's own builds never see them.
# usage (Git Bash): bash port/eenat/pcbuild.sh
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
E=ext/PS2Recomp-comb10; R=$E/ps2xRuntime/src/runner; O=port/eenat/${OUTBIN:-bin}
source port/hw/build_lock.sh
build_lock_wait "${BL_WHO:-eenat-L00} (eenat pcbuild ${OUTBIN:-bin})" 14400 || exit 1
# the tail TUs are parked in port/eenat/tailstash between builds (mv keeps the mtime: unchanged TUs are not recompiled)
tail_cleanup() { [ "${CAPTURE_TAIL:-0}" = 1 ] && { mkdir -p "$ROOT/port/eenat/tailstash"; mv -f "$ROOT/$R"/eenat_tail_*.cpp "$ROOT/port/eenat/tailstash/" 2>/dev/null; git -C "$ROOT/$E" checkout -- ps2xRuntime/CMakeLists.txt; }; build_lock_release; }
trap tail_cleanup EXIT
build_lock_check_dir $E/out/build || exit 1
bash tools/iop/iopn_sync.sh copy $E/ps2xIOP/src/native
cp port/overrides/gow2_overrides.cpp $R/gow2_overrides.cpp.new
printf '\n// gow2-ee1 / eenat: hand-written native EE functions (port/ee1/gow2_ee_native.cpp, port/eenat)\n#include "gow2_ee_native.inc"\n' >> $R/gow2_overrides.cpp.new
cmp -s $R/gow2_overrides.cpp.new $R/gow2_overrides.cpp && rm $R/gow2_overrides.cpp.new || mv $R/gow2_overrides.cpp.new $R/gow2_overrides.cpp
cp port/ee1/gow2_ee_native.cpp $R/gow2_ee_native.inc
echo function > "$ROOT/port/eenat/empty_fns.csv.tmp"
python -I port/ee2/gen_check.py port/output port/output port/eenat/empty_fns.csv.tmp 0 $R
rm -f port/eenat/empty_fns.csv.tmp
[ "${CAPTURE_TAIL:-0}" = 1 ] && ls port/eenat/tailstash/eenat_tail_*.cpp >/dev/null 2>&1 && mv -f port/eenat/tailstash/eenat_tail_*.cpp $R/
python -I port/eenat/gen_all.py $R ${GEN_ALL_ARGS:-} $([ "${CAPTURE_TAIL:-0}" = 1 ] && echo --capture-tail)
if [ "${CAPTURE_TAIL:-0}" = 1 ]; then
  printf '\n# eenat-CAP (temporary, port/eenat/pcbuild.sh CAPTURE_TAIL=1): the capture tail TUs outside the unity batches\nfile(GLOB PS2X_EENAT_TAIL_SRC "${CMAKE_CURRENT_SOURCE_DIR}/src/runner/eenat_tail_*.cpp")\nif(PS2X_EENAT_TAIL_SRC)\n  set_source_files_properties(${PS2X_EENAT_TAIL_SRC} PROPERTIES SKIP_UNITY_BUILD_INCLUSION ON SKIP_PRECOMPILE_HEADERS ON COMPILE_OPTIONS "/bigobj")\nendif()\n' >> $E/ps2xRuntime/CMakeLists.txt
fi
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
F="-O2 -Ob1 -DNDEBUG"; build_lock_check_flags "$F" || exit 1
cd $E; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="$F" -DCMAKE_C_FLAGS_RELWITHDEBINFO="$F" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > "$ROOT/$O.cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
build_lock_check_dir out/build || exit 1
L="$ROOT/$O.build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
t0=$(date +%s)
CL="-FI$H" "$CMK" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
echo "build $(( $(date +%s) - t0 )) s"
if grep -q " error " "$L"; then grep " error " "$L" | head -20; echo BUILD_FAILED; exit 1; fi
mkdir -p "$ROOT/$O"; cp out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$ROOT/$O/"
md5sum < "$ROOT/$O/ps2EntryRunner.exe" | cut -c1-32 | tee "$ROOT/$O/bin.md5"
echo BUILD_OK
