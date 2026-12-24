#!/bin/bash
# nor-gng: build the fault-resume test NRO in WSL (devkitPro libnx), output port/norgng/faulttest/0norgng.nro
set -e
export DEVKITPRO=/opt/devkitpro DEVKITA64=/opt/devkitpro/devkitA64
S="/mnt/c/Users/lovas/Claude/God Of War II/port/norgng/faulttest"
W=/root/norgng_fault; rm -rf $W; mkdir -p $W/0norgng; cd $W/0norgng
cp -r "$S/source" .
sed -e 's/^#APP_TITLE.*/APP_TITLE := 0 nor-gng fault test/' -e 's/^#APP_AUTHOR.*/APP_AUTHOR := nor-gng/' /opt/devkitpro/examples/switch/exception-handler/Makefile > Makefile
grep -q "^APP_TITLE" Makefile || sed -i '1i APP_TITLE := 0 nor-gng fault test\nAPP_AUTHOR := nor-gng\nAPP_VERSION := 1.0' Makefile
make -j1 2>&1 | tail -15
cp 0norgng.nro "$S/0norgng.nro"; md5sum "$S/0norgng.nro"
