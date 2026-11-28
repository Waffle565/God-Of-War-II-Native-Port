#!/usr/bin/env bash
# gow2-meshcpu (copy of port/spr2/seq.sh; earlier port/spr/seq.sh; from port/sh17/seq.sh): PC runs under one PC lock, each only while free RAM >= 6 GB (waits up to 1 h).
# usage: seq.sh "<name> ENV=.. ENV=.." ["menu:<name> ENV=.."] ...   fight = port/gen/run.sh (SECS, default 330),
# menu = port/sh9/menu.sh (load-menu route, runner copied to port/pcsx2cmp/bin_mcpu). Mesh config = the Switch default's.
cd "$(dirname "$0")/../.."
export BIN="$PWD/port/meshcpu/${PCBIN:-bin}"
source port/hw/pc_lock.sh
pc_lock_wait "gow2-meshcpu (seq)" || exit 1; trap pc_lock_release EXIT
ram() { powershell -NoProfile -c "[int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1MB)" | tr -d '\r'; }
for spec in "$@"; do
  set -- $spec; N=$1; shift
  w=0; while [ "$(ram)" -lt 6 ]; do [ $w -ge 60 ] && { echo "RAM < 6 GB for 1 h, stop"; exit 1; }; sleep 60; w=$((w+1)); done
  case $N in
  menu:*) N=${N#menu:}; rm -rf port/pcsx2cmp/bin_mcpu; mkdir -p port/pcsx2cmp/bin_mcpu; cp "$BIN"/ps2EntryRunner.exe port/pcsx2cmp/bin_mcpu/
    PORTBIN=bin_mcpu bash port/sh9/menu.sh $N "$@";;
  *) bash port/gen/run.sh $N ${SECS:-330} GOW_GPU_MESH=0x3FFF35 PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1 GOW_GPU_MESH_TAIL=1 GOW_GPU_MESH_AFAIL=1 GOW_EE_PACE_STEPS=64 "$@";;
  esac
  echo RUN_DONE $N
done
echo SEQ_DONE
