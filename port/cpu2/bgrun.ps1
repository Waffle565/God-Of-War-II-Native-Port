# cpu2-chk: run one bash script of port/cpu2 hidden (no console window: children inherit the hidden console), BelowNormal,
# output to port/cpu2/<name>.out. usage: powershell -File bgrun.ps1 -Script <file.sh> -Out <name> [-Env "A=1 B=2"]
param([string]$Script, [string]$Out, [string]$Env = "")
$d = "C:\Users\lovas\Claude\God Of War II\port\cpu2"
$bash = "C:\Program Files\Git\usr\bin\bash.exe"
$cmd = "cd '/c/Users/lovas/Claude/God Of War II' && env $Env bash port/cpu2/$Script > port/cpu2/$Out.out 2>&1; echo EXIT `$? >> port/cpu2/$Out.out"
$p = Start-Process -FilePath $bash -ArgumentList @("-lc", "`"$cmd`"") -WindowStyle Hidden -PassThru
$p.PriorityClass = 'BelowNormal'
"started pid $($p.Id)"
