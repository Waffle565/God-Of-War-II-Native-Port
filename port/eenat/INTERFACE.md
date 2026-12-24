# eenat lot interface (L00, 2026-12-24)

The contract every lot (L01-L18, T01-T12) codes against. Plan: [docs/ee-native-plan.md](../../docs/ee-native-plan.md);
rules of an exact rewrite: [docs/ee-native.md](../../docs/ee-native.md) ("Rules for a rewrite", "Check mode"). This
file changes only by L00 / INT; a change that breaks lot code is announced to every lot first.

## 1. Files
| file | owner | what |
|---|---|---|
| `port/eenat/lots/<lot>.inc` (lower case: `l01.inc`) | the lot | the lot's native code + its table; nothing else of the lot lives anywhere |
| `port/eenat/lots.csv` | L00 (rank.py) | `lot,entry,f_ms,function`: which lot owns which guest function (190 hot ones today) |
| `port/eenat/dry.h` | L00 | dry environment: overlay, write / call / checkpoint records, `DryEnv`, `DryRuntime`, scratchpad overlay, read observer |
| `port/eenat/gen_all.py` | L00 | writes `eenat_all.inc` + `eeplain_<function>.inc` into the build's runner dir (generated, not in git) |
| `port/eenat/harness.sh`, `tools/eenat/replay.cpp` | L00 | the CPU-only check harness (section 5) |
| `port/ee1/gow2_ee_native.cpp` | L00 (one edit) | includes `eenat_all.inc` (if present) in its REAL / DRY / GLUE sections, calls `eenat::applyLots` |

