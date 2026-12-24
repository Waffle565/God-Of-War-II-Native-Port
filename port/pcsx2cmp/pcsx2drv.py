"""Drive the private PCSX2 copy (port/pcsx2cmp/pcsx2, reference oracle only) without focus.

Library + CLI used by the comparison scripts (docs/pcsx2-compare.md):
  - start(): boots the GoW II USA ISO minimized / not activated (-batch -nogui), returns the Popen;
  - key(name, hold): posts WM_KEYDOWN / WM_KEYUP to every window of that PID (no focus needed);
  - pine: EE memory read / write through PINE (slot 28012 in inis/PCSX2.ini);
  - shot(out): F8 = PCSX2's Screenshot hotkey (internal resolution, uncorrected), waits for the new PNG in snaps/;
  - stop(): kills only the PID we started (whole tree).
Nothing from PCSX2 goes into the port: it is only an external picture reference.
"""
import ctypes
import ctypes.wintypes as wt
import glob
import os
import shutil
import socket
import struct
import subprocess
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PCSX2 = os.path.join(HERE, 'pcsx2')
EXE = os.path.join(PCSX2, 'pcsx2-qt.exe')
ISO = r'D:\Claude Archive\GoW-Archive\gamedata\gow2\iso\God of War II (USA).iso'
PINE_PORT = 28012

user32 = ctypes.WinDLL('user32', use_last_error=True)
EnumProc = ctypes.WINFUNCTYPE(wt.BOOL, wt.HWND, wt.LPARAM)
user32.EnumWindows.argtypes = [EnumProc, wt.LPARAM]
user32.EnumChildWindows.argtypes = [wt.HWND, EnumProc, wt.LPARAM]
user32.GetWindowThreadProcessId.argtypes = [wt.HWND, ctypes.POINTER(wt.DWORD)]
user32.PostMessageW.argtypes = [wt.HWND, wt.UINT, wt.WPARAM, wt.LPARAM]
user32.ShowWindow.argtypes = [wt.HWND, ctypes.c_int]
user32.IsWindowVisible.argtypes = [wt.HWND]
user32.GetForegroundWindow.restype = wt.HWND
user32.SetWindowPos.argtypes = [wt.HWND, wt.HWND, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, wt.UINT]
user32.LockSetForegroundWindow.argtypes = [wt.UINT]

# name -> (vk, scan, extended)
KEYS = {
    'x': (0x4B, 0x25, 0), 'circle': (0x4C, 0x26, 0), 'square': (0x4A, 0x24, 0), 'triangle': (0x49, 0x17, 0),
    'start': (0x0D, 0x1C, 0), 'select': (0x08, 0x0E, 0), 'r1': (0x4F, 0x18, 0), 'l1': (0x55, 0x16, 0),
    'lup': (0x57, 0x11, 0), 'ldown': (0x53, 0x1F, 0), 'lleft': (0x41, 0x1E, 0), 'lright': (0x44, 0x20, 0),
    'up': (0x26, 0x48, 1), 'down': (0x28, 0x50, 1), 'left': (0x25, 0x4B, 1), 'right': (0x27, 0x4D, 1),
    'F8': (0x77, 0x42, 0), 'F9': (0x78, 0x43, 0), 'F6': (0x75, 0x40, 0), 'P': (0x50, 0x19, 0),
}


def windows(pid, top_only=False):
    out = []

    def child(h, _):
        out.append(h)
        return True

    def top(h, _):
        p = wt.DWORD()
        user32.GetWindowThreadProcessId(h, ctypes.byref(p))
        if p.value == pid:
            out.append(h)
            if not top_only:
                user32.EnumChildWindows(h, EnumProc(child), 0)
        return True

    user32.EnumWindows(EnumProc(top), 0)
    return out


def descendants(pid):
    """PIDs of pid's process tree (wmic-free: via PowerShell CIM)."""
    r = subprocess.run(['powershell', '-NoProfile', '-c',
                        'Get-CimInstance Win32_Process | ForEach-Object { "$($_.ProcessId) $($_.ParentProcessId)" }'],
                       capture_output=True, text=True)
    kids = {}
    for line in r.stdout.split():
        pass
    pairs = [tuple(map(int, l.split())) for l in r.stdout.splitlines() if l.strip()]
    for c, p in pairs:
        kids.setdefault(p, []).append(c)
    todo, seen = [pid], []
    while todo:
        q = todo.pop()
        seen.append(q)
        todo += kids.get(q, [])
    return seen


