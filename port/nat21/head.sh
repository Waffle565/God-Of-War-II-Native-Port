#!/bin/bash
# gow2-nat21 (Git bash): the ext worktree's HEAD ps2xRuntime as port/nat21/head.tar, with OVERLAY files (worktree paths) from the worktree
set -e
WT='/c/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat21'; O='/c/Users/lovas/Claude/God Of War II/port/nat21/head.tar'
git -C "$WT" archive -o "$O" HEAD ps2xRuntime
if [ -n "$OVERLAY" ]; then (cd "$WT" && tar -rf "$O" $OVERLAY); fi
ls -la "$O" | awk '{print $5}'
