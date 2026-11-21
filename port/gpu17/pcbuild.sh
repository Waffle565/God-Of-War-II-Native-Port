#!/usr/bin/env bash
# gow2-gpu17 (copy of gpu15): PC build of ext/PS2Recomp-gpu17 (branch gow2-gpu17), exe -> port/gpu17/bin/
# (from port/iopn37/pcbuild2.sh; the build folder was seeded from ext/PS2Recomp-iop's with the paths rewritten)
set -e
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
free=$(df -BG /c | tail -1 | awk '{print $4}' | tr -d G); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
if [ -d port/iop_mods ]; then bash tools/iop/iopn_sync.sh copy ext/PS2Recomp-gpu17/ps2xIOP/src/native; else echo "port/iop_mods archived: iopn files kept as they are"; fi
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
cd ext/PS2Recomp-gpu17; "$CMK" -S . -B out/build -DPS2X_IOP_IRX=ON > "$ROOT/port/gpu17/pc_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/gpu17/pc_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
CL="-FI$H" "$CMK" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
mkdir -p "$ROOT/port/gpu17/bin"; cp out/build/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$ROOT/port/gpu17/bin/"
echo BUILD_OK
