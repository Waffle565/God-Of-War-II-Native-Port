# gow2-fc10: while the marker (port/fc10/run.on) exists, every 10 s set BelowNormal on the suite's runner
# (port/fullcheck/bin_fc10); everything else of the suite (python, PCSX2) inherits BelowNormal from start.sh's bash.
# coordinator 2026-12-24 04:2x (user asleep, builds stay BelowNormal / Idle): -Runner Normal puts the runner at Normal.
param([string]$Marker, [string]$Runner = 'BelowNormal')
while (Test-Path $Marker) {
  Get-Process -Name ps2EntryRunner -ErrorAction SilentlyContinue | Where-Object { $_.Path -like '*\bin_fc10\*' } |
    ForEach-Object { try { if ([string]$_.PriorityClass -ne $Runner) { $_.PriorityClass = $Runner } } catch {} }
  Start-Sleep -Seconds 10
}
