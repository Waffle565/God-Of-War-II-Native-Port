#!/usr/bin/env bash
# WSL (root): tools/switch/build_switch.sh for another ext branch in a private copy of a shared Switch source and build
# folder pair, without a full rebuild. The copies (/root/src-<tag>, /root/<tag>-switch-build, made once with cp -a from
# BASE_SRC / BASE_BUILD) are bind-mounted over the shared paths inside a private mount namespace, so the build sees the
# paths its CMake cache and ninja log were made with; other agents' builds are not touched.
# usage: MSYS_NO_PATHCONV=1 wsl.exe -d Ubuntu -u root -- bash ".../tools/switch/build_private.sh" <tag> <branch>
# env: JOBS (default 2: three agents share the PC), BASE_SRC / BASE_BUILD (default /root/src-gow2 /
#      /root/gow2-switch-build), INPUTS (build_switch.sh's runner snapshot, default /root/g2sw/inputs)
set -euo pipefail
TAG="$1"; BRANCH="$2"
BASE_SRC="${BASE_SRC:-/root/src-gow2}"; BASE_BUILD="${BASE_BUILD:-/root/gow2-switch-build}"
SRC_COPY="/root/src-$TAG"; BUILD_COPY="/root/$TAG-switch-build"
[ -d "$SRC_COPY" ] && [ -d "$BUILD_COPY" ] || { echo "error: make $SRC_COPY and $BUILD_COPY first (cp -a $BASE_SRC / $BASE_BUILD)" >&2; exit 1; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec unshare -m bash -c "mount --make-rprivate / && mount --bind '$SRC_COPY' '$BASE_SRC' && mount --bind '$BUILD_COPY' '$BASE_BUILD' && \
  SRC='$BASE_SRC' BUILD_DIR='$BASE_BUILD' INPUTS='${INPUTS:-/root/g2sw/inputs}' JOBS='${JOBS:-2}' BRANCH='$BRANCH' bash '$HERE/build_switch.sh' && \
  cp '$BASE_BUILD/ps2xRuntime/ps2EntryRunner.elf' '/root/elf_$TAG.elf' && bash '$HERE/prune_elf.sh'"
