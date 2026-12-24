# eenat-L00 (2026-12-24): the helper of port/hw/build_lock.sh (generic form of port/comb10/lowprio.ps1). While the marker
# file exists, every 5 s:
# - cl / link / MSBuild / cmake / ninja / mspdbsrv / VBCSCompiler at BelowNormal (never raised; Idle stays Idle);
# - larp.exe running or Windows free RAM < 5 GB: NtSuspendProcess on cl / link / MSBuild / ninja / cmake (the build
#   tree), resumed when larp.exe is gone and free RAM >= 5 GB again; every pause / resume logged in <PeakLog>.susp;
# - the peak summed working set of those processes into <PeakLog> ("peak build RAM x GB at hh:mm:ss").
# At the end (marker removed) every process it suspended is resumed.
param([string]$Marker, [string]$PeakLog)
Add-Type -Namespace BL -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);'
$peak = 0; $susp = @{}
$names = 'MSBuild','cl','link','cmake','ninja','mspdbsrv','VBCSCompiler'
$tree = 'MSBuild','cl','link','cmake','ninja'
while (Test-Path $Marker) {
  Get-Process -Name $names -ErrorAction SilentlyContinue | ForEach-Object {
    try { if ($_.PriorityClass -ne 'BelowNormal' -and $_.PriorityClass -ne 'Idle') { $_.PriorityClass = 'BelowNormal' } } catch {} }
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
    if ($PeakLog) { "resumed at {0} (free {1:N1} GB)" -f (Get-Date -Format HH:mm:ss), $free | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
    $susp = @{}
  }
  Start-Sleep -Seconds 5
}
foreach ($p in $susp.Values) { try { [void][BL.Nt]::NtResumeProcess($p.Handle) } catch {} }
