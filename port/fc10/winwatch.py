"""gow2-fc10: window / focus watcher for the DISPLAY2 runner check (docs/fullcheck.md "Runner windows on DISPLAY2").
usage: python port/fc10/winwatch.py <out.log> <seconds>   (start it hidden: it must not open a window itself)
Every 15 ms: every top-level window that becomes visible after the start (pid, exe, class, title, rect; a ConsoleWindowClass
= a console flash), the first visible rect of each ps2EntryRunner / pcsx2-qt window and whether it lies inside DISPLAY2
(X -2560..-1, Y 0..1439), every change of GetForegroundWindow, and every 1 s the GPU use (nvidia-smi, own thread).
Summary lines at the end: FG_CHANGES, NEW_WINDOWS, OUTSIDE_DISPLAY2, CONSOLES, GPU max / mean."""
import ctypes, ctypes.wintypes as wt, subprocess, sys, threading, time

u = ctypes.windll.user32
k = ctypes.windll.kernel32
u.SetProcessDPIAware()
P = ctypes.WINFUNCTYPE(wt.BOOL, wt.HWND, wt.LPARAM)
out, secs = sys.argv[1], float(sys.argv[2])
f = open(out, 'w', buffering=1)
t0 = time.time()


def log(m):
    f.write('%7.3f %s\n' % (time.time() - t0, m))


def exe(pid):
    h = k.OpenProcess(0x1000, False, pid)
    if not h:
        return '?'
    b = ctypes.create_unicode_buffer(520)
    n = wt.DWORD(520)
    k.QueryFullProcessImageNameW(h, 0, b, ctypes.byref(n))
    k.CloseHandle(h)
    return b.value.split('\\')[-1]


def visible():
    res = {}

    def cb(h, l):
        if u.IsWindowVisible(h):
            res[h] = 1
        return True
    u.EnumWindows(P(cb), 0)
    return res


def info(h):
    pid = wt.DWORD()
    u.GetWindowThreadProcessId(h, ctypes.byref(pid))
    r = wt.RECT()
    u.GetWindowRect(h, ctypes.byref(r))
    c = ctypes.create_unicode_buffer(128)
    u.GetClassNameW(h, c, 128)
    t = ctypes.create_unicode_buffer(128)
    u.GetWindowTextW(h, t, 128)
    return pid.value, exe(pid.value), c.value, t.value, (r.left, r.top, r.right, r.bottom), bool(u.IsIconic(h))


gpu = []


def gpuloop():
    while time.time() - t0 < secs:
        try:
            v = subprocess.run(['nvidia-smi', '--query-gpu=utilization.gpu', '--format=csv,noheader,nounits'],
                               capture_output=True, text=True, creationflags=0x08000000).stdout.strip()
            gpu.append(int(v.split()[0]))
            log('gpu %s %%' % v)
        except Exception:
            pass
        time.sleep(1)


threading.Thread(target=gpuloop, daemon=True).start()
base = visible()
fg = u.GetForegroundWindow()
log('start fg=%s %s' % (fg, info(fg)[1:4] if fg else ''))
seen, fgc, newc, outside, cons = set(base), 0, 0, 0, 0
while time.time() - t0 < secs:
    v = visible()
    for h in v:
        if h in seen:
            continue
        seen.add(h)
        pid, name, cls, title, r, icon = info(h)
        newc += 1
        ok = -2560 <= r[0] and r[2] <= 0 and 0 <= r[1] and r[3] <= 1440
        if not ok and not icon:
            outside += 1
        if cls == 'ConsoleWindowClass':
            cons += 1
        log('NEW visible pid %d %s class %s title %r rect %s iconic %d in_display2 %d' % (pid, name, cls, title, r, icon, ok))
    g = u.GetForegroundWindow()
    if g != fg:
        fgc += 1
        log('FG change %s -> %s %s' % (fg, g, info(g)[1:4] if g else ''))
        fg = g
    time.sleep(0.015)
log('FG_CHANGES %d NEW_WINDOWS %d OUTSIDE_DISPLAY2 %d CONSOLES %d GPU max %s mean %s' % (
    fgc, newc, outside, cons, max(gpu) if gpu else '-', round(sum(gpu) / len(gpu), 1) if gpu else '-'))