Branch per lot: `eenat-<lot>` in this repo, worktree `C:\Users\lovas\Claude\gow2-wt\<lot>`. The generated code is not
tracked: scripts read it from `EENAT_GEN` (default: the main checkout's `port/output`, read only).

## 2. The lot file
A lot file is included by the aggregator twice and must not `#include` anything (all runtime headers are already in
scope: `ps2_runtime.h`, `ps2_runtime_macros.h`, `<cstring>`, SSE / NEON via the macros header).

```cpp
// l01.inc - lot L01 (owner eenat-L01). Notes, gaps, uncovered paths: here in the header comment.
#if defined(EENAT_CODE)
// included inside `namespace eenat { namespace l01 { ... } }`: helpers may be static / any name, no clash across lots
static constexpr bool kDefaultOn = false;     // true only after INT + console check (plan s. 4.6)

template <class Env> static void nat_13BEF8(Env &env, R5900Context *ctx)
{
    // guest registers as host locals; resume PCs first (every `case 0x...: goto label_` of the plain file)
    ...
}
#elif defined(EENAT_TABLE)
EENAT_FN(13BEF8)   // one line per native function: the 6 hex digits of the entry, upper case
EENAT_FN(2813A8)
#endif
```

- Name: `nat_<ADDR>`, `<ADDR>` = 6 upper-case hex digits of the entry (`nat_13BEF8`). One template per guest function;
  near-identical bodies may share a helper template called by each `nat_`.
- Signature: exactly `template <class Env> static void nat_<ADDR>(Env &env, R5900Context *ctx)` (eegen writes it
  `static PS2_FORCEINLINE void`, eenat-PERF: inlined into its real_ wrapper the env object stays in registers). The same body runs
  for real (`RealEnv`), dry in check mode and dry in the harness (`DryEnv`). Never touch `PS2Runtime` directly: all
  runtime contact goes through `env` (below), or the dry runs cannot record it.
- The table lists only functions the lot has written. A function is in a lot's table only if `lots.csv` gives it to
  that lot (gen_all.py stops otherwise). Resume PCs are **not** listed: gen_all.py takes them from the plain file
  (`case 0x...: goto label_` before `ctx->pc = <entry>`) and registers the native at the entry and at every one of
  them, so the native must accept each (`switch (ctx->pc)` at the top, entering with the context as the generated
  code left it there). The harness tests every resume PC (section 5).
- On entry at the entry PC the function sets `ctx->pc = <entry>` as the generated code does (first statement after
  the resume switch).

## 3. `env` (the only runtime interface)
`Env` is `ee1::RealEnv` (real run) or `ee1::DryEnv` (check mode, harness). Members:

| member | meaning (exactly the generated macros' semantics) |
|---|---|
| `env.rdram`, `env.ctx` | guest RAM base, the context (same as the `ctx` argument) |
| `T env.template rd<T>(addr, pc, sync)` | READn: T = `uint8_t` / `uint16_t` / `uint32_t` / `uint64_t` / `__m128i`. RAM below its end directly; else `sync()` then the special path (scratchpad / runtime->LoadN with `ctx->pc = pc` published) or the mirrored fast path. `pc` = the guest address of the load instruction (the generated `ps2_gen_pc`), or `ee1::kNoPc` (= 0) where the generated code has no `ps2_gen_pc` (delay slots after a branch set `ctx->pc` by hand) |
| `void env.template wr<T>(addr, v, pc, sync)` | WRITEn, same rules |
| `__m128i env.lq(addr, pc, sync)` / `void env.sq(addr, v, pc, sync)` | LQ / SQ: the low 4 address bits cleared, as READ128 / WRITE128. **Rule: every 128-bit guest load / store (LQ, SQ, LQC2, SQC2) uses env.lq / env.sq.** (Since L16's report `rd<__m128i>` / `wr<__m128i>` mask too, so an old call is no longer wrong, but write lq / sq.) |
| `bool env.checkpointq(cycles, sync)` | eenat-PERF, what eegen writes: the checkpoint with the write-back inside: RealEnv runs the quiet fast path (`eeCheckpointQuiet`) and only when that fails calls `sync()` and `eeCheckpointDue`; DryEnv always `sync()`s, then records. `ctx->pc` = the resume PC before it, as for `checkpoint`. Same `true` = return at once |
| `bool env.checkpoint(cycles)` | `runtime->eeCheckpointDue(cycles)`. Before it: `ctx->pc` = the resume PC the generated code stores, all locals written back. `true` = due: **return at once** (the dispatcher re-enters at that resume PC) |
| `bool env.call(target, source, fall)` | JAL: `dispatchGuestBranch(..., DirectCall, "JAL")`. Before it: `ra` set, delay slot done, `ctx->pc = target`, all locals written back. `false` = return at once. `true`: `ctx->pc = fall`, reload every local (the callee may change anything) |
| `bool env.callr(target, source, fall)` | JALR: the same with `IndirectCall, "JALR"` |
| `bool env.callf(target, source, fall, EENAT_DFN(sub_X))` | eenat-PERF: JAL of a generated function: RealEnv `dispatchDirectCall` with the function as an immediate (no table / call-cache load); DryEnv records it as `call`. `EENAT_DFN` = `nullptr` in the harness (EENAT_HARNESS) |
| `T env.template rdsp<T>(addr)` / `void env.template wrsp<T>(addr, v)` | eenat-PERF rule (a), through `EENAT_RDSP / WRSP / LQSP / SQSP` in `nat_X<Env, true>` only: an sp access whose range eegen proved (`EENAT_SPIN`): RealEnv without the range check; DryEnv aborts the harness if it is outside RAM |
| `bool env.dispatch(target, source, fall, kind, name)` | any other dispatched branch (`PS2Runtime::GuestBranchKind`, as the generated line) |
| `void env.brk()` | BREAK (`runtime->handleBreak(rdram, ctx)`; the GCC divide-by-zero guard `beql $tX, $zero; break 0, 7`). Before it: all locals written back, `ctx->pc` / `in_delay_slot` / `branch_pc` as the generated code sets them; after it: reload every local (and clear `in_delay_slot` as the generated code does). Dry runs (check mode, harness): the run is counted as skipped, as for the plain function |
| `uint32_t env.hwread(addr)` / `bool env.hwwrite(addr, v)` | EE timer registers (0x10000000-0x10001FFF): the generated `runtime->memory().eeTimerLoad(addr)` / `eeTimerStore(addr, v)` (eenat-L00b). No sync needed (they do not read the GPRs). Dry: a read takes the register's value once per dry pair (game: the live runtime; harness: the captured value; fuzz: a hash) and is recorded like a RAM read (captures hold it as a 4-byte read at the register address); a write is a recorded write (compared); a read after a write of the same register in one run skips. DMA / GS register calls (`eeDmaLoad / eeDmaStore / gsDisplayStore / gsStatusLoad`) still have no env member |
| `void env.ovf()` | the integer-overflow exception of ADD / ADDI / SUB / DADD... (`runtime->SignalException(ctx, EXCEPTION_INTEGER_OVERFLOW)`). Before it: all locals written back, `ctx->pc` as the generated code set it; after it: reload every local; the code then goes on as the generated line does. Dry: skipped, as for the plain function |

`sync` is a callable (usually a lambda) that writes the host locals back into `ctx`; RealEnv calls it only on the slow
path. eenat-PERF: write the lambdas `[&]() EENAT_INL { ... }` (dry.h; always_inline on GCC): an out-of-line
lambda takes the address of every local it names, and GCC then keeps all of them on the stack (een1, docs/ee-native-plan.md
"Console slowdown"). RealEnv's members are forced inline and its slow path is a free function for the same reason. Values: use `GPR_U64 / GPR_U32 / GPR_VEC`, `Ps2SetGprLow64Bits` (`ee1::setLo`), `ee1::s32`, `ee1Hi / ee1SetHi`
(high 64 bits stay in ctx), `ctx->f[]`, the VU0 fields of `R5900Context` (as the generated code names them), the FPU / VU0 helper functions the generated code calls
(`FPU_MUL_S`, `ps2FpuDivide`, ...): they are pure functions of their arguments and the context.

Rules (ee-native.md): the same GPRs / FPRs / VU0 / flags / `pc` / `in_delay_slot` / `branch_pc`, the same guest writes
in the same order and sizes, the same checkpoint cycles at the same points, the same dispatched calls with the same
context (all 32 GPRs + pc are compared at every call), every resume PC. Anything the generated code does that `env`
has no member for (syscall, exception, VU0 microprogram, LL/SC): leave that function to INT / L00 (tell main)
and do not write it.

## 3a. The converter: port/eenat/eegen.py (canonical; no private copies)
`python -I port/eenat/eegen.py --lot <lot> --out port/eenat/lots/<lot>.inc <ADDR> ...` writes a whole lot file from the
plain generated functions (port/output, or EENAT_GEN): guest GPRs as uint64_t locals, memory through `EENAT_RD / WR /
LQ / SQ` (READ128 / WRITE128 / FAST_*128 -> lq / sq; FAST_READn / FAST_WRITEn -> rd / wr with pc 0), 128-bit producers
through `EENAT_SETQ`, `sync()` before every call / break / return, `env.checkpointq(cycles, sync)` for a checkpoint (eenat-PERF), and `reload()` after a call / break,
`handleBreak` -> `env.brk()`, `runtime->memory().eeTimerLoad / eeTimerStore` -> `env.hwread / hwwrite`,
`runtime->SignalException(ctx, EXCEPTION_INTEGER_OVERFLOW);` -> `{ sync(); env.ovf(); reload(); }`, and a trailing `sync()`
when the plain code falls off its end (`label_fallthrough_*` after a delay-slot resume, T03 0x15C308; L00b grep of every
lot file: no active function had that shape, so no lot must regenerate; L14's 0x24E210 has it but is out of its table). `python -I port/eenat/eegen.py <plain.cpp> <ADDR>` prints one template.
The helpers it uses (`s32`, `setLo`, `q128`, `lo64`, `fbits`, `bitsf` in namespace eenat, and the EENAT_* macros) are in
dry.h, so a lot file needs no copy of them (a lot's own helper of the same name still wins). `--selftest` converts all
190 lots.csv functions and fails on any runtime / rdram contact or guest macro left; it also converts a synthetic
function (timer load / store, overflow, fall-off-the-end exit) and checks the output. Fixes to the converter go into
this file (one commit, tell main), not into lot copies. Its output is an exact translation; the harness still decides.
eenat-PERF passes (docs/ee-native-plan.md "Console slowdown"; each has an env switch, `=0` = off): dirty-only write-back
(always), direct calls `env.callf` (always), FPU / VU0 locals (`EENAT_FPLOCALS`), (a) sp fast path (`EENAT_SPFAST`:
`template <class Env, bool SPOK = true> nat_X` + the noinline `nat_X_c` = the checked instance), (c) lazy pc /
delay-slot bookkeeping (`EENAT_LAZYPC`). `EENAT_SWITCH_ON=1` writes the Switch-default-on kDefaultOn block of INT's lots.

## 4. Calls between lots
Only through the dispatcher: `env.call` / `env.callr` / `env.dispatch` with the guest target address, never a C++
call of another `nat_` (not even inside the own lot) and never `dispatchDirectCall` (exactness first; phase 2 of the
plan is not decided). So lots have no build dependency on each other.

## 5. Switches (environment, read once at start)
| variable | effect |
|---|---|
| `GOW_EENAT_<LOT>=1` / `=0` (`GOW_EENAT_L01`) | lot on / off; unset = the lot's `kDefaultOn` (false until INT) |
| `GOW_EENAT_ALL=1` | every lot on (INT / A/B convenience; an explicit `GOW_EENAT_<LOT>=0` still wins) |
| `GOW_EENAT_OFF=0x143F28,0x13C010` | drop single functions (bisecting) |
| `GOW_EE_NATIVE=0` | no native at all (ee1's and every lot's); `2` = check mode: every enabled native checked on dry runs against its plain function at every fresh entry, `[ee-native] eenat <LOT> 0x<fn> calls= checked= mismatches= skipped=` every 5 s, first 10 mismatches in detail |
| `GOW_EENAT_CAPTURE=<file>` | capture (section 6); `GOW_EENAT_CAPTURE_N` (default 600) entries per function, `GOW_EENAT_CAPTURE_MS` (default 400) |

## 6. Capture (C0, one PC run)
With `GOW_EENAT_CAPTURE`, every function of `lots.csv` gets a wrapper at its entry slot: on a fresh entry (ctx->pc ==
entry) its plain function runs dry once with a read observer, and the record is appended; then the function that was
in the slot runs for real. Which calls: the first 25 fresh entries, then at most one per `GOW_EENAT_CAPTURE_MS` ms (every 64th call is
looked at), up to N per function: spread over the whole run. Dry runs that skip (special address, overflow) are not written.
Record (little endian): `u32 magic 'ENC1'`, `u32 entry`, `u32 sizeof(R5900Context)`, `u32 nreads`, `u64 call index`,
`u32 read bytes`, `u32 0`, the raw `R5900Context`, then `nreads` x {`u32 addr`, `u32 size`, `size` bytes as read from RAM / scratchpad before
the call}. Files under `port/eenat/cap/` (git-ignored), 2 GB cap per file.
C1+ (eenat-CAP): the exe `port/eenat/bin_cap2` (`CAPTURE_TAIL=1 GEN_ALL_ARGS=--capture-all OUTBIN=bin_cap2 bash
port/eenat/pcbuild.sh`) also wraps the tail lots' functions (rank/rank.csv T01-T12, 6211 of 6307; the 96 whose generated
code calls a function or the runtime directly are listed in the runner's `eenat_tail_skipped.txt` and cannot be captured).
A T lot's rows merged into `lots.csv` are captured the same way (own TU; a row in a lot table, i.e. a native, keeps its
plain oracle in the main TU instead); an L lot's row in rank.csv's T range still stops gen_all. Timer loads / stores no
longer exclude a function (dry.h `DryMem`). Their plain oracles sit in 63 own TUs (`eenat_tail_NN.cpp`, each its own dry.h copy under `namespace eenatT<NN>`,
unoptimized; `Cap::ext` runs them); same record format. Runs: `bash port/eenat/capn.sh <name> <fullcheck item | save:<L>>
[secs]`, N 100 per function, >= 1000 ms apart (port/eenat/cap.md).

## 7. Harness (CPU only, no window, no GPU)
`bash port/eenat/harness.sh <lot> [--lots <dir>] [--replay <cap files...>] [--fuzz N] [--fn 13BEF8] [--min 50]
[--resume-max 64] [--selfcap <file> N]` (`--lots`: the folder holding `<lot>.inc`, default port/eenat/lots; in a lot
worktree run it from that worktree; takes build_lock itself, rebuilds only when the inputs changed;
builds `port/eenat/bin/replay_<lot>.exe` from the lot file, dry.h and the lot's plain functions, MSVC -O2, no /Zi).
For every captured entry of the lot's functions: memory = only the captured bytes; plain-dry and native-dry are
compared as check mode does (write sequence, call records, checkpoint cycles, final `R5900Context` memcmp).
Resume test: for every call / checkpoint record k of the plain run, both are stopped at k and re-entered at its
resume PC with the same context and overlay, then compared to the end. A dispatch without a fall-through (IndirectJump,
tail jump) is re-entered at its target only if that is one of the function's entry / resume PCs (a jump table), else the
state at the stop is compared and nothing runs on (eenat-L00b; before, both re-entered at pc 0). UNCOVERED lines name
the resume stop, its pc and whether the native or the plain run read the byte. A native read of a byte not in the capture
= `uncovered` (fails, unlike skipped). `--fuzz N`: random contexts (GPRs: RAM / scratchpad pointers, small and raw values; random FPRs incl. specials;
every 8th case enters at a resume PC; VU0 vf1-31 / ACC / Q / P / I / vi fuzzed too), memory = a fixed hash of the
address (half the words RAM pointers); skipped = a dry run that left RAM. Floats and memory words never hold NaN / Inf
bit patterns (exponent 0xFF) unless `--fuzz-nan`: two NaNs meeting in one SSE op give the payload of the first
operand, and MSVC may commute `_mm_mul_ps` / `_mm_add_ps` differently in the plain and the native build (L02: 36 of
300k cases on 0x170460, none without NaN inputs). **The C0 replay of real data is the authority**; real RAM does hold
exponent-0xFF words (C0 menu capture: 13 665 of 8.9 M aligned words read, mostly small negative integers such as
0xFFFFFF34, e.g. 0x153668 / 0x16C3E8 / 0x123C60): so write every FPU / VU0 operation with the same helper and the same
operand order as the generated line (`FPU_MUL_S(a, b)`, the same `_mm_*_ps(x, y)` argument order). `--selfcap <file> N`: writes N fuzz entries per function in the capture format (with the
bytes the plain run read), to test replay / resume before C0 (`--selfcap f 300 --replay f`).
Pilot: `bash port/eenat/harness.sh l01 --lots tools/eenat/pilot --selfcap port/eenat/cap/p.bin 300 --replay
port/eenat/cap/p.bin --fuzz 50000` (0x2813A8, 0x13BEF8, 0x14C610: PASS; a changed offset or a dropped resume PC FAILs).
Output, one line per function and a verdict (exit 0 only on PASS):
`[eenat] l01 0x13BEF8 entries=200 replayed=200 resumes=0 mismatches=0 uncovered=0 skipped=0 fuzz=100000/0`
`HARNESS PASS l01` / `HARNESS FAIL l01 <reason>`. Pass = 0 mismatches, 0 uncovered, every function >= 50 replayed
(else name the uncovered paths in the lot header).

Body coverage (L00b, 2026-12-24; replaces L02b's call-site count): with `--replay` the harness prints per function
`body: resume points reached h / n` and the most events (calls + checkpoints) one record produced. n = the static
resume points from gen_all: every resume PC of the plain code (the `case 0x...: goto label_` list = checkpoint resumes +
call fall-throughs) plus the source of every dispatch without a fall-through (IndirectJump); h = those the full plain runs
of the replayed records reached (a call by its fall-through, a jump by its source, a checkpoint by the resume pc it stored
in `ctx->pc`). A function under `--min-body` (default 25 %) FAILS, so a capture of early exits only cannot pass. A leaf
(no resume points) prints `body: leaf (no resume points), entry coverage yes` and passes on entry coverage (>= 1 replayed
record; `--min` still applies). So a function whose events are checkpoints (0x143F28: 2 points, 517 resumes) is judged by
them, no longer `--min-body 0`.
The dry logs grow on demand (caps 262144 writes, 65536 calls, 262144 checkpoints per run; were 4096 / 1024 / 8192,
which made every long body "skipped" in capture and replay). Fuzz without `--fuzz-nan` also clears exponent-0xFF
words in all four 32-bit lanes of the 128-bit GPRs.

## 8. Builds and runs
Builds only under `port/hw/build_lock.sh`. Harness builds use the **light** class: `source port/hw/build_lock.sh --light;
build_lock_wait "<agent> (<what>)" 14400 || exit 1; trap build_lock_release EXIT` (one light build at a time, at most 2
threads, may run beside one heavy build; RAM >= 6 GB, C: >= 60 GB, no larp.exe); harness.sh does it for you. Full PC /
Switch builds use the default heavy class (one at a time); copies / seeding never hold the heavy lock (take it only
around configure + compile). While a game runner (ps2EntryRunner.exe: fc10 / pc_lock) is alive, builds run Idle with at most 4 threads
(heavy) / 1 (light); use `$BUILD_JOBS` / `$BUILD_CL_MP`, never a fixed thread count. PC game runs only INT / C0 under pc_lock.sh.
