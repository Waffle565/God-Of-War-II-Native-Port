    // gow2-fullcheck (test only, docs/fullcheck.md): the game's own level warp and movie start, called from the pad read
    // (main loop, once per frame) in gameplay (state word 0x2D8EC0 == 0xB, a hero with health > 0).
    // GOW_WARP=<level>[;<level>...] (WAD names without .WAD, e.g. PEGA10): the level-script builtins LoadForWarp(level) /
    // Warp() (script VM builtin dispatcher 0x1D99D0, ids 4 / 5, jump table 0x2EC4A0, as GoW1's 0x1AFAD0) load the level
    // next to the current one and move Kratos to its warp point ("Jumping to warp point", 0x1DD180). Warp state:
    // 0x2D8484 slot or -1, 0x2D8488 level loaded, 0x2D848C warp requested, 0x2D84D8 warp due (Warp() = 0x1DD038 only
    // when loaded, so it is repeated). Both builtins need a hero (*0x2D8734) with health (+0x178) > 0.
    // GOW_WARP_DELAY=<s> (default 0.5) gameplay seconds before the first warp, GOW_WARP_STAY=<s> (default 60) per level.
    // GOW_MOVIE=<name>[:<flag>] (a PSS name without .PSS): GOW_MOVIE_DELAY (default 2) s after gameplay starts, the
    // script builtins' movie queue 0x1DD438(name, flag) (name -> 0x36AAB6, played by the checkpoint loader 0x1DD6E0
    // through 0x190B40). Logs `[gow2-warp]` / `[gow2-movie]`; `[gow2-hero]` prints the hero record 0x3357E0 (+0 the
    // 4x4 world matrix = the save's block A) before a warp and at every arrival, for port/cmp2/cardlevel.py --matrix.
    // (source: port/fullcheck/tools/warp_hook.cpp, inserted into port/overrides/gow2_overrides.cpp)
    void gow2RunGuest(uint8_t *rdram, R5900Context &call, PS2Runtime *runtime, uint32_t entry)
    {
        SET_GPR_U32(&call, 31, 0u);
        call.pc = entry;
        for (int steps = 0; call.pc != 0u && steps < 100000 && !runtime->isStopRequested(); ++steps)
            runtime->lookupFunction(call.pc)(rdram, &call, runtime);
    }

    void gow2WarpBuiltin(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime, uint32_t id, const std::string &zone)
    {
        const uint32_t vm = (GPR_U32(ctx, 29) - 0x800u) & ~0xFu, result = vm + 0x150u, name = vm + 0x160u;
        std::memset(rdram + vm, 0, 0x200);
        std::memcpy(rdram + name, zone.c_str(), std::min<size_t>(zone.size(), 31));
        std::memcpy(rdram + vm, &name, 4);
        const uint32_t depth = zone.empty() ? 0u : 1u;
        std::memcpy(rdram + vm + 0x140u, &depth, 4);
        R5900Context call = *ctx;
        SET_GPR_U32(&call, 4, 0u);
        SET_GPR_U32(&call, 5, id);
        SET_GPR_U32(&call, 6, result);
        SET_GPR_U32(&call, 7, vm);
        SET_GPR_U32(&call, 29, vm - 0x40u);
        gow2RunGuest(rdram, call, runtime, 0x001D99D0u);
    }

    void gow2HeroLog(uint8_t *rdram, const char *what)
    {
        float m[16];
        std::memcpy(m, rdram + 0x3357E0u, sizeof(m));
        std::fprintf(stderr, "[gow2-hero] %s matrix", what);
        for (float v : m)
            std::fprintf(stderr, " %.4f", v);
        std::fprintf(stderr, "\n");
    }

    void gow2WarpPoll(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime)
    {
        static const std::vector<std::string> zones = [] {
            std::vector<std::string> list;
            if (const char *text = std::getenv("GOW_WARP"))
            {
                std::string item;
                std::istringstream stream(text);
                while (std::getline(stream, item, ';'))
                    if (!item.empty())
                        list.push_back(item);
            }
            return list;
        }();
        static const char *movie = std::getenv("GOW_MOVIE");
        if (zones.empty() && !movie)
            return;
        auto rd = [rdram](uint32_t a) { uint32_t v; std::memcpy(&v, rdram + a, 4); return v; };
        static const auto start = std::chrono::steady_clock::now();
        const double now = std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
        const uint32_t hero = rd(0x2D8734u) & 0x01FFFFFFu;
        const uint32_t heroObj = hero ? rd(hero) & 0x01FFFFFFu : 0u;
        float health = 0.0f;
        if (heroObj)
            std::memcpy(&health, rdram + heroObj + 0x178u, 4);
        const bool gameplay = rd(0x2D8EC0u) == 0xBu && heroObj != 0u && health > 0.0f;
        if (movie)
        {
            static const double movieDelay = std::getenv("GOW_MOVIE_DELAY") ? std::atof(std::getenv("GOW_MOVIE_DELAY")) : 2.0;
            static double movieAt = -1.0;
            static bool movieDone = false;
            if (!movieDone && gameplay && movieAt < 0.0)
                movieAt = now + movieDelay;
            if (!movieDone && gameplay && movieAt >= 0.0 && now >= movieAt)
            {
                movieDone = true;
                const std::string text(movie);
                const size_t colon = text.find(':');
                const std::string name = text.substr(0, colon);
                const uint32_t flag = colon == std::string::npos ? 0u : static_cast<uint32_t>(std::strtoul(text.c_str() + colon + 1, nullptr, 0));
                const uint32_t buf = (GPR_U32(ctx, 29) - 0x900u) & ~0xFu;
                std::memset(rdram + buf, 0, 0x40);
                std::memcpy(rdram + buf, name.c_str(), std::min<size_t>(name.size(), 0x30));
                R5900Context call = *ctx;
                SET_GPR_U32(&call, 4, buf);
                SET_GPR_U32(&call, 5, flag);
                SET_GPR_U32(&call, 29, buf - 0x100u);
                gow2RunGuest(rdram, call, runtime, 0x001DD438u);
                std::fprintf(stderr, "[gow2-movie] queued %s flag %u at %.1f s pending %u\n", name.c_str(), flag, now, rd(0x2D84F8u));
            }
        }
        if (zones.empty())
            return;
        static const double delay = std::getenv("GOW_WARP_DELAY") ? std::atof(std::getenv("GOW_WARP_DELAY")) : 0.5;
        static const double stay = std::getenv("GOW_WARP_STAY") ? std::atof(std::getenv("GOW_WARP_STAY")) : 60.0;
        static size_t next = 0;
        static double due = -1.0, requested = -1.0;
        static bool waiting = false;
        if (due < 0.0)
        {
            if (gameplay)
                due = now + delay;
            return;
        }
        if (waiting)
        {
            const bool done = rd(0x2D848Cu) == 0u && static_cast<int32_t>(rd(0x2D8484u)) < 0;
            if (!done && rd(0x2D8488u) != 0u && rd(0x2D84D8u) == 0u && gameplay)
                gow2WarpBuiltin(rdram, ctx, runtime, 5u, {});
            if (done && gameplay)
            {
                std::fprintf(stderr, "[gow2-warp] arrived %s at %.1f s (%.1f s)\n", zones[next - 1].c_str(), now, now - requested);
                gow2HeroLog(rdram, zones[next - 1].c_str());
                waiting = false;
                due = now + stay;
            }
            else if (now - requested > 90.0)
            {
                std::fprintf(stderr, "[gow2-warp] timeout %s at %.1f s (slot=%d loaded=%u request=%u due=%u)\n",
                             zones[next - 1].c_str(), now, static_cast<int32_t>(rd(0x2D8484u)), rd(0x2D8488u),
                             rd(0x2D848Cu), rd(0x2D84D8u));
                waiting = false;
                due = now;
            }
            return;
        }
        if (now < due || !gameplay)
            return;
        if (next >= zones.size())
        {
            std::fprintf(stderr, "[gow2-warp] done at %.1f s\n", now);
            due = 1e30;
            return;
        }
        const std::string &zone = zones[next++];
        std::fprintf(stderr, "[gow2-warp] request %s at %.1f s\n", zone.c_str(), now);
        gow2HeroLog(rdram, "before");
        requested = now;
        waiting = true;
        gow2WarpBuiltin(rdram, ctx, runtime, 4u, zone); // LoadForWarp(zone)
        gow2WarpBuiltin(rdram, ctx, runtime, 5u, {});   // Warp()
    }

