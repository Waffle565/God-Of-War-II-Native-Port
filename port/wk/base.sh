#!/usr/bin/env bash
# gpu-wk: baseline set on the gow2-wk build: s0 line samples (fight), b1 / b2 GSWorker CPU time (gameplay + fight), k0 KINDTIME
cd "$(dirname "$0")/../.."
P="bash port/wk/prof.sh"
$P ${PFX}s0 samp; echo s0 done
$P ${PFX}b1 time; echo b1 done
$P ${PFX}b2 time; echo b2 done
$P ${PFX}k0 time GOW_VU1PKT_KINDTIME=1; echo k0 done
python port/gpu13/kindsum.py port/wk/runs/${PFX}k0/run.log 19 31 | head -30
echo ALL_DONE
