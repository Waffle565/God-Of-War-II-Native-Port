<#
.SYNOPSIS
  Gives the space freed inside WSL back to C: by compacting the WSL distro's ext4.vhdx (docs/wsl.md).

.DESCRIPTION
  Steps:
    1. Refuses to run while anything is busy: build tools inside WSL (make, ninja, cmake, clang, cc1plus, gcc, ld, ...),
       game / emulator processes on Windows (ps2EntryRunner, pcsx2), other wsl.exe sessions on Windows.
       -Force skips this check (only when you know nothing important is running).
    2. -Cleanup: safe cleanup inside WSL (tools/switch/prune_elf.sh, /tmp entries older than 2 days except *.onnx,
       apt cache), then fstrim. Nothing else is deleted: project trees are cleaned by hand (docs/storage.md).
    3. wsl --shutdown (stops EVERY distro and every agent using WSL).
    4. -MaxSize <size> (e.g. 200GB): wsl --manage <Distro> --resize <size> first (a shrink moves the ext4 blocks
       down, so the compact frees more). No default: without -MaxSize the disk's maximum size is not changed.
       A shrink fails if the used data does not fit.
    5. Compacts the VHDX: Optimize-VHD -Mode Full when the Hyper-V module is installed, else diskpart
       "compact vdisk" (attach read-only, compact, detach). A sparse VHDX is set non-sparse first (diskpart
       refuses sparse disks).
    6. wsl --manage <Distro> --set-sparse true (unless -NoSparse; only if this WSL version knows the option).
       If WSL asks for --allow-unsafe (it warns about possible corruption), it is skipped unless -AllowUnsafe.
    7. Prints C: free before / after and the VHDX size before / after.
  Needs admin (diskpart / Optimize-VHD): the script relaunches itself elevated (UAC prompt) when needed.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File port\hw\wsl_compact.ps1 -WhatIf
  powershell -ExecutionPolicy Bypass -File port\hw\wsl_compact.ps1 -Cleanup
  powershell -ExecutionPolicy Bypass -File port\hw\wsl_compact.ps1 -Cleanup -MaxSize 200GB
#>
[CmdletBinding()]
param(
    [string]$Distro = 'Ubuntu',
    [switch]$Cleanup,
    [string]$MaxSize = '',
    [switch]$NoSparse,
    [switch]$AllowUnsafe,
    [switch]$Force,
    [switch]$WhatIf,
    [switch]$NoPause,
    [switch]$ElevatedRun
)

$ErrorActionPreference = 'Stop'

