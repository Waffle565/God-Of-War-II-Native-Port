R = []
R.append(('''                    if (meshp::partC() && !gsmesh::check()) // gow2-partgpu step C (not with GOW_GPU_MESH_CHECK... see checkEl)
                        keyPlan(form, k);''','''                    if (meshp::partC()) // gow2-partgpu step C
                        keyPlan(form, k);'''))
R.append(('''                    const int32_t sw = wr, st = tag;
                    const uint32_t sd = dpc;
                    wr = tag = buf, dpc = 0;''','''                    const int32_t sw = wr, st = tag;
                    const uint32_t sd = dpc;
                    if (kpl.on) // step C: the exact routine reads the GPU tracks' targets
                        keyFix(kpl.cur, false);
                    wr = tag = buf, dpc = 0;'''))
