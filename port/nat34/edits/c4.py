V = 'C:/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat34/ps2xRuntime/src/lib/vu/'
F = V + 'ps2_vu1_nat_lit.inl'
EDITS = [
(F, '''                secondMatrixVFull(rk, lk, I, out, acc, raw);
            }
            [[gnu::noinline, gnu::cold]] static void secondMatrixVFull(''',
'''                const Rows4 c = secondMatrixVCold(rk[0], rk[1], rk[2], rk[3], lk[0], lk[1], lk[2], lk[3], I);
                for (int k = 0; k < 4; ++k)
                    out[k] = c.r[k];
                acc = c.acc, raw = c.raw;
            }
            // gow2-nat34: the cold calls take values and return values (Rows4): a reference or pointer into the caller's
            // registers would make them memory (stack stores on the hot path). ACC and the MAC source are outputs only.
            struct Rows4
            {
                __m128 r[4], acc, raw;
            };
            [[gnu::noinline, gnu::cold]] static Rows4 secondMatrixVCold(__m128 r0, __m128 r1, __m128 r2, __m128 r3, __m128 l0, __m128 l1,
                                                                        __m128 l2, __m128 l3, __m128 I)
            {
                const __m128 rk[4] = {r0, r1, r2, r3}, lk[4] = {l0, l1, l2, l3};
                Rows4 o;
                secondMatrixVFull(rk, lk, I, o.r, o.acc, o.raw);
                return o;
            }
            [[gnu::noinline, gnu::cold]] static Rows4 lightRows3VCold(__m128 n4, __m128 n5, __m128 n6, __m128 m0, __m128 m1, __m128 m2)
            {
                Rows4 o;
                lightRows3VFull(n4, n5, n6, m0, m1, m2, o.r[0], o.r[1], o.r[2], o.acc, o.raw);
                return o;
            }
            [[gnu::noinline, gnu::cold]] static Rows4 scaleRows4VCold(__m128 n3, __m128 n6, __m128 n2, __m128 v0, __m128 v1, __m128 v2, __m128 v3)
            {
                Rows4 o;
                scaleRows4VFull(n3, n6, n2, v0, v1, v2, v3, o.r[0], o.r[1], o.r[2], o.r[3], o.acc, o.raw);
                return o;
            }
            static void secondMatrixVFull('''),
(F, '''                lightRows3VFull(n4, n5, n6, m0, m1, m2, r0, r1, r2, acc, raw);
            }
            [[gnu::noinline, gnu::cold]] static void lightRows3VFull(''',
'''                const Rows4 c = lightRows3VCold(n4, n5, n6, m0, m1, m2);
                r0 = c.r[0], r1 = c.r[1], r2 = c.r[2], acc = c.acc, raw = c.raw;
            }
            static void lightRows3VFull('''),
(F, '''                scaleRows4VFull(n3, n6, n2, v0, v1, v2, v3, r0, r1, r2, r3, acc, raw);
            }
            [[gnu::noinline, gnu::cold]] static void scaleRows4VFull(''',
'''                const Rows4 c = scaleRows4VCold(n3, n6, n2, v0, v1, v2, v3);
                r0 = c.r[0], r1 = c.r[1], r2 = c.r[2], r3 = c.r[3], acc = c.acc, raw = c.raw;
            }
            static void scaleRows4VFull('''),
]