class Pine:
    def __init__(self, port=PINE_PORT):
        self.sock = socket.create_connection(('127.0.0.1', port), timeout=5)

    def _call(self, opcode, payload=b''):
        self.sock.sendall(struct.pack('<IB', 5 + len(payload), opcode) + payload)
        size, result = struct.unpack('<IB', self._recv(5))
        body = self._recv(size - 5)
        if result != 0:
            raise RuntimeError(f'PINE opcode {opcode} failed')
        return body

    def _recv(self, n):
        data = b''
        while len(data) < n:
            chunk = self.sock.recv(n - len(data))
            if not chunk:
                raise ConnectionError('PINE closed')
            data += chunk
        return data

    def read32(self, a):
        return struct.unpack('<I', self._call(2, struct.pack('<I', a)))[0]

    def write32(self, a, v):
        self._call(6, struct.pack('<II', a, v))

    def status(self):
        return ['running', 'paused', 'shutdown'][struct.unpack('<I', self._call(15))[0]]


# gow2-fc10 (user 2026-12-24): GOW_WINDOW_DISPLAY2=1 (exported by port/hw/pc_lock.sh): PCSX2's windows only on the second
# monitor \\.\DISPLAY2 (X -2560..-1, Y 0..1439), never on the main screen, never activated. PCSX2 is created suspended
# with wShowWindow = SW_HIDE (Qt's first ShowWindow becomes a hide) and STARTF_USEPOSITION on DISPLAY2; an out-of-context
# WinEvent hook on its pid (installed before it runs) moves every top-level window onto DISPLAY2 at creation / show /
# move (SWP_NOACTIVATE); minimize() shows a window still hidden there with SW_SHOWNOACTIVATE. inis/PCSX2.ini [UI]
# DisplayWindowGeometry (Qt saveGeometry v3) also points at DISPLAY2.
D2 = (-2560, 0, 0, 1440)
WinEventProc = ctypes.WINFUNCTYPE(None, wt.HANDLE, wt.DWORD, wt.HWND, wt.LONG, wt.LONG, wt.DWORD, wt.DWORD)
user32.SetWinEventHook.restype = wt.HANDLE
user32.SetWinEventHook.argtypes = [wt.DWORD, wt.DWORD, wt.HMODULE, WinEventProc, wt.DWORD, wt.DWORD, wt.DWORD]
user32.GetAncestor.argtypes = [wt.HWND, wt.UINT]
user32.GetAncestor.restype = wt.HWND
user32.GetWindowRect.argtypes = [wt.HWND, ctypes.POINTER(wt.RECT)]
user32.GetWindow.argtypes = [wt.HWND, wt.UINT]
user32.GetWindow.restype = wt.HWND


def display2_on():
    return os.environ.get('GOW_WINDOW_DISPLAY2') == '1'


def qt_geometry(x, y, w, h):
    """Qt QWidget::saveGeometry() v3 blob (base64): frame at x, y, client w x h (title bar ~31 px, border 8 px)."""
    import base64

    def rect(l, t, r, b):
        return struct.pack('>iiii', l, t, r, b)
    normal = rect(x + 8, y + 31, x + 8 + w - 1, y + 31 + h - 1)
    frame = rect(x, y, x + w + 15, y + h + 38)
    blob = struct.pack('>IHH', 0x1D9D0CB, 3, 0) + frame + normal + struct.pack('>iBBi', 1, 0, 0, D2[2] - D2[0]) + rect(D2[0], D2[1], D2[2] - 1, D2[3] - 1)
    return base64.b64encode(blob).decode()


