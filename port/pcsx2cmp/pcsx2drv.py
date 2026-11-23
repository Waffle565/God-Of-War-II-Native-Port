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
        self.proc = subprocess.Popen([EXE, '-batch', '-nogui', *extra, '--', iso], cwd=PCSX2, startupinfo=si)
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
        return self.proc

    def minimize(self):
        """Move PCSX2's visible windows off screen without activating them (name kept from the first version)."""
        if not self.proc:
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
