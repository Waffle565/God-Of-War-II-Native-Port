G2="/mnt/c/Users/lovas/Claude/God Of War II"
f=/root/g2sw/inputs-hw/iopn/iopn_registry.cpp
git -C "$G2/ext/PS2Recomp-iop" show gow2-switch:ps2xIOP/src/native/iopn_registry.cpp > /tmp/reg_branch.cpp
wc -c $f /tmp/reg_branch.cpp; diff <(tr -d '\r' < $f) <(tr -d '\r' < /tmp/reg_branch.cpp) | head -10
