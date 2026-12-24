# eenat-PERF handoff (2026-12-24)
Why een1's natives were slower than comb10 on the console, and the eegen fixes: docs/ee-native-plan.md
"Console slowdown" (causes, rules a / b / c, L08 bench table, een2 recipe). Converter passes: INTERFACE.md s. 3a.
State:
- master: eegen with dirty-only write-back, direct calls (env.callf), FPU / VU0 locals, rule (a) sp fast path
  (exact), rule (c) lazy pc / delay-slot bookkeeping; switches EENAT_FPLOCALS / EENAT_SPFAST / EENAT_LAZYPC (=0 off).
- L08 qemu bench (executed instructions, comb10 = 100): old 139, now 92.7; (a) alone 95.6, (c) alone 99.9.
- Rule (b) (s-registers kept across calls) not implemented: unsafe upper bound only -0.9, and a safe whitelist needs a
  callee save/restore analyzer that the harness cannot check.
- The 10 INT lots, regenerated with port/eenat/perf/regen_int.sh (COV's four low-coverage functions left out), are in
  port/eenat/build/regen4 (git-ignored): HARNESS PASS on c4-c8 + c10-c26 + fuzz 20000, 159 function runs with
  0 mismatches and 0 uncovered.
Next (not done here): the een2 Switch build per the recipe (one grouped build), then the console A/B against comb10.
Bench: port/eenat/perf/README.txt.
