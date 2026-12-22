R = []
R.append(('''                    if (kpl.on && kpl.lastOn) // gow2-partgpu step C: the last tracked element's GPU tracks (outputs, targets)
                        keyFix(kpl.last, true);''','''                    {
                        static int dbg = 0;
                        if (dbg < 6 && std::getenv("GOW_PARTC_DBG"))
                            ++dbg, std::fprintf(stderr, "[partc-dbg] end on %d last %d mode %u oA %d oB %d nT %d nO %d gForm %u\\n", kpl.on, kpl.lastOn, kpl.mode, kpl.oA, kpl.oB,
                                                kpl.nT, kpl.nO, gForm);
                    }
                    if (kpl.on && kpl.lastOn) // gow2-partgpu step C: the last tracked element's GPU tracks (outputs, targets)
                        keyFix(kpl.last, true);'''))
R.append(('''                        const V r = gsmesh::kinds::partKeyEval(meshp::gpuConsts(), rec, gForm, t);''','''                        const V r = gsmesh::kinds::partKeyEval(meshp::gpuConsts(), rec, gForm, t);
                        {
                            static int dbg = 0;
                            if (outputs && dbg < 6 && std::getenv("GOW_PARTC_DBG"))
                                ++dbg, std::fprintf(stderr, "[partc-dbg] fix t %u o %d dst %d full %d r %08x %08x %08x %08x w %08x %08x %08x\\n", t, o, P.dst[o], P.full[o],
                                                    bitsOf(r, 0), bitsOf(r, 1), bitsOf(r, 2), bitsOf(r, 3), w[0], w[1], w[2]);
                        }'''))
