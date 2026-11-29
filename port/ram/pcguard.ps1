# gow2-ram: suspend (NtSuspendProcess) / resume this build's cl.exe / link.exe / MSBuild.exe (command line or parent
# chain). usage: pcguard.ps1 <root windows pid> suspend|resume  (every descendant of the root pid)
param([int]$root, [string]$op)
Add-Type -Namespace W -Name N -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);'
$all = Get-CimInstance Win32_Process
$ids = @{}
$ids[$root] = 1
$changed = $true
while ($changed) { $changed = $false; foreach ($p in $all) { if ($ids.ContainsKey($p.ParentProcessId) -and -not $ids.ContainsKey($p.ProcessId)) { $ids[$p.ProcessId] = 1; $changed = $true } } }
foreach ($id in @($ids.Keys | Where-Object { $_ -ne $root })) {
  try { $h = (Get-Process -Id $id -ErrorAction Stop).Handle; if ($op -eq "suspend") { [W.N]::NtSuspendProcess($h) | Out-Null } else { [W.N]::NtResumeProcess($h) | Out-Null } } catch {}
}
"$op $($ids.Count)"
