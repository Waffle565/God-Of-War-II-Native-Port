W = 'C:/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat34/ps2xRuntime/src/lib/'
EDITS = [
(W + 'gs/gs_stage.cpp',
'''    size_t maxQueuedBytes()
    {
        static const size_t v = [] {
            const char *e = std::getenv("GOW_GS_STAGE_MAX_KB");
            return e ? static_cast<size_t>(std::strtoull(e, nullptr, 10)) << 10 : kMaxQueuedBytes;
        }();
        return v;
    }
''',
'''    // gow2-nat34: plain globals read on first use (a guarded static is an acquire load per push on the worker)
    size_t g_maxQueued = 0; // 0: not read yet
    [[gnu::noinline]] size_t maxQueuedRead()
    {
        const char *e = std::getenv("GOW_GS_STAGE_MAX_KB");
        const size_t v = e ? static_cast<size_t>(std::strtoull(e, nullptr, 10)) << 10 : kMaxQueuedBytes;
        g_maxQueued = v ? v : 1u; // (0 KB: "at most one packet in flight", as before: inFlightBytes == 0 still fits)
        return v;
    }
    inline size_t maxQueuedBytes() { return __builtin_expect(g_maxQueued != 0, 1) ? g_maxQueued : maxQueuedRead(); }
'''),
(W + 'gs/gs_stage.cpp',
'''    Stage &stage()
    {
        static Stage s;
        return s;
    }
''',
'''    // gow2-nat34: the stage's address in an atomic read relaxed (a plain load) after the first call; the guarded static
    // (thread-safe construction, the first call) only behind it
    std::atomic<Stage *> g_stage{nullptr};
    [[gnu::noinline]] Stage *stageInit()
    {
        static Stage s;
        g_stage.store(&s, std::memory_order_release);
        return &s;
    }
    inline Stage &stage()
    {
        Stage *p = g_stage.load(std::memory_order_relaxed);
        return *(__builtin_expect(p != nullptr, 1) ? p : stageInit());
    }
'''),
(W + 'ps2_memory.cpp',
'''    static const bool enabled = [] {
        const char *e = std::getenv("GOW_GIF_DIRECT");
        return !(e && e[0] == '0');
    }();
    // the arbiter's''',
'''    static int8_t enabled = -1; // gow2-nat34: a plain byte read on first use (a guarded static: an LDAR per VU1 run)
    if (__builtin_expect(enabled < 0, 0))
    {
        const char *e = std::getenv("GOW_GIF_DIRECT");
        enabled = !(e && e[0] == '0') ? 1 : 0;
    }
    // the arbiter's'''),
]
