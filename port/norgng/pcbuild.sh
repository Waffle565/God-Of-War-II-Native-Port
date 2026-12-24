#!/usr/bin/env bash
# nor-gng: PC build of ext/PS2Recomp-norgng (gow2-norgng = gow2-comb10 3bffa1f + the GOW_NORGNG census, off by default),
# exe -> port/norgng/bin. Copy of port/comb10/pcbuild.sh (same flags: -O2 -Ob1 -DNDEBUG, no PDB), under the master
# build_lock.sh (heavy class: one build machine-wide), no iopn_sync (the seeded IOP sources are comb10's).
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
source port/hw/build_lock.sh
build_lock_wait "nor-gng (PC build of ext gow2-norgng)" 14400 || exit 1
trap build_lock_release EXIT
# seed.sh copies comb10's ignored runner files; the eenat files added there after port/comb10/bin (01:26) were removed
# from this tree and the runner gets the master's port/overrides/gow2_overrides.cpp, as port/comb10/bin did
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd ext/PS2Recomp-norgng; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_C_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > "$ROOT/port/norgng/pc_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
build_lock_check_dir out/build || exit 1
L="$ROOT/port/norgng/pc_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
CL="-FI$H" "$CMK" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -8; echo BUILD_FAILED; exit 1; fi
OB="$ROOT/port/norgng/bin"; mkdir -p "$OB"; cp out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$OB/"
md5sum "$OB/ps2EntryRunner.exe"
echo BUILD_OK
