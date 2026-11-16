import sys
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


# the check variant of the raw stage: writes what it computed into storage buffer 3 instead of drawing
rep('''uniform ivec4 uRawZ;   // x: Z bits (16, 24, 32), y: 1 = depth inverted (1 - z), z: FST
''', '''uniform ivec4 uRawZ;   // x: Z bits (16, 24, 32), y: 1 = depth inverted (1 - z), z: FST
#ifdef GS_RAWCHECK
uniform int uRawCheck; // GOW_GS_HW_RAWCHECK: slot of the batch's first vertex minus the draw's first vertex
layout(std430, binding = 3) buffer GSRawCheck { uint rc[]; };
#endif
''')
rep('''    vUVClamp = vec4(-1e30, -1e30, 1e30, 1e30);
}
)";

    const char *kFsSource''', '''    vUVClamp = vec4(-1e30, -1e30, 1e30, 1e30);
#ifdef GS_RAWCHECK
    uint b = uint(uRawCheck + gl_VertexID) * 8u;
    rc[b] = floatBitsToUint(pos.x);
    rc[b + 1u] = floatBitsToUint(pos.y);
    rc[b + 2u] = floatBitsToUint(z);
    rc[b + 3u] = floatBitsToUint(vUV.x);
    rc[b + 4u] = floatBitsToUint(vUV.y);
    rc[b + 5u] = floatBitsToUint(vSTQ.x) ^ floatBitsToUint(vSTQ.y) * 3u ^ floatBitsToUint(vSTQ.z) * 5u;
    rc[b + 6u] = uint(aCol.r) | uint(aCol.g) << 8 | uint(aCol.b) << 16 | uint(aCol.a) << 24;
    rc[b + 7u] = uint(gl_VertexID);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0); // outside the clip volume: nothing drawn
#endif
}
)";

    const char *kFsSource''')
# members
rep('''    struct RawDiag { uint64_t batches = 0, verts = 0, cpuBatches = 0, cpuVerts = 0; } rawDiag;''',
    '''    struct RawDiag { uint64_t batches = 0, verts = 0, cpuBatches = 0, cpuVerts = 0; } rawDiag;
    // GOW_GS_HW_RAWCHECK=<n> (check runs): every n-th raw batch is also drawn as points with the check variant of the
    // raw stage (GS_RAWCHECK: the computed position, Z, UV, STQ and colour go to storage buffer 3); at each present the
    // results are read back and compared bit for bit with the CPU conversion of the same vertices ([gs-hw-rawcheck])
    int rawCheckEvery = 0;
    uint64_t rawCheckSeq = 0;
    GLuint programRawCheck = 0, rawCheckBuf = 0;
    GLint locCheckInvSize = -1, locCheckOff = -1, locCheckHalf = -1, locCheckZ = -1, locCheckBase = -1;
    static constexpr uint32_t kRawCheckVerts = 262144u;
    std::vector<uint32_t> rawCheckExpect; // 8 words per vertex, as the shader writes them
    struct RawCheckDiag { uint64_t batches = 0, verts = 0, bad = 0, badField[8] = {}, frames = 0, full = 0; } rawCheckDiag;''')
# compile the check program in ensure()
rep('''                    rawVerts = g.VertexAttribIPointer != nullptr;''', '''                    rawVerts = g.VertexAttribIPointer != nullptr;
                    if (const char *e = std::getenv("GOW_GS_HW_RAWCHECK"); e && std::atoi(e) > 0 && rawVerts && g.BindBufferBase && g.GetBufferSubData)
                    {
                        const char *afterVersion = std::strchr(kVsRawSource, '\\n') + 1;
                        const std::string checkSrc = std::string(kVsRawSource, afterVersion) + "#define GS_RAWCHECK 1\\n" + afterVersion;
                        if (const GLuint cv = compile(GSGL::kVertexShader, checkSrc.c_str()))
                        {
                            programRawCheck = g.CreateProgram();
                            g.AttachShader(programRawCheck, cv);
                            g.AttachShader(programRawCheck, f);
                            g.LinkProgram(programRawCheck);
                            GLint ok2 = 0;
                            g.GetProgramiv(programRawCheck, kLinkStatus, &ok2);
                            if (ok2)
                            {
                                rawCheckEvery = std::atoi(e);
                                locCheckInvSize = g.GetUniformLocation(programRawCheck, "uInvSize");
                                locCheckOff = g.GetUniformLocation(programRawCheck, "uRawOff");
                                locCheckHalf = g.GetUniformLocation(programRawCheck, "uRawHalf");
                                locCheckZ = g.GetUniformLocation(programRawCheck, "uRawZ");
                                locCheckBase = g.GetUniformLocation(programRawCheck, "uRawCheck");
                                g.GenBuffers(1, &rawCheckBuf);
                                g.BindBuffer(kShaderStorageBuffer, rawCheckBuf);
                                g.BufferData(kShaderStorageBuffer, kRawCheckVerts * 32u, nullptr, kStreamDraw);
                                g.BindBuffer(kShaderStorageBuffer, 0u);
                            }
                        }
                        std::fprintf(stderr, "[gs-hw] raw vertex check: %s (every %d raw batches)\\n", rawCheckEvery ? "on" : "FAILED", rawCheckEvery);
                    }''')
# the check draw, after the raw batch's upload
rep('''        // one draw of elements [from, from + count) of the batch (indexed or not)''', '''        if (sraw && rawCheckEvery > 0 && (rawCheckSeq++ % static_cast<uint64_t>(rawCheckEvery)) == 0u)
            rawCheckDraw(s, *sraw, first, zInv, rt);
        // one draw of elements [from, from + count) of the batch (indexed or not)''')
