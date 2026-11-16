import re
import sys
root = sys.argv[1]
p = root + '/gs_hw_backend.cpp'
s = open(p, encoding='utf-8', newline='').read()


def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (n, old[:100])
    s = s.replace(old, new)


# 1. split kVsRawSource: head (inputs, uniforms) + kRawConvGlsl (zInt, zUnit) + main; no check variant in the VS
a = s.index('    const char *kVsRawSource = R"(#version 430 core')
b = s.index('uint zInt(uvec2 d)', a)
c = s.index('void main()', b)
d = s.index(')";', c) + 3
head = s[a:b]
conv = s[b:c]
main = s[c:d]
head = head.replace('''#ifdef GS_RAWCHECK
uniform int uRawCheck; // GOW_GS_HW_RAWCHECK: slot of the batch's first vertex minus the draw's first vertex
layout(std430, binding = 3) buffer GSRawCheck { uint rc[]; };
#endif
''', '')
head = head.replace('const char *kVsRawSource = R"(', 'const char *kVsRawHead = R"(') + ')";\n'
conv = ('    // the raw stage\'s conversion functions, shared with the check compute shader (kRawCheckCsHead)\n'
        '    const char *kRawConvGlsl = R"(' + conv + ')";\n')
m0 = main.index('#ifdef GS_RAWCHECK')
m1 = main.index('#endif', m0) + len('#endif\n')
main = main[:m0] + main[m1:]
main = '    const char *kVsRawMain = R"(' + main + '\n'
check = '''    // GOW_GS_HW_RAWCHECK: the same conversion as a compute shader over the batch's raw vertices (GSVertex words, 10 per
    // vertex), results 8 words per vertex (position, Z after the inversion, UV, an STQ hash, colour, the vertex number)
    const char *kRawCheckCsHead = R"(#version 430 core
layout(local_size_x = 64) in;
layout(std430, binding = 0) readonly buffer GSRawIn { uint rin[]; };
layout(std430, binding = 1) buffer GSRawOut { uint rout[]; };
uniform vec2 uRawOff;
uniform float uRawHalf;
uniform ivec4 uRawZ; // as kVsRawHead; w: the number of vertices
)";
    const char *kRawCheckCsMain = R"(void main()
{
    uint i = gl_GlobalInvocationID.x;
    if (i >= uint(uRawZ.w))
        return;
    uint w = i * 10u;
    vec2 xy = uintBitsToFloat(uvec2(rin[w], rin[w + 1u]));
    precise vec2 pos = (xy - uRawOff) + vec2(uRawHalf);
    precise float z = zUnit(zInt(uvec2(rin[w + 2u], rin[w + 3u])), uint(uRawZ.x));
    if (uRawZ.y != 0)
        z = 1.0 - z;
    uint uvw = rin[w + 8u];
    vec2 uv = uRawZ.z != 0 ? vec2(float(uvw & 0xFFFFu), float(uvw >> 16)) * 0.0625 : vec2(0.0);
    uint o = i * 8u;
    rout[o] = floatBitsToUint(pos.x);
    rout[o + 1u] = floatBitsToUint(pos.y);
    rout[o + 2u] = floatBitsToUint(z);
    rout[o + 3u] = floatBitsToUint(uv.x);
    rout[o + 4u] = floatBitsToUint(uv.y);
    rout[o + 5u] = rin[w + 6u] ^ rin[w + 7u] * 3u ^ rin[w + 5u] * 5u;
    rout[o + 6u] = rin[w + 4u];
    rout[o + 7u] = i;
}
)";
'''
s = s[:a] + head + conv + main + check + s[d:]

