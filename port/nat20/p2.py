# gow2-nat20 hunk set 2 for ps2_vu1_pkt.inl: runUnlit's header stores / kick flag / movie packet through HdrBuf / Carry
# (only lines outside gow2-nat19's hunks). usage: python p2.py <in> <out>
import sys
s = open(sys.argv[1], 'rb').read().decode('utf-8')
nl = '\r\n'
def rep(old, new, cnt=1):
    global s
    old = old.replace('\n', nl); new = new.replace('\n', nl)
    assert s.count(old) == cnt, (old[:90], s.count(old))
    s = s.replace(old, new)
rep('''        Qw *H = ms.hdr(hb);
        const uint32_t slot = in.pc == 0x00u ? 0u : in.pc == 0x18u ? 341u : 683u;
''', '''        Qw *H = ms.hdr(hb);
        HdrBuf &hd = ms.hdrBuf(hb); // gow2-nat20: the same buffer by its named fields (ps2_vu1_pkt_carry.inl)
        const uint32_t slot = in.pc == 0x00u ? 0u : in.pc == 0x18u ? 341u : 683u;
''')
rep('''            logQ(&H[69]), logQ(ms.shared()), logQ(&H[82]), logQ(q);
            if (storeAB)
                logQ(&H[83]), logQ(&H[84]), logQ(&H[85]);
            if (lights)
                logQ(&H[79]), logQ(&H[80]), logQ(&H[81]);
            commitHdr();
            if (!p15d0) // (0x1120 -> 0x15d0 stores no 82)
                H[82] = s82;
            if (storeAB)
                H[83] = s83, H[84] = s84, H[85] = s85;
            if (lights)
                H[79] = s79, H[80] = s80, H[81] = s81;
''', '''            logQ(&hd.flags), logQ(ms.shared()), logQ(&hd.scale[0]), logQ(q);
            if (storeAB)
                logQ(&hd.scale[1]), logQ(&hd.scale[2]), logQ(&hd.scale[3]);
            if (lights)
                logQ(&hd.clipSave[0]), logQ(&hd.clipSave[1]), logQ(&hd.clipSave[2]);
            commitHdr();
            if (!p15d0) // (0x1120 -> 0x15d0 stores no 82)
                hd.scale[0] = s82;
            if (storeAB)
                hd.scale[1] = s83, hd.scale[2] = s84, hd.scale[3] = s85;
            if (lights)
                hd.clipSave[0] = s79, hd.clipSave[1] = s80, hd.clipSave[2] = s81;
''')
rep('''            H[82] = s82, H[83] = s83, H[84] = s84, H[85] = s85;
            if (lights)
                H[79] = s79, H[80] = s80, H[81] = s81;
''', '''            hd.scale[0] = s82, hd.scale[1] = s83, hd.scale[2] = s84, hd.scale[3] = s85;
            if (lights)
                hd.clipSave[0] = s79, hd.clipSave[1] = s80, hd.clipSave[2] = s81;
''')
rep('''        H[0][0] = 0x8000u;
        stats().clipSnap''', '''        hd.pkt[0][0] = 0x8000u; // the header tag after the kick
        stats().clipSnap''')
rep('''            vu1nat::nrun::kick(ms.bytes(), 128, packets);
''', '''            vu1nat::nrun::kick(ms.bytes(), static_cast<uint32_t>(ms.carry().moviePacket() - ms.vm), packets); // gow2-nat20: Carry's movie packet (qw 128)
''')
open(sys.argv[2], 'wb').write(s.encode('utf-8'))