def ini_display2(path=None):
    """[UI] DisplayWindowGeometry on DISPLAY2 in PCSX2.ini (rewritten only when different)."""
    path = path or os.path.join(PCSX2, 'inis', 'PCSX2.ini')
    s = open(path, newline='').read()
    nl = '\r\n' if '\r\n' in s else '\n'
    g = 'DisplayWindowGeometry = ' + qt_geometry(D2[0] + 40, D2[1] + 40, 1280, 720)
    if g in s:
        return
    lines = [l for l in s.split(nl) if not l.startswith('DisplayWindowGeometry =')]
    lines.insert(lines.index('[UI]') + 1, g)
    open(path, 'w', newline='').write(nl.join(lines))


def in_d2(h):
    r = wt.RECT()
    user32.GetWindowRect(h, ctypes.byref(r))
    return D2[0] <= r.left and r.right <= D2[2] and D2[1] <= r.top and r.bottom <= D2[3], r


class Display2Hook:
    """WinEvent hook thread on PCSX2's pid: its top-level windows onto DISPLAY2 at creation / show / move."""

    def __init__(self, pid, log=print):
        import threading
        self.pid, self.log, self.moves = pid, log, 0
        self.ready = threading.Event()
        threading.Thread(target=self.run, daemon=True).start()
        self.ready.wait(3)

    def place(self, h):
        ok, r = in_d2(h)
        if ok:
            return False
        w, hh = min(r.right - r.left, D2[2] - D2[0] - 80), min(r.bottom - r.top, D2[3] - D2[1] - 80)
        user32.SetWindowPos(h, 0, D2[0] + 40, D2[1] + 40, max(w, 1), max(hh, 1), 0x0004 | 0x0010 | 0x0200)
        self.moves += 1
        return True

    def run(self):
        def cb(hook, ev, h, obj, child, tid, t):
            if obj == 0 and child == 0 and h and user32.GetAncestor(h, 2) == h:
                self.place(h)
        self.cbref = WinEventProc(cb)
        # EVENT_OBJECT_CREATE 0x8000 .. SHOW 0x8002, LOCATIONCHANGE 0x800B; WINEVENT_OUTOFCONTEXT 0
        self.h1 = user32.SetWinEventHook(0x8000, 0x8002, None, self.cbref, self.pid, 0, 0)
        self.h2 = user32.SetWinEventHook(0x800B, 0x800B, None, self.cbref, self.pid, 0, 0)
        self.ready.set()
        msg = wt.MSG()
        while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            user32.TranslateMessage(ctypes.byref(msg))
            user32.DispatchMessageW(ctypes.byref(msg))

    def show_hidden(self):
        """Titled, unowned top-level windows still hidden by the SW_HIDE start: placed, then shown without activation."""
        for h in windows(self.pid, top_only=True):
            if (not user32.IsWindowVisible(h) and user32.GetWindowTextLengthW(h) > 0
                    and not user32.GetWindow(h, 4)):  # GW_OWNER
                self.place(h)
                user32.ShowWindow(h, 4)  # SW_SHOWNOACTIVATE


