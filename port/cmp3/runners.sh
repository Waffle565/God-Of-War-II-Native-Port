#!/usr/bin/env bash
# gow2-cmp4: list the running ps2EntryRunner processes (pid, start, exe)
powershell -NoProfile -c "Get-CimInstance Win32_Process -Filter \"Name='ps2EntryRunner.exe'\" | % { [string]\$_.ProcessId + ' ' + \$_.CreationDate + ' ' + \$_.ExecutablePath }"
