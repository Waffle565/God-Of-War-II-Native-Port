import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()


def rep(old, new, cnt=1):
    global s
    assert s.count(old) == cnt, (old[:80], s.count(old))
    s = s.replace(old, new)


# flags + position ring notes
rep("""    bool pendingRef = false, drawRef = false;
""", """    bool pendingRef = false, drawRef = false;
    // gow2-gpu4: the pending batch has GPU-position vertices (HwVertex::ref <= -2): their x / y are raw bits, so the
    // drawn extent is the scissor's, and the CPU checks that read positions or colours (z inversion, flat soft blend,
    // wrap groups) are skipped for it (counted: posSkips)
    bool pendingPos = false, drawPos = false;
    uint64_t posDraws = 0, posVerts = 0, posSkips = 0, posFst = 0;
    // a marker index (19 bits + the check bit) as the running ring index: the writer's position is ahead of every
    // index in flight by less than the ring
    static uint32_t posRunning(uint32_t idx19)
    {
        const uint32_t next = gs_vu1ref::g_next.load(std::memory_order_relaxed);
        return next - ((next - idx19) & gs_vu1ref::kMask);
    }
    void noteRange(uint32_t lo, uint32_t hi)
    {
        if (!pendingRef)
        {
            pendingRef = true;
            refLo = lo, refHi = hi;
            return;
        }
        if (static_cast<int32_t>(lo - refLo) < 0)
            refLo = lo;
        if (static_cast<int32_t>(hi - refHi) > 0)
            refHi = hi;
    }
    void notePosRef(uint32_t code)
    {
        constexpr uint32_t blockRecs = (gs_vu1pos::kConsts + 2u) / 2u;
        if (code & gs_vu1ref::kPosCheckBit)
        {
            const uint32_t r = posRunning(code & gs_vu1ref::kMask);
            const uint32_t c = gs_vu1ref::rec(r).w[3]; // the block's running index (posCheck)
            noteRange(c, c + blockRecs);
            noteRange(r, r + 2u);
        }
        else
        {
            const uint32_t c = posRunning(code & gs_vu1ref::kMask);
            noteRange(c, c + blockRecs);
        }
        pendingPos = true;
    }
""")
# addVertexC: the position branch
rep("""    void addVertexC(const VertexConsts &k, const GSVertex &v, float u, float tv)
    {
        if (pending.empty())
            firstRawZ = v.z;""", """    // gow2-gpu4: a GPU-position vertex (GSVertex::ref = 2, gs_frontend.cpp posFill): the raw lanes for kVsRefSource
    void addPosVertex(const VertexConsts &k, const GSVertex &v)
    {
        HwVertex &h = pending.emplace_back();
        std::memcpy(&h.x, &v.x, 4);
        std::memcpy(&h.y, &v.y, 4);
        uint64_t zb;
        std::memcpy(&zb, &v.z, 8);
        const uint32_t zraw = static_cast<uint32_t>(zb), aux = static_cast<uint32_t>(zb >> 32);
        h.z = 0.125f * (k.zmax >= 4294967295.0f ? 1.0f : k.zmax < 70000.0f ? 3.0f : 2.0f); // Z class (flippedZ: 1 - it)
        h.r = v.r; h.g = v.g; h.b = v.b; h.a = v.a;
        std::memcpy(&h.s, &v.s, 4);
        std::memcpy(&h.t, &v.t, 4);
        std::memcpy(&h.q, &zraw, 4);
        std::memcpy(&h.u, &aux, 4);
        const uint32_t nxy = static_cast<uint32_t>(v.u) | static_cast<uint32_t>(v.v) << 16;
        std::memcpy(&h.v, &nxy, 4);
        h.cu0 = k.half - k.offX;
        h.cv0 = k.half - k.offY;
        h.cu1 = 0.0f;
        h.cv1 = 0.0f;
        uint32_t code;
        std::memcpy(&code, &v.q, 4);
        h.ref = -2.0f - static_cast<float>(code & 0xFFFFFu);
        notePosRef(code);
    }
    void addVertexC(const VertexConsts &k, const GSVertex &v, float u, float tv)
    {
        if (v.ref == 2) [[unlikely]]
            return addPosVertex(k, v);
        if (pending.empty())
            firstRawZ = v.z;""")
