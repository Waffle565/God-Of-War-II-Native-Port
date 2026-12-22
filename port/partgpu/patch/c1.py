R = []
R.append(('''        inline bool on()
        {
            static const bool v = [] { const char *x = std::getenv("GOW_VU1PKT_PARTCENSUS"); return x && x[0] == '1'; }();
            return v;
        }''','''        inline int level()
        {
            static const int v = [] { const char *x = std::getenv("GOW_VU1PKT_PARTCENSUS"); return x ? std::atoi(x) : 0; }();
            return v;
        }
        inline bool on() { return level() > 0; }'''))
R.append(('''            uint32_t dumps[9] = {}; // packets dumped per routine (whole run, never reset)
        };''','''            uint32_t dumps[9] = {}; // packets dumped per routine (whole run, never reset)
            // gow2-partgpu (level 2): the key part by phase (copy keys, random keys, age, tracks, track keys)
            uint64_t phNs[5] = {};
        };
        // gow2-partgpu (level 2): per run signature (routine, stride, key lists, tracks, track-key targets) runs / elements / drawn
        struct SigC
        {
            uint64_t runs = 0, elems = 0, drawn = 0;
        };
        inline VU1PKT_TLS std::map<std::string, SigC> *sig = nullptr;'''))
R.append(('''            std::fprintf(stderr, "\\n");
            uint32_t keep[9];''','''            std::fprintf(stderr, "\\n");
            if (level() >= 2)
            {
                std::fprintf(stderr, "[vu1pkt-part-phase] copy %.2f rnd %.2f age %.2f tracks %.2f tkeys %.2f ms\\n", c.phNs[0] / 1e6,
                             c.phNs[1] / 1e6, c.phNs[2] / 1e6, c.phNs[3] / 1e6, c.phNs[4] / 1e6);
                if (sig)
                {
                    std::vector<std::pair<uint64_t, const std::string *>> v;
                    for (auto &e : *sig)
                        v.push_back({e.second.elems, &e.first});
                    std::sort(v.begin(), v.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
                    for (size_t i = 0; i < v.size() && i < 40; ++i)
                    {
                        const SigC &q = (*sig)[*v[i].second];
                        std::fprintf(stderr, "[vu1pkt-part-sig] runs %llu elems %llu drawn %llu | %s\\n", (unsigned long long)q.runs,
                                     (unsigned long long)q.elems, (unsigned long long)q.drawn, v[i].second->c_str());
                    }
                    std::fprintf(stderr, "[vu1pkt-part-sig] distinct %zu\\n", v.size());
                    sig->clear();
                }
            }
            uint32_t keep[9];'''))
R.append(('''                // ---- the run ----------------------------------------------------------------------------------------
                VU1N_INLINE bool body(''','''                // gow2-partgpu census (level 2): the key lists' words in order (keyCopy / keyRandom's walk, no loads / stores)
                template <class F>
                void keyWalk(V k, F &&f) const
                {
                    for (int g = 0; g < 64; ++g)
                    {
                        V fv = vu1n::itofv<12>(k);
                        const int32_t key = i16(vu1n::laneBits16<0>(k));
                        k = mr32(k);
                        if (key <= 0)
                        {
                            fv = vu1n::ftoiv<4>(n(fv));
                            if (key == 0)
                                return;
                            k = vu1n::itofv<12>(fv);
                            k = vu1n::ftoiv<4>(n(k));
                            k = mr32(k);
                        }
                        f(key);
                    }
                    f(9999);
                }
                [[gnu::noinline]] vu1pkt::partcensus::SigC *censusSig()
                {
                    std::string s;
                    char b[64];
                    std::snprintf(b, sizeof b, "%04x st%d", static_cast<unsigned>((static_cast<uint32_t>(elemPc) * 8u) & 0x3FFFu), stride);
                    s += b;
                    const char *nm[6] = {" c[", " cw[", " r[", " rw[", " k[", " kw["};
                    const int32_t at[6] = {Layout::kKeyCopy, Layout::kKeyCopyW, Layout::kKeyRnd, Layout::kKeyRndW, Layout::kKeyTrack, Layout::kKeyTrackW};
                    for (int i = 0; i < 6; ++i)
                    {
                        s += nm[i];
                        keyWalk(ld(xt + at[i]), [&](int32_t key) { std::snprintf(b, sizeof b, "%d,", key); s += b; });
                        s += "]";
                        if (i == 3) // the tracks (keys 29 / 30), as body runs them between the random and the track keys
                        {
                            s += " t[";
                            V ka = ld(xt + Layout::kTrackPc), kb = ld(xt + Layout::kTrackData);
                            for (int g = 0; g < 64; ++g)
                            {
                                V fa = vu1n::itofv<12>(ka);
                                const int32_t key = i16(vu1n::laneBits16<0>(ka));
                                V fb = vu1n::itofv<12>(kb);
                                const int32_t off = i16(vu1n::laneBits16<0>(kb));
                                if (key <= 0)
                                {
                                    fa = vu1n::ftoiv<4>(n(fa));
                                    fb = vu1n::ftoiv<4>(n(fb));
                                    if (key == 0)
                                        break;
                                    ka = vu1n::itofv<12>(fa);
                                    kb = vu1n::itofv<12>(fb);
                                    ka = vu1n::ftoiv<4>(n(ka));
                                    kb = vu1n::ftoiv<4>(n(kb));
                                }
                                ka = mr32(ka);
                                kb = mr32(kb);
                                std::snprintf(b, sizeof b, "%04x@%d,", (static_cast<uint32_t>(key) * 8u) & 0x3FFFu, off);
                                s += b;
                            }
                            s += "]";
                        }
                    }
                    if (!vu1pkt::partcensus::sig)
                        vu1pkt::partcensus::sig = new std::map<std::string, vu1pkt::partcensus::SigC>();
                    vu1pkt::partcensus::SigC *c = &(*vu1pkt::partcensus::sig)[s];
                    ++c->runs;
                    return c;
                }
                // ---- the run ----------------------------------------------------------------------------------------
                VU1N_INLINE bool body('''))
