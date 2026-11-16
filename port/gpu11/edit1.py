import sys
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


# members
rep('''    std::vector<HwVertex> pending;
    // GOW-Port: the batch's triangles''', '''    std::vector<HwVertex> pending;
    // GOW-Port (gow2-gpu11): a raw-vertex batch (triangles, strips, fans; GOW_GS_HW_RAWVTX=0: off) keeps the GS vertices
    // as they came, in the order addVertexC would have converted them (pending stays empty); kVsRawSource converts them
    // on the GPU. rawMaxX / rawMaxY: the largest raw x / y (the converted maximum draw() needs: the conversion is
    // monotonic). draw() converts on the CPU (materializeRaw) where it reads the converted vertices (rawNeedsCpu).
    std::vector<GSVertex> pendingRaw;
    bool pendingIsRaw = false;
    float rawMaxX = -INFINITY, rawMaxY = -INFINITY;
    bool rawVerts = false, drawRawNow = false;
    GLuint vaoRaw = 0, drawVsRaw = 0, programRaw = 0;
    struct RawDiag { uint64_t batches = 0, verts = 0, cpuBatches = 0, cpuVerts = 0; } rawDiag;
    size_t pendingCount() const { return pendingIsRaw ? pendingRaw.size() : pending.size(); }
    // GOW-Port: the batch's triangles''')
# addVertex index
rep('''        pendingIdx.push_back(static_cast<uint32_t>(pending.size()));
        addVertexOnly(s, v, u, tv, zmax);''', '''        pendingIdx.push_back(static_cast<uint32_t>(pendingCount()));
        addVertexOnly(s, v, u, tv, zmax);''')
# reserve
rep('''        const size_t needV = pending.size() + verts, needI = pendingIdx.size() + verts * 3u;
        if (pending.capacity() < needV)
            pending.reserve(std::max(needV, pending.capacity() * 2u));''', '''        const size_t needV = pendingCount() + verts, needI = pendingIdx.size() + verts * 3u;
        if (pendingIsRaw)
        {
            if (pendingRaw.capacity() < needV)
                pendingRaw.reserve(std::max(needV, pendingRaw.capacity() * 2u));
        }
        else if (pending.capacity() < needV)
            pending.reserve(std::max(needV, pending.capacity() * 2u));''')
# addVertexC: raw branch + factored conversion
rep('''    void addVertexC(const VertexConsts &k, const GSVertex &v, float u, float tv)
    {
        if (pending.empty())
            firstRawZ = v.z;''', '''    void addVertexC(const VertexConsts &k, const GSVertex &v, float u, float tv)
    {
        if (pendingIsRaw)
        {
            // u / tv are FST ? v.u / 16 : 0 on every triangle path (the only paths of a raw batch): the shader's own
            if (pendingRaw.empty())
                firstRawZ = v.z;
            pendingRaw.push_back(v);
            rawMaxX = std::max(rawMaxX, v.x);
            rawMaxY = std::max(rawMaxY, v.y);
            return;
        }
        if (pending.empty())
            firstRawZ = v.z;
        convertVertex(k, v, u, tv, pending.emplace_back());
    }
    static void convertVertex(const VertexConsts &k, const GSVertex &v, float u, float tv, HwVertex &h)
    {''')
rep('''        HwVertex &h = pending.emplace_back();
        h.x = v.x - k.offX + k.half;''', '''        h.x = v.x - k.offX + k.half;''')
