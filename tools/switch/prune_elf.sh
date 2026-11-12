#!/usr/bin/env bash
# WSL (root): keep only the newest KEEP (default 4) /root/elf_*.elf. Each Switch build leaves a ~1 GB ELF there; they
# piled up to 211 GB on 2026-11-12 and filled C: (the WSL disk image lives there). Run after every Switch build.
KEEP="${KEEP:-4}"
cd /root && ls -t elf_*.elf 2>/dev/null | tail -n +$((KEEP + 1)) | xargs -r rm -f
