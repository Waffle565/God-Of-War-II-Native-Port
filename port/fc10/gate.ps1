# gow2-fc10: the coordinator's start conditions for the comb10 suite (2026-12-23). Prints "CLEAR" when all hold, else
# "BUSY <reasons>": (1) gow2-trim2's PC work finished: no process whose command line names port/trim/ or PS2Recomp-trim
# (seed / chain2 / pcbuild / pcq / lowprio), no ps2EntryRunner from a trim folder (console-session tools and builds do not count),
# no port/hw/pc_run.lock* file naming trim; (2) the disk cleanups finished: no python running d2tool.py, no disk-list /
# disk-d2 command, no robocopy / xcopy, no cp / rsync / mv to D:; (3) Windows free RAM >= 8 GB.
$why = @()
# coordinator 2026-12-23 22:0x: port/fc10/hold.req = hold the auto-start (the user's GPU use) until the coordinator lifts it
if (Test-Path "$PSScriptRoot\hold.req") { $why += "hold.req" }
# coordinator: never start while the user's game larp.exe runs (larpguard.ps1 pauses a running suite for it)
if (Get-Process -Name larp -ErrorAction SilentlyContinue) { $why += "larp.exe running" }
$all = @(Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -notmatch 'gate\.ps1' })
# coordinator 2026-12-24: trim's console-session tools (light on the PC) do not count
$con = 'sess\d*\.sh|runcon\.sh|console_hw|switch_bot|switch_mtp|switch_log|ftp|redact_run'
$t = @($all | Where-Object { $_.CommandLine -match 'port[/\\]trim[/\\]|PS2Recomp-trim' -and $_.CommandLine -notmatch 'claude[/\\]shell-snapshots' -and $_.CommandLine -notmatch $con })
if ($t.Count) { $why += "trim procs " + (($t | ForEach-Object { $_.ProcessId }) -join ',') }
$r = @($all | Where-Object { $_.Name -eq 'ps2EntryRunner.exe' -and $_.ExecutablePath -match 'trim' })
if ($r.Count) { $why += "trim runner" }
# coordinator 2026-12-24: builds (EE lots through build_lock at BelowNormal) do not count: free RAM >= 8 GB decides
$l = @(Get-ChildItem "$PSScriptRoot\..\hw\pc_run.*" -ErrorAction SilentlyContinue | Where-Object { (Get-Content $_.FullName -ErrorAction SilentlyContinue) -match 'trim' })
if ($l.Count) { $why += "trim lock" }
$d = @($all | Where-Object { ($_.CommandLine -match 'd2tool\.py|disk-list|disk-d2' -and $_.CommandLine -notmatch 'claude[/\\]shell-snapshots') -or $_.Name -match '^(robocopy|xcopy)\.exe$' -or
  ($_.Name -match '^(cp|rsync|mv)\.exe$' -and $_.CommandLine -match '(\s|")(/d/|D:)') })
if ($d.Count) { $why += "disk procs " + (($d | ForEach-Object { "$($_.ProcessId)/$($_.Name)" }) -join ',') }
$free = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1)
if ($free -lt 8) { $why += "free RAM $free GB" }
if ($why.Count) { "BUSY " + ($why -join '; ') } else { "CLEAR (free RAM $free GB)" }