# the check functions: before draw()
rep('''    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx,
              const std::vector<GSVertex> *raw = nullptr)''', '''    void rawCheckDraw(const GSDrawState &s, const std::vector<GSVertex> &raw, GLint first, bool zInv, const RenderTarget &rt)
    {
        const size_t base = rawCheckExpect.size() / 8u;
        if (raw.empty() || base + raw.size() > kRawCheckVerts)
        {
            ++rawCheckDiag.full;
            return;
        }
        thread_local std::vector<HwVertex> conv;
        materializeRaw(s, raw, conv);
        const auto bits = [](float f) { uint32_t u; std::memcpy(&u, &f, 4); return u; };
        static const bool noFirst = std::getenv("GOW_GS_HW_RAWCHECK_NOFIRST") != nullptr; // gl_VertexID without the draw's first
        uint32_t vid = noFirst ? 0u : static_cast<uint32_t>(first);
        for (const HwVertex &h : conv)
        {
            const float z = zInv ? 1.0f - h.z : h.z;
            const uint32_t w[8] = {bits(h.x), bits(h.y), bits(z), bits(h.u), bits(h.v),
                                   bits(h.s) ^ bits(h.t) * 3u ^ bits(h.q) * 5u,
                                   uint32_t(h.r) | uint32_t(h.g) << 8 | uint32_t(h.b) << 16 | uint32_t(h.a) << 24, vid++};
            rawCheckExpect.insert(rawCheckExpect.end(), w, w + 8);
        }
        const Api &g = gl();
        const VertexConsts k = vertexConsts(s, 1.0f);
        const uint8_t zpsm = s.context.zbuf.psm;
        g.UseProgram(programRawCheck);
        g.Uniform2f(locCheckInvSize, 1.0f / rt.pxW, 1.0f / rt.pxH);
        g.Uniform2f(locCheckOff, k.offX, k.offY);
        g.Uniform1f(locCheckHalf, k.half);
        g.Uniform4i(locCheckZ, zpsm == 0x30 ? 32 : (zpsm == 0x32 || zpsm == 0x3A) ? 16 : 24, zInv ? 1 : 0, s.prim.fst ? 1 : 0, 0);
        g.Uniform1i(locCheckBase, static_cast<GLint>(base) - (noFirst ? 0 : first));
        g.BindBufferBase(kShaderStorageBuffer, 3u, rawCheckBuf);
        g.DrawArrays(0x0000 /* points */, first, static_cast<GLsizei>(raw.size()));
        g.BindBufferBase(kShaderStorageBuffer, 3u, 0u);
        ++rawCheckDiag.batches;
        rawCheckDiag.verts += raw.size();
    }
    // at a present: the frame's check results against the CPU's
    void rawCheckCollect()
    {
        if (rawCheckExpect.empty())
            return;
        const Api &g = gl();
        g.MemBarrier(kBufferUpdateBarrierBit);
        thread_local std::vector<uint32_t> got;
        got.assign(rawCheckExpect.size(), 0u);
        g.BindBuffer(kShaderStorageBuffer, rawCheckBuf);
        g.GetBufferSubData(kShaderStorageBuffer, 0, static_cast<GLsizeiptr>(got.size() * 4u), got.data());
        g.BindBuffer(kShaderStorageBuffer, 0u);
        static int logged = 0;
        for (size_t i = 0; i < got.size(); i += 8u)
        {
            bool bad = false;
            for (int f = 0; f < 8; ++f)
                if (got[i + f] != rawCheckExpect[i + f])
                    ++rawCheckDiag.badField[f], bad = true;
            if (bad && (++rawCheckDiag.bad, logged < 32))
            {
                ++logged;
                std::fprintf(stderr, "[gs-hw-rawcheck] diff p%d v%zu gpu %08x %08x %08x %08x %08x %08x %08x %08x cpu %08x %08x %08x %08x %08x %08x %08x %08x\\n",
                             presentCount, i / 8u, got[i], got[i + 1], got[i + 2], got[i + 3], got[i + 4], got[i + 5], got[i + 6], got[i + 7],
                             rawCheckExpect[i], rawCheckExpect[i + 1], rawCheckExpect[i + 2], rawCheckExpect[i + 3], rawCheckExpect[i + 4],
                             rawCheckExpect[i + 5], rawCheckExpect[i + 6], rawCheckExpect[i + 7]);
            }
        }
        rawCheckExpect.clear();
        ++rawCheckDiag.frames;
        static auto last = std::chrono::steady_clock::now();
        const auto now = std::chrono::steady_clock::now();
        if (now - last >= std::chrono::seconds(5))
        {
            const RawCheckDiag &c = rawCheckDiag;
            std::fprintf(stderr, "[gs-hw-rawcheck] frames=%llu batches=%llu verts=%llu bad=%llu fields=%llu/%llu/%llu/%llu/%llu/%llu/%llu/%llu full=%llu\\n",
                         (unsigned long long)c.frames, (unsigned long long)c.batches, (unsigned long long)c.verts, (unsigned long long)c.bad,
                         (unsigned long long)c.badField[0], (unsigned long long)c.badField[1], (unsigned long long)c.badField[2],
                         (unsigned long long)c.badField[3], (unsigned long long)c.badField[4], (unsigned long long)c.badField[5],
                         (unsigned long long)c.badField[6], (unsigned long long)c.badField[7], (unsigned long long)c.full);
            rawCheckDiag = RawCheckDiag{};
            last = now;
        }
    }

    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx,
              const std::vector<GSVertex> *raw = nullptr)''')
rep('''    d.updateBisect();
    d.reportGpu();''', '''    if (d.rawCheckEvery > 0)
        d.rawCheckCollect();
    d.updateBisect();
    d.reportGpu();''')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