rep('''    static bool family16(uint8_t psm) { return psm == GS_PSM_CT16 || psm == GS_PSM_CT16S; }
''', '''    // the converted vertices of a raw batch, as the CPU path would have made them
    void materializeRaw(const GSDrawState &s, const std::vector<GSVertex> &raw, std::vector<HwVertex> &out) const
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
    // a raw batch is drawn from CPU-converted vertices where draw() reads them: COLCLAMP = 0 (wrap groups, barrier runs),
    // isZInversion's state, the debug dumps / traces and the GL timer's area (GOW_GS_HW_RAWCPU=1: always)
    bool rawNeedsCpu(const GSDrawState &s) const
    {
        static const bool debugVerts = std::getenv("GOW_GS_HW_DUMPAT") || std::getenv("GOW_GS_HW_DUMP") || std::getenv("GOW_GS_HW_VOLTRACE") ||
                                       std::getenv("GOW_GS_HW_DEPTHTRACE") || std::getenv("GOW_GS_HW_STENCILVOL") || std::getenv("GOW_GS_HW_RAWCPU");
        if (debugVerts || gpuTimer.open || (s.colclamp & 1u) == 0u)
            return true;
        const GSContext &c = s.context;
        const uint64_t al = c.alpha;
        return c.frame.fbp == c.zbuf.zbp && c.frame.psm == GS_PSM_CT24 && !s.prim.tme && s.prim.abe && c.frame.fbmsk == 0u &&
               (al & 0xFFu) == 0xA4u && ((al >> 32) & 0xFFu) == 0x80u;
    }
    // one raw vertex's converted depth (convertVertex's)
    static float rawDepth(float zmax, const GSVertex &v)
    {
        double zq = std::max(v.z, 0.0);
        if (zmax < 4294967295.0f)
            zq = static_cast<double>(static_cast<uint64_t>(zq) & (zmax < 70000.0f ? 0xFFFFull : 0xFFFFFFull));
        return static_cast<float>(std::min(zq / zmax, 1.0));
    }

    static bool family16(uint8_t psm) { return psm == GS_PSM_CT16 || psm == GS_PSM_CT16S; }
''')
# submit: a new batch of a triangle state is raw
rep('''        if (!havePending)
        {
            pendingState = s;
            havePending = true;
        }''', '''        if (!havePending)
        {
            pendingState = s;
            havePending = true;
            pendingIsRaw = rawVerts && tri;
        }''')
rep('''                idx[v] = static_cast<uint32_t>(pending.size());
                addVertexOnly(s, p.vertices[v], u, t, zmax);''', '''                idx[v] = static_cast<uint32_t>(pendingCount());
                addVertexOnly(s, p.vertices[v], u, t, zmax);''')
rep('''            const uint32_t at = static_cast<uint32_t>(pending.size());
            addVertexC(vc, v[i], u, t);''', '''            const uint32_t at = static_cast<uint32_t>(pendingCount());
            addVertexC(vc, v[i], u, t);''')
# flushPending
rep('''        if (!havePending || pending.empty())
        {
            havePending = false;
            pending.clear();
            pendingIdx.clear();
            pendingHostSub = false;
            return;
        }
        havePending = false;
        if (!ensure())
        {
            pending.clear();
            pendingIdx.clear();
            pendingHostSub = false;
            return;
        }
        const auto drawStart = std::chrono::steady_clock::now();
        cpuTiming.vertices += pending.size();
        ++cpuTiming.draws;
        draw(pendingState, pending, pendingIdx);
        cpuTiming.drawNanos += nanosSince(drawStart);
        pending.clear();
        pendingIdx.clear();
        pendingHostSub = false;''', '''        const auto clearPending = [&]
        {
            pending.clear();
            pendingRaw.clear();
            pendingIdx.clear();
            pendingHostSub = false;
            pendingIsRaw = false;
            rawMaxX = rawMaxY = -INFINITY;
        };
        if (!havePending || pendingCount() == 0u)
        {
            havePending = false;
            clearPending();
            return;
        }
        havePending = false;
        if (!ensure())
        {
            clearPending();
            return;
        }
        const auto drawStart = std::chrono::steady_clock::now();
        cpuTiming.vertices += pendingCount();
        ++cpuTiming.draws;
        draw(pendingState, pending, pendingIdx, pendingIsRaw ? &pendingRaw : nullptr);
        cpuTiming.drawNanos += nanosSince(drawStart);
        clearPending();''')

