#!/usr/bin/env bash
# gow2-c3 (copy of port/fullcheck/pcbuild.sh: WT ext/PS2Recomp-c3, exe -> port/c3/<OUTBIN>, logs port/c3; C: free via PowerShell). gow2-fullcheck: PC build of ext/PS2Recomp-cmp (branch gow2-full, off gow2-sh 24ceed4 = the PC code of the console
# default update_sh24) with port/overrides/gow2_overrides.cpp (incl. the GOW_WARP / GOW_MOVIE test hook); exe ->
# port/fullcheck/bin (from port/cmp5/pcbuild.sh). -m:1, needs C: >= 10 GB and free RAM >= 6 GB.
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
WT=${WT:-ext/PS2Recomp-c3}
free=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d "\r"); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
bash tools/iop/iopn_sync.sh copy $WT/ps2xIOP/src/native
cmp -s port/overrides/gow2_overrides.cpp $WT/ps2xRuntime/src/runner/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp $WT/ps2xRuntime/src/runner/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd $WT; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON > "$ROOT/port/c3/pc_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/c3/pc_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
CL="-FI$H" "$CMK" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:2 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
OB="$ROOT/port/c3/${OUTBIN:-bin}"; mkdir -p "$OB"; cp out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$OB/"
echo BUILD_OK
