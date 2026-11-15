# Native EE game functions (hand-written C++, agent gow2-ee1)

Goal (user decision 2026-11-15): 60 fps; GameThread under ~14 ms per frame in heavy fights. The rest of the EE stays
recompiled. Where the GameThread time goes: profile.md section 15. Frame pacing: play.md "Frame pacing".

## Code
`port/ee1/gow2_ee_native.cpp` (main repo). The Switch build copies it as `runner/gow2_ee_native.inc` into its inputs
and includes it at the end of the inputs' copy of `gow2_overrides.cpp` (`port/ee1/build_sw.sh`; a new `.cpp` in the
runner would shift the unity batches). It registers its own game override (`PS2_REGISTER_GAME_OVERRIDE`, applied with
gow2_overrides') and replaces each function's entry and resume PCs in the function table.

Rules for a rewrite:
- same guest-visible results as the recompiled function: GPRs / FPRs / VU0 registers / flags / `pc`, `in_delay_slot`,
  `branch_pc`, guest memory writes (values and order), the cycles charged at checkpoints, the calls it dispatches and
  the context they see;
- guest registers live in host locals; they are written back (`sync`) before every point where the runtime can look at
  the context: `dispatchGuestBranch`, `eeCheckpointDue`, the special-address slow path of a memory access, the return;
  after a dispatched call all locals are reloaded;
- memory accesses keep the generated macros' semantics (RAM direct, else scratchpad / special address with the guest
  pc published, else the mirrored fast path; LQ/SQ ignore the low 4 address bits);
- resume PCs (after a checkpoint or a call the dispatcher resumes) enter with the context as the generated code left it.

## Env
- `GOW_EE_NATIVE=0` recompiled functions (A/B), `1` (default) native, `2` check mode (below).
- `GOW_EE_PACE=1`: `[ee-pace]` every 5 s from 0x18ADD0: target fps word 0x2D80B8, clock flags 0x2D80E0, the frame
  step 0x2D80D8 in fields (avg / min / max per call) and the scaled step 0x2D80DC (play.md "Frame pacing").

## Check mode (the recompiled function as the oracle)
`GOW_EE_NATIVE=2`: on every fresh entry, before the real (native) run, both versions run "dry" on copies of the
context: memory writes go into an overlay (reads see the overlay first), a dispatched call is a no-op that records the
target / source / fall-through / kind / all 32 GPRs / pc and returns to the fall-through, checkpoints are recorded and
never due. The recompiled function for the dry run is its generated file compiled a second time in the same unit with
the memory macros pointed at the overlay and `PS2Runtime` replaced by a small dry runtime (`ee1::DryRuntime`).
Compared: the write sequence (address, size, bytes), the call records, the checkpoint cycles and the whole final
`R5900Context` (memcmp). A dry run that meets a special address or a mirror access, or overflows a log, is counted
as skipped. `[ee-native] <fn> calls= checked= mismatches= skipped=` every 5 s, the first 10 mismatches in detail.
With no-op calls the dry runs check the translation on real data for every path the game takes; what a called
function does is the same in both and not part of the check.

## Functions
| function | what | state |
|---|---|---|
| 0x27CB48 | walk a listener list (obj = a0 + 0x48: depth byte +1, a1 pushed on obj's stack; nodes from *(a1 + 0x80) back to a1 + 0x80) and call each handler whose id differs (table 0x362C48, handler = vt[0x84], a0 = listener + vt[0x80]); loop state in the guest frame as in the original | native, check mode; 783 host instructions incl. slow paths against 2129 generated, the loop body without context traffic |
| 0x27CC00 | the pop of 0x27CB48: s0 = obj[(int8)depth * 4] (0 if negative), depth -1, the same list walk calling vt[0x8C] (a0 = listener + vt[0x88]) of each listener whose id (*(u16 *)(e + 2) & 0xFFF) differs; returns v0 = s0 | native, check mode |
| 0x18ADD0 | wait while the GS FINISH word 0x2D8104 is 1 (busy), 20000-iteration countdown between polls | generated code + the countdown skip of gow2_overrides' 0x186E08 (`advanceQuietRepeated`: same guest cycles, the host sleeps at the scheduler deadline instead of spinning) |

## Candidates (profile.md 15)
Leaves (simplest to check): 0x1034C8 (0.17 ms/f, 291 instr, VU0), 0x179C50 (0.13, 106, segment vs triangle),
0x104580 (0.10, 1256, VU0). Short ones with one call: 0x143F28 (0.25, VU0), 0x27CC00 (0.16), 0x140FF8 (0.12),
0x145458 (0.10). The large ones (0x170DB8 0.78 ms/f / 2386 instr, 0x112380 0.27 / 4372, 0x228F90 0.14 / 2727) are
better served by the generic change (guest registers as locals in the recompiler, profile.md 15).
