# gow2-trim2: while port/trim/pcq is running (marker file), every 3 s: if the user's game larp.exe runs, recreate the hold
# file and suspend (NtSuspendProcess) every process of the trim PC queue (command line with port/trim, trim/bin, bin_trim,
# tr_tee_, c4tr; never the agent's own tool shells), then exit; the suspended PIDs go to port/trim/larp_suspended.txt
# (resume: port/trim/larpresume.ps1).
param([string]$Root)
Add-Type -Namespace W -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);'
$marker = Join-Path $Root 'port/trim/lowprio.on'
while (Test-Path $marker) {
  if (Get-Process -Name larp -ErrorAction SilentlyContinue) {
    New-Item -ItemType File -Force (Join-Path $Root 'port/trim/pcq.hold') | Out-Null
    $ids = @()
    Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine -notmatch 'shell-snapshots|larpguard' -and ($_.CommandLine -match 'port[/\\]trim|trim[/\\]bin|bin_trim|tr_tee_|c4tr|gapseq|lrun\.py|checks\.sh' -or ($_.Name -eq 'ps2EntryRunner.exe' -and $_.ExecutablePath -like '*trim*')) } | ForEach-Object {
      try { $p = Get-Process -Id $_.ProcessId -ErrorAction Stop; [void][W.Nt]::NtSuspendProcess($p.Handle); $ids += $_.ProcessId } catch {}
    }
    "{0} larp.exe seen: hold file set, suspended {1}" -f (Get-Date -Format HH:mm:ss), ($ids -join ',') | Out-File -Encoding utf8 (Join-Path $Root 'port/trim/larp_suspended.txt')
    exit
  }
  Start-Sleep -Seconds 3
}
