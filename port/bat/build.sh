#!/bin/bash
# sw-bat: build the read-only battery reader NRO in WSL (devkitPro libnx) at nice 19, -j1 (light build).
# Output port/bat/0swbat/0swbat.nro. usage (Git Bash): MSYS_NO_PATHCONV=1 wsl.exe -u root -- bash "<this file>"
set -e
export DEVKITPRO=/opt/devkitpro DEVKITA64=/opt/devkitpro/devkitA64
S="/mnt/c/Users/lovas/Claude/God Of War II/port/bat/0swbat"
W=/root/swbat; rm -rf $W; mkdir -p $W/0swbat; cd $W/0swbat
cp -r "$S/source" .
{ printf 'APP_TITLE := 0 sw-bat battery read\nAPP_AUTHOR := Waffle565\nAPP_VERSION := 1.0\n'; grep -v '^#\?APP_TITLE\|^#\?APP_AUTHOR\|^#\?APP_VERSION' /opt/devkitpro/examples/switch/templates/application/Makefile; } > Makefile
nice -n 19 make -j1 2>&1 | tail -15
cp 0swbat.nro "$S/0swbat.nro"; md5sum "$S/0swbat.nro"
rm -rf $W