# 2. the programs: the raw stage from its three parts; the check is a compute program
rep('''            drawVsRaw = compile(GSGL::kVertexShader, kVsRawSource);''', '''            drawVsRaw = compile(GSGL::kVertexShader, {kVsRawHead, kRawConvGlsl, kVsRawMain});''')
i0 = s.index('                    if (const char *e = std::getenv("GOW_GS_HW_RAWCHECK"); e && std::atoi(e) > 0 && rawVerts && g.BindBufferBase && g.GetBufferSubData)')
i1 = s.index('std::fprintf(stderr, "[gs-hw] raw vertex check: %s (every %d raw batches)\\n", rawCheckEvery ? "on" : "FAILED", rawCheckEvery);', i0)
i1 = s.index('}', i1) + 1
s = s[:i0] + '''                    if (const char *e = std::getenv("GOW_GS_HW_RAWCHECK"); e && std::atoi(e) > 0 && rawVerts && g.DispatchCompute &&
                                                                         g.BindBufferBase && g.GetBufferSubData && g.MemBarrier)
                    {
                        if (const GLuint cs = compile(kComputeShader, {kRawCheckCsHead, kRawConvGlsl, kRawCheckCsMain}))
                        {
                            programRawCheck = g.CreateProgram();
                            g.AttachShader(programRawCheck, cs);
                            g.LinkProgram(programRawCheck);
                            GLint ok2 = 0;
                            g.GetProgramiv(programRawCheck, kLinkStatus, &ok2);
                            if (ok2)
                            {
                                rawCheckEvery = std::atoi(e);
                                locCheckOff = g.GetUniformLocation(programRawCheck, "uRawOff");
                                locCheckHalf = g.GetUniformLocation(programRawCheck, "uRawHalf");
                                locCheckZ = g.GetUniformLocation(programRawCheck, "uRawZ");
                                g.GenBuffers(1, &rawCheckIn);
                                g.GenBuffers(1, &rawCheckBuf);
                            }
                        }
                        std::fprintf(stderr, "[gs-hw] raw vertex check: %s (every %d raw batches)\\n", rawCheckEvery ? "on" : "FAILED", rawCheckEvery);
                    }''' + s[i1:]
rep('''    GLuint programRawCheck = 0, rawCheckBuf = 0;
    GLint locCheckInvSize = -1, locCheckOff = -1, locCheckHalf = -1, locCheckZ = -1, locCheckBase = -1;''',
    '''    GLuint programRawCheck = 0, rawCheckIn = 0, rawCheckBuf = 0;
    GLint locCheckOff = -1, locCheckHalf = -1, locCheckZ = -1;''')

