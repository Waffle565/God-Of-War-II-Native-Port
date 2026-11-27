#!/usr/bin/env bash
# gpu-spr3: PC proof of the pulled sprites: checks.sh 1235678m with GOW_GS_HW_SPRPULL unset (the default path), then
# fight tees with GOW_GS_HW_SPRPULL=1 (two with RAWCPU, two without) and the menu tee (menucheck stage 4) with it on.
cd "$(dirname "$0")/../.."
[ "${SKIPCHK:-0}" = 1 ] || TAG=z bash port/spr3/checks.sh > port/spr3/checks_z.out 2>&1
bash port/spr3/mtees.sh "tee_s3b GOW_GS_HW_SPRPULL=1 GOW_GS_HW_RAWCPU=1" "tee_s3c GOW_GS_HW_SPRPULL=1 GOW_GS_HW_RAWCPU=1" "tee_s3d GOW_GS_HW_SPRPULL=1" "tee_s3e GOW_GS_HW_SPRPULL=1" > port/spr3/mtees_b.out 2>&1
source port/hw/pc_lock.sh; pc_lock_wait "gpu-spr3 (menu)" 14400 || exit 1
rm -rf port/pcsx2cmp/bin_s3m; mkdir -p port/pcsx2cmp/bin_s3m; cp port/spr3/bin/ps2EntryRunner.exe port/pcsx2cmp/bin_s3m/
GOW_GS_HW_SPRPULL=1 bash port/pcsx2cmp/menucheck.sh bin_s3m 4 > port/spr3/menu_s3m.out 2>&1
pc_lock_release
echo VERIFY_DONE