class Pcsx2:
    def __init__(self, log=print):
        self.proc = None
        self.pine = None
        self.log = log
        self.t0 = time.time()

    def start(self, iso=ISO, extra=()):
        si = subprocess.STARTUPINFO()
        si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        si.wShowWindow = 4  # SW_SHOWNOACTIVATE (a minimized PCSX2 ignores posted keys and takes no screenshots)
        # no focus stealing: lock SetForegroundWindow for every process while PCSX2 opens its windows, then keep its
        # visible top-level windows at the bottom of the z-order (never minimized, never activated)
        self.fg = user32.GetForegroundWindow()
        user32.LockSetForegroundWindow(1)
        self.d2 = None
        if display2_on():
            si.wShowWindow = 0  # SW_HIDE (see Display2Hook)
            si.dwFlags |= 0x4  # STARTF_USEPOSITION
            si.dwX, si.dwY = D2[0] + 40, D2[1] + 40
            try:
                ini_display2()
            except (OSError, ValueError) as e:
                self.log(f'display2 ini: {e}')
        self.proc = subprocess.Popen([EXE, '-batch', '-nogui', *extra, '--', iso], cwd=PCSX2, startupinfo=si,
                                     creationflags=0x4 if display2_on() else 0)  # CREATE_SUSPENDED: hook before it runs
        if display2_on():
            self.d2 = Display2Hook(self.proc.pid, self.log)
            ctypes.windll.ntdll.NtResumeProcess(ctypes.c_void_p(int(self.proc._handle)))
        self.t0 = time.time()
        self.log(f'pcsx2 pid {self.proc.pid}')
        # keep every top-level window minimized and not activated
        for _ in range(40):
            time.sleep(0.5)
            self.minimize()
            try:
                self.pine = Pine()
                break
            except OSError:
                pass
        if self.d2:  # Qt may show its display window after PINE is up: keep placing / showing it for 10 s
            for _ in range(20):
                time.sleep(0.5)
                self.minimize()
        return self.proc

    def minimize(self):
        """Move PCSX2's visible windows off screen without activating them (name kept from the first version)."""
        if not self.proc:
            return
        if getattr(self, 'd2', None):  # GOW_WINDOW_DISPLAY2=1: kept on DISPLAY2 instead of x -3000
            self.d2.show_hidden()
            for h in windows(self.proc.pid, top_only=True):
                if user32.IsWindowVisible(h):
                    self.d2.place(h)
            if user32.GetForegroundWindow() in windows(self.proc.pid, top_only=True):
                self.log('WARNING: PCSX2 took the foreground')
            return
        for h in windows(self.proc.pid, top_only=True):
            if user32.IsWindowVisible(h):
                # off screen, z-order and activation untouched (HWND_BOTTOM made Qt drop the posted keys)
                user32.SetWindowPos(h, 0, -3000, 40, 0, 0, 0x0001 | 0x0004 | 0x0010)  # NOSIZE|NOZORDER|NOACTIVATE
        fg = user32.GetForegroundWindow()
        if fg in windows(self.proc.pid, top_only=True):
            self.log('WARNING: PCSX2 took the foreground')

    def key(self, name, hold=0.25):
        vk, scan, ext = KEYS[name]
        hs = windows(self.proc.pid)
        lp = 1 | (scan << 16) | (ext << 24)
        for h in hs:
            user32.PostMessageW(h, 0x100, vk, lp)
        time.sleep(hold)
        for h in hs:
            user32.PostMessageW(h, 0x101, vk, lp | 0xC0000000)
        time.sleep(0.05)

    def state(self):
        return self.pine.read32(0x2D8EC0)

    def wait_state(self, states, timeout):
        end = time.time() + timeout
        while time.time() < end:
            try:
                s = self.state()
                if s in states:
                    return s
            except Exception:
                pass
            time.sleep(0.2)
        return None

    def shot(self, out, timeout=10):
        before = set(glob.glob(os.path.join(PCSX2, 'snaps', '**', '*.png'), recursive=True))
        self.key('F8', 0.1)
        end = time.time() + timeout
        while time.time() < end:
            new = set(glob.glob(os.path.join(PCSX2, 'snaps', '**', '*.png'), recursive=True)) - before
            if new:
                f = sorted(new)[0]
                os.makedirs(os.path.dirname(out), exist_ok=True)
                for _ in range(50):  # written by a worker thread: wait until it is closed
                    time.sleep(0.3)
                    try:
                        shutil.move(f, out)
                        break
                    except PermissionError:
                        pass
                self.log(f'shot {out}')
                return out
            time.sleep(0.2)
        self.log(f'shot FAILED {out}')
        return None

    def stop(self):
        if self.proc and self.proc.poll() is None:
            for p in reversed(descendants(self.proc.pid)):
                subprocess.run(['taskkill', '/PID', str(p), '/F'], capture_output=True)
        self.proc = None
        user32.LockSetForegroundWindow(2)


if __name__ == '__main__':
    import sys
    p = Pcsx2()
    p.start()
    try:
        secs = float(sys.argv[1]) if len(sys.argv) > 1 else 40
        end = time.time() + secs
        while time.time() < end:
            time.sleep(5)
            try:
                print(f't={time.time() - p.t0:.0f} state={p.state()} status={p.pine.status()} fg={user32.GetForegroundWindow()}')
            except Exception as e:
                print('pine', e)
        p.shot(os.path.join(HERE, 'runs', 'smoke', 'title.png'))
    finally:
        p.stop()