# ---- draw() ----
rep('''    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx)
    {
        // indexed when vertices are shared; the COLCLAMP=0 paths (wrap groups, per-triangle barrier runs) and the
        // debug dumps look at triangles in order and get the expanded list
        bool indexed = indexedDraws && idx.size() != vertsIn.size();
        thread_local std::vector<HwVertex> expanded;
        if (indexed && (s.colclamp & 1u) == 0u)''', '''    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx,
              const std::vector<GSVertex> *raw = nullptr)
    {
        if (raw && rawNeedsCpu(s))
        {
            thread_local std::vector<HwVertex> converted;
            materializeRaw(s, *raw, converted);
            ++rawDiag.cpuBatches;
            rawDiag.cpuVerts += raw->size();
            draw(s, converted, idx, nullptr);
            return;
        }
        if (raw)
            ++rawDiag.batches, rawDiag.verts += raw->size();
        drawRawNow = raw != nullptr;
        struct RawReset
        {
            bool &flag;
            ~RawReset() { flag = false; }
        } rawReset{drawRawNow};
        // indexed when vertices are shared; the COLCLAMP=0 paths (wrap groups, per-triangle barrier runs) and the
        // debug dumps look at triangles in order and get the expanded list
        bool indexed = indexedDraws && idx.size() != (raw ? raw->size() : vertsIn.size());
        thread_local std::vector<HwVertex> expanded;
        if (raw)
        {
        }
        else if (indexed && (s.colclamp & 1u) == 0u)''')
rep('''        const std::vector<HwVertex> &verts = (idx.size() != vertsIn.size() && !indexed) ? expanded : vertsIn;''',
    '''        const std::vector<HwVertex> &verts = (!raw && idx.size() != vertsIn.size() && !indexed) ? expanded : vertsIn;''')
rep('''        const GLsizei batchCount = static_cast<GLsizei>(indexed ? idx.size() : verts.size());''',
    '''        const GLsizei batchCount = static_cast<GLsizei>(indexed ? idx.size() : raw ? raw->size() : verts.size());''')
rep('''            float mx[4] = {0.0f, 0.0f, 0.0f, 0.0f}, my[4] = {0.0f, 0.0f, 0.0f, 0.0f};
            const size_t nv = verts.size(), n4 = nv & ~size_t(3);''', '''            float mx[4] = {0.0f, 0.0f, 0.0f, 0.0f}, my[4] = {0.0f, 0.0f, 0.0f, 0.0f};
            if (raw)
            {
                // the conversion is monotonic: the converted maximum is the conversion of the raw one
                const VertexConsts k = vertexConsts(s, 1.0f);
                mx[0] = std::max(mx[0], rawMaxX - k.offX + k.half);
                my[0] = std::max(my[0], rawMaxY - k.offY + k.half);
            }
            const size_t nv = verts.size(), n4 = nv & ~size_t(3);''')
# uniforms of the raw vertex stage, recorded with the others
rep('''        u2f(locInvSize, 1.0f / rt.pxW, 1.0f / rt.pxH);''', '''        u2f(locInvSize, 1.0f / rt.pxW, 1.0f / rt.pxH);
        if (raw)
        {
            const VertexConsts k = vertexConsts(s, 1.0f);
            const uint8_t zpsm = c.zbuf.psm;
            u2f(locRawOff, k.offX, k.offY);
            u1f(locRawHalf, k.half);
            u4i(locRawZ, zpsm == 0x30 ? 32 : (zpsm == 0x32 || zpsm == 0x3A) ? 16 : 24, zInv ? 1 : 0, s.prim.fst ? 1 : 0, 0);
        }''')
rep('''        const AlphaPlan aplan = alphaPlanFor(s, verts, idx, indexed, zwrite, zAlias, ma, softBlend && !zAliasWrite, !wrapGroupsBuilt && !barrierRun,
                                               blend && df == kOne && equation == kFuncAdd);''', '''        const AlphaPlan aplan = raw ? alphaPlanFor(s, *raw, idx, indexed, zwrite, zAlias, ma, softBlend && !zAliasWrite, !wrapGroupsBuilt && !barrierRun,
                                                     blend && df == kOne && equation == kFuncAdd)
                                    : alphaPlanFor(s, verts, idx, indexed, zwrite, zAlias, ma, softBlend && !zAliasWrite, !wrapGroupsBuilt && !barrierRun,
                                                   blend && df == kOne && equation == kFuncAdd);''')
