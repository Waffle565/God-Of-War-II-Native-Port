#!/usr/bin/env bash
# gpu-sprite: build + run sftest.cpp (the GLSL integer IEEE arithmetic vs the CPU, both rounding modes). usage: sftest.sh [count] [seed]
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; D="$ROOT/port/part2"; X="$ROOT/ext/PS2Recomp-part2"
O="${TEMP:-/tmp}/gow2_sftest"; mkdir -p "$O"
sed -n '/^\/\/ sf-begin/,/^\/\/ sf-end/p' "${SF:-$X/ps2xRuntime/src/lib/gs/gs_mesh_kinds.cpp}" | tr -d '\r' > "$O/sf_gen.inc"
cat > "$O/b.bat" <<B
@cd /d "$(cygpath -w "$O")"
@call "C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul
cl /nologo /O2 /std:c++20 /EHsc /arch:AVX2 /fp:strict /DNOMINMAX /I "$(cygpath -w "$X/ps2xRuntime/include")" /I "$(cygpath -w "$X/ps2xRuntime/third_party")" /I "$(cygpath -w "$O")" /Fe"$(cygpath -w "$O/sftest.exe")" "$(cygpath -w "$D/sftest.cpp")"
B
rm -f "$O/sftest.exe"
cmd //c "$(cygpath -w "$O/b.bat")" 2>&1 | grep -v "^sftest.cpp$" | head -20
[ -f "$O/sftest.exe" ] || { echo BUILD_FAILED; exit 1; }
"$O/sftest.exe" "$@"
