R = []
R.append(('''            uint32_t nC = 0;
            std::vector<uint32_t> corV;
            uint32_t *cor = nullptr;
        };''','''            uint32_t nC = 0;
            std::vector<uint32_t> corV;
            uint32_t *cor = nullptr;
            // gow2-partgpu step C: the run's key mode (gs_mesh_kinds.h kPartKeyRow: bit 0 the colour track on the GPU, bit 1
            // the sprite's angle / strip1's rim colour) and the element's words; rgbaPend: r.rgba is the last record's model
            // colour, not computed yet (resolveRgba)
            uint32_t keyMode = 0, kw[3] = {};
            bool rgbaPend = false;
        };'''))
R.append(('''            c.nV = c.nI = c.elems = c.nC = 0;
            c.prim = ~0u;
            c.r = Regs{};''','''            c.nV = c.nI = c.elems = c.nC = 0;
            c.prim = ~0u;
            c.r = Regs{};
            c.keyMode = 0, c.rgbaPend = false;'''))
R.append(('''        // the command so far into the packets (pool, index list, ring command, the 2-qword packet)
        inline void flush(std::vector<uint8_t> &packets)
        {
            Col &c = g_col;
            if (!c.on || c.nV == 0u)
                return;''','''        // gow2-partgpu step C: the register state's RGBA = the model's colour of the last record (when it was left to the GPU)
        inline void resolveRgba()
        {
            Col &c = g_col;
            if (!c.rgbaPend)
                return;
            c.rgbaPend = false;
            uint32_t o[kVtxWords];
            kinds::partKeyRecord(c.consts, c.vtx + static_cast<size_t>(c.nV - 1u) * kVtxWords, o);
            c.r.rgba = o[6];
        }
        inline const uint32_t *gpuConsts() { return g_col.consts; }
        inline void gpuKey(uint32_t mode, const uint32_t *w)
        {
            Col &c = g_col;
            c.keyMode = mode;
            if (w)
                c.kw[0] = w[0], c.kw[1] = w[1], c.kw[2] = w[2];
        }
        // step C: the element's words into the record's free slots (kinds::partKeySlot), the RGBA left pending
        inline void keyWords(uint32_t *o)
        {
            Col &c = g_col;
            const bool two = c.form == kinds::kPartStrip1 || (c.form == kinds::kPartSprite && !(c.keyMode & 2u));
            if (two)
                o[6] = c.kw[0], o[7] = c.kw[1];
            else
                o[4] = c.kw[0], o[6] = c.kw[1], o[7] = c.kw[2];
        }
        // GOW_GPU_MESH_PARTC=1: step C (default off)
        inline bool partC()
        {
            static const bool v = [] { const char *e = std::getenv("GOW_GPU_MESH_PARTC"); return e && e[0] == '1'; }();
            return v;
        }
        // the command so far into the packets (pool, index list, ring command, the 2-qword packet)
        inline void flush(std::vector<uint8_t> &packets)
        {
            Col &c = g_col;
            if (!c.on || c.nV == 0u)
                return;
            resolveRgba();'''))
R.append(('''            Col &c = g_col;
            if (!c.on)
                return false;
            ++g_st.elems;
            Regs r = c.r;''','''            Col &c = g_col;
            if (!c.on)
                return false;
            resolveRgba();
            ++g_st.elems;
            Regs r = c.r;'''))
R.append(('''                o[5] = kFam << 16 | kinds::kPartSprite << 8 | k << 3 | uvb | (k == 0u ? 1u : 0u) | (k < 2u ? 2u : 0u);
                o[6] = rgba, o[7] = 0u;
            }''','''                o[5] = kFam << 16 | kinds::kPartSprite << 8 | k << 3 | uvb | (k == 0u ? 1u : 0u) | (k < 2u ? 2u : 0u);
                o[6] = rgba, o[7] = 0u;
                if (c.keyMode)
                    keyWords(o);
            }'''))
R.append(('''            // the state the packet leaves: RGBAQ (Q latched), the last UV = corner d's
            c.r.rgba = rgba, c.r.cq = c.r.q, c.r.cqK = c.r.stK, c.r.rgbaK = true;''','''            // the state the packet leaves: RGBAQ (Q latched), the last UV = corner d's
            c.r.rgba = rgba, c.r.cq = c.r.q, c.r.cqK = c.r.stK, c.r.rgbaK = true, c.rgbaPend = c.keyMode != 0u;'''))
R.append(('''                o[5] = kFam << 16 | kinds::kPartQuad << 8 | k << 3 | uvb | (k == 0u ? 1u : 0u) | (k < 2u ? 2u : 0u);
                o[6] = rgba, o[7] = 0u;
            }
            const uint32_t b = c.nV;
            const uint32_t t[6] = {b, b + 1u, b + 2u, b + 1u, b + 2u, b + 3u};
            std::memcpy(c.idx + c.nI, t, sizeof t);
            c.nV += 4u, c.nI += 6u;
            c.r.rgba = rgba, c.r.cq = c.r.q, c.r.cqK = c.r.stK, c.r.rgbaK = true;''','''                o[5] = kFam << 16 | kinds::kPartQuad << 8 | k << 3 | uvb | (k == 0u ? 1u : 0u) | (k < 2u ? 2u : 0u);
                o[6] = rgba, o[7] = 0u;
                if (c.keyMode)
                    keyWords(o);
            }
            const uint32_t b = c.nV;
            const uint32_t t[6] = {b, b + 1u, b + 2u, b + 1u, b + 2u, b + 3u};
            std::memcpy(c.idx + c.nI, t, sizeof t);
            c.nV += 4u, c.nI += 6u;
            c.r.rgba = rgba, c.r.cq = c.r.q, c.r.cqK = c.r.stK, c.r.rgbaK = true, c.rgbaPend = c.keyMode != 0u;'''))
R.append(('''                o[6] = k == 0u ? rgbaC : rgbaR, o[7] = 0u;
                if (k >= 2u)''','''                o[6] = k == 0u ? rgbaC : rgbaR, o[7] = 0u;
                if (c.keyMode)
                    keyWords(o);
                if (k >= 2u)'''))
R.append(('''            c.nV += n;
            c.r.rgba = rgbaR, c.r.cq = c.r.q, c.r.cqK = c.r.stK, c.r.rgbaK = true;''','''            c.nV += n;
            c.r.rgba = rgbaR, c.r.cq = c.r.q, c.r.cqK = c.r.stK, c.r.rgbaK = true, c.rgbaPend = c.keyMode != 0u;'''))
R.append(('''            Col &c = g_col;
            static VU1PKT_TLS std::vector<uint32_t> sv, si;''','''            Col &c = g_col;
            resolveRgba();
            static VU1PKT_TLS std::vector<uint32_t> sv, si;'''))
