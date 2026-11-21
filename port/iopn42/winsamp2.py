# gow2-iopn42: PC sampler with call stacks (StackWalk64) for one named thread of a Windows process
# usage: python -I winsamp2.py <pid> <delay s> <secs> <out.txt> <thread name> [hz] [depth]
import ctypes, ctypes.wintypes as W, sys, time, collections
k = ctypes.WinDLL('kernel32', use_last_error=True)
d = ctypes.WinDLL(r'C:\Windows\System32\dbghelp.dll', use_last_error=True)
pid, delay, secs, out, want = int(sys.argv[1]), float(sys.argv[2]), float(sys.argv[3]), sys.argv[4], sys.argv[5]
hz = float(sys.argv[6]) if len(sys.argv) > 6 else 300.0
depth = int(sys.argv[7]) if len(sys.argv) > 7 else 14
class TE(ctypes.Structure):
    _fields_ = [('dwSize', W.DWORD), ('cntUsage', W.DWORD), ('th32ThreadID', W.DWORD), ('th32OwnerProcessID', W.DWORD),
                ('tpBasePri', W.LONG), ('tpDeltaPri', W.LONG), ('dwFlags', W.DWORD)]
class ME(ctypes.Structure):
    _fields_ = [('dwSize', W.DWORD), ('th32ModuleID', W.DWORD), ('th32ProcessID', W.DWORD), ('GlblcntUsage', W.DWORD),
                ('ProccntUsage', W.DWORD), ('modBaseAddr', ctypes.c_void_p), ('modBaseSize', W.DWORD), ('hModule', W.HMODULE),
                ('szModule', ctypes.c_char * 256), ('szExePath', ctypes.c_char * 260)]
k.CreateToolhelp32Snapshot.restype = W.HANDLE
k.OpenThread.restype = W.HANDLE
k.OpenProcess.restype = W.HANDLE
time.sleep(delay)
hp = k.OpenProcess(0x0400 | 0x0010, False, pid)
d.SymSetOptions(0x4)  # deferred loads
d.SymInitializeW(W.HANDLE(hp), None, True)
d.SymFunctionTableAccess64.restype = ctypes.c_void_p
d.SymFunctionTableAccess64.argtypes = [W.HANDLE, ctypes.c_uint64]
d.SymGetModuleBase64.restype = ctypes.c_uint64
d.SymGetModuleBase64.argtypes = [W.HANDLE, ctypes.c_uint64]
FTA = ctypes.CFUNCTYPE(ctypes.c_void_p, W.HANDLE, ctypes.c_uint64)(lambda h, a: d.SymFunctionTableAccess64(h, a))
GMB = ctypes.CFUNCTYPE(ctypes.c_uint64, W.HANDLE, ctypes.c_uint64)(lambda h, a: d.SymGetModuleBase64(h, a))
d.StackWalk64.argtypes = [W.DWORD, W.HANDLE, W.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
                          ctypes.c_void_p, ctypes.c_void_p]
snap = k.CreateToolhelp32Snapshot(0x8 | 0x10, pid)
me = ME(); me.dwSize = ctypes.sizeof(ME)
k.Module32First(snap, ctypes.byref(me))
base, size = me.modBaseAddr, me.modBaseSize
k.CloseHandle(snap)
snap = k.CreateToolhelp32Snapshot(0x4, 0)
te = TE(); te.dwSize = ctypes.sizeof(TE)
th = None
ok = k.Thread32First(snap, ctypes.byref(te))
GetDesc = k.GetThreadDescription
GetDesc.argtypes = [W.HANDLE, ctypes.POINTER(ctypes.c_wchar_p)]
while ok:
    if te.th32OwnerProcessID == pid:
        h = k.OpenThread(0x0002 | 0x0008 | 0x0800 | 0x0040 | 0x0010, False, te.th32ThreadID)
        if h:
            p = ctypes.c_wchar_p()
            if GetDesc(h, ctypes.byref(p)) >= 0 and p.value == want:
                th = h
    ok = k.Thread32Next(snap, ctypes.byref(te))
k.CloseHandle(snap)
if not th:
    sys.exit('thread not found')
buf = ctypes.create_string_buffer(1232 + 16)
addr = (ctypes.addressof(buf) + 15) & ~15
fr = ctypes.create_string_buffer(1024)
counts = collections.Counter()
n = 0
dt = 1.0 / hz
t_end = time.perf_counter() + secs
def rel(a):
    r = a - base
    return r if 0 <= r < size else -1
while time.perf_counter() < t_end:
    if k.SuspendThread(th) != 0xFFFFFFFF:
        ctypes.memset(addr, 0, 1232)
        ctypes.c_uint32.from_address(addr + 0x30).value = 0x10000B
        if k.GetThreadContext(th, ctypes.c_void_p(addr)):
            rip = ctypes.c_uint64.from_address(addr + 0xF8).value
            ctypes.memset(fr, 0, 1024)
            fa = ctypes.addressof(fr)
            ctypes.c_uint64.from_address(fa + 0).value = rip
            ctypes.c_uint32.from_address(fa + 12).value = 3
            ctypes.c_uint64.from_address(fa + 32).value = ctypes.c_uint64.from_address(addr + 0xA0).value
            ctypes.c_uint32.from_address(fa + 44).value = 3
            ctypes.c_uint64.from_address(fa + 48).value = ctypes.c_uint64.from_address(addr + 0x98).value
            ctypes.c_uint32.from_address(fa + 60).value = 3
            st = []
            first = rel(rip)
            if first >= 0:  # only stacks that start in the exe (the IOP / EE code)
                for i in range(depth):
                    if not d.StackWalk64(0x8664, hp, th, fa, addr, None, FTA, GMB, None):
                        break
                    pc = ctypes.c_uint64.from_address(fa).value
                    if pc == 0:
                        break
                    st.append(rel(pc))
                counts[tuple(st)] += 1
            else:
                counts[(-1,)] += 1
        k.ResumeThread(th)
    n += 1
    time.sleep(dt)
with open(out, 'w') as f:
    f.write('# base %x size %x rounds %d\n' % (base, size, n))
    for st, c in counts.most_common():
        f.write('%d %s\n' % (c, ' '.join('%x' % (x & 0xFFFFFFFFFFFFFFFF) for x in st)))
print('rounds', n)
