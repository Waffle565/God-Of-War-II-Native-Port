#!/usr/bin/env bash
# gow2-fc10: start port/fc10/run.sh detached (survives the calling shell), hidden, at BelowNormal (children inherit it).
# Only on the coordinator's / PC manager's go. Resumes from the comb10 state when it was stopped before.
cd "$(dirname "$0")/../.."
B="$(cygpath -w "$(command -v bash)")"
powershell -NoProfile -c "\$p = Start-Process -FilePath '$B' -ArgumentList 'port/fc10/run.sh' -WorkingDirectory '$(cygpath -w "$PWD")' -WindowStyle Hidden -RedirectStandardOutput '$(cygpath -w "$PWD")\port\fc10\run_sh.out' -RedirectStandardError '$(cygpath -w "$PWD")\port\fc10\run_sh.err' -PassThru; \$p.PriorityClass = 'BelowNormal'; 'started pid ' + \$p.Id"
