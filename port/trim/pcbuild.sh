#!/usr/bin/env bash
# gow2-trim2: copy of port/comb10/pcbuild.sh (paths -> trim; no /Zi /debug). gow2-comb10: copy of port/comb9/pcbuild.sh (paths -> comb10). gow2-comb9: copy of port/comb8/pcbuild.sh for ext/PS2Recomp-trim (seeded from PS2Recomp-comb8 by port/trim/seed.sh), exe -> port/trim/<OUTBIN, default bin>; no NO_IRX build for comb9 (pcq step 7 stays on port/trim/bin_noirx). gow2-comb8: IRX=OFF BDIR=out/build_noirx OUTBIN=bin_noirx = the NO_IRX build (iopnat pcq step 4, a fresh configure: full build). gow2-comb4: copy of port/mipmesh/pcbuild.sh; gow2-mipmesh: copy of port/comb/pcbuild.sh (paths -> port/comb4)
# gpu-spr2 (copy of port/sh17/pcbuild.sh): PC build of ext/PS2Recomp-trim (gow2-sh), exe -> port/comb4/bin
# (from port/iopn37/pcbuild2.sh; the build folder was seeded from ext/PS2Recomp-iop's with the paths rewritten)
set -e
# gow2-comb10 (coordinator 2026-12-23, RAM): RelWithDebInfo optimisation flags (/O2 /Ob1 /DNDEBUG: same code) WITHOUT /Zi and
# /debug (dash spelling: Git Bash rewrites a leading /O2 into a path): the runner's unity files writing one PDB through mspdbsrv took 4.3 GB. No PDB = no symbols in the exe.
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
free=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d "\r"); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }  # df on /c hangs in Git Bash here
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
bash tools/iop/iopn_sync.sh copy ext/PS2Recomp-trim/ps2xIOP/src/native
# gow2-comb4: the runner gets port/overrides/gow2_overrides.cpp (incl. the fullcheck GOW_WARP / GOW_MOVIE / GOW_RAMDUMP test
# hooks: without them every warp item is UNREACHED)
cmp -s port/overrides/gow2_overrides.cpp ext/PS2Recomp-trim/ps2xRuntime/src/runner/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp ext/PS2Recomp-trim/ps2xRuntime/src/runner/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd ext/PS2Recomp-trim; "$CMK" -S . -B ${BDIR:-out/build} -DPS2X_IOP_IRX=${IRX:-ON} -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_C_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > "$ROOT/port/trim/pc_${OUTBIN:-bin}_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/trim/pc_${OUTBIN:-bin}_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
CL="-FI$H" "$CMK" --build ${BDIR:-out/build} --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
OB="$ROOT/port/trim/${OUTBIN:-bin}"; mkdir -p "$OB"; cp ${BDIR:-out/build}/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$OB/"
echo BUILD_OK
