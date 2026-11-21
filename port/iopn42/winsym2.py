# gow2-iopn42: symbolize winsamp2.py stacks (dbghelp). usage: python -I winsym2.py <exe> <stacks.txt> <focus fn substring> [top]
import ctypes, ctypes.wintypes as W, sys, collections, os
exe, path, focus = sys.argv[1], sys.argv[2], sys.argv[3]
top = int(sys.argv[4]) if len(sys.argv) > 4 else 30
d = ctypes.WinDLL(r'C:\Windows\System32\dbghelp.dll', use_last_error=True)
H = W.HANDLE(0x1234)
d.SymSetOptions(0x2 | 0x10)
d.SymInitializeW(H, ctypes.c_wchar_p(os.path.dirname(exe)), False)
d.SymLoadModuleExW.restype = ctypes.c_uint64
BASE = 0x140000000
if not d.SymLoadModuleExW(H, None, ctypes.c_wchar_p(exe), None, ctypes.c_uint64(BASE), 0x20000000, None, 0):
    sys.exit('load failed')
class SI(ctypes.Structure):
    _fields_ = [('SizeOfStruct', W.ULONG), ('TypeIndex', W.ULONG), ('Reserved', ctypes.c_uint64 * 2), ('Index', W.ULONG),
                ('Size', W.ULONG), ('ModBase', ctypes.c_uint64), ('Flags', W.ULONG), ('Value', ctypes.c_uint64),
                ('Address', ctypes.c_uint64), ('Register', W.ULONG), ('Scope', W.ULONG), ('Tag', W.ULONG),
                ('NameLen', W.ULONG), ('MaxNameLen', W.ULONG), ('Name', ctypes.c_char * 512)]
class LN(ctypes.Structure):
    _fields_ = [('SizeOfStruct', W.DWORD), ('Key', ctypes.c_void_p), ('LineNumber', W.DWORD), ('FileName', ctypes.c_char_p),
                ('Address', ctypes.c_uint64)]
cache = {}
def sym(rel, ret):
    if rel < 0:
        return ('<ext>', 0)
    key = (rel, ret)
    if key in cache:
        return cache[key]
    a = BASE + rel - (1 if ret else 0)  # return addresses: the call instruction
    s = SI(); s.SizeOfStruct = 88; s.MaxNameLen = 511
    disp = ctypes.c_uint64()
    nm = s.Name.decode(errors='replace') if d.SymFromAddr(H, ctypes.c_uint64(a), ctypes.byref(disp), ctypes.byref(s)) else '?'
    nm = nm.replace("ps2x::iop::detail::", "").replace("`anonymous namespace'::", "").replace("`anonymous-namespace'::", "")
    l = LN(); l.SizeOfStruct = ctypes.sizeof(LN); d32 = W.DWORD()
    ln = l.LineNumber if d.SymGetLineFromAddr64(H, ctypes.c_uint64(a), ctypes.byref(d32), ctypes.byref(l)) else 0
    cache[key] = (nm, ln)
    return cache[key]
ACC = ('Engine::r8', 'Engine::r16', 'Engine::r32', 'Engine::w', 'Engine::lineDirty', 'IopByteOverlay', 'IopMemory::', 'Engine::sdGet',
       'std::', 'phys', 'Engine::w8', 'Engine::w16', 'Engine::w32', 'IopNativeWrites::add', 'operator new', 'malloc', 'free', '<ext>')
tot = 0; ft = 0
selfc, incl, attr, lines, edge = (collections.Counter() for _ in range(5))
for line in open(path):
    if line.startswith('#'):
        continue
    parts = line.split()
    c = int(parts[0]); tot += c
    st = [int(x, 16) if x != 'ffffffffffffffff' else -1 for x in parts[1:]]
    st = [x if x < 0xFFFFFFFF else -1 for x in st]
    fr = [sym(x, i > 0) for i, x in enumerate(st)]
    if not any(focus in n for n, _ in fr):
        continue
    ft += c
    selfc[fr[0][0]] += c
    lines['%s:%d' % fr[0]] += c
    for n in set(n for n, _ in fr[:fr.index(next(f for f in fr if focus in f[0])) + 1]):
        incl[n] += c
    for i, (n, l) in enumerate(fr):
        if not any(a in n for a in ACC):
            attr['%s:%d' % (n, l)] += c
            if i > 0:
                edge['%s <- %s:%d' % (fr[0][0][-40:], n, l)] += c
            break
def show(title, ctr):
    print('--', title)
    for n, c in ctr.most_common(top):
        print('%6d %5.1f%% %s' % (c, 100.0 * c / max(ft, 1), n[:160]))
print('samples %d, with %s: %d' % (tot, focus, ft))
show('self', selfc); show('self lines', lines); show('inclusive (up to the focus frame)', incl); show('first non-accessor frame:line', attr); show('accessor <- caller', edge)
