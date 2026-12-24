# gow2-trim2: resume the PIDs larpguard.ps1 suspended (port/trim/larp_suspended.txt)
param([string]$Root)
Add-Type -Namespace W -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);'
$l = Get-Content (Join-Path $Root 'port/trim/larp_suspended.txt') | Select-Object -Last 1
($l -replace '.*suspended ', '').Split(',') | Where-Object { $_ } | ForEach-Object { try { [void][W.Nt]::NtResumeProcess((Get-Process -Id ([int]$_)).Handle) } catch {} }
