// perf-gswb2: tests the GS chain bench replay's write-back order (ext gow2-gswb ps2xRuntime/src/lib/gow_gsw_pages.h).
// It simulates guest RAM, a queue of jobs, and a worker that runs them in order, then checks two things:
// - every job reads exactly the bytes it was captured with (the game's view);
// - no write waits for its own job (the console hang of g03 / g04).
// Build: g++ -std=c++17 -O1 -I <ext>/ps2xRuntime/src/lib tools/gswb/pages_test.cpp -o pages_test  (exit 0 = pass)
#include "gow_gsw_pages.h"
#include <cstdio>
#include <cstring>
#include <deque>
#include <vector>

namespace
{
    struct Seg { uint32_t off, n; uint8_t fill; }; // a captured in-place segment: n bytes of `fill` at off
    struct Job { std::vector<Seg> segs; };

    int g_fail = 0;
    void check(bool ok, const char *what)
    {
        std::printf("%s %s\n", ok ? "ok  " : "FAIL", what);
        g_fail += !ok;
    }

    // replays `jobs` as runPass does. The worker runs queued jobs only when the replay waits (the worst case: it is
    // otherwise idle), so a job's segments are verified against RAM at the moment it runs.
    bool replay(const std::vector<Job> &jobs, bool &selfWait, bool &orderOk)
    {
        std::vector<uint8_t> ram(64u * 1024u, 0u);
        gsw_pages::Table t;
        t.reset(ram.size() / gsw_pages::kPage);
        std::deque<uint32_t> queue; // pass sequence numbers of queued, not yet run jobs
        uint32_t done = 0;
        selfWait = false, orderOk = true;
        auto runOne = [&] {
            const uint32_t s = queue.front();
            queue.pop_front();
            for (const Seg &g : jobs[s - 1u].segs) // the job reads its segments now
                for (uint32_t i = 0; i < g.n; ++i)
                    orderOk &= ram[g.off + i] == g.fill;
            done = s;
        };
        for (uint32_t s = 1; s <= jobs.size(); ++s)
        {
            for (const Seg &g : jobs[s - 1u].segs)
            {
                bool own = false;
                const uint32_t need = t.need(g.off, g.n, s, &own);
                if (need >= s)
                    selfWait = true; // would wait for a job that is not queued yet: the hang
                while (done < need && !queue.empty())
                    runOne();
                if (done < need)
                    return false;
                std::memset(ram.data() + g.off, g.fill, g.n);
                t.mark(g.off, g.n, s);
            }
            queue.push_back(s);
        }
        while (!queue.empty())
            runOne();
        return true;
    }

    void testCase(const char *name, const std::vector<Job> &jobs)
    {
        bool selfWait = false, orderOk = false;
        const bool finished = replay(jobs, selfWait, orderOk);
        char buf[160];
        std::snprintf(buf, sizeof buf, "%s: finished", name);
        check(finished, buf);
        std::snprintf(buf, sizeof buf, "%s: no write waits for its own job", name);
        check(!selfWait, buf);
        std::snprintf(buf, sizeof buf, "%s: every job reads its captured bytes (game order)", name);
        check(orderOk, buf);
    }
}

int main()
{
    // 1. two segments of one job on the same 4 KB page (the console case), the next job rewrites that page
    testCase("same job, same page", {{{{0x1000, 64, 0xA1}, {0x1800, 64, 0xA2}}}, {{{0x1000, 64, 0xB1}}}});
    // 2. the same, the two segments overlapping and equal (a capture copies RAM once per job: equal bytes)
    testCase("same job, overlapping", {{{{0x2000, 128, 0xC1}, {0x2040, 64, 0xC1}}}, {{{0x2040, 32, 0xD1}}}});
    // 3. a page shared by three jobs, the middle one twice: each rewrite waits for the previous reader only
    testCase("three readers", {{{{0x3000, 16, 0x11}}}, {{{0x3100, 16, 0x21}, {0x3200, 16, 0x22}}}, {{{0x3000, 16, 0x31}, {0x3100, 16, 0x32}}}});
    // 4. a segment across two pages, the second page named earlier by the same job
    testCase("page straddle", {{{{0x4F00, 16, 0x41}, {0x4FF0, 32, 0x42}}}, {{{0x5000, 16, 0x51}}}});
    // 5. the pre-fix rule (wait for the page's last reader, whoever it is) must be detected as a self wait
    {
        gsw_pages::Table t;
        t.reset(4);
        t.mark(0x0000, 16, 1);
        bool own = false;
        check(t.need(0x0100, 16, 1, &own) == 0u && own, "own page: needs no job, flagged own");
        t.mark(0x0100, 16, 1);
        check(t.need(0x0200, 16, 2) == 1u, "next job: needs job 1");
        t.mark(0x0200, 16, 2);
        check(t.need(0x0300, 16, 2) == 1u, "next job, own page again: still needs job 1, not 2");
    }
    std::printf("%s (%d failed)\n", g_fail ? "PAGES TEST FAILED" : "PAGES TEST OK", g_fail);
    return g_fail ? 1 : 0;
}
