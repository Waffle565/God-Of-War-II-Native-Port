"""perf-shufuse (2026-12-28): add the families of a fresh deko3d table (tools/switch/dk_shaders.py output) that the
committed table lacks, with their shader binaries, to the committed table; every other binary stays the tested one (a fresh
uam run gives some large mesh vertex stages a few different bytes for the same source: docs/performance.md, gpualpha).
usage: python -I port/shufuse/dkmerge.py <committed gen.cpp> <fresh gen.cpp> <family name>...   (rewrites the committed file)"""
import re
import sys

FAM = re.compile(r'    \{"(\w+)", (kUniforms\d+), (kSamplers\d+), (\d+)u\},\n')
SH = re.compile(r'    \{0x([0-9a-f]{16})ull, (\d+)u, (\d+)u, kCode_\w+, sizeof\(kCode_\w+\)\},\n')


def block(text, name):
    m = re.search(r'static const (?:UniformInfo|char \*const) %s\[\] = \{.*?\};\n' % name, text, re.S)
    if not m:
        raise SystemExit('no block ' + name)
    return m.group(0)


def code(text, h):
    m = re.search(r'alignas\(256\) static const unsigned char kCode_%s\[\] = \{[^}]*\};\n' % h, text)
    if not m:
        raise SystemExit('no code ' + h)
    return m.group(0)


def main(old_path, new_path, names):
    old = open(old_path, encoding='utf-8', newline='').read()
    new = open(new_path, encoding='utf-8', newline='').read()
    old_fams = FAM.findall(old)
    new_fams = FAM.findall(new)
    have = {f[0] for f in old_fams}
    new_index = {f[0]: i for i, f in enumerate(new_fams)}
    n_un = 1 + max(int(re.search(r'\d+', f[1]).group(0)) for f in old_fams)
    decl, fam_lines, sh_lines = '', '', ''
    added = 0
    for name in names:
        if name in have:
            raise SystemExit('family %s already in the committed table' % name)
        if name not in new_index:
            raise SystemExit('family %s not in the fresh table' % name)
        _, un, sa, size = new_fams[new_index[name]]
        idx = len(old_fams) + len(fam_lines.splitlines())
        decl += block(new, un).replace(un + '[]', 'kUniforms%d[]' % n_un)
        decl += block(new, sa).replace(sa + '[]', 'kSamplers%d[]' % n_un)
        fam_lines += '    {"%s", kUniforms%d, kSamplers%d, %su},\n' % (name, n_un, n_un, size)
        n_un += 1
        for h, stage, fam in SH.findall(new):
            if int(fam) == new_index[name]:
                if 'kCode_%s[]' % h in old:
                    raise SystemExit('hash %s already in the committed table' % h)
                decl += code(new, h)
                sh_lines += '    {0x%sull, %su, %du, kCode_%s, sizeof(kCode_%s)},\n' % (h, stage, idx, h, h)
                added += 1
        print('family %s -> index %d, binaries %d' % (name, idx, added))
    out = old.replace('const Family kFamilies[] = {\n', decl + 'const Family kFamilies[] = {\n', 1)
    last_fam = FAM.findall(out)[-1]
    lf = '    {"%s", %s, %s, %su},\n' % last_fam
    out = out.replace(lf, lf + fam_lines, 1)
    m = re.search(r'const unsigned kShaderCount = (\d+)u;', out)
    count = int(m.group(1))
    out = out.replace('};\n' + m.group(0), sh_lines + '};\nconst unsigned kShaderCount = %du;' % (count + added), 1)
    if out.count('const unsigned kShaderCount = %du;' % (count + added)) != 1:
        raise SystemExit('kShaders end not found')
    open(old_path, 'w', encoding='utf-8', newline='').write(out)
    print('shaders %d -> %d' % (count, count + added))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
