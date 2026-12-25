#!/usr/bin/env bash
# cpu2-chk: seed (once) + PC build of gow2-cpu2 -> port/cpu2/bin (one build at a time: the build lock inside pcbuild.sh)
cd "/c/Users/lovas/Claude/God Of War II"
bash port/cpu2/seed.sh || exit 1
t0=$(date +%s); bash port/cpu2/pcbuild.sh; rc=$?
echo "build ${rc} after $(( $(date +%s) - t0 )) s"
[ $rc = 0 ] && md5sum < port/cpu2/bin/ps2EntryRunner.exe | cut -c1-32 | tee port/cpu2/bin/bin.md5
exit $rc
