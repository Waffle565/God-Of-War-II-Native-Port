# gow2-trim2: one long-lived hidden loop (no per-poll process spawns = no console window flashes): while the marker exists,
# every 3 s write 1 (larp.exe running) or 0 to port/trim/larp.state for port/trim/pcqsup.sh.
param([string]$Root)
$m = Join-Path $Root 'port/trim/lowprio.on'; $f = Join-Path $Root 'port/trim/larp.state'
while (Test-Path $m) {
  $v = if (Get-Process -Name larp -ErrorAction SilentlyContinue) { '1' } else { '0' }
  [IO.File]::WriteAllText($f, $v)
  [IO.File]::WriteAllText($f + '.ram', [string][int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB))
  Start-Sleep -Seconds 3
}
