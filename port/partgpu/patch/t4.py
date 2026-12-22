R = []
R.append(('''                // tracks() / the track keys with the plan: the GPU tracks skipped (their op slots kept)''','''                // the current element's GPU tracks as tracks() runs them (the snippet on VU memory, not the model): before an exact
                // routine for it (GOW_GPU_MESH_CHECK's checkEl, an element of another routine), so the check stays independent
                [[gnu::noinline]] bool keyFixCur()
                {
                    const KPlan &P = kpl;
                    for (const int o : {P.oA, P.oB})
                    {
                        if (o < 0)
                            continue;
                        kp = P.kq[o];
                        op = Layout::kTrackOut + o;
                        V r;
                        if (!snippet(P.pc[o], r))
                            return false;
                        sq<15>(r, Layout::kTrackOut + o);
                        if (P.full[o])
                            sq<15>(r, P.dst[o]);
                        else
                            sq<8>(r, P.dst[o]);
                    }
                    return true;
                }
                // tracks() / the track keys with the plan: the GPU tracks skipped (their op slots kept)'''))
R.append(('''                    if (kpl.on)
                        keyFix(kpl.cur, false);
                    return element(pc);''','''                    if (kpl.on && !keyFixCur())
                        return false;
                    return element(pc);'''))
R.append(('''                    if (kpl.on) // step C: the exact routine reads the GPU tracks' targets
                        keyFix(kpl.cur, false);''','''                    if (kpl.on) // step C: the exact routine reads the GPU tracks' targets
                        keyFixCur();'''))