rep('''        g.BindVertexArray(vao);
        g.BindBuffer(kArrayBuffer, vbo);
        thread_local std::vector<HwVertex> grouped;''', '''        g.BindVertexArray(raw ? vaoRaw : vao);
        g.BindBuffer(kArrayBuffer, vbo);
        thread_local std::vector<HwVertex> grouped;
        thread_local std::vector<GSVertex> groupedRaw;''')
rep('''        else if (aplan.kind == AlphaPlan::Split && !indexed)
        {
            // the passing triangles first, then the failing ones, each set in its original order
            grouped.resize(alphaOrder.size() * 3u);''', '''        else if (aplan.kind == AlphaPlan::Split && !indexed && raw)
        {
            groupedRaw.resize(alphaOrder.size() * 3u);
            for (size_t i = 0; i < alphaOrder.size(); ++i)
                std::memcpy(&groupedRaw[i * 3u], &(*raw)[static_cast<size_t>(alphaOrder[i]) * 3u], 3u * sizeof(GSVertex));
        }
        else if (aplan.kind == AlphaPlan::Split && !indexed)
        {
            // the passing triangles first, then the failing ones, each set in its original order
            grouped.resize(alphaOrder.size() * 3u);''')
rep('''        const GLint first = streamVertices(drawStream, sverts.data(), sverts.size() * sizeof(HwVertex), sizeof(HwVertex));''', '''        const std::vector<GSVertex> *sraw = !raw ? nullptr : (aplan.kind == AlphaPlan::Split && !indexed) ? &groupedRaw : raw;
        const GLint first = sraw ? streamVertices(drawStream, sraw->data(), sraw->size() * sizeof(GSVertex), sizeof(GSVertex))
                                 : streamVertices(drawStream, sverts.data(), sverts.size() * sizeof(HwVertex), sizeof(HwVertex));''')
rep('''            float z0 = dverts.empty() ? 0.0f : dverts[0].z, z1 = z0;
            for (const HwVertex &v : dverts)
                z0 = std::min(z0, v.z), z1 = std::max(z1, v.z);''', '''            float z0 = dverts.empty() ? 0.0f : dverts[0].z, z1 = z0;
            for (const HwVertex &v : dverts)
                z0 = std::min(z0, v.z), z1 = std::max(z1, v.z);
            if (raw && !raw->empty())
            {
                const float zmax = zMaxFor(c.zbuf.psm);
                const auto zOf = [&](const GSVertex &v) { const float z = rawDepth(zmax, v); return zInv ? 1.0f - z : z; };
                z0 = z1 = zOf((*raw)[0]);
                for (const GSVertex &v : *raw)
                {
                    const float z = zOf(v);
                    z0 = std::min(z0, z), z1 = std::max(z1, z);
                }
            }''')
# alphaPlanFor templated on the vertex type (reads .a only)
rep('''    AlphaPlan alphaPlanFor(const GSDrawState &s, const std::vector<HwVertex> &verts, const std::vector<uint32_t> &idx, bool indexed,''',
    '''    template <class Vertex>
    AlphaPlan alphaPlanFor(const GSDrawState &s, const std::vector<Vertex> &verts, const std::vector<uint32_t> &idx, bool indexed,''')
rep('''                const HwVertex &a = verts[indexed ? idx[t * 3u] : t * 3u], &b = verts[indexed ? idx[t * 3u + 1u] : t * 3u + 1u],''',
    '''                const Vertex &a = verts[indexed ? idx[t * 3u] : t * 3u], &b = verts[indexed ? idx[t * 3u + 1u] : t * 3u + 1u],''')
# variant key + programs
rep('''               bit(zalias != 0 && recordedInt(locZAliasWrite) != 0) << 19 | bit(recordedInt(locDate) != 0) << 20 | bit(dualSource) << 21;
        return key;''', '''               bit(zalias != 0 && recordedInt(locZAliasWrite) != 0) << 19 | bit(recordedInt(locDate) != 0) << 20 | bit(dualSource) << 21 |
               bit(drawRawNow) << 22;
        return key;''')
