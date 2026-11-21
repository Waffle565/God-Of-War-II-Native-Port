V = 'C:/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat34/ps2xRuntime/src/lib/vu/'
EDITS = [
(V + 'ps2_vu1_nat_lit.inl',
'''            static VU1N_INLINE void secondMatrixV(const __m128 *rk, const __m128 *lk, __m128 I, __m128 *out, __m128 &acc, __m128 &raw)
            {
''',
'''            // gow2-nat34: the set-up groups' hot path (BoundOps) inline, every other path (FastOpsF / FastOps / the exact
            // redo) in one out-of-line cold function (...VFull: the whole group as before, from its by-value inputs again,
            // so the same results): the three inlined fast forms and the redo made tagT / pathA 16 KB functions whose NEON
            // values spilled (stores 43 % of tagT's samples, profile.md section 13). GOW_VU1_SET34=0: always VFull.
            static VU1N_INLINE void secondMatrixV(const __m128 *rk, const __m128 *lk, __m128 I, __m128 *out, __m128 &acc, __m128 &raw)
            {
                if (g_setHot34 && vu1n::lane<0>(I) == -0x1p-9f &&
                    x::bigWithin<x::kBoundF>(rk[0], rk[1], rk[2], rk[3], lk[0], lk[1], lk[2], lk[3])) [[likely]]
                {
                    x::BoundOps fo;
                    __m128 a = _mm_setzero_ps(), o[4];
                    for (int k = 0; k < 4; ++k)
                    {
                        a = fo.mul(rk[k], I);
                        o[k] = fo.msub(a, lk[k], I);
                    }
                    if (fo.ok()) [[likely]]
                    {
                        for (int k = 0; k < 4; ++k)
                            out[k] = o[k];
                        acc = a, raw = o[3];
                        return;
                    }
                }
                secondMatrixVFull(rk, lk, I, out, acc, raw);
            }
            [[gnu::noinline, gnu::cold]] static void secondMatrixVFull(const __m128 *rk, const __m128 *lk, __m128 I, __m128 *out, __m128 &acc,
                                                                       __m128 &raw)
            {
'''),
(V + 'ps2_vu1_nat_lit.inl',
'''            static VU1N_INLINE void lightRows3V(__m128 n4, __m128 n5, __m128 n6, __m128 m0, __m128 m1, __m128 m2, __m128 &r0, __m128 &r1,
                                                __m128 &r2, __m128 &acc, __m128 &raw)
            {
''',
'''            // gow2-nat34: the BoundOps path inline, the rest in lightRows3VFull (secondMatrixV)
            static VU1N_INLINE void lightRows3V(__m128 n4, __m128 n5, __m128 n6, __m128 m0, __m128 m1, __m128 m2, __m128 &r0, __m128 &r1,
                                                __m128 &r2, __m128 &acc, __m128 &raw)
            {
                if (g_setHot34 && x::bigWithin<x::kBoundF>(n5, n6, m0, m1, m2) && x::within<x::kBoundF>(n4)) [[likely]]
                {
                    x::BoundOps fo;
                    __m128 a, q0, q1, q2;
                    a = fo.mul(n4, bc<0>(m0)), a = fo.madd(a, n5, bc<1>(m0)), q0 = fo.madd(a, n6, bc<2>(m0));
                    a = fo.mul(n4, bc<0>(m1)), a = fo.madd(a, n5, bc<1>(m1)), q1 = fo.madd(a, n6, bc<2>(m1));
                    a = fo.mul(n4, bc<0>(m2)), a = fo.madd(a, n5, bc<1>(m2)), q2 = fo.maddT(a, n6, bc<2>(m2));
                    if (fo.ok()) [[likely]]
                    {
                        r0 = q0, r1 = q1, r2 = q2, acc = a, raw = q2;
                        return;
                    }
                }
                lightRows3VFull(n4, n5, n6, m0, m1, m2, r0, r1, r2, acc, raw);
            }
            [[gnu::noinline, gnu::cold]] static void lightRows3VFull(__m128 n4, __m128 n5, __m128 n6, __m128 m0, __m128 m1, __m128 m2, __m128 &r0,
                                                                     __m128 &r1, __m128 &r2, __m128 &acc, __m128 &raw)
            {
'''),
(V + 'ps2_vu1_nat_lit.inl',
'''            static VU1N_INLINE void scaleRows4V(__m128 n3, __m128 n6, __m128 n2, __m128 v0, __m128 v1, __m128 v2, __m128 v3, __m128 &r0,
                                                __m128 &r1, __m128 &r2, __m128 &r3, __m128 &acc, __m128 &raw)
            {
''',
'''            // gow2-nat34: the BoundOps path inline, the rest in scaleRows4VFull (secondMatrixV)
            static VU1N_INLINE void scaleRows4V(__m128 n3, __m128 n6, __m128 n2, __m128 v0, __m128 v1, __m128 v2, __m128 v3, __m128 &r0,
                                                __m128 &r1, __m128 &r2, __m128 &r3, __m128 &acc, __m128 &raw)
            {
                if (g_setHot34 && x::bigWithin<x::kBoundF>(n6, n2, v0, v1, v2, v3) && x::within<x::kBoundF>(n3)) [[likely]]
                {
                    x::BoundOps fo;
                    __m128 a, q0, q1, q2, q3;
                    q0 = scaleRowF(fo, n3, n6, n2, v0, a), q1 = scaleRowF(fo, n3, n6, n2, v1, a), q2 = scaleRowF(fo, n3, n6, n2, v2, a),
                    q3 = scaleRowF<true>(fo, n3, n6, n2, v3, a);
                    if (fo.ok()) [[likely]]
                    {
                        r0 = q0, r1 = q1, r2 = q2, r3 = q3, acc = a, raw = q3;
                        return;
                    }
                }
                scaleRows4VFull(n3, n6, n2, v0, v1, v2, v3, r0, r1, r2, r3, acc, raw);
            }
            [[gnu::noinline, gnu::cold]] static void scaleRows4VFull(__m128 n3, __m128 n6, __m128 n2, __m128 v0, __m128 v1, __m128 v2, __m128 v3,
                                                                     __m128 &r0, __m128 &r1, __m128 &r2, __m128 &r3, __m128 &acc, __m128 &raw)
            {
'''),
]
EDITS.append((V + 'ps2_vu1_nat_lit.inl',
'''        struct Op : nrun::Vu
''',
'''        // gow2-nat34: the set-up groups' hot path inline (secondMatrixV / lightRows3V / scaleRows4V); GOW_VU1_SET34=0 (set by
        // vu1pkt::tv::n30Switches on the game's first run): every call through the whole out-of-line group
        inline bool g_setHot34 = true;
        struct Op : nrun::Vu
'''))
EDITS.append((V + 'ps2_vu1_pkt_vtx.inl',
'''            const char *e = std::getenv("GOW_VU1_CULL30");
            g_cull30 = !(e && e[0] == '0');
''',
'''            const char *e = std::getenv("GOW_VU1_CULL30");
            g_cull30 = !(e && e[0] == '0');
            const char *s34 = std::getenv("GOW_VU1_SET34"); // gow2-nat34
            vu1nat::nlit::g_setHot34 = !(s34 && s34[0] == '0');
'''))
