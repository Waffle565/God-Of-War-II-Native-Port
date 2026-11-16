set -e
D=/root/ee3-deps; [ -d $D ] || [ ! -d /root/ee2-deps ] || mv /root/ee2-deps $D; S="/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp/out/build-tools/_deps"
[ -d $D ] || { mkdir -p $D; for x in elfio fmt libdwarf nlohmann_json rabbitizer toml11; do cp -a "$S/$x-src" $D/; done; }
SRC="/mnt/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-ee3"
B=/root/ee3-recomp-build; mkdir -p $B; cd $B
[ -f build.ninja ] || cmake -G Ninja -DCMAKE_BUILD_TYPE=Release -DFETCHCONTENT_FULLY_DISCONNECTED=ON -DPS2X_BUILD_RUNTIME=OFF -DPS2X_BUILD_ANALYZER=OFF -DPS2X_BUILD_TEST=OFF -DPS2X_BUILD_STUDIO=OFF \
 -DFETCHCONTENT_SOURCE_DIR_ELFIO=$D/elfio-src -DFETCHCONTENT_SOURCE_DIR_FMT=$D/fmt-src -DFETCHCONTENT_SOURCE_DIR_LIBDWARF=$D/libdwarf-src \
 -DFETCHCONTENT_SOURCE_DIR_NLOHMANN_JSON=$D/nlohmann_json-src -DFETCHCONTENT_SOURCE_DIR_RABBITIZER=$D/rabbitizer-src -DFETCHCONTENT_SOURCE_DIR_TOML11=$D/toml11-src "$SRC" > cmake.log 2>&1 || { tail -20 cmake.log; exit 1; }
ninja -j1 ps2_recomp 2>&1 | grep -E "error|FAILED|warning: unused" | head -20
ls -la $B/ps2xRecomp/ps2_recomp
