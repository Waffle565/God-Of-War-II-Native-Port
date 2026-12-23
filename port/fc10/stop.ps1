# gow2-fc10: stop the comb10 full suite now: resume (a suspended tree dies cleanly), kill every suite process tree
# (sel.ps1, taskkill /T /F), remove run.on / paused.txt, log FC10_STOPPED. The pc_lock slot file becomes stale (dead pid)
# and is cleaned by the next waiter. The state keeps every finished item: start.sh resumes (the killed item is redone).
. "$PSScriptRoot\sel.ps1"
& "$PSScriptRoot\resume.ps1" | Out-Null
$ps = @(Get-Fc10Procs)
foreach ($p in $ps) { if (Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue) { taskkill /PID $p.ProcessId /T /F 2>$null | Out-Null } }
Remove-Item -ErrorAction SilentlyContinue (Join-Path $Fc10Dir 'run.on'), (Join-Path $Fc10Dir 'paused.txt')
"$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') FC10_STOPPED (stop.ps1, $($ps.Count) processes killed)" | Out-File -Append -Encoding ascii (Join-Path $Fc10Dir 'progress.txt')
$left = @(Get-Fc10Procs); "killed $($ps.Count), left $($left.Count)"
