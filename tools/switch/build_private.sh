#!/usr/bin/env bash
# WSL (root): tools/switch/build_switch.sh for another ext branch in a private copy of the shared Switch source and build
# folders, without a full rebuild. The copies (/root/src-<tag>, /root/<tag>-switch-build, made once with cp -a from
# /root/src-gow2 and /root/gow2-switch-build) are bind-mounted over the shared paths inside a private mount namespace,
# so the build sees the paths its CMake cache and ninja log were made with; other agents' builds are not touched.
# usage: MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash ".../tools/switch/build_private.sh" <tag> <branch>
# env: JOBS (default 2: three agents share the PC)
set -euo pipefail
TAG="$1"; BRANCH="$2"
SRC_COPY="/root/src-$TAG"; BUILD_COPY="/root/$TAG-switch-build"
[ -d "$SRC_COPY" ] && [ -d "$BUILD_COPY" ] || { echo "error: make $SRC_COPY and $BUILD_COPY first (cp -a)" >&2; exit 1; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec unshare -m bash -c "mount --make-rprivate / && mount --bind '$SRC_COPY' /root/src-gow2 && mount --bind '$BUILD_COPY' /root/gow2-switch-build && JOBS='${JOBS:-2}' BRANCH='$BRANCH' bash '$HERE/build_switch.sh'"
