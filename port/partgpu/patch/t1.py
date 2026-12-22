R = []
R.append(('''            inline void gpuReplayed(bool ok);
        }''','''            inline void gpuReplayed(bool ok);
            // gow2-partgpu step C (docs/native-render.md section 28)
            inline bool partC();
            inline const uint32_t *gpuConsts();
            inline void gpuKey(uint32_t mode, const uint32_t *w);
        }'''))
R.append(('''                struct Pend
                {
                    bool on = false;
                    uint8_t in[64];
                } pend[2];''','''                struct Pend
                {
                    bool on = false;
                    uint8_t in[64];
                    uint32_t w[3]; // gow2-partgpu step C: the element's words (its GPU tracks' inputs)
                } pend[2];
                // gow2-partgpu step C (docs/native-render.md section 28): the run's key plan. The colour track (A, routed to
                // 546) and the sprite's angle (548.w) / strip1's rim colour (547) track (B) are left to the GPU (the vertex stage
                // evaluates them from the command's rows and the element's words); the worker skips them and their key copies.
                // VU memory exact: their outputs / targets written at the run's end for the last tracked element (keyFix), before
                // a replay or an exact routine for the element in question
                struct KPlan
                {
                    bool on = false;
                    uint32_t mode = 0;
                    int nT = 0, nO = 0, nS = 0, oA = -1, oB = -1;
                    uint32_t pc[16];
                    int32_t kq[16];
                    bool gpuT[16];
                    int32_t dst[16];
                    bool full[16];
                    int32_t slot[3];  // the slot qwords (their w lane): 0 = TOP + 31
                    uint32_t cur[3], last[3];
                    bool lastOn = false;
                } kpl;'''))