R.append(('''                    const bool cen = vu1pkt::partcensus::on();
                    if (cen) [[unlikely]]
                        ++vu1pkt::partcensus::g.runs, vu1pkt::partcensus::report();''','''                    const bool cen = vu1pkt::partcensus::on();
                    const bool cen2 = cen && vu1pkt::partcensus::level() >= 2;
                    vu1pkt::partcensus::SigC *sc = nullptr;
                    if (cen) [[unlikely]]
                    {
                        ++vu1pkt::partcensus::g.runs, vu1pkt::partcensus::report();
                        if (cen2)
                            sc = censusSig();
                    }
                    uint64_t ph[6] = {};
                    auto phase = [&](int i) { if (cen2) [[unlikely]] ph[i] = ps2_perf::nowNanos(); };'''))
R.append(('''                        if (cen) [[unlikely]]
                            ++vu1pkt::partcensus::g.elems;
                        kp = el;
                        keyCopy<15, false>(ld(xt + Layout::kKeyCopy));
                        kp = el;
                        keyCopy<8, false>(ld(xt + Layout::kKeyCopyW));
                        kp = i16(xt + Layout::kElems);
                        keyRandom<15>(ld(xt + Layout::kKeyRnd));
                        keyRandom<8>(ld(xt + Layout::kKeyRndW));''','''                        if (cen) [[unlikely]]
                        {
                            ++vu1pkt::partcensus::g.elems;
                            if (sc)
                                ++sc->elems;
                        }
                        phase(0);
                        kp = el;
                        keyCopy<15, false>(ld(xt + Layout::kKeyCopy));
                        kp = el;
                        keyCopy<8, false>(ld(xt + Layout::kKeyCopyW));
                        phase(1);
                        kp = i16(xt + Layout::kElems);
                        keyRandom<15>(ld(xt + Layout::kKeyRnd));
                        keyRandom<8>(ld(xt + Layout::kKeyRndW));
                        phase(2);'''))
R.append(('''                            if (vu1n::macSignW16(_mm_add_ps(n(t), bc<0>(z0()))) == 0u)
                            {
                                if (!tracks())
                                    return false;
                                kp = Layout::kTrackOut;
                                keyCopy<15, true>(ld(xt + Layout::kKeyTrack));
                                kp = i16(kp - 1);
                                keyCopy<8, true>(ld(xt + Layout::kKeyTrackW));''','''                            if (vu1n::macSignW16(_mm_add_ps(n(t), bc<0>(z0()))) == 0u)
                            {
                                phase(3);
                                if (!tracks())
                                    return false;
                                phase(4);
                                kp = Layout::kTrackOut;
                                keyCopy<15, true>(ld(xt + Layout::kKeyTrack));
                                kp = i16(kp - 1);
                                keyCopy<8, true>(ld(xt + Layout::kKeyTrackW));
                                phase(5);
                                if (cen2) [[unlikely]]
                                {
                                    auto &P = vu1pkt::partcensus::g.phNs;
                                    P[0] += ph[1] - ph[0], P[1] += ph[2] - ph[1], P[2] += ph[3] - ph[2], P[3] += ph[4] - ph[3], P[4] += ph[5] - ph[4];
                                }'''))
R.append(('''                                if (shown && conv)
                                {''','''                                if (shown && sc) [[unlikely]]
                                    ++sc->drawn;
                                if (shown && conv)
                                {'''))
