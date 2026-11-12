# gow2-nat20 hunk set 1 for ps2_vu1_pkt.inl (MainState, Session / Game API): applied to a file's text (CRLF kept).
# usage: python p1.py <in> <out>
import sys
s = open(sys.argv[1], 'rb').read().decode('utf-8')
nl = '\r\n'
def rep(old, new, cnt=1):
    global s
    old = old.replace('\n', nl); new = new.replace('\n', nl)
    assert s.count(old) == cnt, (old[:80], s.count(old))
    s = s.replace(old, new)
rep('''    // gow2-pkt3: one array indexed by VU data address (input regions, header buffers, shared words and the rest of the
    // address space: the particle / movie programs and the clipper use other addresses). Written only by the parser's
    // UNPACKs and by the runs' stores; the families that are not ported to typed batches run their hand-written code on it
    // (runFamily) with a run-local register file.
    struct MainState
''', '''    // gow2-pkt3: one array indexed by VU data address (input regions, header buffers, shared words and the rest of the
    // address space: the particle / movie programs and the clipper use other addresses). Written only by the parser's
    // UNPACKs and by the runs' stores; the families that are not ported to typed batches run their hand-written code on it
    // (runFamily) with a run-local register file.
    // gow2-nat20: typed as RunMem (ps2_vu1_pkt_carry.inl): the carried buffers (Carry: three input regions + two header
    // buffers, qw 0..927) and the run scratch (928..1023, carries nothing but CarryK's two words).
#include "ps2_vu1_pkt_carry.inl"
    struct MainState
''')
rep('''        Qw *hdr(int b) { return vm + kHdrBase[b]; }
        Qw *shared() { return vm + kSharedBase; }
''', '''        RunMem &mem() { return *reinterpret_cast<RunMem *>(vm); }
        const RunMem &mem() const { return *reinterpret_cast<const RunMem *>(vm); }
        Carry &carry() { return mem().carry; }
        const Carry &carry() const { return mem().carry; }
        CarryK k; // gow2-nat20: the scratch's two carried words between runs
        HdrBuf &hdrBuf(int b) { return carry().hdr(b); }
        Qw *hdr(int b) { return carry().hdr(b).q(); }
        Qw *shared() { return mem().scratch.shared; }
''')
rep('''        const uint32_t entry = (ms.vm[(itop + 69u) & 0x3FFu][1] & 0x7FFu) * 8u;
''', '''        const int hb = ms.hdrIndex(itop); // gow2-nat20: the header buffer's named entry word
        const uint32_t entry = hb >= 0 ? ms.carry().hdr(hb).entry() : (ms.vm[(itop + 69u) & 0x3FFu][1] & 0x7FFu) * 8u;
''')
rep('''    s->ms.load(mem16k);
''', '''    s->ms.load(mem16k);
    vu1pkt::carryEndRun(s->ms.mem(), s->ms.k); // gow2-nat20: CarryK from the snapshot (scratch poisoned when checking)
''')
rep('''    const uint8_t *code = s.runCode();
    if (s.cmds.unsupported)
''', '''    const uint8_t *code = s.runCode();
    vu1pkt::carryBeginRun(s.ms.mem(), s.ms.k); // gow2-nat20
    if (s.cmds.unsupported)
''')
rep('''    s.parsed = 0;
    s.cmds.clear();
    return ok;
''', '''    s.parsed = 0;
    s.cmds.clear();
    vu1pkt::carryEndRun(s.ms.mem(), s.ms.k); // gow2-nat20: nothing but Carry + CarryK reaches the next run
    return ok;
''')
rep('''    s.ms.load(memAfter);
''', '''    s.ms.load(memAfter);
    vu1pkt::carryEndRun(s.ms.mem(), s.ms.k); // gow2-nat20
''')
rep('''    const vu1pkt::Qw *q = s.ms.at(qw);
''', '''    if (vu1pkt::tv2On(vu1pkt::kTv2Carry) && !vu1pkt::carriedQw(qw)) // gow2-nat20: the run scratch is not carried state
        return false;
    const vu1pkt::Qw *q = s.ms.at(qw);
''')
rep('''    static thread_local vu1pkt::MainState ms;
    ms.load(mem);
''', '''    static thread_local vu1pkt::MainState ms;
    ms.load(mem);
    vu1pkt::carryEndRun(ms.mem(), ms.k), vu1pkt::carryBeginRun(ms.mem(), ms.k); // gow2-nat20: the record's scratch poisoned (checks)
''')
rep('''    vu1pkt::tv::kstatsPrint(); // gow2-nat8''', '''    if (vu1pkt::carryPoisonOn()) // gow2-nat20
        std::fprintf(stderr, " carry poisoned %llu (CarryK from an UNPACK %llu)", (unsigned long long)vu1pkt::carryStats().poisoned,
                     (unsigned long long)vu1pkt::carryStats().kFromUnpack);
    vu1pkt::tv::kstatsPrint(); // gow2-nat8''')
rep('''    vu1pkt::MainState &ms = *g.ms;
    ++g.runs;
''', '''    vu1pkt::MainState &ms = *g.ms;
    vu1pkt::carryBeginRun(ms.mem(), ms.k); // gow2-nat20
    ++g.runs;
''')
rep('''            g.t0 = now;
        }
    }
    return ok;
}
''', '''            g.t0 = now;
        }
    }
    vu1pkt::carryEndRun(ms.mem(), ms.k); // gow2-nat20: nothing but Carry + CarryK reaches the next run
    return ok;
}
''')
open(sys.argv[2], 'wb').write(s.encode('utf-8'))
