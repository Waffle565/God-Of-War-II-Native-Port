#!/usr/bin/env python3
# gow2-iopn36: GOW_SND_CTRL_TIME=1 - the front lane's control steps timed ([snd-ctrl] time line every 5 s)
import os
p = r'C:\Users\lovas\Claude\God Of War II\ext\PS2Recomp-iop\ps2xIOP\src\emulator\core\sound_engine.cpp'
b = open(p, 'rb').read().decode()
old = """        static const bool bulk = [] { const char *e = std::getenv("GOW_SND_CTRL_BULK"); return !(e && e[0] == '0'); }();
        static const bool check = std::getenv("GOW_SND_CTRL_CHECK") != nullptr;
"""
new = """        static const bool bulk = [] { const char *e = std::getenv("GOW_SND_CTRL_BULK"); return !(e && e[0] == '0'); }();
        static const bool check = std::getenv("GOW_SND_CTRL_CHECK") != nullptr;
        // GOW_SND_CTRL_TIME=1 (diagnostic, also on the console): the time in these control steps per 5 s of wall time
        static const bool timeOn = std::getenv("GOW_SND_CTRL_TIME") != nullptr;
        struct Timer
        {
            bool on;
            uint64_t samples;
            std::chrono::steady_clock::time_point t0{};
            Timer(bool o, uint64_t s) : on(o), samples(s)
            {
                if (on)
                    t0 = std::chrono::steady_clock::now();
            }
            ~Timer()
            {
                if (!on)
                    return;
                static double seconds = 0.0;
                static uint64_t calls = 0, laneSamples = 0;
                static auto mark = std::chrono::steady_clock::now();
                const auto now = std::chrono::steady_clock::now();
                seconds += std::chrono::duration<double>(now - t0).count();
                ++calls;
                laneSamples += samples;
                if (now - mark >= std::chrono::seconds(5))
                {
                    std::fprintf(stderr, "[snd-ctrl] time %.1f ms in %llu control steps (%llu samples) per %.1f s\\n", seconds * 1e3,
                                 (unsigned long long)calls, (unsigned long long)laneSamples,
                                 std::chrono::duration<double>(now - mark).count());
                    seconds = 0.0;
                    calls = laneSamples = 0;
                    mark = now;
                }
            }
        } timer(timeOn, samples);
"""
assert b.count(old) == 1
b = b.replace(old, new)
open(p, 'wb').write(b.encode())
print('patched')
