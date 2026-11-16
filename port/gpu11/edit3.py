import sys
root = sys.argv[1]


def patch(path, pairs):
    s = open(path, encoding='utf-8', newline='').read()
    for old, new in pairs:
        n = s.count(old)
        assert n == 1, (path, n, old[:90])
        s = s.replace(old, new)
    open(path, 'w', encoding='utf-8', newline='').write(s)


patch(root + '/gs_texture_store.h', [(
    '''    std::array<uint32_t, 2> m_clutCbp{};''',
    '''    std::array<uint32_t, 2> m_clutCbp{};
    // gow2-gpu11: the source words of recent CLUT loads read from the records, valid while the store is unchanged
    // (m_gen, as the resolved-block cache); a load that hits skips the source pixel reads (GOW_GS_CLUT_WORDS=0: off)
    struct ClutWords
    {
        uint64_t gen = 0;
        uint32_t cbp = 0, cpsm = 0, csm = 0, width = 0, first = 0, count = 0, cou = 0, cov = 0;
        std::array<uint32_t, 256> words{};
    };
    std::array<ClutWords, 8> m_clutWords{};''')])

patch(root + '/gs_texture_store.cpp', [(
    '''    const uint32_t sourceWidth = tex0.csm == 0u ? 1u : (texclut.cbw != 0u ? static_cast<uint32_t>(texclut.cbw) : 1u);
    std::array<uint16_t, 512> xy{};
    const uint32_t count = entryCount - first;
    for (uint32_t i = 0; i < count; ++i)
    {''', '''    const uint32_t sourceWidth = tex0.csm == 0u ? 1u : (texclut.cbw != 0u ? static_cast<uint32_t>(texclut.cbw) : 1u);
    std::array<uint16_t, 512> xy{};
    const uint32_t count = entryCount - first;
    // gow2-gpu11: a load of the same source while the store is unchanged reads the same words (m_clutWords)
    static const bool wordsOn = [] { const char *v = std::getenv("GOW_GS_CLUT_WORDS"); return !v || *v != '0'; }();
    ClutWords &cw = m_clutWords[(tex0.cbp ^ (tex0.cbp >> 3) ^ first) & 7u];
    const bool cacheable = wordsOn && !source && m_imageMode == 0;
    if (cacheable && cw.gen == m_gen && cw.cbp == tex0.cbp && cw.cpsm == tex0.cpsm && cw.csm == tex0.csm && cw.width == sourceWidth &&
        cw.first == first && cw.count == count && (tex0.csm == 0u || (cw.cou == texclut.cou && cw.cov == texclut.cov)))
    {
        storeClutWords(tex0, first, count, destinationBase, loadCsm1Suffix, sixteenBit, cw.words.data());
        return;
    }
    for (uint32_t i = 0; i < count; ++i)
    {'''), (
    '''        else
            for (uint32_t i = 0; i < count; ++i)
                words[i] = Read(tex0.cpsm, tex0.cbp, sourceWidth, xy[i * 2u], xy[i * 2u + 1u]);
    }
    for (uint32_t i = 0; i < count; ++i)
    {
        const uint32_t entry = first + i, raw = words[i];''', '''        else
            for (uint32_t i = 0; i < count; ++i)
                words[i] = Read(tex0.cpsm, tex0.cbp, sourceWidth, xy[i * 2u], xy[i * 2u + 1u]);
        if (cacheable)
        {
            cw.gen = m_gen;
            cw.cbp = tex0.cbp, cw.cpsm = tex0.cpsm, cw.csm = tex0.csm, cw.width = sourceWidth;
            cw.first = first, cw.count = count, cw.cou = texclut.cou, cw.cov = texclut.cov;
            std::memcpy(cw.words.data(), words.data(), count * sizeof(uint32_t));
        }
    }
    storeClutWords(tex0, first, count, destinationBase, loadCsm1Suffix, sixteenBit, words.data());
}

void GSTextureStore::storeClutWords(const GSTex0Reg &, uint32_t first, uint32_t count, uint32_t destinationBase, bool loadCsm1Suffix,
                                    bool sixteenBit, const uint32_t *words)
{
    for (uint32_t i = 0; i < count; ++i)
    {
        const uint32_t entry = first + i, raw = words[i];'''), (
    '''uint64_t GSTextureStore::ClutHash() const
{
    uint64_t hash = 1469598103934665603ull;
    for (uint16_t v : m_clut)
        hash = (hash ^ v) * 1099511628211ull;
    return hash;
}''', '''uint64_t GSTextureStore::ClutHash() const
{
    // gow2-gpu11: four independent lanes over 64-bit words (the one 16-bit FNV chain, 512 dependent multiplies, was
    // ~0.4 ms/f of the GS thread in fights); a cache key only (palettes, texture keys), as before
    uint64_t w[128];
    std::memcpy(w, m_clut.data(), sizeof(w));
    uint64_t h[4] = {1469598103934665603ull, 0x9E3779B97F4A7C15ull, 0xC2B2AE3D27D4EB4Full, 0x165667B19E3779F9ull};
    for (uint32_t i = 0; i < 128u; i += 4u)
        for (uint32_t k = 0; k < 4u; ++k)
        {
            h[k] = (h[k] ^ w[i + k]) * 0x100000001B3ull;
            h[k] ^= h[k] >> 29;
        }
    uint64_t hash = h[0];
    for (uint32_t k = 1; k < 4u; ++k)
        hash = (hash ^ (h[k] + 0x9E3779B97F4A7C15ull + (hash << 6) + (hash >> 2))) * 0xBF58476D1CE4E5B9ull;
    return hash ^ (hash >> 31);
}''')])
s = open(root + '/gs_texture_store.h', encoding='utf-8', newline='').read()
old = '''    uint32_t ClutColor(const GSDrawState &state, uint32_t index) const;'''
assert s.count(old) == 1
s = s.replace(old, old + '''
    void storeClutWords(const GSTex0Reg &tex0, uint32_t first, uint32_t count, uint32_t destinationBase, bool loadCsm1Suffix, bool sixteenBit,
                        const uint32_t *words);''')
open(root + '/gs_texture_store.h', 'w', encoding='utf-8', newline='').write(s)
print('ok')
