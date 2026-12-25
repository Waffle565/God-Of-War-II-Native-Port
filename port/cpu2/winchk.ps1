# cpu2-chk: print every ps2EntryRunner window: rect, visible, minimized, foreground (window placement check)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W2 { [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r); [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
public struct RECT { public int L,T,R,B; } }
"@
Get-Process ps2EntryRunner -ErrorAction SilentlyContinue | % { $r = New-Object W2+RECT; [void][W2]::GetWindowRect($_.MainWindowHandle, [ref]$r)
  "{0} {1} rect {2},{3},{4},{5} visible={6} minimized={7} foreground={8}" -f $_.Id, $_.Path, $r.L, $r.T, $r.R, $r.B, [W2]::IsWindowVisible($_.MainWindowHandle), [W2]::IsIconic($_.MainWindowHandle), ([W2]::GetForegroundWindow() -eq $_.MainWindowHandle) }
