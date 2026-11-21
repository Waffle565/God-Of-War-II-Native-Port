p = 'port/overrides/gow2_overrides.cpp'
s = open(p).read()


def rep(old, new):
    global s
    assert s.count(old) == 1, old[:70]
    s = s.replace(old, new)


rep('''    unsigned g_padReads = 0;
''', '''    unsigned g_padReads = 0;
    // steady-clock times of the GOW_DEBUG_SAVE requests (anchors of the "r<k>+<s>:button" pad script items)
    std::array<std::chrono::steady_clock::time_point, 8> g_saveRequestAt{};
    unsigned g_saveRequests = 0;
''')
rep('''    // GOW_PAD_CAPTURAS="t1,t2,...": the presented frame''', '''    //   "r<k>+<s>:button": s seconds after the k-th GOW_DEBUG_SAVE request (k from 1), so menu inputs do not depend
    //   on how long the level took to load.
    // GOW_PAD_CAPTURAS="t1,t2,...": the presented frame''')
rep('''save menu requested (mode %u)\\n", seconds, mode);
''', '''save menu requested (mode %u)\\n", seconds, mode);
                if (g_saveRequests < g_saveRequestAt.size())
                    g_saveRequestAt[g_saveRequests++] = std::chrono::steady_clock::now();
''')
rep('''        struct Press { double at; uint8_t byte; uint8_t mask; double hold; bool axis; };''',
    '''        struct Press { double at; uint8_t byte; uint8_t mask; double hold; bool axis; unsigned anchor; };''')
rep('''                const double at = std::strtod(item.c_str(), nullptr);
                for (const auto &[button, bit] : buttons)
                    if (name == button)
                        presses.push_back({at, bit.first, bit.second, hold, false});
                for (const auto &[stick, axis] : sticks)
                    if (name == stick)
                        presses.push_back({at, axis.first, axis.second, hold, true});''', '''                unsigned anchor = 0;
                double at = 0.0;
                if (item[0] == 'r')
                {
                    char *plus = nullptr;
                    anchor = static_cast<unsigned>(std::strtoul(item.c_str() + 1, &plus, 10));
                    at = (plus && *plus == '+') ? std::strtod(plus + 1, nullptr) : 0.0;
                }
                else
                    at = std::strtod(item.c_str(), nullptr);
                for (const auto &[button, bit] : buttons)
                    if (name == button)
                        presses.push_back({at, bit.first, bit.second, hold, false, anchor});
                for (const auto &[stick, axis] : sticks)
                    if (name == stick)
                        presses.push_back({at, axis.first, axis.second, hold, true, anchor});''')
rep('''        for (const Press &press : script)
            if (seconds >= press.at && seconds < press.at + press.hold)''', '''        for (const Press &press : script)
        {
            double at = press.at;
            if (press.anchor)
            {
                if (press.anchor > g_saveRequests)
                    continue;
                at += std::chrono::duration<double>(g_saveRequestAt[press.anchor - 1u] - testStart).count();
            }
            if (seconds >= at && seconds < at + press.hold)''')
rep('''                    state[press.byte] &= static_cast<uint8_t>(~press.mask);
            }
        static const std::vector<double> captures''', '''                    state[press.byte] &= static_cast<uint8_t>(~press.mask);
            }
        }
        static const std::vector<double> captures''')
open(p, 'w').write(s)
print('ok')
