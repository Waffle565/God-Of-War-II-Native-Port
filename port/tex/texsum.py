"""gow2-tex: texture / CLUT counters of console logs in the fight window (5 s lines 22..66 = t 105..330 s, as gssum).
usage: python -I port/tex/texsum.py <log.txt>...
Prints per log: mean per 5 s of [gs-hw-cpu] tex_ms / clut_ms / tex_decodes / tex_revalidated / cluts / clut_kept and of
[gs-texbk] uploads / unchanged / diverged / clut loads / changed, plus the last check counters (mode 2)."""
import re
import sys

KV = re.compile(r"(\w+)=([0-9.]+)")


def mean(rows, key):
    v = [r[key] for r in rows if key in r]
    return sum(v) / len(v) if v else float("nan")


for path in sys.argv[1:]:
    cpu, bk, chk = [], [], ""
    with open(path, errors="replace") as f:
        for line in f:
            if line.startswith("[gs-hw-cpu]"):
                cpu.append({k: float(v) for k, v in KV.findall(line)})
            elif line.startswith("[gs-texbk] mode"):
                m = re.search(r"uploads (\d+) unchanged (\d+) diverged (\d+) \| clut loads (\d+) changed (\d+)", line)
                if m:
                    bk.append(dict(zip(("up", "same", "div", "cl", "clch"), map(int, m.groups()))))
                if "check:" in line:
                    chk = line.split("check:", 1)[1].strip()
    cpu, bk = cpu[21:66], bk[21:66]
    out = "%s: %dw tex_ms %.1f clut_ms %.1f decodes %.0f revalidated %.0f cluts %.0f kept %.0f" % (
        path, len(cpu), mean(cpu, "tex_ms"), mean(cpu, "clut_ms"), mean(cpu, "tex_decodes"), mean(cpu, "tex_revalidated"),
        mean(cpu, "cluts"), mean(cpu, "clut_kept"))
    if bk:
        out += " | texbk uploads %.0f unchanged %.0f diverged %.0f clut loads %.0f changed %.0f" % tuple(
            mean(bk, k) for k in ("up", "same", "div", "cl", "clch"))
    if chk:
        out += " | check (cumulative) " + chk
    print(out)