function Write-Step([string]$m) { Write-Host "== $m" -ForegroundColor Cyan }
function Get-CFreeGB { [math]::Round((Get-PSDrive C).Free / 1GB, 1) }
function Invoke-Wsl([string[]]$WslArgs) {
    # wsl.exe prints UTF-16 for its own messages; strip the NULs so the text is readable / matchable
    $ErrorActionPreference = 'Continue'   # PS 5.1 turns native stderr into error records
    $out = & wsl.exe @WslArgs 2>&1 | ForEach-Object { "$_" } | Out-String
    return ($out -replace "`0", '')
}
function Invoke-WslScript([string]$Text) {
    # run a bash script inside the distro as root; --exec avoids a second shell parse of the command line
    $tmp = Join-Path $env:TEMP ("wsl_compact_{0}.sh" -f [guid]::NewGuid().ToString('N').Substring(0, 8))
    [IO.File]::WriteAllText($tmp, ($Text -replace "`r`n", "`n"))
    $lin = '/mnt/' + $tmp.Substring(0, 1).ToLower() + $tmp.Substring(2).Replace('\', '/')
    try { return Invoke-Wsl @('-d', $Distro, '-u', 'root', '--exec', 'bash', $lin) }
    finally { Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue }
}
function Exit-Script([int]$code) {
    if (-not $NoPause -and $script:Elevated) { Read-Host 'Press Enter to close' | Out-Null }
    exit $code
}

# ---- elevation -------------------------------------------------------------------------------------------------
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$script:Elevated = $false
if (-not $isAdmin -and -not $WhatIf) {
    Write-Host 'Not elevated: relaunching as administrator (UAC prompt).'
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Distro', $Distro, '-ElevatedRun')
    if ($Cleanup) { $a += '-Cleanup' }
    if ($MaxSize) { $a += @('-MaxSize', $MaxSize) }
    if ($NoSparse) { $a += '-NoSparse' }
    if ($AllowUnsafe) { $a += '-AllowUnsafe' }
    if ($Force) { $a += '-Force' }
    if ($NoPause) { $a += '-NoPause' }
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $a -Wait
    exit 0
}
if ($ElevatedRun) { $script:Elevated = $true }

# ---- locate the VHDX -------------------------------------------------------------------------------------------
$lx = Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue |
    ForEach-Object { Get-ItemProperty $_.PSPath } | Where-Object { $_.DistributionName -eq $Distro } | Select-Object -First 1
if (-not $lx) {
    # elevated with another account: the distro is registered under the user that ran the script
    Write-Host "Distro '$Distro' not found in this user's registry (elevated as another account?)." -ForegroundColor Red
    Exit-Script 2
}
$vhdName = if ($lx.VhdFileName) { $lx.VhdFileName } else { 'ext4.vhdx' }
$vhd = Join-Path ($lx.BasePath -replace '^\\\\\?\\', '') $vhdName
if (-not (Test-Path -LiteralPath $vhd)) { Write-Host "VHDX not found: $vhd" -ForegroundColor Red; Exit-Script 2 }

$cBefore = Get-CFreeGB
$vBefore = [math]::Round((Get-Item -LiteralPath $vhd).Length / 1GB, 1)
Write-Step "C: free $cBefore GB; $Distro VHDX $vBefore GB ($vhd)"

# ---- 1. busy check ---------------------------------------------------------------------------------------------
$running = (Invoke-Wsl @('--list', '--running', '--quiet')) -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }
$busy = @()
$games = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(ps2EntryRunner.*|pcsx2.*|gow.*)$' }
foreach ($g in $games) { $busy += "Windows: $($g.ProcessName) (pid $($g.Id))" }
$others = @(Get-Process -Name 'wsl' -ErrorAction SilentlyContinue)
if ($others.Count -gt 0) { $busy += "Windows: $($others.Count) wsl.exe session(s) open (an agent or terminal is using WSL)" }
if ($running -contains $Distro) {
    $ps = Invoke-WslScript @'
ps -eo pid=,comm=,args= | awk '$2 ~ /^(make|gmake|ninja|cmake|clang|clang\+\+|cc1|cc1plus|gcc|g\+\+|ld|ld\.lld|lld|ccache|rsync|tar|gzip|python3?|aarch64-none-elf-.*)$/'
'@
    foreach ($l in ($ps -split "`r?`n" | Where-Object { $_.Trim() })) { $busy += "WSL: $($l.Trim())" }
}
if ($busy.Count -gt 0) {
    Write-Host 'Busy, not compacting:' -ForegroundColor Yellow
    $busy | ForEach-Object { Write-Host "  $_" }
    if (-not $Force) { Write-Host 'Wait for these to finish (or pass -Force if you are sure).'; Exit-Script 1 }
    Write-Host '-Force given: continuing anyway.' -ForegroundColor Yellow
}

if ($WhatIf) {
    Write-Step 'WhatIf: would run'
    if ($Cleanup) { Write-Host '  cleanup inside WSL (prune_elf.sh, /tmp > 2 days except *.onnx, apt-get clean, fstrim)' }
    Write-Host '  wsl --shutdown'
    if ($MaxSize) { Write-Host "  wsl --manage $Distro --resize $MaxSize" }
    Write-Host "  compact $vhd ($(if (Get-Command Optimize-VHD -ErrorAction SilentlyContinue) {'Optimize-VHD -Mode Full'} else {'diskpart compact vdisk'}))"
    if (-not $NoSparse) { Write-Host "  wsl --manage $Distro --set-sparse true (skipped if WSL wants --allow-unsafe and -AllowUnsafe is not given)" }
    Exit-Script 0
}

