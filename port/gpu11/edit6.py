import sys
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


# gow2-gpu11: the per-draw CPU timing (steady_clock reads, ~10 per batch: ~0.5 ms/f in fights) only with GOW_PERF_DIAG
rep('''    void cpuMark(int part)
    {
        const auto now = std::chrono::steady_clock::now();''', '''    // gow2-gpu11: the per-batch timing reads the clock ~10 times per batch (~0.5 ms/f of the GS thread in fights): only
    // when it is reported (GOW_PERF_DIAG)
    const bool cpuTimed = ps2_perf::countFrames();
    std::chrono::steady_clock::time_point timedNow() const
    {
        return cpuTimed ? std::chrono::steady_clock::now() : std::chrono::steady_clock::time_point{};
    }
    void cpuMark(int part)
    {
        if (!cpuTimed)
            return;
        const auto now = std::chrono::steady_clock::now();''')
rep('''        static const bool timed = ps2_perf::countFrames();
        const auto now = std::chrono::steady_clock::now();
        if (!timed || now - cpuTiming.last < std::chrono::seconds(5))
            return;''', '''        if (!cpuTimed)
            return;
        const auto now = std::chrono::steady_clock::now();
        if (now - cpuTiming.last < std::chrono::seconds(5))
            return;''')
rep('''        const auto streamStart = std::chrono::steady_clock::now();
        struct StreamTimer
        {
            CpuTiming &t;
            std::chrono::steady_clock::time_point start;
            ~StreamTimer() { t.streamNanos += nanosSince(start); }
        } streamTimer{cpuTiming, streamStart};''', '''        const auto streamStart = timedNow();
        struct StreamTimer
        {
            CpuTiming &t;
            std::chrono::steady_clock::time_point start;
            bool on;
            ~StreamTimer()
            {
                if (on)
                    t.streamNanos += nanosSince(start);
            }
        } streamTimer{cpuTiming, streamStart, cpuTimed};''')
rep('''        const auto drawStart = std::chrono::steady_clock::now();
        cpuTiming.vertices += pendingCount();''', '''        const auto drawStart = timedNow();
        cpuTiming.vertices += pendingCount();''')
rep('''        cpuTiming.drawNanos += nanosSince(drawStart);
        clearPending();''', '''        if (cpuTimed)
            cpuTiming.drawNanos += nanosSince(drawStart);
        clearPending();''')
rep('''        cpuTiming.mark = std::chrono::steady_clock::now();
        struct PostMark''', '''        cpuTiming.mark = timedNow();
        struct PostMark''')
rep('''        static const auto t0 = std::chrono::steady_clock::now();
        const double nowSec = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();''',
    '''        static const auto t0 = std::chrono::steady_clock::now();
        const double nowSec = dumpAtSec >= 0.0 ? std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count() : 0.0;''')
rep('''        cpuTiming.mark = std::chrono::steady_clock::now(); // the upload itself is stream_ms''',
    '''        cpuTiming.mark = timedNow(); // the upload itself is stream_ms''')
rep('''        const auto clutStart = std::chrono::steady_clock::now();
        const std::array<uint16_t, 512> before = d.store.Clut();''', '''        const auto clutStart = d.timedNow();
        const std::array<uint16_t, 512> before = d.store.Clut();''')
rep('''            d.cpuTiming.clutNanos += Impl::nanosSince(clutStart);
            d.flushPending(); // with the old palette''', '''            if (d.cpuTimed)
                d.cpuTiming.clutNanos += Impl::nanosSince(clutStart);
            d.flushPending(); // with the old palette''')
rep('''        d.cpuTiming.clutNanos += Impl::nanosSince(clutStart);
        ++d.cpuTiming.cluts;
        return;
    }''', '''        if (d.cpuTimed)
            d.cpuTiming.clutNanos += Impl::nanosSince(clutStart);
        ++d.cpuTiming.cluts;
        return;
    }''')
rep('''    const auto clutStart = std::chrono::steady_clock::now();
    struct ClutTimer
    {
        Impl &d;
        std::chrono::steady_clock::time_point start;
        ~ClutTimer() { d.cpuTiming.clutNanos += Impl::nanosSince(start); ++d.cpuTiming.cluts; }
    } clutTimer{d, clutStart};''', '''    const auto clutStart = d.timedNow();
    struct ClutTimer
    {
        Impl &d;
        std::chrono::steady_clock::time_point start;
        ~ClutTimer()
        {
            if (d.cpuTimed)
                d.cpuTiming.clutNanos += Impl::nanosSince(start);
            ++d.cpuTiming.cluts;
        }
    } clutTimer{d, clutStart};''')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
