#!/usr/bin/env bash
# gow2-shuf: copy of port/comb9/pcbuild.sh for ext/PS2Recomp-shuf (seeded from PS2Recomp-comb9 by port/shuf/seed.sh), exe -> port/shuf/<OUTBIN, default bin>
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
free=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d "\r"); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }  # df on /c hangs in Git Bash here
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
bash tools/iop/iopn_sync.sh copy ext/PS2Recomp-shuf/ps2xIOP/src/native
# gow2-comb4: the runner gets port/overrides/gow2_overrides.cpp (incl. the fullcheck GOW_WARP / GOW_MOVIE / GOW_RAMDUMP test
# hooks: without them every warp item is UNREACHED)
cmp -s port/overrides/gow2_overrides.cpp ext/PS2Recomp-shuf/ps2xRuntime/src/runner/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp ext/PS2Recomp-shuf/ps2xRuntime/src/runner/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd ext/PS2Recomp-shuf; "$CMK" -S . -B ${BDIR:-out/build} -DPS2X_IOP_IRX=${IRX:-ON} > "$ROOT/port/shuf/pc_${OUTBIN:-bin}_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/shuf/pc_${OUTBIN:-bin}_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
CL="-FI$H" "$CMK" --build ${BDIR:-out/build} --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
OB="$ROOT/port/shuf/${OUTBIN:-bin}"; mkdir -p "$OB"; cp ${BDIR:-out/build}/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$OB/"
echo BUILD_OK
