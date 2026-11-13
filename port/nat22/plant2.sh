#!/bin/bash
# gow2-nat22: the two replacement plants (plantall.sh's b / c were dead: vi2 is rewritten by 0x03a0's scan, the squares'
# MAC mask 3 / 7 give the same flags). usage (WSL root): plant2.sh
P='/mnt/c/Users/lovas/Claude/God Of War II/port/nat22/plant.sh'
bash "$P" ps2_vu1_pkt.inl 'ra = cont->a, inRegs = false;' 'ra = cont->a, ra.m[0] = ra.m[1], inRegs = false;'
bash "$P" ps2_vu1_pkt.inl 'tv::tclip::secondPassS(x, mem, u, in.itop, code' 'tv::tclip::secondPassS(x, mem, u, in.itop ^ 1u, code'
echo PLANTS_DONE
