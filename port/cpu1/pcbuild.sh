#!/usr/bin/env bash
# cpu-cut1 (port/cpu1/README.md): PC exe of ext gow2-cpu1 (worktree ext/PS2Recomp-cpu1, off gow2-comb10 3bffa1f). = port/gsl1/pcbuild.sh.
# NOT RUN by cpu-cut1: it is a Windows cl.exe build (MSVC), not allowed while the user plays. Run when the PC is free.
# Under port/hw/build_lock.sh. First run seeds ext/PS2Recomp-cpu1 from ext/PS2Recomp-comb10 (read only, as
# port/comb10/seed.sh: ignored generated files + out/build, mtimes of equal tracked files, paths rewritten by
# port/comb8/seed.py), so only gs_hw_backend.cpp rebuilds. Flags as port/comb10/pcbuild.sh (-O2 -Ob1 -DNDEBUG, no /Zi /debug,
# -INCREMENTAL:NO, MSBuild -m:1). The runner gets the plain port/overrides/gow2_overrides.cpp (the comb10 tree may hold
# eenat's variant). exe -> port/cpu1/<OUTBIN, default bin>/ps2EntryRunner.exe (+ bin.md5). One build tree only.
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
A=ext/PS2Recomp-comb10; B=ext/PS2Recomp-cpu1; O=port/cpu1/${OUTBIN:-bin}
source port/hw/build_lock.sh
build_lock_wait "cpu-cut1 (pcbuild ${OUTBIN:-bin})" 14400 || exit 1
trap build_lock_release EXIT
if [ ! -d "$B/out/build" ]; then
  (cd "$A"; git status --short --ignored | grep '^!!' | sed 's/^!! //' | grep -v '^out/' | while read -r p; do
    mkdir -p "$ROOT/$B/$(dirname "$p")"; cp -a "$ROOT/$A/$p" "$ROOT/$B/$(dirname "$p")/"; done)
  mkdir -p "$B/out"; cp -a "$A/out/build" "$B/out/build"
  (cd "$B"; git ls-files | while read -r p; do cmp -s "$ROOT/$A/$p" "$p" && touch -r "$ROOT/$A/$p" "$p"; done)
  python -I port/comb8/seed.py "$B/out/build" PS2Recomp-comb10 PS2Recomp-cpu1
  echo SEED_DONE
fi
build_lock_check_dir $B/out/build || exit 1
bash tools/iop/iopn_sync.sh copy $B/ps2xIOP/src/native
R=$B/ps2xRuntime/src/runner
cmp -s port/overrides/gow2_overrides.cpp $R/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp $R/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
F="-O2 -Ob1 -DNDEBUG"; build_lock_check_flags "$F" || exit 1
mkdir -p port/cpu1
cd $B; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="$F" -DCMAKE_C_FLAGS_RELWITHDEBINFO="$F" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > "$ROOT/$O.cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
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
