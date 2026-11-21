#!/usr/bin/env bash
# gow2-iopn42 (from iopn26): PC build of ext/PS2Recomp-iop (iopn regenerated), exe copied to port/iopn42/<dir>
# CL: MSVC has no __builtin_expect (nat24's ps2_vu1_native.h), PC-only define
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
OUT=${1:-b1}
bash tools/iop/iopn_sync.sh copy ext/PS2Recomp-iop/ps2xIOP/src/native
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd ext/PS2Recomp-iop; "$CMK" -S . -B ${BD:-out/build} -DPS2X_IOP_IRX=${IRX:-ON} > "$ROOT/port/iopn42/pc_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }; grep -a "PS2X_IOP_IRX" "$ROOT/port/iopn42/pc_cfg.log"
L="$ROOT/port/iopn42/pc_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once
#ifdef _MSC_VER
#define __builtin_expect(e, v) (e)
#endif
' > "$(cygpath -u "$H")"
CL="-FI$H" "/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe" --build ${BD:-out/build} --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | sort -u | head -40; echo BUILD_FAILED; exit 1; fi
mkdir -p "$ROOT/port/iopn42/$OUT"; cp ${BD:-out/build}/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$ROOT/port/iopn42/$OUT/"
echo BUILD_OK