rep('''    static constexpr uint32_t kUberVariant = 0xFFFFFFFFu;''', '''    static constexpr uint32_t kUberVariant = 0xFFFFFFFFu, kUberRawVariant = 0xFFFFFFFEu;''')
rep('''            prog = g.CreateProgram();
            g.AttachShader(prog, drawVs);
            g.AttachShader(prog, f);''', '''            prog = g.CreateProgram();
            g.AttachShader(prog, field(22, 1) ? drawVsRaw : drawVs); // gow2-gpu11: bit 22 = the raw-vertex stage
            g.AttachShader(prog, f);''')
rep('''            DrawVariant &uber = drawVariants[kUberVariant];
            drawVariants[key].alias = &uber; // map nodes keep their address
            return uber;''', '''            DrawVariant &uber = drawVariants[field(22, 1) ? kUberRawVariant : kUberVariant];
            drawVariants[key].alias = &uber; // map nodes keep their address
            return uber;''')
rep('''        uint32_t key = specializeDraws ? drawVariantKey(dualSource) : kUberVariant;''',
    '''        uint32_t key = specializeDraws ? drawVariantKey(dualSource) : drawRawNow ? kUberRawVariant : kUberVariant;''')
rep('''        if (diagFs && (key == 0x207425u || key == 0x203425u))''', '''        if (diagFs && !drawRawNow && (key == 0x207425u || key == 0x203425u))''')
# ensure(): raw stage, uber raw program, raw vertex array
rep('''        buildTables();
        {''', '''        // gow2-gpu11: the raw-vertex stage (kVsRawSource), its uber program and vertex array (GSVertex as stored)
        if (indexedDraws && [] { const char *v = std::getenv("GOW_GS_HW_RAWVTX"); return !v || *v != '0'; }())
        {
            static_assert(offsetof(GSVertex, z) == 8 && offsetof(GSVertex, r) == 16 && offsetof(GSVertex, q) == 20 &&
                              offsetof(GSVertex, s) == 24 && offsetof(GSVertex, t) == 28 && offsetof(GSVertex, u) == 32 &&
                              offsetof(GSVertex, v) == 34 && sizeof(double) == 8,
                          "kVsRawSource reads GSVertex at these offsets");
            drawVsRaw = compile(GSGL::kVertexShader, kVsRawSource);
            if (drawVsRaw)
            {
                programRaw = g.CreateProgram();
                g.AttachShader(programRaw, drawVsRaw);
                g.AttachShader(programRaw, f);
                g.LinkProgram(programRaw);
                GLint linked = 0;
                g.GetProgramiv(programRaw, kLinkStatus, &linked);
                if (linked)
                {
                    drawVariants[kUberRawVariant] = makeDrawVariant(programRaw);
                    g.GenVertexArrays(1, &vaoRaw);
                    g.BindVertexArray(vaoRaw);
                    g.BindBuffer(kArrayBuffer, vbo);
                    const GLsizei rs = sizeof(GSVertex);
                    g.VertexAttribPointer(0, 2, kFloat, kFalse, rs, reinterpret_cast<const void *>(offsetof(GSVertex, x)));
                    g.VertexAttribIPointer(1, 2, GSGL::kUnsignedInt, rs, reinterpret_cast<const void *>(offsetof(GSVertex, z)));
                    g.VertexAttribPointer(2, 4, kUnsignedByte, kFalse, rs, reinterpret_cast<const void *>(offsetof(GSVertex, r)));
                    g.VertexAttribPointer(3, 1, kFloat, kFalse, rs, reinterpret_cast<const void *>(offsetof(GSVertex, q)));
                    g.VertexAttribPointer(4, 2, kFloat, kFalse, rs, reinterpret_cast<const void *>(offsetof(GSVertex, s)));
                    g.VertexAttribIPointer(5, 1, GSGL::kUnsignedInt, rs, reinterpret_cast<const void *>(offsetof(GSVertex, u)));
                    for (GLuint i = 0; i < 6; ++i)
                        g.EnableVertexAttribArray(i);
                    g.BindBuffer(kElementArrayBuffer, ibo); // vertex-array state
                    g.BindVertexArray(vao);
                    rawVerts = g.VertexAttribIPointer != nullptr;
                }
            }
            std::fprintf(stderr, "[gs-hw] raw vertices (GPU conversion): %s\\n", rawVerts ? "on" : "unavailable");
        }
        buildTables();
        {''')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
