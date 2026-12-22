#!/usr/bin/env bash
# gow2-vu1vis: copy of port/comb4/pcbuild.sh (ext/PS2Recomp-vu1vis, exe -> port/vu1vis/bin; PS2X_ORACLES defaults ON on the PC). gow2-comb4: copy of port/mipmesh/pcbuild.sh; gow2-mipmesh: copy of port/comb/pcbuild.sh (paths -> port/comb4)
# gpu-spr2 (copy of port/sh17/pcbuild.sh): PC build of ext/PS2Recomp-vu1vis (gow2-sh), exe -> port/vu1vis/bin
# (from port/iopn37/pcbuild2.sh; the build folder was seeded from ext/PS2Recomp-iop's with the paths rewritten)
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
free=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d "\r"); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }  # df on /c hangs in Git Bash here
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
bash tools/iop/iopn_sync.sh copy ext/PS2Recomp-vu1vis/ps2xIOP/src/native
# gow2-comb4: the runner gets port/overrides/gow2_overrides.cpp (incl. the fullcheck GOW_WARP / GOW_MOVIE / GOW_RAMDUMP test
# hooks: without them every warp item is UNREACHED)
cmp -s port/overrides/gow2_overrides.cpp ext/PS2Recomp-vu1vis/ps2xRuntime/src/runner/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp ext/PS2Recomp-vu1vis/ps2xRuntime/src/runner/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd ext/PS2Recomp-vu1vis; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON > "$ROOT/port/vu1vis/pc_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/vu1vis/pc_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
CL="-FI$H" "$CMK" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
OB="$ROOT/port/vu1vis/${OUTBIN:-bin}"; mkdir -p "$OB"; cp out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$OB/"
echo BUILD_OK
