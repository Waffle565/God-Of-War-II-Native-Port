eenat-PERF qemu bench (docs/ee-native-plan.md "Console slowdown"): one lot under RealEnv vs comb10's runner code for the
same entries, compiled with the Switch flags (devkitA64 -O2), replayed from capture records under qemu-aarch64 (WSL).
  variant dir (Git Bash):  EPERF_VARS_WIN=/c/.../vars bash mkvar.sh <V> <lot.inc>   (master's dry.h + RealEnv + the lot)
  build (WSL):             EPERF_VARS=/mnt/c/.../vars bash build.sh <V>   |  bash build.sh c10 (EPERF_C10 = a folder
                           with comb10's sub_<entry>.cpp of the lot: ext gow2-comb10 inputs-ee2 runner)
  executed instructions:   bash trace.sh <V> 40   (c17 + c18, 40 records per function; FNS row = the lot's code)
  relax.py: crude upper-bound variants (not exact, timing only) of rules a / b / c
nat.cpp / c10.cpp list L08's entries; another lot needs its own table there.
