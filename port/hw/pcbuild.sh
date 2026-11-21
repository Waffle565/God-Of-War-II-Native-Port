#!/bin/bash
# gow2-hw1: PC build of the gow2-hw worktree (ext/PS2Recomp-gstex), 2 jobs. usage: pcbuild.sh <logname>
CM="/c/Program Files (x86)/Microsoft Visual Studio/18/BuildTools/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe"
bash "/c/Users/lovas/Claude/God Of War II/port/hw/diskcheck.sh" || exit 1
cd "/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-gstex" || exit 1
"$CM" --build out/build --config RelWithDebInfo --target ps2EntryRunner -- -m:2 > "../../port/hw/$1.log" 2>&1
echo "EXIT $?" >> "../../port/hw/$1.log"
grep -E " error |EXIT" "../../port/hw/$1.log" | tail -5
