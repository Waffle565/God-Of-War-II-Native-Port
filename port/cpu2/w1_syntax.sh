#!/bin/bash
# one TU, -fsyntax-only, nice 19 (cpu-w1)
W="/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-cpu2"
B=/root/comb9-switch-build
cd /tmp
nice -n 19 /opt/devkitpro/devkitA64/bin/aarch64-none-elf-g++ -DGRAPHICS_API_OPENGL_33 -DPLATFORM_DESKTOP_SDL -DPLATFORM_SWITCH -DPS2X_DK -DPS2X_ENABLE_IOP_RPC_TRACE=0 -DPS2X_HAS_FFMPEG=0 -DPS2X_ORACLES=0 -DSSE2NEON_PRECISE_DIV=1 -DSSE2NEON_PRECISE_DP=1 -DSSE2NEON_PRECISE_MINMAX=1 -DSSE2NEON_PRECISE_SQRT=1 -DUSE_SSE2NEON -DPS2X_VU1_ORACLE=0 -I$B/_deps/sse2neon-src -I"$W/ps2xRuntime/include" -I"$W/ps2xRuntime/src/lib/Kernel" -I"$W/ps2xRuntime/src/lib/ee_ref" -I"$W/ps2xRuntime/src/lib/vu_pcsx2" -I$B/_deps/raylib-src/src -I"$W/ps2xRuntime/third_party/libmpeg2" -I"$W/ps2xIOP/include" -isystem /opt/devkitpro/portlibs/switch/include/SDL2 -isystem /opt/devkitpro/portlibs/switch/include -isystem /opt/devkitpro/libnx/include -march=armv8-a+crc+crypto -mtune=cortex-a57 -mtp=soft -ftls-model=local-exec -D__SWITCH__ -march=armv8-a+fp+simd+crypto+crc -O2 -DNDEBUG -std=gnu++20 -march=armv8-a+fp+simd -fsigned-char -ffp-contract=off -fPIE -DEGL_NO_X11 -Wall -Wno-unused -fsyntax-only "$W/ps2xRuntime/src/lib/vu/ps2_vu1_core.cpp" 2>&1 | grep -E "error|warning: .*(w1|W1|offsetof)|ps2_vu1_pkt_(setup|mesh|lazy|batch)" | head -40
echo "exit ${PIPESTATUS[0]}"
