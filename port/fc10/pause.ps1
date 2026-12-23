# gow2-fc10: pause the comb10 full suite at once: NtSuspendProcess on every suite process (sel.ps1), list in paused.txt,
# "pause <epoch>" in pause.log (run.sh redoes the item that was running). Second pause while paused: refused.
. "$PSScriptRoot\sel.ps1"
$pf = Join-Path $Fc10Dir 'paused.txt'
if (Test-Path $pf) { "already paused (paused.txt): run resume.ps1 first"; exit 1 }
$ps = @(Get-Fc10Procs)
if ($ps.Count -eq 0) { "no suite process found"; exit 1 }
"pause $([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File -Append -Encoding ascii (Join-Path $Fc10Dir 'pause.log')
$done = @()
foreach ($p in $ps) {
  try { $h = [System.Diagnostics.Process]::GetProcessById([int]$p.ProcessId); $rc = [Fc10.Nt]::NtSuspendProcess($h.Handle)
        if ($rc -eq 0) { $done += $p.ProcessId; "suspended $($p.ProcessId) $($p.Name)" } else { "suspend $($p.ProcessId) rc $rc" } } catch { "suspend $($p.ProcessId) failed: $_" }
}
$done | Out-File -Encoding ascii $pf
"paused $($done.Count) processes"
