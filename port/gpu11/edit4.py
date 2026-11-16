import sys
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


rep('''    bool pendingIsRaw = false;
''', '''    bool pendingIsRaw = false;
    // GOW_GS_HW_RAWBULK (default on): after a strip / fan run's first triangle its remaining kicks are appended in one
    // copy; the batch then holds vertices no triangle uses (ADC kicks the run never draws with) and is drawn indexed.
    // rawMaxX / rawMaxY still cover only the used ones; the CPU path compacts the list back (materializeRaw).
    bool pendingRawSparse = false;
''')
rep('''            pendingIsRaw = false;
            rawMaxX = rawMaxY = -INFINITY;''', '''            pendingIsRaw = false;
            pendingRawSparse = false;
            rawMaxX = rawMaxY = -INFINITY;''')
# materialize: compact a sparse batch (first-use order over the indices = the order addVertexC converted them)
rep('''    void materializeRaw(const GSDrawState &s, const std::vector<GSVertex> &raw, std::vector<HwVertex> &out) const
    {
        const VertexConsts k = vertexConsts(s, zMaxFor(s.context.zbuf.psm));
        out.resize(raw.size());
        for (size_t i = 0; i < raw.size(); ++i)
        {
            const GSVertex &v = raw[i];
            out[i] = HwVertex{};
            convertVertex(k, v, s.prim.fst ? static_cast<float>(v.u) / 16.0f : 0.0f, s.prim.fst ? static_cast<float>(v.v) / 16.0f : 0.0f, out[i]);
        }
    }''', '''    void materializeRaw(const GSDrawState &s, const std::vector<GSVertex> &raw, std::vector<HwVertex> &out) const
    {
        const VertexConsts k = vertexConsts(s, zMaxFor(s.context.zbuf.psm));
        out.resize(raw.size());
        for (size_t i = 0; i < raw.size(); ++i)
        {
            const GSVertex &v = raw[i];
            out[i] = HwVertex{};
            convertVertex(k, v, s.prim.fst ? static_cast<float>(v.u) / 16.0f : 0.0f, s.prim.fst ? static_cast<float>(v.v) / 16.0f : 0.0f, out[i]);
        }
    }
    // a sparse raw batch as the CPU path would have built it: the used vertices in the order of first use, the indices
    // renumbered (the CPU path converted each vertex where a triangle first needed it, in triangle order)
    void compactRaw(const std::vector<GSVertex> &raw, const std::vector<uint32_t> &idx, std::vector<GSVertex> &outRaw,
                    std::vector<uint32_t> &outIdx) const
    {
        thread_local std::vector<uint32_t> remap;
        remap.assign(raw.size(), 0xFFFFFFFFu);
        outRaw.clear();
        outIdx.resize(idx.size());
        for (size_t i = 0; i < idx.size(); ++i)
        {
            uint32_t &r = remap[idx[i]];
            if (r == 0xFFFFFFFFu)
            {
                r = static_cast<uint32_t>(outRaw.size());
                outRaw.push_back(raw[idx[i]]);
            }
            outIdx[i] = r;
        }
    }''')
# draw(): sparse handling
rep('''        if (raw && rawNeedsCpu(s))
        {
            thread_local std::vector<HwVertex> converted;
            materializeRaw(s, *raw, converted);
            ++rawDiag.cpuBatches;
            rawDiag.cpuVerts += raw->size();
            draw(s, converted, idx, nullptr);
            return;
        }''', '''        if (raw && rawNeedsCpu(s))
        {
            thread_local std::vector<HwVertex> converted;
            ++rawDiag.cpuBatches;
            rawDiag.cpuVerts += raw->size();
            if (pendingRawSparse)
            {
                thread_local std::vector<GSVertex> dense;
                thread_local std::vector<uint32_t> denseIdx;
                compactRaw(*raw, idx, dense, denseIdx);
                materializeRaw(s, dense, converted);
                draw(s, converted, denseIdx, nullptr);
                return;
            }
            materializeRaw(s, *raw, converted);
            draw(s, converted, idx, nullptr);
            return;
        }''')
