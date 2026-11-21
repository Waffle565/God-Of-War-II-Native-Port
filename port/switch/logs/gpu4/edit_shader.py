import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()


def rep(old, new):
    global s
    assert s.count(old) == 1, (old[:70], s.count(old))
    s = s.replace(old, new)


rep("""    //   (n24 nx + n25 ny + n26 nz) * weight (ITOF4 of 2 * the low 16 bits of XYZ's w, 16-bit wrap), then as lit.
""", """    //   (n24 nx + n25 ny + n26 nz) * weight (ITOF4 of 2 * the low 16 bits of XYZ's w, 16-bit wrap), then as lit.
    // gow2-gpu4 (docs/gpu-vu1.md "Step 4"): a vertex with aRef <= -2 is a GPU-position 39f38df4 vertex (family 4): its
    // attributes hold the raw input lanes (addVertexC: aPos = raw X / Y bits, aSTQ = raw S / T bits + raw Z bits, aUV.x
    // = weight word | nz << 16, aUV.y = nx | ny << 16, aCol = raw RGBA, aUVClamp.xy = half - XYOFFSET, aZ = 0.125 * the
    // Z format class, 1 - that under the inverted depth), -2 - aRef = the marker index (gs_vu1ref.h). The stage computes
    // what skinLoopT stores (gs_vu1pos_model.h, line by line: position = A + B * weight with A / B the two matrices, Q =
    // 1 / w toward zero, XYZ = FTOI4(f2 * Q), STQ = (S, T, f9.z) * Q, the lit colour) and then the backend's conversion
    // (X / Y: the low 16 bits / 16 + aUVClamp; Z: masked / zmax as addVertexC, exactly). Block: n11 n16 n17 n18 n24 n25
    // n26 n27 n28 n29 a31 n12 n13 n14 a15 n20 n21 n22 a23 f9.
""")
rep("""vec4 maddZ(vec4 acc, vec4 a, vec4 b) { return addZ(acc, mulZ(a, b)); }
void main()
{
    gl_Position = vec4(aPos * uInvSize * 2.0 - 1.0, aZ * 2.0 - 1.0, 1.0);
    vec4 col = aCol;
    if (aRef >= 0.0)""", """vec4 maddZ(vec4 acc, vec4 a, vec4 b) { return addZ(acc, mulZ(a, b)); }
float pow2(int e) { return uintBitsToFloat(uint(127 + e) << 23u); }
float itofZ(int i, float scale) // ITOF: rounded toward zero to 24 significant bits, scaled by a power of two
{
    uint a = uint(abs(i));
    if (a >= 0x1000000u)
        a &= ~((1u << uint(findMSB(a) - 23)) - 1u);
    float f = float(a) * scale;
    return i < 0 ? -f : f;
}
float rcpZ(float w) // 1 / w rounded toward zero (fma residuals around the round-to-nearest reciprocal)
{
    float a = abs(w);
    precise float r = 1.0 / a;
    for (int k = 0; k < 4; ++k)
    {
        precise float e = fma(-r, a, 1.0);
        if (e >= 0.0)
            break;
        r = uintBitsToFloat(floatBitsToUint(r) - 1u);
    }
    for (int k = 0; k < 4; ++k)
    {
        float n = uintBitsToFloat(floatBitsToUint(r) + 1u);
        precise float e = fma(-n, a, 1.0);
        if (e < 0.0)
            break;
        r = n;
    }
    return w < 0.0 ? -r : r;
}
int ftoi4(float f)
{
    precise float x = f * 16.0;
    if (isnan(x))
        return 0;
    if (x >= 2147483648.0)
        return 0x7FFFFFFF;
    if (x <= -2147483648.0)
        return int(0x80000000u);
    return int(x);
}
float zToUnit(uint z, int cls) // addVertexC's Z (masked, / zmax in double, to float), exactly (gs_vu1pos_model.h)
{
    if (cls == 1)
        return min(float(z) * 2.3283064365386963e-10, 1.0);
    if (cls == 2)
    {
        uint zq = z & 0xFFFFFFu;
        return zq == 0u ? 0.0 : uintBitsToFloat(floatBitsToUint(float(zq) * 5.9604644775390625e-08) + 1u);
    }
    uint zq = z & 0xFFFFu;
    if (zq == 0u)
        return 0.0;
    int n = findMSB(zq) + 1;
    uint lo = (zq << 16u) | zq;
    int sh = n + 7;
    uint bits25 = (zq << uint(32 - sh)) | (lo >> uint(sh));
    uint mant = (bits25 + 1u) >> 1u;
    return min(float(mant) * pow2(n - 40), 1.0);
}
vec4 C(int c, int k) { return uintBitsToFloat(gsRef[c + 1 + k]); }
void main()
{
    vec2 pos = aPos;
    float zd = aZ;
    vec4 col = aCol;
    vec3 stq = aSTQ;
    vec2 uv = aUV;
    vec4 uvClamp = aUVClamp;
    if (aRef < -1.5) // gow2-gpu4: GPU-position 39f38df4 vertex
    {
        uint code = uint(-aRef - 2.0);
        bool chk = (code & 0x80000u) != 0u;
        int r = int(code & 0x7FFFFu);
        int c = chk ? int(gsRef[r * 2].w & 0x7FFFFu) * 2 : r * 2;
        int xr = floatBitsToInt(aPos.x), yr = floatBitsToInt(aPos.y), zr = floatBitsToInt(aSTQ.z);
        uint aux = floatBitsToUint(aUV.x), nxy = floatBitsToUint(aUV.y);
        float x = itofZ(xr, 0.0625), y = itofZ(yr, 0.0625), z = itofZ(zr, 0.0625);
        int w2 = int(aux << 16u) >> 16;
        w2 = ((w2 * 2) << 16) >> 16;
        vec4 wgt = vec4(itofZ(w2, 0.0625));
        vec4 b = maddZ(maddZ(maddZ(C(c, 14), C(c, 11), vec4(x)), C(c, 12), vec4(y)), C(c, 13), vec4(z));
        vec4 a = maddZ(maddZ(maddZ(C(c, 18), C(c, 15), vec4(x)), C(c, 16), vec4(y)), C(c, 17), vec4(z));
        vec4 f2 = maddZ(a, b, wgt);
        vec4 q = vec4(rcpZ(f2.w));
        vec4 f2q = mulZ(f2, q);
        ivec3 ix = ivec3(ftoi4(f2q.x), ftoi4(f2q.y), ftoi4(f2q.z));
        vec4 f9 = C(c, 19);
        f9.x = itofZ(floatBitsToInt(aSTQ.x), 0.000244140625);
        f9.y = itofZ(floatBitsToInt(aSTQ.y), 0.000244140625);
        vec4 f5 = mulZ(f9, q);
        vec4 nrm = vec4(itofZ(int(nxy << 16u) >> 16, 3.0517578125e-05), itofZ(int(nxy) >> 16, 3.0517578125e-05),
                        itofZ(int(aux) >> 16, 3.0517578125e-05), 0.0);
        vec4 la = maddZ(maddZ(mulZ(C(c, 1), nrm.xxxx), C(c, 2), nrm.yyyy), C(c, 3), nrm.zzzz);
        vec4 lb = maddZ(maddZ(mulZ(C(c, 4), nrm.xxxx), C(c, 5), nrm.yyyy), C(c, 6), nrm.zzzz);
        vec4 L = max(maddZ(la, lb, wgt), C(c, 0));
        vec4 acc = maddZ(mulZ(C(c, 7), L.xxxx), C(c, 8), L.yyyy);
        acc.w = addZ(L.wwww, L.zzzz).w;
        vec4 f7 = addZ(acc, C(c, 9));
        vec4 lit = min(maddZ(C(c, 10), f7, vec4(ivec4(aCol))), uintBitsToFloat(uvec4(0x4B0000FFu)));
        uvec4 bytes = floatBitsToUint(lit) & uvec4(0xFFu);
        col = vec4(bytes);
        stq = vec3(f5.x, f5.y, f5.z == 0.0 ? 1.0 : f5.z);
        uv = vec2(0.0);
        uvClamp = vec4(-1e30, -1e30, 1e30, 1e30);
        pos = vec2(float(uint(ix.x) & 0xFFFFu) * 0.0625 + aUVClamp.x, float(uint(ix.y) & 0xFFFFu) * 0.0625 + aUVClamp.y);
        bool inv = aZ > 0.5;
        int cls = int((inv ? 1.0 - aZ : aZ) * 8.0 + 0.5);
        zd = zToUnit(uint(ix.z), cls);
        if (inv)
            zd = 1.0 - zd;
        if (chk)
        {
            uvec4 e0 = gsRef[r * 2], e1 = gsRef[r * 2 + 1];
            bool badPos = any(notEqual(uvec3(ix), e0.xyz)) || any(notEqual(floatBitsToUint(f5.xyz), e1.xyz));
            bool badCol = bytes.x != (e1.w & 0xFFu) || bytes.y != ((e1.w >> 8u) & 0xFFu) ||
                          bytes.z != ((e1.w >> 16u) & 0xFFu) || bytes.w != (e1.w >> 24u);
            atomicAdd(gsRef[0].y, 1u);
            if (badPos || badCol)
            {
                atomicAdd(gsRef[0].x, 1u);
                if (badPos)
                    atomicAdd(gsRef[0].z, 1u);
                if (badCol)
                    atomicAdd(gsRef[0].w, 1u);
                col = vec4(255.0, 0.0, 255.0, 128.0);
            }
        }
    }
    gl_Position = vec4(pos * uInvSize * 2.0 - 1.0, zd * 2.0 - 1.0, 1.0);
    if (aRef >= 0.0)""")
rep("""    vCol = col;
    vColFlat = col;
    vSTQ = aSTQ;
    vUV = aUV;
    vUVClamp = aUVClamp;
}
)";

    const char *kFsSource""", """    vCol = col;
    vColFlat = col;
    vSTQ = stq;
    vUV = uv;
    vUVClamp = uvClamp;
}
)";

    const char *kFsSource""")
open(p, 'w', encoding='utf-8', newline='\n').write(s)
print('ok')
