#!/bin/bash
# gow2-mipmesh: tie-break session c2 (3 more paired rounds), then c3: the BOG80 start card (mipmapped mesh batches:
# the temple light shaft), 1b = the GPU mip path (default on), 1x = GOW_GS_HW_MIPMESH=0 (the CPU path), for the montage
cd "$(dirname "$0")/../.."
waitcon() { local t=0; while [ -f port/switch/console.lock ] && [ $t -lt 14400 ]; do sleep 60; t=$((t + 60)); done; sleep 30; }  # another agent's session first
waitcon; UPD=update_mip2 bash port/mipmesh/runcon.sh c2 "1b Pb Pb 1b 1b Pb"
waitcon; UPD=update_mip2 CARD_SRC="$PWD/port/mipmesh/st_BOG80_copy.ps2" bash port/mipmesh/runcon.sh c3 "1b 1x" "" "GOW_GS_HW_MIPMESH=0"
echo CON2_DONE
