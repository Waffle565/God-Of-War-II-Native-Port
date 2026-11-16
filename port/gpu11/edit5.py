import sys
root = sys.argv[1]
p = root + '/gs_hw_backend.cpp'
s = open(p, encoding='utf-8', newline='').read()


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


# a span type for raw vertices (pendingRaw or the stream buffer itself)
rep('''    std::vector<GSVertex> pendingRaw;
    bool pendingIsRaw = false;''', '''    std::vector<GSVertex> pendingRaw;
    // the raw vertices draw() reads: pendingRaw, or (direct batch) the vertex stream's own memory
    struct RawSpan
    {
        const GSVertex *p = nullptr;
        size_t n = 0;
        size_t size() const { return n; }
        bool empty() const { return n == 0; }
        const GSVertex *data() const { return p; }
        const GSVertex &operator[](size_t i) const { return p[i]; }
        const GSVertex *begin() const { return p; }
        const GSVertex *end() const { return p + n; }
    };
    // GOW_GS_HW_RAWDIRECT (default on, deko3d): a raw batch whose state needs no CPU read of its vertices (rawDirectOk) is
    // written straight into the vertex stream (drawStream) as it arrives, one copy from the GS stage's chunk instead of
    // two (into pendingRaw, then the stream); draw() then streams nothing. directFirst: the batch's first vertex in the
    // stream, directCount its vertices; a stream that fills up is orphaned and the batch's vertices copied over.
    bool pendingDirect = false;
    GLint directFirst = 0;
    size_t directCount = 0;
    bool pendingIsRaw = false;''')
rep('''    size_t pendingCount() const { return pendingIsRaw ? pendingRaw.size() : pending.size(); }''',
    '''    size_t pendingCount() const { return pendingDirect ? directCount : pendingIsRaw ? pendingRaw.size() : pending.size(); }''')
rep('''            pendingIsRaw = false;
            pendingRawSparse = false;''', '''            pendingIsRaw = false;
            pendingDirect = false;
            directCount = 0;
            pendingRawSparse = false;''')
# addVertexC raw branch: direct
rep('''            if (pendingRaw.empty())
                firstRawZ = v.z;
            pendingRaw.push_back(v);
            rawMaxX = std::max(rawMaxX, v.x);''', '''            if (pendingDirect)
                std::memcpy(directReserve(1u), &v, sizeof(GSVertex));
            else
            {
                if (pendingRaw.empty())
                    firstRawZ = v.z;
                pendingRaw.push_back(v);
            }
            rawMaxX = std::max(rawMaxX, v.x);''')
rep('''        if (pendingIsRaw)
        {
            if (pendingRaw.capacity() < needV)''', '''        if (pendingDirect)
            ;
        else if (pendingIsRaw)
        {
            if (pendingRaw.capacity() < needV)''')
# materialize / compact on spans
rep('''    void materializeRaw(const GSDrawState &s, const std::vector<GSVertex> &raw, std::vector<HwVertex> &out) const''',
    '''    void materializeRaw(const GSDrawState &s, const RawSpan &raw, std::vector<HwVertex> &out) const''')
rep('''    void compactRaw(const std::vector<GSVertex> &raw, const std::vector<uint32_t> &idx, std::vector<GSVertex> &outRaw,''',
    '''    void compactRaw(const RawSpan &raw, const std::vector<uint32_t> &idx, std::vector<GSVertex> &outRaw,''')
rep('''    template <class Vertex>
    AlphaPlan alphaPlanFor(const GSDrawState &s, const std::vector<Vertex> &verts, const std::vector<uint32_t> &idx, bool indexed,''',
    '''    template <class Verts>
    AlphaPlan alphaPlanFor(const GSDrawState &s, const Verts &verts, const std::vector<uint32_t> &idx, bool indexed,''')
rep('''                const Vertex &a = verts[indexed ? idx[t * 3u] : t * 3u], &b = verts[indexed ? idx[t * 3u + 1u] : t * 3u + 1u],''',
    '''                const auto &a = verts[indexed ? idx[t * 3u] : t * 3u], &b = verts[indexed ? idx[t * 3u + 1u] : t * 3u + 1u],''')
