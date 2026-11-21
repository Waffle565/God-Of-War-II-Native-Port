p = 'src/lib/ps2_memory.cpp'
s = open(p, newline='', encoding='utf-8').read()
i = s.index('namespace\n{\n    // VIF0 / VIF1 / GIF channel base')
j = s.index('\n}\n\n', i) + 4
blk = s[i:j]
s = s[:i] + s[j:]
a = '// GOW-Port: native DMA request service (see ps2_memory.h).\n'
assert s.count(a) == 1
s = s.replace(a, blk + a)
c = '// GOW-Port: cadenas DMA del scratchpad (canales 8 y 9), según la especificación del DMAC del EE.\n'
assert s.count(c) == 1
s = s.replace(c, '')
a = 'void PS2Memory::scratchpadChainCopy('
assert s.count(a) == 1
s = s.replace(a, c + a)
open(p, 'w', newline='', encoding='utf-8').write(s)
print('ok')
