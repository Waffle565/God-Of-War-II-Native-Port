# eenat-L00 (2026-12-24): the helper of port/hw/build_lock.sh (generic form of port/comb10/lowprio.ps1). While the marker
# file exists, every 5 s:
# - cl / link / MSBuild / cmake / ninja / mspdbsrv / VBCSCompiler at BelowNormal (never raised; Idle stays Idle);
# - larp.exe running or Windows free RAM < 5 GB: NtSuspendProcess on cl / link / MSBuild / ninja / cmake (the build
#   tree), resumed when larp.exe is gone and free RAM >= 5 GB again; every pause / resume logged in <PeakLog>.susp;
# - the peak summed working set of those processes into <PeakLog> ("peak build RAM x GB at hh:mm:ss").
# - a game runner alive (ps2EntryRunner.exe, fc10 / pc_lock): every build process Idle, and the cl.exe beyond the cap
#   (oldest kept; 5 = 4 threads + driver for the heavy slot, 2 = 1 + driver for the light slot, summed when both are
#   held) suspended until the runner is gone; done by the heavy guard while build.lock exists, else by the light one;
#   logged in <PeakLog>.susp.
# At the end (marker removed) every process it suspended is resumed.
param([string]$Marker, [string]$PeakLog, [string]$Class = 'heavy', [string]$LockDir = '')
Add-Type -Namespace BL -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);'
$peak = 0; $susp = @{}; $gsusp = @{}
$names = 'MSBuild','cl','link','cmake','ninja','mspdbsrv','VBCSCompiler'
$tree = 'MSBuild','cl','link','cmake','ninja'
while (Test-Path $Marker) {
  $game = [bool](Get-Process -Name ps2EntryRunner -ErrorAction SilentlyContinue)
  Get-Process -Name $names -ErrorAction SilentlyContinue | ForEach-Object {
    try {
      if ($game) { if ($_.PriorityClass -ne 'Idle') { $_.PriorityClass = 'Idle' } }
      elseif ($_.PriorityClass -ne 'BelowNormal' -and $_.PriorityClass -ne 'Idle') { $_.PriorityClass = 'BelowNormal' }
    } catch {} }
  $heavyHeld = $LockDir -and (Test-Path (Join-Path $LockDir 'build.lock'))
  $lightHeld = $LockDir -and (Test-Path (Join-Path $LockDir 'build.light.lock'))
  $capOwner = ($Class -eq 'heavy') -or (-not $heavyHeld)
  if ($capOwner) {
    if ($game) {
      $cap = 0; if ($heavyHeld) { $cap += 5 }; if ($lightHeld) { $cap += 2 }; if ($cap -eq 0) { $cap = 2 }
      $cls = @(Get-Process -Name cl -ErrorAction SilentlyContinue | Sort-Object StartTime)
      $run = @($cls | Where-Object { -not $gsusp.ContainsKey($_.Id) })
      if ($run.Count -gt $cap) {
        $run | Select-Object -Skip $cap | ForEach-Object { try { [void][BL.Nt]::NtSuspendProcess($_.Handle); $gsusp[$_.Id] = $_ } catch {} }
        if ($PeakLog) { "runner: cl capped at {0}, suspended {1} at {2}" -f $cap, ($gsusp.Keys -join ','), (Get-Date -Format HH:mm:ss) | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
      } elseif ($run.Count -lt $cap -and $gsusp.Count -gt 0) {
        $free1 = $cap - $run.Count
        @($gsusp.Values | Sort-Object StartTime | Select-Object -First $free1) | ForEach-Object { try { [void][BL.Nt]::NtResumeProcess($_.Handle) } catch {}; $gsusp.Remove($_.Id) }
      }
    } elseif ($gsusp.Count -gt 0) {
      foreach ($p in $gsusp.Values) { try { [void][BL.Nt]::NtResumeProcess($p.Handle) } catch {} }
      if ($PeakLog) { "runner gone: resumed at {0}" -f (Get-Date -Format HH:mm:ss) | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
      $gsusp = @{}
    }
  }
  foreach ($k in @($gsusp.Keys)) { if (-not (Get-Process -Id $k -ErrorAction SilentlyContinue)) { $gsusp.Remove($k) } }
  $ws = (Get-Process -Name $names -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum
  if ($ws -gt $peak) { $peak = $ws; if ($PeakLog) { "peak build RAM {0:N2} GB at {1}" -f ($peak / 1GB), (Get-Date -Format HH:mm:ss) | Out-File -Encoding utf8 $PeakLog } }
  $free = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB
  $larp = [bool](Get-Process -Name larp -ErrorAction SilentlyContinue)
  if ($larp -or $free -lt 5) {
    Get-Process -Name $tree -ErrorAction SilentlyContinue | Where-Object { -not $susp.ContainsKey($_.Id) } | ForEach-Object {
      try { [void][BL.Nt]::NtSuspendProcess($_.Handle); $susp[$_.Id] = $_ } catch {} }
    if ($PeakLog -and $susp.Count -gt 0) { "suspended {0} at {1} (free {2:N1} GB, larp {3})" -f ($susp.Keys -join ','), (Get-Date -Format HH:mm:ss), $free, $larp | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
  } elseif ($susp.Count -gt 0) {
    foreach ($p in $susp.Values) { try { [void][BL.Nt]::NtResumeProcess($p.Handle) } catch {} }
foreach ($p in $gsusp.Values) { try { [void][BL.Nt]::NtResumeProcess($p.Handle) } catch {} }
    if ($PeakLog) { "resumed at {0} (free {1:N1} GB)" -f (Get-Date -Format HH:mm:ss), $free | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
    $susp = @{}
  }
  Start-Sleep -Seconds 5
}
foreach ($p in $susp.Values) { try { [void][BL.Nt]::NtResumeProcess($p.Handle) } catch {} }
foreach ($p in $gsusp.Values) { try { [void][BL.Nt]::NtResumeProcess($p.Handle) } catch {} }