rep('''        bool indexed = indexedDraws && idx.size() != (raw ? raw->size() : vertsIn.size());''',
    '''        bool indexed = indexedDraws && (idx.size() != (raw ? raw->size() : vertsIn.size()) || (raw && pendingRawSparse));''')
rep('''                z0 = z1 = zOf((*raw)[0]);
                for (const GSVertex &v : *raw)
                {
                    const float z = zOf(v);
                    z0 = std::min(z0, z), z1 = std::max(z1, z);
                }''', '''                z0 = z1 = zOf((*raw)[pendingRawSparse ? idx[0] : 0u]);
                if (pendingRawSparse) // the used vertices only (the CPU path's list)
                    for (const uint32_t i : idx)
                    {
                        const float z = zOf((*raw)[i]);
                        z0 = std::min(z0, z), z1 = std::max(z1, z);
                    }
                else
                    for (const GSVertex &v : *raw)
                    {
                        const float z = zOf(v);
                        z0 = std::min(z0, z), z1 = std::max(z1, z);
                    }''')
# submitKicks: hand the rest of the run to the bulk loop once the first triangle is in a raw batch
rep('''            if (!fan)
            {
                window[0] = window[1];
                windowIdx[0] = windowIdx[1];
            }
            window[1] = i;
            windowIdx[1] = newIdx;
        }
    }''', '''            if (!fan)
            {
                window[0] = window[1];
                windowIdx[0] = windowIdx[1];
            }
            window[1] = i;
            windowIdx[1] = newIdx;
            if (accepted && pendingIsRaw && indexedDraws && rawBulk)
            {
                submitKicksBulk(v, count, i + 1u, window, windowIdx, fan);
                return;
            }
        }
    }
    const bool rawBulk = [] { const char *v = std::getenv("GOW_GS_HW_RAWBULK"); return !v || *v != '0'; }();
    // the rest of a run [j0, count) into a raw batch: the vertices in one copy, then only the window walk, the indices and
    // the extent of the vertices the triangles use (each at its first use, as convert() did)
    void submitKicksBulk(const GSVertex *v, uint32_t count, uint32_t j0, uint32_t window[2], uint32_t windowIdx[2], bool fan)
    {
        if (j0 >= count)
            return;
        constexpr uint32_t kNone = 0xFFFFFFFFu;
        const uint32_t base = static_cast<uint32_t>(pendingRaw.size()) - j0; // index of vertex j = base + j
        pendingRaw.insert(pendingRaw.end(), v + j0, v + count);
        pendingRawSparse = true;
        pendingIdx.reserve(pendingIdx.size() + static_cast<size_t>(count - j0) * 3u);
        float mx = rawMaxX, my = rawMaxY;
        uint64_t draws = 0;
        uint32_t w0 = window[0], w1 = window[1], i0 = windowIdx[0], i1 = windowIdx[1];
        for (uint32_t i = j0; i < count; ++i)
        {
            uint32_t newIdx = kNone;
            if (v[i].kick)
            {
                if (i0 == kNone)
                    i0 = base + w0, mx = std::max(mx, v[w0].x), my = std::max(my, v[w0].y);
                if (i1 == kNone)
                    i1 = base + w1, mx = std::max(mx, v[w1].x), my = std::max(my, v[w1].y);
                newIdx = base + i;
                mx = std::max(mx, v[i].x), my = std::max(my, v[i].y);
                pendingIdx.push_back(i0);
                pendingIdx.push_back(i1);
                pendingIdx.push_back(newIdx);
                ++draws;
            }
            if (!fan)
                w0 = w1, i0 = i1;
            w1 = i, i1 = newIdx;
        }
        rawMaxX = mx;
        rawMaxY = my;
        stats.draws += draws;
    }''')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