# flushPending: the clears and the draw flag
rep("""        if (!havePending || pending.empty())
        {
            havePending = false;
            pendingRef = false;""", """        if (!havePending || pending.empty())
        {
            havePending = false;
            pendingRef = false;
            pendingPos = false;""")
rep("""            pendingHostSub = false;
            pendingRef = false;
            return;""", """            pendingHostSub = false;
            pendingRef = false;
            pendingPos = false;
            return;""")
rep("""        if (pendingRef) // gow2-gpu3
        {
            uploadRefs();
            drawRef = drawRefVs != 0;
            ++refDraws, refVerts += pending.size();""", """        if (pendingRef) // gow2-gpu3
        {
            uploadRefs();
            drawRef = drawRefVs != 0;
            drawPos = pendingPos;
            if (pendingPos)
            {
                ++posDraws, posVerts += pending.size();
                if (pendingState.prim.fst)
                    ++posFst; // (UV from the normals: the family draws with ST; counted)
            }
            ++refDraws, refVerts += pending.size();""")
rep("""                    std::fprintf(stderr, "[gpuvu1-check] mismatching %u of %u vertex invocations\\n", cnt[0], cnt[1]);""",
    """                    std::fprintf(stderr, "[gpuvu1-check] mismatching %u of %u vertex invocations (positions / STQ %u, colours %u)\\n",
                                 cnt[0], cnt[1], cnt[2], cnt[3]);""")
rep("""                refDraws = refVerts = refBytes = 0;""", """                if (posDraws)
                    std::fprintf(stderr, "[gpuvu1-gs] position draws %llu verts %llu, CPU checks skipped %llu, fst %llu\\n",
                                 static_cast<unsigned long long>(posDraws), static_cast<unsigned long long>(posVerts),
                                 static_cast<unsigned long long>(posSkips), static_cast<unsigned long long>(posFst));
                posDraws = posVerts = posSkips = posFst = 0;
                refDraws = refVerts = refBytes = 0;""")
rep("""        draw(pendingState, pending, pendingIdx);
        drawRef = false;
        pendingRef = false;""", """        draw(pendingState, pending, pendingIdx);
        drawRef = false;
        pendingRef = false;
        drawPos = false;
        pendingPos = false;""")
# draw(): extents
rep("""            rt.usedW = std::max<uint32_t>(rt.usedW, std::min<uint32_t>(bx, rt.pxW));
            rt.usedH = std::max<uint32_t>(rt.usedH, std::min<uint32_t>(by, rt.pxH));
        }""", """            rt.usedW = std::max<uint32_t>(rt.usedW, std::min<uint32_t>(drawPos ? c.scissor.x1 + 1u : bx, rt.pxW));
            rt.usedH = std::max<uint32_t>(rt.usedH, std::min<uint32_t>(drawPos ? c.scissor.y1 + 1u : by, rt.pxH));
        }""")
rep("""        if (isZInversion(s, verts))""", """        if (!drawPos && isZInversion(s, verts))""")
rep("""        if (softBlend && !zAliasWrite && (s.colclamp & 1u) == 0u && !s.prim.tme && !verts.empty())""",
    """        if (drawPos && softBlend && !zAliasWrite && (s.colclamp & 1u) == 0u && !s.prim.tme)
            ++posSkips;
        if (!drawPos && softBlend && !zAliasWrite && (s.colclamp & 1u) == 0u && !s.prim.tme && !verts.empty())""")
open(p, 'w', encoding='utf-8', newline='\n').write(s)
print('ok')
