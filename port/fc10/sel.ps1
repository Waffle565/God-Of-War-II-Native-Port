# gow2-fc10: the processes of the comb10 full suite (dot-sourced by pause / resume / stop.ps1): every process whose
# command line is port/fc10/run.sh, port/fc10/lowprio.ps1, the fullcheck.py call that ends in " fc10", or the pc_lock
# bash / run_port.sh with a port/fc10/fc/runs path, or whose exe is port/fullcheck/bin_fc10\ps2EntryRunner.exe, plus all
# their Windows descendants (sleep, powershell RAM probes, PCSX2 via pcsx2seq.py). Never the caller, never the watcher
# (fc10.py watch) or pause / resume / stop / sel.ps1 themselves.
function Get-Fc10Procs {
  $all = @(Get-CimInstance Win32_Process)
  $skip = 'pause\.ps1|resume\.ps1|stop\.ps1|sel\.ps1|fc10\.py"? watch|fc10\.py watch'
  $roots = @($all | Where-Object { $_.ProcessId -ne $PID -and (
      (($_.CommandLine -match 'port[/\\]fc10[/\\]run\.sh|fc10[/\\]lowprio\.ps1|fc10[/\\]fc[/\\]runs|fullcheck\.py run .* fc10\s*$') -and ($_.CommandLine -notmatch $skip)) -or
      ($_.ExecutablePath -like '*\port\fullcheck\bin_fc10\ps2EntryRunner.exe')) })
  $ids = @{}; foreach ($r in $roots) { $ids[[int]$r.ProcessId] = $r }
  $grow = $true
  while ($grow) {
    $grow = $false
    foreach ($p in $all) {
      if (-not $ids.ContainsKey([int]$p.ProcessId) -and $ids.ContainsKey([int]$p.ParentProcessId) -and $p.ProcessId -ne $PID -and
          ($p.CommandLine -notmatch $skip)) { $ids[[int]$p.ProcessId] = $p; $grow = $true }
    }
  }
  $ids.Values | Sort-Object ProcessId
}
Add-Type -Namespace Fc10 -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);' -ErrorAction SilentlyContinue
$Fc10Dir = $PSScriptRoot
