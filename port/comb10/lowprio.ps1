# gow2-comb10: (-PeakLog <file>: the peak summed working set of the build processes incl. mspdbsrv / link) while the given bash-side marker file exists, every 10 s set MSBuild / cl / link / cmake / ps2EntryRunner
# processes (ps2EntryRunner only from a comb10 folder) to BelowNormal (coordinator rule 2026-12-23: heavy PC jobs at low priority).
param([string]$Marker, [string]$PeakLog)
$peak = 0
while (Test-Path $Marker) {
  Get-Process -Name MSBuild,cl,link,cmake,ps2EntryRunner,VBCSCompiler -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'ps2EntryRunner' -or $_.Path -like '*comb10*' } | ForEach-Object { try { if ($_.PriorityClass -ne 'BelowNormal' -and $_.PriorityClass -ne 'Idle') { $_.PriorityClass = 'BelowNormal' } } catch {} }
  $ws = (Get-Process -Name MSBuild,cl,link,mspdbsrv,cmake,VBCSCompiler -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum
  if ($ws -gt $peak) { $peak = $ws; if ($PeakLog) { "peak build RAM {0:N2} GB at {1}" -f ($peak / 1GB), (Get-Date -Format HH:mm:ss) | Out-File -Encoding utf8 $PeakLog } }
  Start-Sleep -Seconds 5
}