rep('''    void rawCheckDraw(const GSDrawState &s, const std::vector<GSVertex> &raw, GLint first, bool zInv, const RenderTarget &rt)''',
    '''    void rawCheckDraw(const GSDrawState &s, const RawSpan &raw, GLint first, bool zInv, const RenderTarget &rt)''')
# flushPending passes a span
rep('''        draw(pendingState, pending, pendingIdx, pendingIsRaw ? &pendingRaw : nullptr);''', '''        RawSpan span;
        if (pendingDirect)
        {
            const Api &g = gl();
            g.BindBuffer(kArrayBuffer, vbo);
            span = {reinterpret_cast<const GSVertex *>(g.BufferCpu(kArrayBuffer)) + directFirst, directCount};
        }
        else if (pendingIsRaw)
            span = {pendingRaw.data(), pendingRaw.size()};
        draw(pendingState, pending, pendingIdx, pendingIsRaw ? &span : nullptr);''')
# draw signature and the recursion
rep('''    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx,
              const std::vector<GSVertex> *raw = nullptr)''', '''    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx,
              const RawSpan *raw = nullptr)''')
rep('''                compactRaw(*raw, idx, dense, denseIdx);
                materializeRaw(s, dense, converted);''', '''                compactRaw(*raw, idx, dense, denseIdx);
                materializeRaw(s, RawSpan{dense.data(), dense.size()}, converted);''')
# upload: a direct batch is in the stream already
rep('''        const std::vector<GSVertex> *sraw = !raw ? nullptr : (aplan.kind == AlphaPlan::Split && !indexed) ? &groupedRaw : raw;
        const GLint first = sraw ? streamVertices(drawStream, sraw->data(), sraw->size() * sizeof(GSVertex), sizeof(GSVertex))
                                 : streamVertices(drawStream, sverts.data(), sverts.size() * sizeof(HwVertex), sizeof(HwVertex));''',
    '''        const bool regroupedRaw = raw && aplan.kind == AlphaPlan::Split && !indexed;
        const RawSpan groupedSpan{groupedRaw.data(), groupedRaw.size()};
        const RawSpan *sraw = !raw ? nullptr : regroupedRaw ? &groupedSpan : raw;
        const bool direct = raw && pendingDirect && !regroupedRaw;
        const GLint first = direct ? directFirst
                            : sraw ? streamVertices(drawStream, sraw->data(), sraw->size() * sizeof(GSVertex), sizeof(GSVertex))
                                   : streamVertices(drawStream, sverts.data(), sverts.size() * sizeof(HwVertex), sizeof(HwVertex));''')
# draw(): the CPU-path decision for a direct batch reads the stream memory (rare: the state was checked at batch start)
# directReserve + rawDirectOk: before materializeRaw
rep('''    // the converted vertices of a raw batch, as the CPU path would have made them''', '''    // room for n more vertices of the direct batch, contiguous after the ones it has; returns where they go
    GSVertex *directReserve(size_t n)
    {
        const Api &g = gl();
        g.BindBuffer(kArrayBuffer, vbo);
        constexpr GLsizeiptr stride = sizeof(GSVertex);
        StreamBuffer &sb = drawStream;
        if (directCount == 0u)
            directFirst = static_cast<GLint>((sb.used + stride - 1) / stride);
        const GLsizeiptr end = (static_cast<GLsizeiptr>(directFirst) + static_cast<GLsizeiptr>(directCount + n)) * stride;
        if (end > sb.size)
        {
            // a new stream (the old one is freed once the GPU is done with it); the batch's vertices move along
            const uint8_t *old = g.BufferCpu(kArrayBuffer);
            const GLsizeiptr keep = static_cast<GLsizeiptr>(directCount) * stride, need = keep + static_cast<GLsizeiptr>(n) * stride;
            thread_local std::vector<uint8_t> moved;
            if (keep > 0 && old)
                moved.assign(old + static_cast<GLsizeiptr>(directFirst) * stride, old + static_cast<GLsizeiptr>(directFirst) * stride + keep);
            sb.size = std::max<GLsizeiptr>(kStreamBytes, need);
            g.BufferData(kArrayBuffer, sb.size, nullptr, kStreamDraw);
            ++stats.orphans;
            directFirst = 0;
            if (keep > 0)
                std::memcpy(g.BufferCpu(kArrayBuffer), moved.data(), static_cast<size_t>(keep));
        }
        uint8_t *cpu = g.BufferCpu(kArrayBuffer);
        GSVertex *at = reinterpret_cast<GSVertex *>(cpu) + directFirst + directCount;
        directCount += n;
        sb.used = (static_cast<GLsizeiptr>(directFirst) + static_cast<GLsizeiptr>(directCount)) * stride;
        stats.uploadBytes += n * sizeof(GSVertex);
        return at;
    }
    // a raw batch of this state may go straight into the stream: draw() reads none of its vertices on the CPU (no
    // CPU path, no vertex-alpha test plan, no fail split's depth range, no check draws)
    bool rawDirectOk(const GSDrawState &s) const
    {
        static const bool on = [] { const char *v = std::getenv("GOW_GS_HW_RAWDIRECT"); return !v || *v != '0'; }();
        if (!on || !directStream || rawCheckEvery > 0 || rawNeedsCpu(s))
            return false;
        const GSContext &c = s.context;
        if ((c.test & 1u) == 0u)
            return true;
        const bool vertexAlpha = !s.prim.tme || c.tex0.tcc == 0u;
        return !vertexAlpha && !failSplitEnabled();
    }

    // the converted vertices of a raw batch, as the CPU path would have made them''')
