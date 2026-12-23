# gow2-trim2: copy of port/comb10/lowprio.ps1 (ps2EntryRunner filter -> *trim*)
# gow2-comb10: (-PeakLog <file>: the peak summed working set of the build processes incl. mspdbsrv / link) while the given bash-side marker file exists, every 10 s set MSBuild / cl / link / cmake / ps2EntryRunner
# processes (ps2EntryRunner only from a comb10 folder) to BelowNormal (coordinator rule 2026-12-23: heavy PC jobs at low priority).
param([string]$Marker, [string]$PeakLog)
$peak = 0
# (PC manager 2026-12-23) Windows free RAM < 5 GB: suspend the running cl / link (NtSuspendProcess) until it is >= 5 GB again
Add-Type -Namespace W -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);'
$susp = @{}
while (Test-Path $Marker) {
  Get-Process -Name MSBuild,cl,link,cmake,ps2EntryRunner,VBCSCompiler -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'ps2EntryRunner' -or $_.Path -like '*trim*' } | ForEach-Object { try { if ($_.PriorityClass -ne 'BelowNormal' -and $_.PriorityClass -ne 'Idle') { $_.PriorityClass = 'BelowNormal' } } catch {} }
  $ws = (Get-Process -Name MSBuild,cl,link,mspdbsrv,cmake,VBCSCompiler -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum
  if ($ws -gt $peak) { $peak = $ws; if ($PeakLog) { "peak build RAM {0:N2} GB at {1}" -f ($peak / 1GB), (Get-Date -Format HH:mm:ss) | Out-File -Encoding utf8 $PeakLog } }
  $free = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB
  if ($free -lt 5) {
    Get-Process -Name cl,link -ErrorAction SilentlyContinue | Where-Object { -not $susp.ContainsKey($_.Id) } | ForEach-Object { [void][W.Nt]::NtSuspendProcess($_.Handle); $susp[$_.Id] = $_ }
    if ($PeakLog) { "suspended {0} at {1} (free {2:N1} GB)" -f ($susp.Keys -join ','), (Get-Date -Format HH:mm:ss), $free | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
  } elseif ($susp.Count -gt 0) {
    foreach ($p in $susp.Values) { try { [void][W.Nt]::NtResumeProcess($p.Handle) } catch {} }
    if ($PeakLog) { "resumed at {0} (free {1:N1} GB)" -f (Get-Date -Format HH:mm:ss), $free | Out-File -Append -Encoding utf8 ($PeakLog + '.susp') }
    $susp = @{}
  }
  Start-Sleep -Seconds 5
}
foreach ($p in $susp.Values) { try { [void][W.Nt]::NtResumeProcess($p.Handle) } catch {} }
