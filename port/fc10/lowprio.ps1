# gow2-fc10: while the marker (port/fc10/run.on) exists, every 10 s set BelowNormal on the suite's runner
# (port/fullcheck/bin_fc10); everything else of the suite (python, PCSX2) inherits BelowNormal from start.sh's bash.
param([string]$Marker)
while (Test-Path $Marker) {
  Get-Process -Name ps2EntryRunner -ErrorAction SilentlyContinue | Where-Object { $_.Path -like '*\bin_fc10\*' } |
    ForEach-Object { try { if ($_.PriorityClass -ne 'BelowNormal' -and $_.PriorityClass -ne 'Idle') { $_.PriorityClass = 'BelowNormal' } } catch {} }
  Start-Sleep -Seconds 10
}