rep('''    bool rawVerts = false, drawRawNow = false;''', '''    bool rawVerts = false, drawRawNow = false, directStream = false;''')
rep('''                    rawVerts = g.VertexAttribIPointer != nullptr;''', '''                    rawVerts = g.VertexAttribIPointer != nullptr;
                    directStream = g.BufferCpu != nullptr;''')
# a new raw batch: direct when the state allows
rep('''            pendingIsRaw = rawVerts && tri;
        }''', '''            pendingIsRaw = rawVerts && tri;
            pendingDirect = pendingIsRaw && rawDirectOk(s);
        }''')
# bulk: straight into the stream
rep('''        const uint32_t base = static_cast<uint32_t>(pendingRaw.size()) - j0; // index of vertex j = base + j
        pendingRaw.insert(pendingRaw.end(), v + j0, v + count);''', '''        const uint32_t base = static_cast<uint32_t>(pendingCount()) - j0; // index of vertex j = base + j
        if (pendingDirect)
            std::memcpy(directReserve(count - j0), v + j0, static_cast<size_t>(count - j0) * sizeof(GSVertex));
        else
            pendingRaw.insert(pendingRaw.end(), v + j0, v + count);''')
open(p, 'w', encoding='utf-8', newline='').write(s)

# the GL API: the CPU address of a bound buffer's storage (deko3d only)
h = root + '/gs_gl.h'
t = open(h, encoding='utf-8', newline='').read()
old = '''        void (*BindBufferBase)(GLenum, GLuint, GLuint) = nullptr;'''
assert t.count(old) == 1
t = t.replace(old, old + '''
        // gow2-gpu11: the CPU address of the storage of the buffer bound to the target (deko3d: CPU-visible memory; GL:
        // none); valid until the next BufferData on that buffer
        uint8_t *(*BufferCpu)(GLenum) = nullptr;''')
open(h, 'w', encoding='utf-8', newline='').write(t)

d = root + '/gs_dk.cpp'
t = open(d, encoding='utf-8', newline='').read()
old = '''    void dkGetBufferSubData(GLenum target, GLintptr offset, GLsizeiptr size, void *data)'''
assert t.count(old) == 1
t = t.replace(old, '''    uint8_t *dkBufferCpu(GLenum target)
    {
        Buffer *b = bound(target);
        return b && b->mem ? b->cpu : nullptr;
    }
''' + old)
old = '''        a.BufferSubData = dkBufferSubData;'''
assert t.count(old) == 1
t = t.replace(old, old + '''
        a.BufferCpu = dkBufferCpu;''')
open(d, 'w', encoding='utf-8', newline='').write(t)
print('ok')
