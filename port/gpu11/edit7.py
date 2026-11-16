import sys
root = sys.argv[1]


def patch(path, pairs):
    s = open(path, encoding='utf-8', newline='').read()
    for old, new in pairs:
        n = s.count(old)
        assert n == 1, (path, n, old[:90])
        s = s.replace(old, new)
    open(path, 'w', encoding='utf-8', newline='').write(s)


patch(root + '/gs_dk.cpp', [
    ('''        DkGpuAddr gpu = 0;
        uint32_t size = 0;
    };

    struct Shader''', '''        DkGpuAddr gpu = 0;
        uint32_t size = 0;
        // gow2-gpu11: CPU-cached storage (the vertex / index streams): every CPU write is flushed to memory before the
        // GPU reads it (BufferSubData, BufferFlush); writes into uncached memory ran at ~2 GB/s on the GS thread
        bool cached = false;
    };

    struct Shader'''),
    ('''        bool pool = false; // a buffer's storage: kept for reuse (bufferPool) instead of destroyed''',
     '''        bool pool = false; // a buffer's storage: kept for reuse (bufferPool) instead of destroyed'''),
    ('''        uint32_t slot = 0; // GOW-Port: an image descriptor slot, back to State::freeSlots (0 = none)
    };''', '''        uint32_t slot = 0; // GOW-Port: an image descriptor slot, back to State::freeSlots (0 = none)
        bool cached = false; // gow2-gpu11: a pooled buffer storage that is CPU-cached (bufferPoolCached)
    };'''),
    ('''        std::vector<DkMemBlock> bufferPool;''', '''        std::vector<DkMemBlock> bufferPool, bufferPoolCached;'''),
    ('''            else if (g.pool && s->bufferPool.size() < 4u)
                s->bufferPool.push_back(g.mem);''', '''            else if (g.pool && (g.cached ? s->bufferPoolCached : s->bufferPool).size() < 4u)
                (g.cached ? s->bufferPoolCached : s->bufferPool).push_back(g.mem);'''),
    ('''    void storage(Buffer &b, GLsizeiptr size, const void *data)
    {
        if (b.mem)
            s->garbage.push_back({s->nextSerial, b.mem, b.size >= (1u << 20)});''', '''    void storage(Buffer &b, GLsizeiptr size, const void *data, bool cached = false)
    {
        if (b.mem)
        {
            s->garbage.push_back({s->nextSerial, b.mem, b.size >= (1u << 20)});
            s->garbage.back().cached = b.cached;
        }
        std::vector<DkMemBlock> &pool = cached ? s->bufferPoolCached : s->bufferPool;
        b.cached = cached;'''),
    ('''            for (size_t i = 0; i < s->bufferPool.size(); ++i)
                if (dkMemBlockGetSize(s->bufferPool[i]) == align(b.size, DK_MEMBLOCK_ALIGNMENT))
                {
                    b.mem = s->bufferPool[i];
                    s->bufferPool.erase(s->bufferPool.begin() + static_cast<std::ptrdiff_t>(i));''', '''            for (size_t i = 0; i < pool.size(); ++i)
                if (dkMemBlockGetSize(pool[i]) == align(b.size, DK_MEMBLOCK_ALIGNMENT))
                {
                    b.mem = pool[i];
                    pool.erase(pool.begin() + static_cast<std::ptrdiff_t>(i));'''),
    ('''            b.mem = makeMem(b.size, DkMemBlockFlags_CpuUncached | DkMemBlockFlags_GpuCached), ++s->poolCreates;''',
     '''            b.mem = makeMem(b.size, (cached ? DkMemBlockFlags_CpuCached : DkMemBlockFlags_CpuUncached) | DkMemBlockFlags_GpuCached), ++s->poolCreates;'''),
    ('''        if (data)
            std::memcpy(b.cpu, data, static_cast<size_t>(size));
    }
    void dkBufferData(GLenum target, GLsizeiptr size, const void *data, GLenum)
    {
        if (Buffer *b = bound(target))
            storage(*b, size, data);
    }''', '''        if (data)
        {
            std::memcpy(b.cpu, data, static_cast<size_t>(size));
            if (cached)
                dkMemBlockFlushCpuCache(b.mem, 0, static_cast<uint32_t>(size));
        }
    }
    void dkBufferData(GLenum target, GLsizeiptr size, const void *data, GLenum usage)
    {
        // gow2-gpu11: the backend's big stream buffers (GL_STREAM_DRAW vertex / index data) in CPU-cached memory
        // (GOW_DK_CACHED_STREAM=0: uncached as before)
        static const bool cachedStreams = [] { const char *v = std::getenv("GOW_DK_CACHED_STREAM"); return !v || *v != '0'; }();
        const bool cached = cachedStreams && usage == 0x88E0 /* STREAM_DRAW */ && size >= (GLsizeiptr(1) << 20) &&
                            (target == kArrayBuffer || target == kElementArray);
        if (Buffer *b = bound(target))
            storage(*b, size, data, cached);
    }'''),
    ('''        if (Buffer *b = bound(target); b && b->mem && offset + size <= static_cast<GLintptr>(b->size))
            std::memcpy(b->cpu + offset, data, static_cast<size_t>(size));''', '''        if (Buffer *b = bound(target); b && b->mem && offset + size <= static_cast<GLintptr>(b->size))
        {
            std::memcpy(b->cpu + offset, data, static_cast<size_t>(size));
            if (b->cached)
                dkMemBlockFlushCpuCache(b->mem, static_cast<uint32_t>(offset), static_cast<uint32_t>(size));
        }'''),
    ('''    uint8_t *dkBufferCpu(GLenum target)
    {
        Buffer *b = bound(target);
        return b && b->mem ? b->cpu : nullptr;
    }''', '''    uint8_t *dkBufferCpu(GLenum target)
    {
        Buffer *b = bound(target);
        return b && b->mem ? b->cpu : nullptr;
    }
    void dkBufferFlush(GLenum target, GLintptr offset, GLsizeiptr size)
    {
        if (Buffer *b = bound(target); b && b->mem && b->cached && size > 0 && offset + size <= static_cast<GLintptr>(b->size))
            dkMemBlockFlushCpuCache(b->mem, static_cast<uint32_t>(offset), static_cast<uint32_t>(size));
    }'''),
    ('''        a.BufferCpu = dkBufferCpu;''', '''        a.BufferCpu = dkBufferCpu;
        a.BufferFlush = dkBufferFlush;'''),
])
patch(root + '/gs_gl.h', [(
    '''        uint8_t *(*BufferCpu)(GLenum) = nullptr;''', '''        uint8_t *(*BufferCpu)(GLenum) = nullptr;
        // gow2-gpu11: CPU writes through BufferCpu reach the GPU after this (a CPU-cached storage's cache lines written back)
        void (*BufferFlush)(GLenum, GLintptr, GLsizeiptr) = nullptr;''')])
patch(root + '/gs_hw_backend.cpp', [(
    '''        RawSpan span;
        if (pendingDirect)
        {
            const Api &g = gl();
            g.BindBuffer(kArrayBuffer, vbo);
            span = {reinterpret_cast<const GSVertex *>(g.BufferCpu(kArrayBuffer)) + directFirst, directCount};
        }''', '''        RawSpan span;
        if (pendingDirect)
        {
            const Api &g = gl();
            g.BindBuffer(kArrayBuffer, vbo);
            span = {reinterpret_cast<const GSVertex *>(g.BufferCpu(kArrayBuffer)) + directFirst, directCount};
            if (g.BufferFlush) // the batch's vertices out of the CPU cache before the GPU reads them
                g.BufferFlush(kArrayBuffer, static_cast<GLintptr>(directFirst) * static_cast<GLintptr>(sizeof(GSVertex)),
                              static_cast<GLsizeiptr>(directCount * sizeof(GSVertex)));
        }''')])
print('ok')
