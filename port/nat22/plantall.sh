#!/bin/bash
# gow2-nat22: the four planted errors of "Native packet path 20" one after the other (plant.sh). usage (WSL root): plantall.sh
P='/mnt/c/Users/lovas/Claude/God Of War II/port/nat22/plant.sh'
bash "$P" ps2_vu1_pkt_clip.inl 'f22 = ldq(d, vi12 + 64);' 'f22 = ldq(d, vi12 + 65);'
bash "$P" ps2_vu1_pkt.inl 'ra = cont->a, inRegs = false;' 'ra = cont->a, ra.i[2] ^= 1, inRegs = false;'
bash "$P" ps2_vu1_pkt.inl 'x.macM = 7.0; // (Op::macLast(7, m3))' 'x.macM = 3.0; // (Op::macLast(7, m3))'
bash "$P" ps2_vu1_pkt.inl 'I[10] = vu1n::sx16(tv::tclip::ilw(mem, I[12] + 69, 0));' 'I[10] = vu1n::sx16(tv::tclip::ilw(mem, I[12] + 69, 1));'
echo PLANTS_DONE
