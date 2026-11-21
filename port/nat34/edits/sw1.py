W = 'C:/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat34/ps2xRuntime/src/lib/'
V = W + 'vu/'
EDITS = [
(V + 'ps2_vu1_pkt_vtx.inl',
'''        inline bool kcheckOn()
        {
            static const bool on = [] { const char *e = std::getenv("GOW_VU1PKT_KCHECK"); return e && e[0] == '1'; }();
            return on;
        }
''',
'''        // gow2-nat34: the switches read on first use into plain globals (byte -1 = not read yet), as vu1hle::timeKernels:
        // a guarded function-local static is an acquire load (LDAR) on every call and, where it is not inlined, a call
        // that spills the caller's live NEON values (tvOn / tagCheckedA / proChecked / pathAChecked ... ~2-3 % of the
        // worker in fights, docs/profile.md section 14). Same values: the environment is read once either way.
        inline int8_t g_kcheck = -1;
        [[gnu::noinline, gnu::cold]] inline bool kcheckRead()
        {
            const char *e = std::getenv("GOW_VU1PKT_KCHECK");
            g_kcheck = e && e[0] == '1' ? 1 : 0;
            return g_kcheck != 0;
        }
        VU1N_INLINE bool kcheckOn() { return __builtin_expect(g_kcheck >= 0, 1) ? g_kcheck != 0 : kcheckRead(); }
'''),
(V + 'ps2_vu1_pkt_vtx.inl',
'''        inline bool tvOn(int id)
        {
            static const unsigned long long mask = [] { const char *e = std::getenv("GOW_VU1PKT_TV"); return e ? static_cast<unsigned long long>(std::strtoull(e, nullptr, 0)) : ~0ull; }();
            return id >= 0 && id < 64 && ((mask >> id) & 1u); // (gow2-nat19: 64 bits)
        }
''',
'''        inline unsigned long long g_tvMask = ~0ull; // (gow2-nat34: valid once g_tvRead is 1)
        inline int8_t g_tvRead = 0;
        [[gnu::noinline, gnu::cold]] inline unsigned long long tvRead()
        {
            const char *e = std::getenv("GOW_VU1PKT_TV");
            g_tvMask = e ? static_cast<unsigned long long>(std::strtoull(e, nullptr, 0)) : ~0ull;
            g_tvRead = 1;
            return g_tvMask;
        }
        VU1N_INLINE bool tvOn(int id)
        {
            const unsigned long long mask = __builtin_expect(g_tvRead != 0, 1) ? g_tvMask : tvRead();
            return id >= 0 && id < 64 && ((mask >> id) & 1u); // (gow2-nat19: 64 bits)
        }
'''),
(V + 'ps2_vu1_pkt_vtx.inl',
'''        inline bool ktimeOn()
        {
            static const bool on = [] { const char *e = std::getenv("GOW_VU1PKT_KTIME"); return e && e[0] == '1'; }();
            return on;
        }
''',
'''        inline int8_t g_ktime = -1; // (gow2-nat34: as g_kcheck)
        [[gnu::noinline, gnu::cold]] inline bool ktimeRead()
        {
            const char *e = std::getenv("GOW_VU1PKT_KTIME");
            g_ktime = e && e[0] == '1' ? 1 : 0;
            return g_ktime != 0;
        }
        VU1N_INLINE bool ktimeOn() { return __builtin_expect(g_ktime >= 0, 1) ? g_ktime != 0 : ktimeRead(); }
'''),
(V + 'ps2_vu1_pkt_stream.inl',
'''        inline uint64_t tv2Mask()
        {
            static const uint64_t m = [] { const char *e = std::getenv("GOW_VU1PKT_TV2"); return e ? std::strtoull(e, nullptr, 0) : ~0ull; }();
            return m;
        }
''',
'''        // gow2-nat34: a plain global read on first use (tv::tvOn)
        inline uint64_t g_tv2Mask = ~0ull;
        inline int8_t g_tv2Read = 0;
        [[gnu::noinline, gnu::cold]] inline uint64_t tv2Read()
        {
            const char *e = std::getenv("GOW_VU1PKT_TV2");
            g_tv2Mask = e ? std::strtoull(e, nullptr, 0) : ~0ull;
            g_tv2Read = 1;
            return g_tv2Mask;
        }
        VU1N_INLINE uint64_t tv2Mask() { return __builtin_expect(g_tv2Read != 0, 1) ? g_tv2Mask : tv2Read(); }
'''),
(V + 'ps2_vu1_pkt_batch.inl',
'''    inline bool svStatsOn()
    {
        static const bool on = [] { const char *e = std::getenv("GOW_VU1PKT_SVSTATS"); return e && e[0] == '1'; }();
        return on;
    }
''',
'''    inline int8_t g_svStats = -1; // gow2-nat34: a plain byte read on first use (tv::kcheckOn)
    [[gnu::noinline, gnu::cold]] inline bool svStatsRead()
    {
        const char *e = std::getenv("GOW_VU1PKT_SVSTATS");
        g_svStats = e && e[0] == '1' ? 1 : 0;
        return g_svStats != 0;
    }
    VU1N_INLINE bool svStatsOn() { return __builtin_expect(g_svStats >= 0, 1) ? g_svStats != 0 : svStatsRead(); }
'''),
(V + 'ps2_vu1_pkt_carry.inl',
'''inline bool carryPoisonOn()
{
    static const bool on = [] { const char *e = std::getenv("GOW_VU1PKT_CARRYPOISON"); return e && e[0] == '1'; }();
    return on && tv2On(kTv2Carry);
}
''',
'''inline int8_t g_carryPoison = -1; // gow2-nat34: a plain byte read on first use (tv::kcheckOn)
[[gnu::noinline, gnu::cold]] inline bool carryPoisonRead()
{
    const char *e = std::getenv("GOW_VU1PKT_CARRYPOISON");
    g_carryPoison = e && e[0] == '1' ? 1 : 0;
    return g_carryPoison != 0;
}
VU1N_INLINE bool carryPoisonOn()
{
    const bool on = __builtin_expect(g_carryPoison >= 0, 1) ? g_carryPoison != 0 : carryPoisonRead();
    return on && tv2On(kTv2Carry);
}
'''),
(V + 'ps2_vu1_pkt.inl',
'''    inline Stats &stats()
    {
        static Stats s;
        return s;
    }
''',
'''    inline Stats g_pktStats; // gow2-nat34: a namespace-scope object (a function-local one with std::map members is guarded)
    VU1N_INLINE Stats &stats() { return g_pktStats; }
'''),
(V + 'ps2_vu1_pkt.inl',
'''    inline bool pktForceDecline()
    {
        static const bool f = std::getenv("GOW_VU1PKT_FORCE_DECLINE") != nullptr;
        return f;
    }
''',
'''    inline int8_t g_forceDecline = -1; // gow2-nat34: a plain byte read on first use (tv::kcheckOn)
    [[gnu::noinline, gnu::cold]] inline bool pktForceDeclineRead()
    {
        g_forceDecline = std::getenv("GOW_VU1PKT_FORCE_DECLINE") != nullptr ? 1 : 0;
        return g_forceDecline != 0;
    }
    VU1N_INLINE bool pktForceDecline() { return __builtin_expect(g_forceDecline >= 0, 1) ? g_forceDecline != 0 : pktForceDeclineRead(); }
'''),
(V + 'ps2_vu1_pkt.inl',
'''        static const bool partDecline = std::getenv("GOW_VU1NAT_PART_DECLINE") != nullptr;
        if (ok && partDecline)
''',
'''        static int8_t partDecline = -1; // gow2-nat34: a plain byte (no guard), read on first use
        if (__builtin_expect(partDecline < 0, 0))
            partDecline = std::getenv("GOW_VU1NAT_PART_DECLINE") != nullptr ? 1 : 0;
        if (ok && partDecline)
'''),
(V + 'ps2_vu1_pkt.inl',
'''    static const bool n30 = [] { vu1pkt::tv::n30Switches(); return true; }(); // gow2-nat30: the A/B switches, once
    (void)n30;
''',
'''    // gow2-nat34: the run's switches in plain bytes read on the first run (a guarded static is an LDAR per run)
    static int8_t typedOn = -1, statsOn = -1;
    if (__builtin_expect(typedOn < 0, 0))
    {
        vu1pkt::tv::n30Switches(); // gow2-nat30: the A/B switches, once
        const char *t = std::getenv("GOW_VU1PKT_TYPED"), *s = std::getenv("GOW_VU1PKT_STATS");
        statsOn = s && s[0] == '1' ? 1 : 0;
        typedOn = !(t && t[0] == '0') ? 1 : 0;
    }
'''
),
(V + 'ps2_vu1_pkt.inl',
'''        static const bool typedOn = [] { const char *e = std::getenv("GOW_VU1PKT_TYPED"); return !(e && e[0] == '0'); }();
        if (typedOn && vu1pkt::typedKind(kind))
''',
'''        if (typedOn && vu1pkt::typedKind(kind))
'''),
(V + 'ps2_vu1_pkt.inl',
'''    static const bool statsOn = [] { const char *e = std::getenv("GOW_VU1PKT_STATS"); return e && e[0] == '1'; }();
    if (statsOn)
''',
'''    if (statsOn)
'''),
]
