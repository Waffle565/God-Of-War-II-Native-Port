#!/usr/bin/env bash
# gpu-mile3 (copy of port/part2/svtest.sh on ext/PS2Recomp-gen, port/mile/svtest.cpp). gpu-part2: build + run svtest.cpp (the GLSL integer VU arithmetic vs vu1n). usage: svtest.sh [count]
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; D="$ROOT/port/mile"; X="$ROOT/ext/PS2Recomp-gen"
O="${TEMP:-/tmp}/gow2_svtest_mile"; mkdir -p "$O"
sed -n '/^\/\/ sv-begin/,/^\/\/ sv-end/p' "$X/ps2xRuntime/src/lib/gs/gs_mesh_kinds.cpp" > "$O/sv_gen.inc"
cat > "$O/b.bat" <<B
@cd /d "$(cygpath -w "$O")"
@call "C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
cl /nologo /O2 /std:c++20 /EHsc /arch:AVX2 /DNOMINMAX /I "$(cygpath -w "$X/ps2xRuntime/include")" /I "$(cygpath -w "$X/ps2xRuntime/third_party")" /I "$(cygpath -w "$O")" /Fe"$(cygpath -w "$O/svtest.exe")" "$(cygpath -w "$D/svtest.cpp")"
B
rm -f "$O/svtest.exe"
cmd //c "$(cygpath -w "$O/b.bat")" 2>&1 | grep -v "^svtest.cpp$" | head -20
[ -f "$O/svtest.exe" ] || { echo BUILD_FAILED; exit 1; }
"$O/svtest.exe" "$@"
