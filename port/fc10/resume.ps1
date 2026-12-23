# gow2-fc10: resume the comb10 full suite: NtResumeProcess on the pids in paused.txt (and on any suite process found
# now, harmless when not suspended), then paused.txt is removed.
. "$PSScriptRoot\sel.ps1"
$pf = Join-Path $Fc10Dir 'paused.txt'
$want = @(); if (Test-Path $pf) { $want = @(Get-Content $pf | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ }) }
$want = @($want + @(Get-Fc10Procs | ForEach-Object { [int]$_.ProcessId }) | Sort-Object -Unique)
$n = 0
foreach ($id in $want) {
  try { $h = [System.Diagnostics.Process]::GetProcessById($id); if ([Fc10.Nt]::NtResumeProcess($h.Handle) -eq 0) { $n++ } } catch {}
}
Remove-Item -ErrorAction SilentlyContinue $pf
"resume $([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File -Append -Encoding ascii (Join-Path $Fc10Dir 'pause.log')
"resumed $n processes"