R.append(('''                    std::memcpy(e.in, m + vu1nat::nrun::Vu::qa(546), 64);
                }''','''                    std::memcpy(e.in, m + vu1nat::nrun::Vu::qa(546), 64);
                    e.w[0] = kpl.cur[0], e.w[1] = kpl.cur[1], e.w[2] = kpl.cur[2];
                }
                // ---- gow2-partgpu step C -------------------------------------------------------------------------------
                static int nOps(uint32_t pc) { return pc == 0x0530u ? 1 : pc == 0x0728u ? 4 : (pc == 0x0668u || pc == 0x06e8u) ? 3 : 2; }
                // the plan from the run's key lists / tracks (after the set-up); k = the command's rows (row 5.. filled)
                bool keyPlan(uint32_t form, uint32_t *k)
                {
                    KPlan &P = kpl;
                    P.on = P.lastOn = false, P.mode = 0, P.nT = P.nO = P.nS = 0, P.oA = P.oB = -1;
                    uint8_t wr[1024]; // qwords the copy / random keys write: 1 the w lane, 2 all lanes
                    std::memset(wr, 0, sizeof wr);
                    bool ok = true;
                    const auto mark = [&](int32_t key, uint8_t how) {
                        if (key == 9999)
                            ok = false;
                        else
                        {
                            uint8_t &x = wr[static_cast<uint32_t>(key + xt) & 1023u];
                            x = x > how ? x : how;
                        }
                    };
                    keyWalk(ld(xt + Layout::kKeyCopy), [&](int32_t key) { mark(key, 2); });
                    keyWalk(ld(xt + Layout::kKeyCopyW), [&](int32_t key) { mark(key, 1); });
                    keyWalk(ld(xt + Layout::kKeyRnd), [&](int32_t key) { mark(key, 2); });
                    keyWalk(ld(xt + Layout::kKeyRndW), [&](int32_t key) { mark(key, 1); });
                    for (int32_t q = Layout::kSeed + 1; q <= Layout::kTrackData; ++q)
                        ok = ok && !wr[static_cast<uint32_t>(xt + q) & 1023u];
                    for (uint32_t q = 546; q <= 549; ++q)
                        ok = ok && !wr[q];
                    if (!ok)
                        return false;
                    {
                        V ka = ld(xt + Layout::kTrackPc), kb = ld(xt + Layout::kTrackData);
                        for (int g = 0;; ++g)
                        {
                            if (g >= 16)
                                return false;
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
                            const uint32_t pc = (static_cast<uint32_t>(key) * 8u) & 0x3FFFu;
                            if (pc == 0x05c0u || pc == 0x0698u || pc == 0x0d88u || pc == 0x0d10u)
                                return false; // (side outputs / c17 c18)
                            P.pc[P.nT] = pc, P.kq[P.nT] = i16(off + xt), P.gpuT[P.nT] = false, ++P.nT;
                        }
                    }
                    const auto out = [&](int32_t key, bool full) {
                        if (key == 9999 || P.nO >= 16)
                            ok = false;
                        else
                            P.dst[P.nO] = key, P.full[P.nO] = full, ++P.nO;
                    };
                    keyWalk(ld(xt + Layout::kKeyTrack), [&](int32_t key) { out(key, true); });
                    keyWalk(ld(xt + Layout::kKeyTrackW), [&](int32_t key) { out(key, false); });
                    if (!ok)
                        return false;
                    const auto target = [&](uint32_t q, int need) { // the one output routed to q (need: 1 full, 2 any)
                        int o = -1;
                        for (int i = 0; i < P.nO; ++i)
                            if ((static_cast<uint32_t>(P.dst[i]) & 1023u) == q)
                            {
                                if (o >= 0)
                                    return -2;
                                o = i;
                            }
                        return o >= 0 && (need == 2 || P.full[o]) && o < P.nT ? o : -1;
                    };
                    const int oA = target(546, 1);
                    const int oB = form == gsmesh::kinds::kPartSprite ? target(548, 2) : form == gsmesh::kinds::kPartStrip1 ? target(547, 1) : -1;
                    // a track's operands: not written whole by a key, not a track output / key target / packet buffer; a w lane
                    // a key writes = an element word (slot)
                    int32_t slot[3] = {i16(xt + Layout::kAge), 0, 0};
                    int nS = 1;
                    const auto fits = [&](int o, int cap, int32_t *sl, int &ns) {
                        if (o < 0 || !gsmesh::kinds::partKeyKind(P.pc[o]))
                            return false;
                        for (int s = 0; s < nOps(P.pc[o]); ++s)
                        {
                            const uint32_t q = static_cast<uint32_t>(P.kq[o] + s) & 1023u;
                            if (wr[q] == 2u || (q >= 265u && q < 265u + 16u) || (q >= 546u && q <= 549u) || q >= 563u)
                                return false;
                            for (int i = 0; i < P.nO; ++i)
                                if ((static_cast<uint32_t>(P.dst[i]) & 1023u) == q)
                                    return false;
                            if (wr[q] == 1u)
                            {
                                bool have = false;
                                for (int i = 0; i < ns; ++i)
                                    have = have || (static_cast<uint32_t>(sl[i]) & 1023u) == q;
                                if (!have)
                                {
                                    if (ns >= cap)
                                        return false;
                                    sl[ns++] = P.kq[o] + s;
                                }
                            }
                        }
                        return true;
                    };
                    const int capA = form == gsmesh::kinds::kPartStrip1 ? 2 : 3;
                    if (!fits(oA, form == gsmesh::kinds::kPartSprite ? 2 : capA, slot, nS))
                        return false;
                    P.mode = 1u, P.oA = oA;
                    if (oB >= 0)
                    {
                        int32_t s2[3] = {slot[0], slot[1], slot[2]};
                        int n2 = nS;
                        if (fits(oB, capA, s2, n2))
                        {
                            P.mode |= 2u, P.oB = oB, nS = n2;
                            for (int i = 0; i < 3; ++i)
                                slot[i] = s2[i];
                        }
                    }
                    if (form == gsmesh::kinds::kPartStrip1 && !(P.mode & 2u))
                        return P.mode = 0, false;
                    // the CPU tracks read no GPU track's output / target
                    for (int t = 0; t < P.nT; ++t)
                    {
                        if (t == P.oA || t == P.oB)
                            continue;
                        for (int s = 0; s < 4; ++s)
                        {
                            const uint32_t q = static_cast<uint32_t>(P.kq[t] + s) & 1023u;
                            for (const int g : {P.oA, P.oB})
                                if (g >= 0 && (q == 265u + static_cast<uint32_t>(g) || q == (static_cast<uint32_t>(P.dst[g]) & 1023u)))
                                    return P.mode = 0, false;
                        }
                    }
                    P.gpuT[oA] = true;
                    if (P.oB >= 0)
                        P.gpuT[P.oB] = true;
                    P.nS = nS;
                    for (int i = 0; i < 3; ++i)
                        P.slot[i] = slot[i];
                    // rows 5-13 (gs_mesh_kinds.h kPartKeyRow)
                    uint32_t map = 0;
                    for (int t = 0; t < 2; ++t)
                    {
                        const int o = t ? P.oB : P.oA;
                        if (o < 0)
                            continue;
                        for (int s = 0; s < 4; ++s)
                        {
                            const int32_t q = P.kq[o] + s;
                            for (int i = 1; i < nS; ++i)
                                if ((static_cast<uint32_t>(slot[i]) & 1023u) == (static_cast<uint32_t>(q) & 1023u))
                                    map |= static_cast<uint32_t>(i) << (4 * (4 * t + s));
                            for (int l = 0; l < 4; ++l)
                                k[(6u + 4u * t + s) * 4u + l] = static_cast<uint32_t>(ilw(q, l));
                        }
                    }
                    uint32_t *row = k + gsmesh::kinds::kPartKeyRow * 4u;
                    row[0] = P.mode, row[1] = P.pc[oA] | (P.oB >= 0 ? P.pc[P.oB] : 0u) << 16;
                    row[2] = static_cast<uint32_t>(ilw(xt + Layout::kRange, 3)), row[3] = map;
                    P.on = true;
                    return true;
                }
                // the element's words (slot qwords' w lanes, as the keys left them)
                VU1N_INLINE void keyWordsCur()
                {
                    KPlan &P = kpl;
                    for (int i = 0; i < 3; ++i)
                        P.cur[i] = i < P.nS ? static_cast<uint32_t>(ilw(P.slot[i], 3)) : 0u;
                    P.last[0] = P.cur[0], P.last[1] = P.cur[1], P.last[2] = P.cur[2], P.lastOn = true;
                }
                // the GPU tracks of the element whose words are w, on the CPU (the model): their targets (and outputs)
                [[gnu::noinline]] void keyFix(const uint32_t *w, bool outputs)
                {
                    const KPlan &P = kpl;
                    uint32_t rec[gsmesh::kVtxWords] = {};
                    rec[5] = gForm << 8;
                    const bool two = gForm == gsmesh::kinds::kPartStrip1 || (gForm == gsmesh::kinds::kPartSprite && !(P.mode & 2u));
                    if (two)
                        rec[6] = w[0], rec[7] = w[1];
                    else
                        rec[4] = w[0], rec[6] = w[1], rec[7] = w[2];
                    for (uint32_t t = 0; t < 2u; ++t)
                    {
                        const int o = t ? P.oB : P.oA;
                        if (o < 0)
                            continue;
                        const V r = gsmesh::kinds::partKeyEval(meshp::gpuConsts(), rec, gForm, t);
                        if (outputs)
                            sq<15>(r, Layout::kTrackOut + o);
                        if (P.full[o])
                            sq<15>(r, P.dst[o]);
                        else
                            sq<8>(r, P.dst[o]);
                    }
                }
                // tracks() / the track keys with the plan: the GPU tracks skipped (their op slots kept)
                VU1N_INLINE bool tracksPlan()
                {
                    const KPlan &P = kpl;
                    for (int t = 0; t < P.nT; ++t)
                    {
                        if (P.gpuT[t])
                            continue;
                        kp = P.kq[t];
                        op = Layout::kTrackOut + t;
                        V r;
                        if (!snippet(P.pc[t], r))
                            return false;
                        sq<15>(r, Layout::kTrackOut + t);
                    }
                    for (int o = 0; o < P.nO; ++o)
                    {
                        if (o < P.nT && P.gpuT[o])
                            continue;
                        const V x = ld(Layout::kTrackOut + o);
                        if (P.full[o])
                            sq<15>(x, P.dst[o]);
                        else
                            sq<8>(x, P.dst[o]);
                    }
                    return true;
                }'''))
