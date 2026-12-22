#!/bin/bash
# gow2-pgo (WSL): -fsyntax-only of ps2_vu1_core.cpp (and its .inl files) from an ext worktree, with the Switch flags,
# against /root/src-pgo's other sources. usage: synchk.sh <worktree path under /mnt/c>
set -e
W="$1"; T=/tmp/pgo_synchk; rm -rf $T; mkdir -p $T
cp -a /root/src-pgo/ps2xRuntime $T/
cp -a "$W/ps2xRuntime/src/lib/." $T/ps2xRuntime/src/lib/
cp -a "$W/ps2xRuntime/include/." $T/ps2xRuntime/include/
S=$T/ps2xRuntime; B=/root/pgo-switch-build
/opt/devkitpro/devkitA64/bin/aarch64-none-elf-g++ -DGRAPHICS_API_OPENGL_33 -DPLATFORM_DESKTOP_SDL -DPLATFORM_SWITCH -DPS2X_DK -DPS2X_ENABLE_IOP_RPC_TRACE=0 -DPS2X_HAS_FFMPEG=0 -DSSE2NEON_PRECISE_DIV=1 -DSSE2NEON_PRECISE_DP=1 -DSSE2NEON_PRECISE_MINMAX=1 -DSSE2NEON_PRECISE_SQRT=1 -DUSE_SSE2NEON -DPS2X_VU1_ORACLE=1 -I$B/_deps/sse2neon-src -I$S/include -I$S/src/lib/Kernel -I$S/src/lib/ee_ref -I$S/src/lib/vu_pcsx2 -I$B/_deps/raylib-src/src -I$S/third_party/libmpeg2 -I/root/src-pgo/ps2xIOP/include -isystem /opt/devkitpro/portlibs/switch/include/SDL2 -isystem /opt/devkitpro/portlibs/switch/include -isystem /opt/devkitpro/libnx/include -march=armv8-a+crc+crypto -mtune=cortex-a57 -mtp=soft -ftls-model=local-exec -D__SWITCH__ -O2 -DNDEBUG -std=gnu++20 -march=armv8-a+fp+simd -fsigned-char -ffp-contract=off -fPIE -Wall -fsyntax-only $S/src/lib/vu/ps2_vu1_core.cpp 2>&1 | grep -E "error|warning: unused" | head -30
echo SYNCHK_DONE
rm -rf $T