# ---- 2. optional cleanup inside WSL ----------------------------------------------------------------------------
if ($Cleanup) {
    Write-Step 'Cleanup inside WSL'
    $sh = @'
set -u
df -h / | tail -1
G2="/mnt/c/Users/lovas/Claude/God Of War II"
[ -f "$G2/tools/switch/prune_elf.sh" ] && KEEP=4 bash "$G2/tools/switch/prune_elf.sh"
find /tmp -mindepth 1 -maxdepth 1 -mtime +2 ! -name '*.onnx' ! -name '.X11-unix' ! -name 'systemd-*' ! -name 'snap-private-tmp' -exec rm -rf {} + 2>/dev/null
command -v apt-get >/dev/null && apt-get clean
df -h / | tail -1
fstrim -v / 2>&1 | tail -1
'@
    Write-Host (Invoke-WslScript $sh)
}

# ---- 3. shutdown -----------------------------------------------------------------------------------------------
Write-Step 'wsl --shutdown'
Invoke-Wsl @('--shutdown') | Out-Null
Start-Sleep -Seconds 8   # let the VM release the VHDX
for ($i = 0; $i -lt 30; $i++) {
    try { $fs = [IO.File]::Open($vhd, 'Open', 'Read', 'None'); $fs.Close(); break } catch { Start-Sleep -Seconds 2 }
}

# ---- 4. max size (before compacting) -------------------------------------------------------------------------
if ($MaxSize) {
    Write-Step "wsl --manage $Distro --resize $MaxSize"
    Write-Host "  $((Invoke-Wsl @('--manage', $Distro, '--resize', $MaxSize)).Trim())"
    Invoke-Wsl @('--shutdown') | Out-Null
    Start-Sleep -Seconds 8
}

# ---- 5. compact ------------------------------------------------------------------------------------------------
$sparseNow = ((Get-Item -LiteralPath $vhd).Attributes -band [IO.FileAttributes]::SparseFile) -ne 0
if ($sparseNow) {
    Write-Step 'VHDX is sparse: unsetting it (diskpart refuses sparse disks)'
    & fsutil sparse setflag "$vhd" 0 | Out-Null
}
if (Get-Command Optimize-VHD -ErrorAction SilentlyContinue) {
    Write-Step 'Optimize-VHD -Mode Full'
    Optimize-VHD -Path $vhd -Mode Full
} else {
    Write-Step 'diskpart compact vdisk (can take a long time on a big disk)'
    $dp = Join-Path $env:TEMP 'wsl_compact_diskpart.txt'
    @(
        "select vdisk file=`"$vhd`"",
        'attach vdisk readonly',
        'compact vdisk',
        'detach vdisk',
        'exit'
    ) | Set-Content -LiteralPath $dp -Encoding ASCII
    & diskpart.exe /s $dp | ForEach-Object { Write-Host "  $_" }
    $rc = $LASTEXITCODE
    Remove-Item -LiteralPath $dp -ErrorAction SilentlyContinue
    if ($rc -ne 0) {
        Write-Host "diskpart exit ${rc}: trying to detach in case the disk stayed attached" -ForegroundColor Yellow
        @("select vdisk file=`"$vhd`"", 'detach vdisk', 'exit') | Set-Content -LiteralPath $dp -Encoding ASCII
        & diskpart.exe /s $dp | Out-Null
        Remove-Item -LiteralPath $dp -ErrorAction SilentlyContinue
    }
}

# ---- 6. sparse -------------------------------------------------------------------------------------------------
if (-not $NoSparse) {
    $help = Invoke-Wsl @('--help')
    if ($help -match '--set-sparse') {
        Write-Step "wsl --manage $Distro --set-sparse true"
        $a = @('--manage', $Distro, '--set-sparse', 'true')
        $o = Invoke-Wsl $a
        if ($o -match 'allow-unsafe') {
            if ($AllowUnsafe) { $o = Invoke-Wsl ($a + '--allow-unsafe') }
            else { Write-Host '  WSL requires --allow-unsafe for sparse disks (it warns about possible corruption); rerun with -AllowUnsafe to accept.' -ForegroundColor Yellow }
        }
        Write-Host "  $($o.Trim())"
    } else {
        Write-Host 'This WSL version has no --set-sparse: skipped.' -ForegroundColor Yellow
    }
}

# ---- 7. report -------------------------------------------------------------------------------------------------
$cAfter = Get-CFreeGB
$vAfter = [math]::Round((Get-Item -LiteralPath $vhd).Length / 1GB, 1)
Write-Step "C: free $cBefore -> $cAfter GB; VHDX $vBefore -> $vAfter GB"
Exit-Script 0
