#!/bin/bash
# gow2-pgo (WSL): private build copies /root/src-pgo + /root/pgo-switch-build from the mile copies (comb4's last build).
[ -d /root/src-pgo ] || cp -a /root/src-mile /root/src-pgo
[ -d /root/pgo-switch-build ] || cp -a /root/mile-switch-build /root/pgo-switch-build
echo SEED_DONE
