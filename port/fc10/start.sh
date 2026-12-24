#!/usr/bin/env bash
# gow2-fc10: start port/fc10/run.sh detached (survives the calling shell), hidden, at BelowNormal (children inherit it).
# Only on the coordinator's / PC manager's go. Resumes from the comb10 state when it was stopped before.
cd "$(dirname "$0")/../.."
B="$(cygpath -w "$(command -v bash)")"
powershell -NoProfile -c "\$p = Start-Process -FilePath '$B' -ArgumentList 'port/fc10/run.sh' -WorkingDirectory '$(cygpath -w "$PWD")' -WindowStyle Hidden -RedirectStandardOutput '$(cygpath -w "$PWD")\port\fc10\run_sh.out' -RedirectStandardError '$(cygpath -w "$PWD")\port\fc10\run_sh.err' -PassThru; \$p.PriorityClass = 'BelowNormal'; 'started pid ' + \$p.Id"
# gow2-fc10: the larp.exe guard (larpguard.ps1) when it is not running (a restarted suite after FC10_STOPPED)
powershell -NoProfile -c "if (-not (Get-CimInstance Win32_Process | ? { \$_.CommandLine -match 'larpguard\.ps1\"' })) { \$p = Start-Process -FilePath powershell -ArgumentList '-NoProfile -WindowStyle Hidden -File \"$(cygpath -w "$PWD")\port\fc10\larpguard.ps1\"' -WindowStyle Hidden -PassThru; \$p.PriorityClass = 'BelowNormal'; 'larpguard pid ' + \$p.Id } else { 'larpguard running' }"
