# gow2-gpu14: CURRENT_DEFAULT = update_gpu14b (exactly one main_md5=); the previous default named without its md5 key
import re, sys
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()
m = re.search(r'^CURRENT_DEFAULT: (\S+) main_md5=([0-9a-f]{32}) source=(\S+ \S+)', s, re.M)
prev, pmd5, psrc = m.group(1), m.group(2), m.group(3)
line = ("CURRENT_DEFAULT: update_gpu14b main_md5=6678f58048688014e554d44c5c4325b8 source=gow2-switch a2ad80f (= 07dfbc9 + "
        "merge of gow2-gpu14 25640a0: GS raw-vertex batches converted on the GPU, bulk / direct / CPU-cached streams, CLUT "
        "words cache; the merged head rebuilds to the same md5) on inputs-ee2 (update_ee2b's generated code, lang patch / "
        "overlay), port/gpu14/build_sw.sh; gow2-gpu14 full check g1 (max, M M 1 2 3 1b Pb Pb 1b) + g2 (default clocks, "
        "1b Pb Pb 1b) all ACCEPT ok, GPU check 0 differences over 118 M vertices; fight GSThread 11.03 vs 15.51 / 12.41 vs "
        f"15.43 ms/f, fps unchanged (docs/gs-gpu.md). Previous default: {prev} (md5 {pmd5[:8]}, {psrc}).")
s = s[:m.start()] + line + s[s.index('\n', m.start()):]
assert s.count('CURRENT_DEFAULT:') >= 1 and line.count('main_md5=') == 1
open(p, 'w', encoding='utf-8', newline='').write(s)
