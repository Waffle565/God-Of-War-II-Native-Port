R = []
R.append(('''// form 1: routine 0x1488's corner (w5 bits 3-4) from the divided centre f5 (w0-w3) and the angle (w4); rows 0 (c15.xy,
// scale.xy) and 2 / 3 (the corners' U / V)
void meshPartSprite(uint vb, uint cb, uint w5)
{
    vec4 f5 = uintBitsToFloat(uvec4(mw[vb], mw[vb + 1u], mw[vb + 2u], mw[vb + 3u]));
    float w = uintBitsToFloat(mw[vb + 4u]);''','''// gow2-partgpu (step C): gs_mesh_kinds.h partKeySlot / partKeyAge / partKeyTrack / partKeyEval / partKeyRgba in
// integers (sv*: vu1n's operations bit for bit). Row 5 = mode, the two tracks' pcs, the age's "now", the w-lane map; rows
// 6-9 / 10-13 = track A's / B's operands; the element's words in the record's free slots
uint pkSlot(uint vb, uint form, uint mode, uint s)
{
    bool two = form == 2u || (form == 1u && (mode & 2u) == 0u);
    return two ? mw[vb + (s == 0u ? 6u : 7u)] : mw[vb + (s == 0u ? 4u : (s == 1u ? 6u : 7u))];
}
uint pkAdd0(uint a) // add(n(a), 0): -0 + 0 = +0
{
    uint x = svNorm(a);
    return x == 0x80000000u ? 0u : x;
}
uvec4 pkMadd(uvec4 acc, uvec4 s, uint t) // maddcM<false, 15>(acc, n(s), n(t) broadcast)
{
    uvec3 a = svFmac(acc.x, s.x, t), b = svFmac(acc.y, s.y, t), c = svFmac(acc.z, s.z, t), d = svFmac(acc.w, s.w, t);
    return ((a.z | b.z | c.z | d.z) != 0u) ? uvec4(a.y, b.y, c.y, d.y) : uvec4(a.x, b.x, c.x, d.x);
}
uint pkClamp(uint r) // max(min(n(r), 255), 0) as _mm_min_ps / _mm_max_ps
{
    uint x = svNorm(r);
    x = uintBitsToFloat(x) < 255.0 ? x : 0x437f0000u;
    return uintBitsToFloat(x) > 0.0 ? x : 0u;
}
uvec2 pkAge(uint now, uint birth)
{
    uint acc = svMul(0x3f800000u, now);
    acc = svMadd(acc, 0xbf800000u, birth);
    uint ax = svMadd(acc, 0u, 0u);
    return uvec2(ax, svMul(svMul(ax, ax), 0x3f000000u));
}
uvec4 pkTrack(uint pc, uvec4 o0, uvec4 o1, uvec4 o2, uvec4 o3, uint ax, uint ay)
{
    if (pc == 0x0530u)
        return o0;
    if (pc == 0x0580u)
        return uvec4(svMul(o1.x, o0.x), svMul(o1.y, o0.y), svMul(o1.z, o0.z), svMul(o1.w, o0.w));
    bool f = pc == 0x0728u;
    uvec4 a = f ? o1 : o0, b = f ? o2 : o1, c = f ? o3 : o2;
    uvec4 r = pkMadd(uvec4(pkAdd0(a.x), pkAdd0(a.y), pkAdd0(a.z), pkAdd0(a.w)), b, ax);
    if (pc == 0x0668u || pc == 0x06e8u || f)
        r = pkMadd(r, c, ay);
    if (pc == 0x0600u || pc == 0x06e8u)
        r = uvec4(pkClamp(r.x), pkClamp(r.y), pkClamp(r.z), pkClamp(r.w));
    if (f)
        r = uvec4(svMul(r.x, o0.x), svMul(r.y, o0.y), svMul(r.z, o0.z), svMul(r.w, o0.w));
    return r;
}
uvec4 pkEval(uint vb, uint cb, uint form, uint t)
{
    uint mode = mw[cb + 20u], pcs = mw[cb + 21u], map = mw[cb + 23u];
    uint base = cb + 24u + 16u * t;
    uvec4 o[4];
    for (uint s = 0u; s < 4u; ++s)
    {
        o[s] = uvec4(mw[base + 4u * s], mw[base + 4u * s + 1u], mw[base + 4u * s + 2u], mw[base + 4u * s + 3u]);
        uint w = (map >> (4u * (4u * t + s))) & 15u;
        if (w != 0u)
            o[s].w = pkSlot(vb, form, mode, w);
    }
    uvec2 ag = pkAge(mw[cb + 22u], pkSlot(vb, form, mode, 0u));
    return pkTrack(t != 0u ? pcs >> 16u : pcs & 0xFFFFu, o[0], o[1], o[2], o[3], ag.x, ag.y);
}
vec4 pkRgba(uvec4 x)
{
    uvec4 b = uvec4(uint(ftoik(uintBitsToFloat(svNorm(x.x)))), uint(ftoik(uintBitsToFloat(svNorm(x.y)))),
                    uint(ftoik(uintBitsToFloat(svNorm(x.z)))), uint(ftoik(uintBitsToFloat(svNorm(x.w)))));
    return vec4(b & 0xFFu);
}
vec4 pkColour(uint vb, uint cb, uint form, uint t) { return (mw[cb + 20u] & 1u) != 0u ? pkRgba(pkEval(vb, cb, form, t)) : rgbaK(vb); }
// form 1: routine 0x1488's corner (w5 bits 3-4) from the divided centre f5 (w0-w3) and the angle (w4); rows 0 (c15.xy,
// scale.xy) and 2 / 3 (the corners' U / V)
void meshPartSprite(uint vb, uint cb, uint w5)
{
    vec4 f5 = uintBitsToFloat(uvec4(mw[vb], mw[vb + 1u], mw[vb + 2u], mw[vb + 3u]));
    float w = uintBitsToFloat((mw[cb + 20u] & 2u) != 0u ? svNorm(pkEval(vb, cb, 1u, 1u).w) : mw[vb + 4u]);'''))
R.append(('''    kindOut(ivec3(int(xy.x), int(xy.y), int(mw[vb + 2u])), rgbaK(vb), vec3(uintBitsToFloat(uv), 0.0));''',
'''    kindOut(ivec3(int(xy.x), int(xy.y), int(mw[vb + 2u])), pkColour(vb, cb, 1u, 0u), vec3(uintBitsToFloat(uv), 0.0));'''))
R.append(('''    kindOut(ivec3(int(o.x & 0xFFFFu), int(o.y & 0xFFFFu), int(o.z)), rgbaK(vb), vec3(0.0));''',
'''    kindOut(ivec3(int(o.x & 0xFFFFu), int(o.y & 0xFFFFu), int(o.z)), pkColour(vb, cb, 2u, k != 0u ? 1u : 0u), vec3(0.0));'''))
R.append(('''    kindOut(ivec3(int(x & 0xFFFFu), int(y & 0xFFFFu), int(z)), rgbaK(vb), vec3(uintBitsToFloat(uv), 0.0));''',
'''    kindOut(ivec3(int(x & 0xFFFFu), int(y & 0xFFFFu), int(z)), pkColour(vb, cb, 3u, 0u), vec3(uintBitsToFloat(uv), 0.0));'''))
