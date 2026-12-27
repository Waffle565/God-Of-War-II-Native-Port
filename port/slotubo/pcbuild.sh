#!/usr/bin/env bash
# perf-slotubo (2026-12-27): PC light build of tmp-slotubo-pc = tmp-gpucut-pc + gow2-slotubo bdf1593 (slot rows as a uniform window); copy of port/gpucensus/pcbuild.sh: gow2-census (worktree
# ext/PS2Recomp-census, on tmp-gswb-pc = gow2-cpu2 + the GS chain bench) compiled in the seeded tree ext/PS2Recomp-cpu2:
# under the light build lock that tree is put on the census commit (detached), built (MSVC -m:1, the gswb recipe
# port/gswb/pcbuild.sh), and put back on the branch it was on. Exe -> port/gpucensus/bin. usage: bash port/gpucensus/pcbuild.sh
set -e
ROOT="/c/Users/lovas/Claude/God Of War II"; cd "$ROOT"
source "$ROOT/port/hw/build_lock.sh" --light
build_lock_wait "perf-slotubo (PC light build tmp-slotubo-pc)" 14400 || exit 1
T=ext/PS2Recomp-cpu2
SHA=$(git -C ext/PS2Recomp rev-parse tmp-slotubo-pc)
[ -z "$(git -C $T status --short --untracked-files=no)" ] || { echo "$T has local changes, stop"; build_lock_release; exit 1; }
PREV=$(git -C $T rev-parse --abbrev-ref HEAD); [ "$PREV" = HEAD ] && PREV=$(git -C $T rev-parse HEAD)
restore() { git -C "$ROOT/$T" checkout -q "$PREV" && echo "tree back on $PREV"; build_lock_release; }
trap restore EXIT
export MSYS2_ENV_CONV_EXCL=CL
free=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d "\r"); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
git -C $T checkout -q --detach "$SHA"
bash tools/iop/iopn_sync.sh copy $T/ps2xIOP/src/native
rm -f $T/ps2xRuntime/src/runner/eenat_* $T/ps2xRuntime/src/runner/ee1xf_all.inc
cmp -s port/overrides/gow2_overrides.cpp $T/ps2xRuntime/src/runner/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp $T/ps2xRuntime/src/runner/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
build_lock_check_dir $T/out/build || exit 1
( cd $T; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_C_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > "$ROOT/port/slotubo/pc_cfg.log" 2>&1 ) || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/slotubo/pc_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
( cd $T; CL="-FI$H" "$CMK" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 ) || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
OB=port/slotubo/${CENSUS_BIN:-bin}; mkdir -p $OB; cp $T/out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe $OB/
md5sum $OB/ps2EntryRunner.exe | cut -c1-8 > $OB.md5
echo "BUILD_OK $SHA"
