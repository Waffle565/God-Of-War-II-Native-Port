# gow2-fc10 (coordinator 2026-12-23): while the user's game larp.exe runs, the comb10 suite is paused at once (pause.ps1);
# it is resumed (resume.ps1) only after larp.exe has been gone for 5 min, and only if this guard paused it (guard_paused.txt;
# a manager pause = paused.txt without it is left alone). Checks every 10 s; idle while the suite is not running (no run.on).
# Ends after FC10_DONE / FC10_STOPPED in progress.txt or GATE_TIMEOUT in gate.out. Log port/fc10/larpguard.log.
$d = $PSScriptRoot; $gp = Join-Path $d 'guard_paused.txt'; $lg = Join-Path $d 'larpguard.log'; $gone = $null
function Log($m) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $m" | Out-File -Append -Encoding ascii $lg }
Log "guard start pid $PID"
while ($true) {
  $prog = Join-Path $d 'progress.txt'; $gate = Join-Path $d 'gate.out'
  if (((Test-Path $prog) -and (Select-String -Quiet -Path $prog -Pattern 'FC10_(DONE|STOPPED)')) -or
      ((Test-Path $gate) -and (Select-String -Quiet -Path $gate -Pattern 'GATE_TIMEOUT'))) {
    if (Test-Path $gp) { & (Join-Path $d 'resume.ps1') | Out-Null; Remove-Item $gp -ErrorAction SilentlyContinue }
    Log "guard end"; break }
  $larp = [bool](Get-Process -Name larp -ErrorAction SilentlyContinue)
  if ($larp) {
    $gone = $null
    if ((Test-Path (Join-Path $d 'run.on')) -and -not (Test-Path $gp) -and -not (Test-Path (Join-Path $d 'paused.txt'))) {
      $o = & (Join-Path $d 'pause.ps1') | Out-String; "larp" | Out-File -Encoding ascii $gp; Log "larp.exe running: paused ($($o.Trim() -replace '\s+',' '))" }
  } elseif (Test-Path $gp) {
    if (-not $gone) { $gone = Get-Date; Log "larp.exe gone, resume in 5 min" }
    elseif (((Get-Date) - $gone).TotalSeconds -ge 300) {
      $o = & (Join-Path $d 'resume.ps1') | Out-String; Remove-Item $gp -ErrorAction SilentlyContinue; $gone = $null; Log "resumed ($($o.Trim()))" }
  }
  Start-Sleep -Seconds 10
}
