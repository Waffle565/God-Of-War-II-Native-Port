V = 'C:/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat34/ps2xRuntime/src/lib/vu/'
EDITS = [(V + 'ps2_vu1_pkt_vtx.inl',
'''            bool done;
            if constexpr (hasBound<K>::value)
            {
                if (K::fastOk(k, p) && K::bounded(k)) [[likely]]
                    done = runAll(x::BoundOps());
                else
                    done = K::fastOk(k, p) ? runAll(x::FastOpsF(K::h0(k))) : runAll(x::FastOps(K::h0(k)));
            }
            else
                done = K::fastOk(k, p) ? runAll(x::FastOpsF(K::h0(k))) : runAll(x::FastOps(K::h0(k)));
            if (!done) [[unlikely]]
                runAll(eo);
''',
'''            if constexpr (hasBound<K>::value)
            {
                // gow2-nat34: only the BoundOps loop inline; FastOpsF / FastOps and the exact redo (the same choice and
                // order as before) in one cold out-of-line lambda, so the tag's function holds one copy of the loop, not four
                auto rest = [&](bool boundFailed) __attribute__((noinline, cold)) {
                    if (!boundFailed && (K::fastOk(k, p) ? runAll(x::FastOpsF(K::h0(k))) : runAll(x::FastOps(K::h0(k)))))
                        return;
                    runAll(eo);
                };
                if (K::fastOk(k, p) && K::bounded(k)) [[likely]]
                {
                    if (!runAll(x::BoundOps())) [[unlikely]]
                        rest(true);
                }
                else
                    rest(false);
            }
            else
            {
                const bool done = K::fastOk(k, p) ? runAll(x::FastOpsF(K::h0(k))) : runAll(x::FastOps(K::h0(k)));
                if (!done) [[unlikely]]
                    runAll(eo);
            }
''')]
