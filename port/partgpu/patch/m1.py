R = []
R.append(('''inline void part(const float *c, const uint32_t *v, VOut &o)
{
    const uint32_t form = partForm(v);
    if (form == kPartSprite || form == kPartStrip1 || form == kPartQuad)
    {''','''// gow2-partgpu (step C, docs/native-render.md section 28): the element's colour track (A, routed to 546) and the sprite's
// angle / strip1's rim colour track (B: 548.w / 547) evaluated here from the run's operands (rows) and the element's words,
// instead of on the worker. Row 5 (kPartKeyRow): x = mode (bit 0 A on, bit 1 B on), y = A's snippet pc | B's << 16, z =
// 21(TOP).w bits (the age's "now"), w = per operand slot (A a b c f = 0-3, B = 4-7) 4 bits: 0 the row's qword, 1-3 its w
// lane from the record's word slot 1-2 (slot 0 = 31(TOP).w, the element's birth); rows 6-9 / 10-13 = A's / B's operand
// qwords (bits as VU memory holds them at the run's start). Record word slots by form: sprite with B w4 w6 w7, sprite
// without B / strip1 w6 w7, axes w4 w6 w7. Every operation is TRun::body's / TRun::snippet's in order (vu1n semantics).
constexpr uint32_t kPartKeyRow = 5;
inline uint32_t partKeySlot(const uint32_t *v, uint32_t form, uint32_t mode, uint32_t s)
{
    const bool two = form == kPartStrip1 || (form == kPartSprite && !(mode & 2u));
    return two ? v[s == 0u ? 6 : 7] : v[s == 0u ? 4 : s == 1u ? 6 : 7];
}
// body's age lanes x / y (every lane of the first FMACs takes the same operands): x = n(1 * now) - 1 * birth (+0 for a zero),
// y = x * x * 0.5
inline void partKeyAge(uint32_t now, uint32_t birth, __m128 &ax, __m128 &ay)
{
    using namespace p16;
    float fn, fb;
    std::memcpy(&fn, &now, 4), std::memcpy(&fb, &birth, 4);
    const V one = _mm_set1_ps(1.0f), zero = _mm_setzero_ps();
    V acc = mul(n(one), n(_mm_set1_ps(fn)));
    acc = msub<15>(acc, n(one), n(_mm_set1_ps(fb)));
    ax = madd<15>(acc, n(zero), n(zero));
    ay = mul(n(ax), n(ax));
    ay = mul(n(ay), imm(0x3f000000u));
}
// one track snippet (TRun::snippet's kinds without side outputs); o = the operands kp .. kp + 3 (bits)
inline __m128 partKeyTrack(uint32_t pc, const __m128 *o, __m128 ax, __m128 ay)
{
    using namespace p16;
    const V zero = _mm_setzero_ps();
    V acc, r = zero;
    switch (pc)
    {
    case 0x0530u:
        return o[0];
    case 0x0580u:
        return mul(n(o[1]), n(o[0]));
    case 0x05a0u:
    case 0x0600u:
        acc = add(n(o[0]), zero);
        r = madd<15>(acc, n(o[1]), n(ax));
        if (pc == 0x0600u)
            r = _mm_max_ps(_mm_min_ps(n(r), imm(0x437f0000u)), zero);
        return r;
    case 0x0668u:
    case 0x06e8u:
        acc = add(n(o[0]), zero);
        acc = madd<15>(acc, n(o[1]), n(ax));
        r = madd<15>(acc, n(o[2]), n(ay));
        if (pc == 0x06e8u)
            r = _mm_max_ps(_mm_min_ps(n(r), imm(0x437f0000u)), zero);
        return r;
    case 0x0728u:
        acc = add(n(o[1]), zero);
        acc = madd<15>(acc, n(o[2]), n(ax));
        r = madd<15>(acc, n(o[3]), n(ay));
        return mul(n(r), n(o[0]));
    default:
        return zero;
    }
}
inline bool partKeyKind(uint32_t pc) { return pc == 0x0530u || pc == 0x0580u || pc == 0x05a0u || pc == 0x0600u || pc == 0x0668u || pc == 0x06e8u || pc == 0x0728u; }
// track t (0 = A, 1 = B) of the element whose record is v: its 4 lanes (as stored to its output qw)
inline __m128 partKeyEval(const uint32_t *k, const uint32_t *v, uint32_t form, uint32_t t)
{
    const uint32_t *row = k + kPartKeyRow * 4u, mode = row[0], map = row[3];
    const uint32_t pc = t ? row[1] >> 16 : row[1] & 0xFFFFu;
    alignas(16) uint32_t ops[16];
    std::memcpy(ops, k + (6u + 4u * t) * 4u, sizeof ops);
    for (uint32_t s = 0; s < 4u; ++s)
    {
        const uint32_t w = (map >> (4u * (4u * t + s))) & 15u;
        if (w)
            ops[4u * s + 3u] = partKeySlot(v, form, mode, w);
    }
    __m128 ax, ay, o[4];
    partKeyAge(row[2], partKeySlot(v, form, mode, 0u), ax, ay);
    for (int i = 0; i < 4; ++i)
        o[i] = _mm_load_ps(reinterpret_cast<const float *>(ops + 4 * i));
    return partKeyTrack(pc, o, ax, ay);
}
inline uint32_t partKeyRgba(__m128 x)
{
    const uint32_t a = p16::lb(vu1n::ftoiv<0>(p16::n(x)), 0), b = p16::lb(vu1n::ftoiv<0>(p16::n(x)), 1);
    const uint32_t c = p16::lb(vu1n::ftoiv<0>(p16::n(x)), 2), d = p16::lb(vu1n::ftoiv<0>(p16::n(x)), 3);
    return (a & 0xFFu) | (b & 0xFFu) << 8 | (c & 0xFFu) << 16 | (d & 0xFFu) << 24;
}
// the record as the worker wrote it before step C: w4 = the sprite's angle (n(548).w), w6 = the RGBAQ bytes (strip1: the
// centre's A, the rim's B)
inline void partKeyRecord(const uint32_t *k, const uint32_t *v, uint32_t *out)
{
    std::memcpy(out, v, kVtxWords * 4u);
    const uint32_t form = partForm(v), mode = k[kPartKeyRow * 4u];
    if (!(mode & 1u) || (form != kPartSprite && form != kPartStrip1 && form != kPartQuad))
        return;
    const bool rim = form == kPartStrip1 && v[4] != 0u;
    out[6] = partKeyRgba(partKeyEval(k, v, form, rim ? 1u : 0u));
    if (form == kPartSprite && (mode & 2u))
        out[4] = p16::lb(p16::n(partKeyEval(k, v, form, 1u)), 3);
}
inline void part(const float *c, const uint32_t *v0, VOut &o)
{
    uint32_t vk[kVtxWords];
    partKeyRecord(reinterpret_cast<const uint32_t *>(c), v0, vk); // gow2-partgpu (step C)
    const uint32_t *v = vk;
    const uint32_t form = partForm(v);
    if (form == kPartSprite || form == kPartStrip1 || form == kPartQuad)
    {'''))
