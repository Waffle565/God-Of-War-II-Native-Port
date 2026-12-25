# Watchdog for one PC game run (port/hw/pc_window_env.sh pc_window_guard): kills a runner of -ExePath whose window is
# visible on the primary monitor, or visible at all with -Hidden 1, for -Seconds; prints one line per event.
param([string]$ExePath, [int]$Seconds = 600, [int]$Hidden = 1)
Add-Type @"
using System; using System.Runtime.InteropServices;
public class GowWin { [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
public struct RECT { public int L,T,R,B; } }
"@
Add-Type -AssemblyName System.Windows.Forms
$t0 = Get-Date; $seen = $false
while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
  $pb = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  foreach ($p in @(Get-Process ps2EntryRunner -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $ExePath })) {
    $h = $p.MainWindowHandle
    if ($h -eq [IntPtr]::Zero) { continue }
    $r = New-Object GowWin+RECT; [void][GowWin]::GetWindowRect($h, [ref]$r)
    $vis = [GowWin]::IsWindowVisible($h); $onPrimary = $r.L -lt $pb.Right -and $r.R -gt $pb.Left -and $r.T -lt $pb.Bottom -and $r.B -gt $pb.Top
    if (-not $seen) { "{0:T} first window pid {1}: rect {2},{3},{4},{5} visible {6} minimized {7}" -f (Get-Date), $p.Id, $r.L, $r.T, $r.R, $r.B, $vis, [GowWin]::IsIconic($h); $seen = $true }
    if ($vis -and ($Hidden -eq 1 -or $onPrimary -or [GowWin]::IsIconic($h))) {
      Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
      "{0:T} KILLED pid {1}: window visible (rect {2},{3},{4},{5}, primary {6}, hidden wanted {7})" -f (Get-Date), $p.Id, $r.L, $r.T, $r.R, $r.B, $onPrimary, $Hidden
    }
  }
  Start-Sleep -Milliseconds 500
}
