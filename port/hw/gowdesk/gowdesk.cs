// gowdesk (cpu2-chk, coordinator 2026-12-25; docs/pc-test-windows.md): keeps PC test runs off the user's screen.
//   gowdesk.exe run <desktop> <exe> [args...]  : runs <exe> on the separate desktop WinSta0\<desktop> (CreateDesktop, never
//       switched to = never visible), STARTUPINFO.lpDesktop, std handles and environment inherited, the child in a job
//       object with KILL_ON_JOB_CLOSE (killing gowdesk kills the run); waits and returns the child's exit code.
//   gowdesk.exe watch <seconds> <log> [stopfile] : on the user's desktop, enumerates the top-level windows every 50 ms and
//       logs every VISIBLE one that belongs to ps2EntryRunner.exe / gowdesk.exe or has "PS2-Recomp" in its title
//       ("VISIBLE <time> pid <p> <name> hwnd <h> rect .. title .."), once per (hwnd, state change); ends after <seconds>
//       or when <stopfile> exists; last line "WATCH_END samples <n> visible <v>".
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static class GowDesk
{
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr devmode, uint flags, uint access, IntPtr sa);
    [DllImport("user32.dll", SetLastError = true)] static extern bool CloseDesktop(IntPtr h);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct STARTUPINFO { public int cb; public string lpReserved, lpDesktop, lpTitle; public int dwX, dwY, dwXSize, dwYSize,
        dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags; public short wShowWindow, cbReserved2; public IntPtr lpReserved2,
        hStdInput, hStdOutput, hStdError; }
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int pid, tid; }
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env,
        string cwd, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] static extern bool SetHandleInformation(IntPtr h, uint mask, uint flags);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
    [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
    [DllImport("kernel32.dll")] static extern uint ResumeThread(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr a, string n);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr j, IntPtr p);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr j, int cls, ref JOBX info, int len);
    [StructLayout(LayoutKind.Sequential)] struct JOBB { public long a, b; public uint flags; public UIntPtr c, d; public uint e; public UIntPtr f; public uint g, h; }
    [StructLayout(LayoutKind.Sequential)] struct IOC { public ulong a, b, c, d, e, f; }
    [StructLayout(LayoutKind.Sequential)] struct JOBX { public JOBB basic; public IOC io; public UIntPtr pm, jm, ppm, pjm; }

    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);

    static string Quote(string a)
    {
        if (a.Length > 0 && a.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) return a;
        var s = new StringBuilder("\"");
        int bs = 0;
        foreach (char c in a)
        {
            if (c == '\\') { bs++; continue; }
            if (c == '"') { s.Append('\\', bs * 2 + 1); bs = 0; s.Append('"'); continue; }
            s.Append('\\', bs); bs = 0; s.Append(c);
        }
        s.Append('\\', bs * 2); s.Append('"');
        return s.ToString();
    }

    static int Run(string desk, string exe, string[] args, int from)
    {
        const uint GENERIC_ALL = 0x10000000;
        IntPtr hd = CreateDesktop(desk, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
        if (hd == IntPtr.Zero) { Console.Error.WriteLine("gowdesk: CreateDesktop failed " + Marshal.GetLastWin32Error()); return 120; }
        var cmd = new StringBuilder(Quote(exe));
        for (int i = from; i < args.Length; ++i) cmd.Append(' ').Append(Quote(args[i]));
        var si = new STARTUPINFO();
        si.cb = Marshal.SizeOf(si);
        si.lpDesktop = "WinSta0\\" + desk;
        si.dwFlags = 0x100; // STARTF_USESTDHANDLES
        si.hStdInput = GetStdHandle(-10); si.hStdOutput = GetStdHandle(-11); si.hStdError = GetStdHandle(-12);
        foreach (var h in new[] { si.hStdInput, si.hStdOutput, si.hStdError })
            if (h != IntPtr.Zero && h != new IntPtr(-1)) SetHandleInformation(h, 1, 1); // HANDLE_FLAG_INHERIT
        IntPtr job = CreateJobObject(IntPtr.Zero, null);
        var jx = new JOBX(); jx.basic.flags = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        SetInformationJobObject(job, 9, ref jx, Marshal.SizeOf(jx));
        PROCESS_INFORMATION pi;
        // CREATE_SUSPENDED | CREATE_UNICODE_ENVIRONMENT(env null = inherited) | CREATE_NO_WINDOW (console processes get no console window)
        if (!CreateProcess(null, cmd, IntPtr.Zero, IntPtr.Zero, true, 0x4 | 0x08000000, IntPtr.Zero, null, ref si, out pi))
        { Console.Error.WriteLine("gowdesk: CreateProcess failed " + Marshal.GetLastWin32Error()); CloseDesktop(hd); return 121; }
        AssignProcessToJobObject(job, pi.hProcess);
        ResumeThread(pi.hThread);
        Console.Error.WriteLine("[gowdesk] pid " + pi.pid + " on desktop WinSta0\\" + desk);
        WaitForSingleObject(pi.hProcess, 0xFFFFFFFF);
        uint code; GetExitCodeProcess(pi.hProcess, out code);
        CloseDesktop(hd);
        return (int)code;
    }

    static int Watch(int secs, string log, string stop)
    {
        var state = new Dictionary<IntPtr, string>();
        var names = new Dictionary<uint, string>();
        long samples = 0, visible = 0;
        var sw = Stopwatch.StartNew();
        using (var w = new StreamWriter(log, true) { AutoFlush = true })
        {
            w.WriteLine("WATCH_START " + DateTime.Now.ToString("HH:mm:ss.fff") + " every 50 ms for " + secs + " s");
            while (sw.Elapsed.TotalSeconds < secs && (stop == null || !File.Exists(stop)))
            {
                samples++;
                var now = new Dictionary<IntPtr, string>();
                EnumWindows((h, l) =>
                {
                    if (!IsWindowVisible(h)) return true;
                    uint pid; GetWindowThreadProcessId(h, out pid);
                    string name;
                    if (!names.TryGetValue(pid, out name))
                    {
                        try { name = Process.GetProcessById((int)pid).ProcessName; } catch { name = "?"; }
                        names[pid] = name;
                    }
                    var t = new StringBuilder(256); GetWindowText(h, t, 256);
                    string title = t.ToString();
                    if (name.Equals("ps2EntryRunner", StringComparison.OrdinalIgnoreCase) || name.Equals("gowdesk", StringComparison.OrdinalIgnoreCase) || title.Contains("PS2-Recomp"))
                    {
                        RECT r; GetWindowRect(h, out r);
                        now[h] = string.Format("pid {0} {1} hwnd {2} rect {3},{4},{5},{6} iconic {7} title {8}", pid, name, h, r.L, r.T, r.R, r.B, IsIconic(h), title);
                    }
                    return true;
                }, IntPtr.Zero);
                foreach (var kv in now)
                {
                    visible++;
                    string old;
                    if (!state.TryGetValue(kv.Key, out old) || old != kv.Value)
                        w.WriteLine("VISIBLE " + DateTime.Now.ToString("HH:mm:ss.fff") + " " + kv.Value);
                }
                state = now;
                if (samples % 200 == 0) names.Clear();
                Thread.Sleep(40);
            }
            w.WriteLine("WATCH_END " + DateTime.Now.ToString("HH:mm:ss.fff") + " samples " + samples + " visible " + visible);
        }
        return visible > 0 ? 1 : 0;
    }

    static int Main(string[] a)
    {
        if (a.Length >= 3 && a[0] == "run") return Run(a[1], a[2], a, 3);
        if (a.Length >= 3 && a[0] == "watch") return Watch(int.Parse(a[1]), a[2], a.Length > 3 ? a[3] : null);
        Console.Error.WriteLine("usage: gowdesk run <desktop> <exe> [args...] | gowdesk watch <seconds> <log> [stopfile]");
        return 2;
    }
}