# 3. the check itself: one dispatch per checked batch, read back at once (a check run is slow by design)
i0 = s.index('    void rawCheckDraw(const GSDrawState &s, const RawSpan &raw, GLint first, bool zInv, const RenderTarget &rt)')
i1 = s.index('    void draw(const GSDrawState &s, const std::vector<HwVertex> &vertsIn, const std::vector<uint32_t> &idx,', i0)
s = s[:i0] + '''    void rawCheckDraw(const GSDrawState &s, const RawSpan &raw, bool zInv)
    {
        if (raw.empty() || raw.size() > kRawCheckVerts)
        {
            ++rawCheckDiag.full;
            return;
        }
        const Api &g = gl();
        const size_t n = raw.size();
        g.BindBuffer(kShaderStorageBuffer, rawCheckIn);
        g.BufferData(kShaderStorageBuffer, static_cast<GLsizeiptr>(n * sizeof(GSVertex)), raw.data(), kStreamDraw);
        g.BindBuffer(kShaderStorageBuffer, rawCheckBuf);
        g.BufferData(kShaderStorageBuffer, static_cast<GLsizeiptr>(n * 32u), nullptr, kStreamDraw);
        g.BindBuffer(kShaderStorageBuffer, 0u);
        const VertexConsts k = vertexConsts(s, 1.0f);
        const uint8_t zpsm = s.context.zbuf.psm;
        g.UseProgram(programRawCheck);
        g.Uniform2f(locCheckOff, k.offX, k.offY);
        g.Uniform1f(locCheckHalf, k.half);
        g.Uniform4i(locCheckZ, zpsm == 0x30 ? 32 : (zpsm == 0x32 || zpsm == 0x3A) ? 16 : 24, zInv ? 1 : 0, s.prim.fst ? 1 : 0,
                    static_cast<GLint>(n));
        g.BindBufferBase(kShaderStorageBuffer, 0u, rawCheckIn);
        g.BindBufferBase(kShaderStorageBuffer, 1u, rawCheckBuf);
        g.DispatchCompute(static_cast<GLuint>((n + 63u) / 64u), 1u, 1u);
        g.MemBarrier(kBufferUpdateBarrierBit);
        g.BindBufferBase(kShaderStorageBuffer, 0u, 0u);
        g.BindBufferBase(kShaderStorageBuffer, 1u, 0u);
        thread_local std::vector<uint32_t> got;
        got.assign(n * 8u, 0u);
        g.BindBuffer(kShaderStorageBuffer, rawCheckBuf);
        g.GetBufferSubData(kShaderStorageBuffer, 0, static_cast<GLsizeiptr>(got.size() * 4u), got.data());
        g.BindBuffer(kShaderStorageBuffer, 0u);
        thread_local std::vector<HwVertex> conv;
        materializeRaw(s, raw, conv);
        const auto bits = [](float f) { uint32_t u; std::memcpy(&u, &f, 4); return u; };
        static int logged = 0;
        for (size_t i = 0; i < n; ++i)
        {
            const HwVertex &h = conv[i];
            const GSVertex &v = raw[i];
            const float z = zInv ? 1.0f - h.z : h.z;
            const uint32_t w[8] = {bits(h.x), bits(h.y), bits(z), bits(h.u), bits(h.v), bits(v.s) ^ bits(v.t) * 3u ^ bits(v.q) * 5u,
                                   uint32_t(v.r) | uint32_t(v.g) << 8 | uint32_t(v.b) << 16 | uint32_t(v.a) << 24, static_cast<uint32_t>(i)};
            bool bad = false;
            for (int f = 0; f < 8; ++f)
                if (got[i * 8u + f] != w[f])
                    ++rawCheckDiag.badField[f], bad = true;
            if (bad && (++rawCheckDiag.bad, logged < 32))
            {
                ++logged;
                std::fprintf(stderr, "[gs-hw-rawcheck] diff p%d v%zu zpsm=%x gpu %08x %08x %08x %08x %08x %08x %08x %08x cpu %08x %08x %08x %08x %08x %08x %08x %08x\\n",
                             presentCount, i, zpsm, got[i * 8u], got[i * 8u + 1], got[i * 8u + 2], got[i * 8u + 3], got[i * 8u + 4],
                             got[i * 8u + 5], got[i * 8u + 6], got[i * 8u + 7], w[0], w[1], w[2], w[3], w[4], w[5], w[6], w[7]);
            }
        }
        ++rawCheckDiag.batches;
        rawCheckDiag.verts += n;
    }
    // at a present: the check counters every 5 s
    void rawCheckCollect()
    {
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

''' + s[i1:]
rep('''            rawCheckDraw(s, *sraw, first, zInv, rt);''', '''            rawCheckDraw(s, *sraw, zInv);''')
rep('''    std::vector<uint32_t> rawCheckExpect; // 8 words per vertex, as the shader writes them
''', '')
s = s.replace('''    // GOW_GS_HW_RAWCHECK=<n> (check runs): every n-th raw batch is also drawn as points with the check variant of the
    // raw stage (GS_RAWCHECK: the computed position, Z, UV, STQ and colour go to storage buffer 3); at each present the
    // results are read back and compared bit for bit with the CPU conversion of the same vertices ([gs-hw-rawcheck])''',
              '''    // GOW_GS_HW_RAWCHECK=<n> (check runs): every n-th raw batch also goes through the check compute shader (the raw
    // stage's conversion functions, kRawConvGlsl); its results are read back at once and compared bit for bit with the
    // CPU conversion of the same vertices ([gs-hw-rawcheck], diff lines)''')
open(p, 'w', encoding='utf-8', newline='').write(s)
print('ok')
