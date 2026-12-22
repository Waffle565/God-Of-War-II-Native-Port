R = []
R.append(('''                            for (int i = 1; i < nS; ++i)
                                if ((static_cast<uint32_t>(slot[i]) & 1023u) == (static_cast<uint32_t>(q) & 1023u))
                                    map |= static_cast<uint32_t>(i) << (4 * (4 * t + s));''','''                            if (wr[static_cast<uint32_t>(q) & 1023u] == 1u)
                                for (int i = 0; i < nS; ++i)
                                    if ((static_cast<uint32_t>(slot[i]) & 1023u) == (static_cast<uint32_t>(q) & 1023u))
                                        map |= static_cast<uint32_t>(i + 1) << (4 * (4 * t + s));'''))
R.append(('''                    const uint32_t r = (static_cast<uint32_t>(elemPc) * 8u) & 0x3FFFu;
                    if (r != 0x1488u && r != 0x1db0u && (r != 0x1a68u || !meshp::partQ()))
                        return 0;''','''                    const uint32_t r = (static_cast<uint32_t>(elemPc) * 8u) & 0x3FFFu;
                    kpl.on = false;
                    if (r != 0x1488u && r != 0x1db0u && (r != 0x1a68u || !meshp::partQ()))
                        return 0;'''))
R.append(('''                    const uint32_t form = r == 0x1488u ? gsmesh::kinds::kPartSprite : r == 0x1a68u ? gsmesh::kinds::kPartQuad : gsmesh::kinds::kPartStrip1;
                    return meshp::gpuBegin(form, k, ta, tb) ? form : 0u;''','''                    const uint32_t form = r == 0x1488u ? gsmesh::kinds::kPartSprite : r == 0x1a68u ? gsmesh::kinds::kPartQuad : gsmesh::kinds::kPartStrip1;
                    if (meshp::partC() && !gsmesh::check()) // gow2-partgpu step C (not with GOW_GPU_MESH_CHECK... see checkEl)
                        keyPlan(form, k);
                    if (!meshp::gpuBegin(form, k, ta, tb))
                        return kpl.on = false, 0u;
                    meshp::gpuKey(kpl.on ? kpl.mode : 0u, nullptr);
                    return form;'''))
R.append(('''                        std::memcpy(m + a, e.in, 64);
                        const int32_t b = i ? Layout::kGifBuf1 : Layout::kGifBuf0;''','''                        std::memcpy(m + a, e.in, 64);
                        if (kpl.on) // step C: the element's GPU tracks' targets
                            keyFix(e.w, false);
                        const int32_t b = i ? Layout::kGifBuf1 : Layout::kGifBuf0;'''))
R.append(('''                    conv = false;
                    replay();
                    return element(pc);''','''                    conv = false;
                    replay();
                    if (kpl.on)
                        keyFix(kpl.cur, false);
                    return element(pc);'''))
R.append(('''                                phase(3);
                                if (!tracks())
                                    return false;
                                phase(4);
                                kp = Layout::kTrackOut;
                                keyCopy<15, true>(ld(xt + Layout::kKeyTrack));
                                kp = i16(kp - 1);
                                keyCopy<8, true>(ld(xt + Layout::kKeyTrackW));
                                phase(5);''','''                                phase(3);
                                if (kpl.on) // gow2-partgpu step C: the GPU tracks skipped
                                {
                                    if (!tracksPlan())
                                        return false;
                                    keyWordsCur();
                                    meshp::gpuKey(kpl.mode, kpl.cur);
                                    phase(4);
                                }
                                else
                                {
                                    if (!tracks())
                                        return false;
                                    phase(4);
                                    kp = Layout::kTrackOut;
                                    keyCopy<15, true>(ld(xt + Layout::kKeyTrack));
                                    kp = i16(kp - 1);
                                    keyCopy<8, true>(ld(xt + Layout::kKeyTrackW));
                                }
                                phase(5);'''))
R.append(('''                    if (gForm) // gow2-part step B: VU memory exact
                        replay();''','''                    if (kpl.on && kpl.lastOn) // gow2-partgpu step C: the last tracked element's GPU tracks (outputs, targets)
                        keyFix(kpl.last, true);
                    if (gForm) // gow2-part step B: VU memory exact
                        replay();'''))
