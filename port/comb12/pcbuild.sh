#!/usr/bin/env bash
# comb12 (2026-12-28): copy of port/c11d/pcbuild.sh for tmp-comb12-pc (= tmp-comb11d-pc + gpualpha fa93833 / ffee165 cherry-picked + MESHSEL default on). Original header: c11d. PC build of tmp-comb12-pc = tmp-gpucut-pc (gow2-census + the GPU cuts) + lot 1a (GOW_GS_SETUP_STAGE) + the keys commit + gow2-cullsoa (GOW_VU1_CULLSOA) + the setupRows hoist. exe -> port/comb12/bin. Heavy lock (the shared tree is switched to tmp-comb12-pc for the build and back to its branch after).
set -e
source "/c/Users/lovas/Claude/God Of War II/port/comb11/pcgate.sh"; pc_gate
source "/c/Users/lovas/Claude/God Of War II/port/comb12/gradle_wait.sh"; gradle_wait
source "/c/Users/lovas/Claude/God Of War II/port/hw/build_lock.sh" 
build_lock_wait "comb12 (PC build tmp-comb12-pc)" 14400 || exit 1
# gow2-comb10 (coordinator 2026-12-23, RAM): RelWithDebInfo optimisation flags (/O2 /Ob1 /DNDEBUG: same code) WITHOUT /Zi and
# /debug (dash spelling: Git Bash rewrites a leading /O2 into a path): the runner's unity files writing one PDB through mspdbsrv took 4.3 GB. No PDB = no symbols in the exe.
export MSYS2_ENV_CONV_EXCL=CL
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"
T=ext/PS2Recomp-cpu2
[ -z "$(git -C $T status --porcelain --untracked-files=no)" ] || { echo "ext/PS2Recomp-cpu2 has tracked changes, stop"; exit 1; }
ORIG=$(git -C $T rev-parse --abbrev-ref HEAD); echo "tree was on $ORIG"
restore() { git -C "$ROOT/$T" checkout -q "$ORIG" && echo "tree back on $ORIG"; build_lock_release; }
trap restore EXIT
git -C $T checkout -q tmp-comb12-pc || { echo "checkout tmp-comb12-pc failed"; exit 1; }
free=$(powershell -NoProfile -c "[int]((Get-PSDrive C).Free/1GB)" | tr -d "\r"); [ "$free" -lt 10 ] && { echo "C: < 10 GB, stop"; exit 1; }  # df on /c hangs in Git Bash here
ram=$(powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d "\r"); [ "$ram" -lt 6 ] && { echo "free RAM ${ram} GB < 6, stop"; exit 1; }
bash tools/iop/iopn_sync.sh copy ext/PS2Recomp-cpu2/ps2xIOP/src/native
# gow2-comb4: the runner gets port/overrides/gow2_overrides.cpp (incl. the fullcheck GOW_WARP / GOW_MOVIE / GOW_RAMDUMP test
# hooks: without them every warp item is UNREACHED)
rm -f ext/PS2Recomp-cpu2/ps2xRuntime/src/runner/eenat_* ext/PS2Recomp-cpu2/ps2xRuntime/src/runner/ee1xf_all.inc   # seed copies of other agents' eenat lots in comb10's tree (untracked, not part of the exe; as port/irxfix/pcbuild.sh)
cmp -s port/overrides/gow2_overrides.cpp ext/PS2Recomp-cpu2/ps2xRuntime/src/runner/gow2_overrides.cpp || cp port/overrides/gow2_overrides.cpp ext/PS2Recomp-cpu2/ps2xRuntime/src/runner/
CMK="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
build_lock_check_dir ext/PS2Recomp-cpu2/${BDIR:-out/build} || exit 1
cd ext/PS2Recomp-cpu2; "$CMK" -S . -B ${BDIR:-out/build} -DPS2X_IOP_IRX=${IRX:-ON} -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_C_FLAGS_RELWITHDEBINFO="-O2 -Ob1 -DNDEBUG" -DCMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_SHARED_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" -DCMAKE_MODULE_LINKER_FLAGS_RELWITHDEBINFO="-INCREMENTAL:NO" > "$ROOT/port/comb12/pc_${OUTBIN:-bin}_cfg.log" 2>&1 || { echo CFG_FAILED; exit 1; }
L="$ROOT/port/comb12/pc_${OUTBIN:-bin}_build.log"
H="$(cygpath -m "${TEMP:-/tmp}")/gow2_msvc_builtin.h"; printf '#pragma once\n#ifdef _MSC_VER\n#define __builtin_expect(e, v) (e)\n#endif\n' > "$(cygpath -u "$H")"
# CL exactly as comb10 built the seeded tree (no /MP: one cl.exe, one TU at a time; a different CL changes the tracked
# command line and MSBuild recompiles every TU, incl. the 4.4 GB iopn_989nomid one; docs/iop-native.md seeding lesson)
CL="-FI$H" "$CMK" --build ${BDIR:-out/build} --config RelWithDebInfo --target ps2EntryRunner -- -m:1 > "$L" 2>&1 || true
if grep -q " error " "$L"; then grep " error " "$L" | head -5; echo BUILD_FAILED; exit 1; fi
OB="$ROOT/port/comb12/${OUTBIN:-bin}"; mkdir -p "$OB"; cp ${BDIR:-out/build}/ps2xRuntime/RelWithDebInfo/ps2EntryRunner.exe "$OB/"
echo BUILD_OK
