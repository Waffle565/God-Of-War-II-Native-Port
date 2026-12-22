R = []
R.append(('''            uint64_t gpuRuns = 0, gpuEl = 0, layout = 0, replays = 0, replayBad = 0, chk = 0, chkBad = 0; // step B''','''            uint64_t gpuRuns = 0, gpuEl = 0, layout = 0, replays = 0, replayBad = 0, chk = 0, chkBad = 0; // step B
            uint64_t keyRuns = 0, keyEl = 0, keyB = 0; // gow2-partgpu step C: runs / elements with the colour track (B: + angle / rim)'''))
R.append(('''            std::fprintf(stderr, "[gpu-mesh-part] step B: runs %llu elements %llu (other layout %llu) replays %llu (failed %llu) | check %llu bad %llu\\n",
                         (unsigned long long)s.gpuRuns, (unsigned long long)s.gpuEl, (unsigned long long)s.layout, (unsigned long long)s.replays,
                         (unsigned long long)s.replayBad, (unsigned long long)s.chk, (unsigned long long)s.chkBad);''','''            std::fprintf(stderr, "[gpu-mesh-part] step B: runs %llu elements %llu (other layout %llu) replays %llu (failed %llu) | check %llu bad %llu | step C runs %llu (B %llu) elements %llu\\n",
                         (unsigned long long)s.gpuRuns, (unsigned long long)s.gpuEl, (unsigned long long)s.layout, (unsigned long long)s.replays,
                         (unsigned long long)s.replayBad, (unsigned long long)s.chk, (unsigned long long)s.chkBad, (unsigned long long)s.keyRuns,
                         (unsigned long long)s.keyB, (unsigned long long)s.keyEl);'''))
R.append(('''            c.keyMode = mode;
            if (w)
                c.kw[0] = w[0], c.kw[1] = w[1], c.kw[2] = w[2];''','''            c.keyMode = mode;
            if (w)
                c.kw[0] = w[0], c.kw[1] = w[1], c.kw[2] = w[2], ++g_st.keyEl;
            else if (mode)
                ++g_st.keyRuns, g_st.keyB += (mode & 2u) ? 1u : 0u;'''))
