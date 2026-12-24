# eenat-L00: the harness of one lot (port/eenat/harness.sh configures it with GEN_DIR = the lot's gen_all.py output and
# EXT = the ext tree whose headers the runner uses). Release = -O2, no debug info.
cmake_minimum_required(VERSION 3.20)
project(eenat_harness CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_FLAGS_RELEASE "-O2 -DNDEBUG")
set(CMAKE_EXE_LINKER_FLAGS_RELEASE "-INCREMENTAL:NO")
add_executable(replay "${CMAKE_CURRENT_SOURCE_DIR}/replay.cpp")
target_include_directories(replay PRIVATE "${GEN_DIR}" "${EXT}/ps2xRuntime/include" "${EXT}/ps2xRuntime/src/lib/Kernel" "${EXT}/ps2xIOP/include")
target_compile_definitions(replay PRIVATE WIN32 _WINDOWS NDEBUG PS2X_ENABLE_IOP_RPC_TRACE=0 _CRT_SECURE_NO_WARNINGS)
target_compile_options(replay PRIVATE /bigobj /EHsc /FS /W1 /wd4996)
