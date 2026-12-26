# cpu2: one PGO session for items 1, 3, 4 of optimize-plan.md s.14.1 (+ GOW_GS_DRAWCACHE)

Agent cpu-cut1, 2026-12-25, coordinator's job. Preparation only: nothing heavy was built, nothing ran on the PC or the
console, nothing was installed.

## Branch

ext **gow2-cpu2** (worktree `ext/PS2Recomp-cpu2`) = gow2-irxfix 6947872 (= gow2-comb10 3bffa1f + the two IOP-only SMPD
commits; a fast-forward of the merge) + **cb5240e** = gow2-cpu1's GOW_GS_DRAWCACHE commit 9e64b57 cherry-picked.

## Items: status (item 1: first slice written, W1a below; item 3: first slice written, VIF-a below; item 4: written, OREF below)

| item | flag (reserved; off by default) | status | files (PGO TU = needs this session) |
|---|---|---|---|
| DRAWCACHE | `GOW_GS_DRAWCACHE=1` (=2 check) | **done** (cb5240e); **PC gate passed** (cpu2-chk: =2 bad 0 on 14 routes, tee 0 / 121) | `gpu/gs_hw_backend.cpp` (not PGO) |
| 4 output by reference | `GOW_GSOUT_REF=1` (=2 check) | **OREF written** (cpu-oref): PATH2 (VIF1 DIRECT) packets in guest RAM queued to GSStage as (pointer, size); only `-fsyntax-only` of the two TUs (aarch64, clean); not built, not run (section "OREF") | `gs/gs_stage.cpp`, `inc/gs/gs_stage.h`, one argument in `ps2_runtime.cpp`; **no PGO TU** (`ps2_vif1_interpreter.cpp`, `vu/ps2_vu1_pkt*.inl`, `ps2_memory.cpp`, gs_mesh.h untouched) |
| 3 VIF segment plan replay | `GOW_VIF_PLAN=1` (=2 check) | **VIF-a written** (cpu-vif): span plans of the walk (`vu1pktGameWalk`); only `-fsyntax-only` of the VU1 core TU (aarch64, clean); not built, not run. Classify / MSCAL glue not written (section "VIF") | new `vu/ps2_vu1_pkt_plan.inl`, the hook in `vu/ps2_vu1_pkt.inl` (both in the PGO TU); `ps2_vif1_interpreter.cpp` **not** touched |
| 1 W1 set-up into the vertex stage | `GOW_W1_SETUP=1` (=2 check, =3 poison) | **W1a written** (ext 875dd7c, cpu-w1): path A's float groups of Skin / Lit runs deferred to the first tag's record; only `-fsyntax-only` of the VU1 core TU (aarch64, clean); not built, not run. Rest of W1 (strip families, the last tag) not written | `vu/ps2_vu1_pkt_setup.inl`, `vu/ps2_vu1_pkt_mesh.inl`, `vu/ps2_vu1_pkt_lazy.inl`, `vu/ps2_vu1_pkt_batch.inl` (all in the PGO TU); **not** `gs_mesh.h`, the shaders or `vu/ps2_vu1_pkt.inl` |

**PC gate passed for all four flags (cpu2-chk, 2026-12-25, exe of ext 1d6b2d0; section "PC gate"):** every =2 check
mode bad 0 on the fight route plus 13 level / boss / movie routes, W1a =3 + VCHK 0 bad vertices, VIF-a off under GOW_VU1_LAZY,
tees 121 / 0 for each flag alone and all four together (with and without RAWCPU). OREF verified only on the routes
listed there. All four may be =1 in the GEN session.

Why not written in this job: the plan's own efforts are M (item 4), M-H 4-6 days (item 3) and M-H 5-8 (item 1), each
with its own check mode (chain-stream / KEYCHK-style walker-vs-plan, SETCHK + VCHK + RZCHK), and this agent's context
is used up by the ranking, update_cpu1 and this preparation. Recommendation: one agent per item on gow2-cpu2 (disjoint
files except `vu/ps2_vu1_pkt.inl`: items 3 and 4 touch it, so 4 after 3 or one agent for both), each committing to
gow2-cpu2 behind the flag above; the GEN build waits until all three are in and their PC check modes pass.

Handoff notes per item (what was found here):
- **4**: the LR sample (optimize-plan s.10, t1) puts the worker's out-of-line memcpy mostly in `KeyTab::rehome` (5.3 %
  of memcpy samples) and `ps2_gs_stage::push` (4.8 %); the XGKICK copy cannot be by reference. By reference only for
  DIRECT / PATH2 payloads read in place from guest RAM (`PS2Memory::submitGifPacket` <- `ps2_vif1_interpreter.cpp:516`)
  when the arbiter is empty and the stage runs (the condition `gifDirectBuffer` already uses). Lifetime: the stage is
  part of the worker for sync (`waitIdle` in the worker-idle wait), so the bytes are protected exactly as long as the
  worker's own reads of them are - check that the pointer is guest RAM and not a worker scratch copy. Stage side: a
  Packet entry kind (path, ptr, size) processed in order with the copied ones. Expected gain small (ceiling ~0.3 of the
  0.93 memmove at 1785); ranked #4 for that reason.
- **3**: entry points `vu1pktGameWalk` (`vu/ps2_vu1_pkt.inl` ~3410, `vu1pkt::walk`) and `PS2Memory::processVIF1Data`
  (`ps2_vif1_interpreter.cpp` 499 / 769); plan key = the segment's VIFcode words + VIF register state (CYCLE / MASK /
  ROW / COL / STMOD / ITOP / BASE / OFST) + MPG upload generation; design in gs-worker-lots.md lot 2.
- **1**: the later tags already run their set-up on the GPU since gow2-gpu23 (`tagDefer`, `gsmesh::setupRows`); W1
  extends it to path A / pro / first and last tagT of Skin / Lit, then the strip families 13 / 14 (stripPos,
  tagT<Skin28> / <Ad23>); design in gs-worker-lots.md lot 3 and native-render.md s.14.

## W1a: path A's set-up groups on the GPU (agent cpu-w1, 2026-12-25; code only)

**What.** gow2-gpu23 (native-render.md s.14) already sends the later tags' set-up groups of Skin / Lit runs to the mesh
vertex stage (`tset::tagDefer`: the record carries the inputs, `meshSetup` in `kVsMeshMain` / `gsmesh::setupRows` compute
them). The run's first tag still had path A compute them on the worker. W1a does for path A what tagDefer does for a
later tag: with `GOW_W1_SETUP=1`, `tset::pathA` skips its four float groups (0x0428 the second matrix, 0x05f0 the light
rows and the second matrix's, 0x0760 the matrix and the second matrix scaled) and leaves their inputs in `tset::g_defer`
in tagDefer's format (raw matrix rows, raw loaded second-matrix rows, light rows and scale rows normalised, flags
kSetM2 / kSetLr, `full`), so **the first tag's record is a deferred record like any later tag's: gs_mesh.h, setupRows, the
GLSL and dksh_rz.py are unchanged** (no generated-code rebuild; only the VU1 core TU and what it includes).
ERLENG, the lights' ERSQRT / RSQRT, the colour rows, texGen, 0x11d0 and everything integer stay on the worker.

**Where it is taken.** Path A runs before the run knows whether it is on the mesh path, so the groups are "pending":
- `tv::mesh::begin` (Skin / Lit runs, default gate: kinds 5 / 4, not 18): the run active and `deferOk` (stage 2's own
  conditions) -> `g_defer.on = true`, the first tag's `tv::mesh::tag` records them as it records a deferred later tag;
  otherwise the groups are finished there (`w1Settle` = `tagFloat` with `keepP`: P is path A's ERSQRT, not ERLENG).
- every other path-A run with the full set-up (kinds 6, 7, 28, 33-35, the kX / generic loops) finishes them in
  `lazy::flushAll` (runUnlit calls `flushAll(kFwNotMesh)` for every such run after the mesh begins and before the first
  vertex loop: a safety net, exact whenever it runs).
- after begin the run's registers m, m2, lr, lr2, ACC, MAC are stale (`g_w1.stale`): the next tag's set-up (`tagT` /
  `tagDefer`, hook `w1Retire`) drops them when it is a full set-up from the same header flags word (i10: the same branch
  words, so it writes every one of them), else finishes them first; a fallback of the first tag (`mesh::tag`'s undef)
  finishes them; the run's values are dropped at its end (`ra` is a local of runUnlit; mesh::finish / the CPU uses of a
  record go through setupRows).
- arming only where all of this holds: in place on the run's values (pathAChecked's typed form, no KCHECK, typed set-up
  on), full set-up, no texGen (i1 >= 0), no 0x11d0 (i5 >= 0), **>= 2 tags** (`sv::g_runTags`: a one-tag run's first tag is
  its last, whose rows `gsmesh::setLast` would compute again on the worker), stage 2's static conditions (Skin or Lit
  family on, `tailMode() >= 1`, no CHECK / vskip), every group input in the bounded form (`bigWithin<kBoundF>`, as
  tagDefer), and the header packet kicks (`w1HeaderKicks` = kickHeader's test: the only decline between path A and
  begin, so pending groups never outlive the run). A run start (`proChecked`) clears both states without touching them.

**Exactness argument.**
1. The groups are the same operations on the same inputs as tagT's (secondMatrixV with I = -2^-9, lightRows3V,
   scaleRows4V; order second matrix -> light rows -> scaled rows), so the record is bit for bit tagDefer's for those
   inputs, and gpu23's SETCHK (8.43 M deferred tags, 0 rows different) and VCHK cover the record -> vertex step.
2. Nothing in path A after a group reads its outputs: m2 feeds only the second light rows, texGen (excluded) and its
   scaling; lr / lr2 only texGen; the scaled rows nothing; ACC after the second matrix is overwritten whole at 0x0480
   (`aFin<15>(acc, 0)`, which also sets the MAC state) and the second matrix's MAC result is never kept; after the light
   rows nothing reads ACC / MAC before the scaled rows overwrite both. So the deferred registers can be filled in later
   (tagFloat) with exactly path A's final values.
3. A bound failing mid-way (light rows or scale rows outside) computes the skipped groups on the spot in order
   (`catchUp`, ACC restored around the late second matrix), then path A goes on as before: the old result.
4. Between path A and the first tag's loop nothing reads the deferred registers (kickHeader reads the header buffer,
   the begins read flags); the first tag's loop on the mesh path is `tv::mesh::tag` (typed loop on, no KCHECK: deferOk).
5. A later full tag from the same i10 writes P, m2 (i6 < 0), lr (i3 < 0), lr2 (both), m, m2 scaled, ACC and MAC from its
   own inputs (tagT; a deferred later tag's tagFloat does the same), so the stale values are never read; any other
   reader finishes them first.

**Check modes (PC first, then console).** `GOW_W1_SETUP=2`: every path A that could defer also runs the old path A on a
copy (`g_w1Ex`): deferred ones finish the groups on a copy and compare every register, ACC, I / Q / P, vi, MAC and AOut
with it; not deferred ones (a bound, a catch-up, texGen, 0x11d0) compare the result itself; the record's rows go
through tv::mesh::tag's SETCHK against the old registers (`[gpu-mesh-setchk]`, the stats' setChk / setBad).
`[w1-setup] mode .. armed .. to record .. finished .. dropped .. check .. bad ..` every 2^16 arms (2^20 in mode 1).
`GOW_W1_SETUP=3`: the deferred registers are NaN until finished (a read that the argument says cannot happen shows as
NaN vertices in VCHK / the tees).

**Test plan (none run yet).**
1. PC (gs worker on, `GOW_GPU_MESH=5 TAIL=1 AFAIL=1`, fight + Rhodes Load): `GOW_W1_SETUP=2` -> check bad 0, setBad 0;
   `GOW_W1_SETUP=3 GOW_GPU_MESH_VCHK=1` -> 0 bad vertices; tees (`tee_ab.sh`, 121 shots) with `GOW_W1_SETUP=1` -> 0 px;
   `GOW_GPU_MESH_VSTATE=1` with =1: no new diffs. Also `GOW_W1_SETUP=1` with `GOW_VU1PKT_KCHECK=1` must not arm.
2. Console (after the PC passes, in the cpu2 GEN session's arm ON as planned): `[w1-setup]` armed / to record ratio,
   `GOW_VU1PKT_KINDTIME=1` set-up phase of K5 / K4 (path A was 0.86 ms/f at 1785), worker ms/f ABBA vs flags off; GPU
   time (`GOW_DK_GPU_TIME=1`): the first tag now pays the vertex stage's set-up like the later ones.

**Expected (ESTIMATED).** The deferrable share of path A is its four group calls (~40-50 % of path A's 0.86 ms/f at 1785,
p1 sampler s.1a): worker about -0.3 .. -0.5 ms/f at 1785, **-0.5 .. -0.7 at 1020**; GPU +0.05 .. +0.15 (one more
deferred tag per Skin run, ~1 in 7). Most of W1's -1.5 .. -3.0 ceiling is not in W1a.

**What is left of W1** (not written): (b) the last tag (`t + 1 < nTags` in the later-tag loop is in `vu/ps2_vu1_pkt.inl`,
owned by items 3 / 4; deferring it only pays if `gsmesh::setLast` stops recomputing its rows: setLast from the record's
last vertex on the GPU side or from a cached row set); (c) the strip families 13 / 14 (stripPos, `tagT<Skin28>` /
`<Ad23>` vertex kernels: they need their own vertex-stage code, i.e. the GLSL, `dksh_rz.py` and very likely
`gs_mesh.h` -> the 2-3 h rebuild); (d) the prologue `pro` (0.57 ms/f) is mostly the sphere / cull decision and stays.

## VIF-a: span plans of the VIF walk (agent cpu-vif, 2026-12-25; code only)

**What.** `vu1pktGameWalk` (the GS worker's walk of the register / UNPACK commands between two other VIF commands,
`vu1pkt::walk`, gow2-nat25) is a dependent chain: each command's offset is known only after the previous command's
decode (UNPACK size from NUM, VN / VL and CYCLE), so its command-word loads (cold EE RAM) come one after another, and each
command pays the size / CL / WL / completeness arithmetic. The game sends the same spans every frame (REF'd model packets
at the same EE addresses). With `GOW_VIF_PLAN=1` (new `vu/ps2_vu1_pkt_plan.inl`, `vu1pkt::plan`, hooked at the top of
`vu1pktGameWalk`; nothing else changed):
- the first walk of a span records its commands in a direct-mapped slot keyed by the span's address `data + pos` (1024
  slots, <= 32 steps each, 12 bytes a step: VIFcode word, offset from the span start, UNPACK payload bytes; ~420 KB bss),
  with CYCLE at the span start;
- a later walk at that address with the same CYCLE prefetches every recorded command word at once (the chain's loads in
  parallel), then per step: the step complete inside the call's bytes? load the word, equal to the recorded one? apply it
  (walk's body; only the payload size comes from the record, address / mode / CL / WL / mask from the live registers,
  STMASK / STROW / STCOL payloads and UNPACK sources from the stream, the UNPACK through the same `unpackInto`);
- the first step that differs or would be incomplete ends the replay; the plain walk takes over from there and records the
  rest into the slot (the matched prefix kept). After the last step the plain walk always runs on (it stops at once on the
  command that ended the recorded span, or goes on, recording);
- a span whose first command walk would not apply (IRQ bit, MSCAL / DIRECT / MPG / ..., < 4 bytes) returns at once without a
  slot (processVIF1Data calls the walk before every command of its general loop);
- not with `GOW_VU1_LAZY` (lazy::g_mode > 0: the plain walk); `GOW_VU1PKT_KINDTIME=1` times the plan path as the walk.

**Exactness argument.**
1. Induction over the steps: before step k the registers equal what the plain walk would have at that offset. Step 0's
   offset is 0 for both. If steps 0..k-1 were applied, the plain walk's offset for command k is the sum of their sizes; a
   size depends only on the command word (verified equal) and, for an UNPACK, on CYCLE at that command, which is the
   span's start CYCLE (checked equal) changed only by STCYCL words among the earlier steps (verified equal). So the
   recorded offset and payload size are the plain walk's.
2. A step is applied only if its bytes end inside `[q, q + m)` (the recorded offset of the next step / the span end <= m):
   the walk's own completeness tests (`pos + 4 <= n`, `pos + 4 + u.bytes <= n`, `+8` for STMASK, `+20` for STROW /
   STCOL) all pass; the word has no IRQ bit (only applied commands are recorded, and the word is equal).
3. The apply is walk's body for that word: the same Unpack fields (vn, vl, masked, num, cl / wl from r.cycle, addr with
   r.tops, usn, mode from r.mode, mask from r.mask, src in the stream, bytes = the walk's value by 1.), the same
   `unpackInto` (u.row / u.bytes are not read by it); the register commands the same assignments. r.code / r.num are
   set after the last applied step to its word (nothing between reads them: unpackInto does not read r).
4. Stopping early at any step and handing the rest to the plain walk is exact because walk's whole state is (r, the VU
   data block, pos): it is resumable at any command boundary. The address key and the slot contents are only hints: a
   stale slot, a collision or a changed stream fails the word compare / the CYCLE test / the bound and falls back.
5. The stream bytes are only read; the writes go to the VU data block and r, which do not alias the stream (EE RAM or the
   chain's join / inline buffers).

**Check mode.** `GOW_VIF_PLAN=2`: every span runs the plan path on the real state and the plain walk on copies of the
registers and the 16 KB data block; offsets, all 23 VIFRegisters words and the 16 KB compared; on a difference the
plain walk's result is restored (old result kept) and `[vif-plan] BAD ..` printed (first 16).
`[vif-plan] mode .. spans .. empty .. hit .. partial .. miss .. steps .. recorded .. check .. bad ..` every 2^14 spans
(=2) / 2^20 (=1). `bad` must be 0; hit / (hit + partial + miss) and steps / recorded show whether the plans repeat.

**Test plan (none run yet).**
1. PC (gs worker on, the usual mesh env, fight + Rhodes Load + BOG80): `GOW_VIF_PLAN=2` -> bad 0, hit ratio (expected
   high for in-place chains, low for inline CNT copies); `GOW_VIF_PLAN=1` tees (`tee_ab.sh`, 121 shots) -> 0 px; with
   `GOW_VU1_LAZY=1` the `[vif-plan]` line must not appear (plan off); `GOW_VIF_PLAN=1 GOW_W1_SETUP=2` together: both
   check counters 0.
2. Console (the cpu2 GEN session's arm ON already sets `GOW_VIF_PLAN=1`): then on the USE package `GOW_VU1PKT_KINDTIME=1`
   `[vu1-kind] vif ms` with the flag on vs off, worker ms/f in ABBA pairs vs flags off.

**Expected (ESTIMATED).** VIF-a covers only the walk's own time (walk 0.54 of the 1.18 walk / parse ms/f at 1785, s.9):
worker **-0.15 .. -0.35 ms/f at 1785, -0.2 .. -0.5 at 1020**, the high end only if the walk is stall-bound on the
command words (the prefetch burst is the main lever); 0 or a small loss if the slot loads miss as often as the words.
The rest of item 3's ceiling is **not written**:
- VIF-b, the classify memo in `vu1pktGameRun` (kindOf / codeInfoFor / isProgram ~0.33 ms/f): exact only if it also
  reproduces their side effects (codeInfoFor's slot pick `cur` and LRU ticks, isProgram's `gates()` copy), keyed by the
  canonical generation, pc and the header entry word; a cached result per (gen, pc, entry) with those side effects
  replayed is the next slice;
- VIF-c, the MSCAL glue of processVIF1Data's general loop (the loop top, the opcode chain, DBF / TOPS, the direct run):
  needs a span plan that crosses the MSCAL in `ps2_vif1_interpreter.cpp` (to be checked: that vu1AsyncWait / vif1RecFlush do
  nothing on the direct-run path); the 0.36 ms/f of processVIF1Data is mostly per-command overhead there.

## OREF: worker output by reference (agent cpu-oref, 2026-12-25; code only)

**What** (ext gow2-cpu2 b749749). On the GS worker every PATH2 packet (a VIF1 DIRECT / DIRECTHL payload: `processVIF1Data` ->
`submitVif1DirectPayload` -> `submitGifPacket` -> `GifArbiter::submitAndDrain` -> the arbiter's process function in
`ps2_runtime.cpp` -> `ps2_gs_stage::push`) was copied into the stage's packet buffer (`prepareAppend` + vector insert =
the out-of-line memmove; profile.md / vu1.md: ~25-31 % of the worker's memmove). With in-place chains (GOW_CHAIN_INPLACE,
default on) the payload pointer is already guest RAM whenever the DIRECT lies inside one RAM segment. With
`GOW_GSOUT_REF=1` `push` queues such a packet as an entry (pointer, size, path, kRef) in the same `Packet::sizes` list and
the stage passes the pointer to `GS::processGIFPacket` in order with the copied packets (whose running offset into
`Packet::data` skips the kRef entries). Conditions, all tested in `push` (`refHow`): path == PATH2, size >= 128 bytes,
`[data, data + size)` wholly inside `[rdram, rdram + PS2_RAM_SIZE)` (the range `start()` gets from
`PS2Runtime::syncCoreSubsystems`). Everything else is copied as before: XGKICK output (already written straight into the
stage buffer by `gifDirectBuffer`, and VU memory is overwritten by the next UNPACKs), PATH3, PATH2 packets the arbiter had
to queue (its own copy, not guest RAM), DIRECTs split across segments (`m_vif1DirectPayload` / `m_vif1Join`), the inline
bytes of a chain (small blocks, scratchpad: the job's DMA buffer, returned to the pool after the job) and non-in-place
chains (`item.data`, same). A kRef entry adds `size` to `stagedBytes` / `inFlightBytes` exactly as the copy did, so the
flush (16 KB), wake (64 KB) and queue bound (4 MB) points, and therefore the stage's processing times, are unchanged.
No other file: `vu/ps2_vu1_pkt.inl` (W1a's and VIF-a's hooks), the PGO TUs and `gs_mesh.h` are untouched, so this item
does **not** make the worker's PGO profile stale.

**Exactness argument.**
1. The stage calls `process(path, bytes, size)` with the same path, size and order for every packet; only where the
   bytes are read changes, and the frontend takes them as `const uint8_t *` and keeps no pointer past the call (the copy
   buffer is cleared and refilled right after each Packet, so any retention would already be wrong).
2. The bytes in place equal the copy iff guest RAM `[data, data + size)` is not written between the worker's push and the
   stage's `process`. Nothing on the worker or the stage writes guest RAM (VIF1 / VU1 / the GS frontend write VU memory,
   GS state and the backend). The EE / IOP threads could: this is the assumption GOW_CHAIN_INPLACE already ships with
   ("the game does not rewrite those blocks before the worker has read them", GOW_CHAIN_VERIFY: 0 changed blocks),
   extended from the worker's read to the stage's. Every EE access that syncs with the worker (`waitGsWorkerIdle`) also
   waits for the stage (`ps2_gs_stage::waitIdle`), so the extension is the stage's lag behind the worker only; it is the
   same lag as with copies (point 3), which is what =2 measures. **So OREF is exact if =2 shows 0 bad** on the routes;
   it is not exact by construction (there is no write tracking of guest RAM).
3. Because the accounting is unchanged, =2 (copied + compared at the moment =1 would read) sees the same push -> process
   windows as =1 would have.
4. Mode 0 (default): `g_refMode` 0, `push` takes one never-taken branch more; entries carry `how = kCopy`.

**Check mode.** `GOW_GSOUT_REF=2`: every eligible packet is copied (the stage processes the copy: the old result) and its
entry carries the pointer (kCheck); right before `process` the stage compares the bytes in place with the copy
(`refCheck`). `[gs-out-ref] mode .. path2 .. ref .. (KB) small .. outside .. check .. bad ..` every 2^14 PATH2 pushes (=2)
/ 2^18 (=1) from the producer; the first 16 differences as `[gs-out-ref] BAD #n: guest <addr> size .. first differing
byte ..`. `bad` must be 0; `ref / path2` and the KB show how much of the PATH2 volume goes by reference (the rest is
`small` or `outside` = inline / split / queued).

**Test plan (none run yet).**
1. PC (gs worker on, the usual mesh env; fight + Rhodes Load + BOG80 + a menu / movie pass for PATH2 IMAGE): `GOW_GSOUT_REF=2`
   -> bad 0 and the ref share; `GOW_GSOUT_REF=1` tees (`tee_ab.sh`, 121 shots) -> 0 px; with `GOW_CHAIN_INPLACE=0` the
   `ref` count must be ~0 (nothing in guest RAM is pushed); `GOW_GSOUT_REF=2` together with `GOW_VIF_PLAN=2 GOW_W1_SETUP=2`:
   all three check counters 0.
2. Console (the cpu2 GEN session's arm ON already sets `GOW_GSOUT_REF=1`; =2 for one route of the USE package first):
   worker ms/f ABBA vs flags off, `GOW_GSW_FINE=1` vif share, GSStage busy (the stage now reads guest RAM, colder than its
   own buffer: it has idle time on core 3).

**Expected (ESTIMATED).** PATH2 pushes ~25-31 % of the worker's memmove (0.93 ms/f at 1785, p1) plus their share of
range_insert / prepareAppend: worker **-0.2 .. -0.35 ms/f at 1785, -0.3 .. -0.5 at 1020**, times the `ref` byte share =2
reports (lower if many DIRECTs are inline). Below s.14.1's -0.6 .. -0.9, which counted copies that cannot go by reference
(the XGKICK / kick output, KeyTab::rehome). GSStage +0 .. +0.2 ms/f (in place reads miss more), on core 3's idle time.

## PC gate (agent cpu2-chk, 2026-12-25): every flag passes, OREF included

**Exe.** `port/cpu2/bin/ps2EntryRunner.exe` md5 fcbe1ad9bad446c5de12e41367bd2ce8 = ext gow2-cpu2 **1d6b2d0** = b749749 + one
PC-only window change (`ps2_pad_rumble_win.cpp`, `GOW_WINDOW_HIDDEN`; not compiled for the Switch, no flag code touched).
It was built by `port/cpu2/seedbuild.sh` (seed.sh from comb10's tree, pcbuild.sh = port/pwr's recipe: the seeded eenat
lots deleted, MSVC -O2 -Ob1, no /Zi /DEBUG, -m:1, BelowNormal; first build 1835 s because the whole IOP lib and the 206
runner unity files rebuilt, then 51 s). Every run went through `port/cpu2/checks.sh` / `levels.py`: GS worker on as on the
Switch (`PS2X_GS_WORKER=1 GOW_GS_FINISH_ASINCRONO=1`; the walk, W1a, VIF-a and OREF only run on the worker),
`GOW_GPU_MESH=0x3FFF35 TAIL=1 AFAIL=1 GOW_EE_PACE_STEPS=64`, audio off, no pad. Each run used the PC lock, the
**separate hidden desktop** (port/hw/gowdesk, docs/pc-test-windows.md) and the outside window watcher. All 26 runs on the hidden desktop
reported `visible 0`. Logs: port/gen/runs/cpu2*/, tee_cpu2*/, port/cpu2/fc/runs/cpu2_*/, port/cpu2/{chk_*,levels}.out.

**Check modes, fight route (port/gen/run.sh, 330 s; last counter line):**

| flag / mode | result |
|---|---|
| `GOW_GS_DRAWCACHE=2` (+ PERF_DIAG) | sends 5270479, fast 2717352, lookups 5270479, hits 4969248 (94 %): **bad 0, bad_lookup 0** |
| `GOW_W1_SETUP=2` | armed 2490368, to record 2348585, finished at begin / flush 141782, dropped by a later tag 2348585, check 14789952: **bad 0**; SETCHK (`[gpu-mesh] .. setchk`) **bad 0** |
| `GOW_W1_SETUP=3 GOW_GPU_MESH_VCHK=1` | armed 524288 (VCHK slows the run to ~13 fps); VCHK **0 bad verts** of 13.4 M (every component 0), 0 bad triangle lists, sprite / line 0 bad |
| `GOW_VIF_PLAN=2` | spans 45056000: empty 6461631, hit 6734793, partial 111496, miss 31748080; steps 57.7 M of 209.5 M recorded; check 45056000: **bad 0** |
| `GOW_VIF_PLAN=2 GOW_VU1_LAZY=1` | only the `span plans on` banner, **no counter line** (0 spans through the plan: the plan is off under LAZY, as designed) |
| `GOW_GSOUT_REF=2` | path2 1638400, ref 466395 (8.5 GB), small 958585, outside 213420, check 466391: **bad 0** |

**The four check modes together** (`GOW_GSOUT_REF=2 GOW_VIF_PLAN=2 GOW_W1_SETUP=2 GOW_GS_DRAWCACHE=2`, `levels.py`, the
fullcheck reach and pad scripts: start-locator card, then 108 s of play or 182 s of fight, the movie 116 s). There were 13 runs on 9 start
locations, 4 boss fights and a movie. **Every counter shows bad 0 in every run:**

| route | OREF ref / path2 (KB by ref) | VIF-a check (hit) | W1a check | DRAWCACHE lookups |
|---|---|---|---|---|
| level RHOD10 | 210644 / 770048 (4.4 GB) | 17.3 M (2.79 M) | 4.89 M | 2.07 M |
| level ISLE20 | 170124 / 622592 (2.7 GB) | 11.6 M (2.63 M) | 2.84 M | 1.78 M |
| level BOG80 | 175448 / 655360 (2.6 GB) | 14.7 M (1.82 M) | 2.80 M | 1.87 M |
| level PEGA50 | 184539 / 671744 (3.7 GB) | 12.3 M (2.02 M) | 2.11 M | 1.51 M |
| level PAL17 | 254307 / 868352 (4.6 GB) | 11.6 M (2.03 M) | 2.54 M | 1.47 M |
| level SPIR40 | 156999 / 573440 (6.1 GB) | 15.7 M (2.17 M) | 4.89 M | 1.40 M |
| level ATLAS230 | 193556 / 704512 (4.7 GB) | 13.6 M (2.02 M) | 3.00 M | 1.58 M |
| level ZEUS10 | 211587 / 770048 (5.2 GB) | 11.9 M (2.22 M) | 2.91 M | 1.66 M |
| boss Colossus of Rhodes (RHOD10 card, fight script) | 407598 / 1458176 (7.7 GB) | 35.1 M (5.35 M) | 9.89 M | 4.45 M |
| boss Kraken (PAL17 card, fight) | 526540 / 1720320 (8.0 GB) | 23.3 M (3.57 M) | 4.84 M | 2.89 M |
| boss Theseus (ISLE20 card, fight) | 306789 / 1081344 (3.0 GB) | 23.2 M (5.07 M) | 5.47 M | 3.76 M |
| boss Zeus / Blade of Olympus (RHOD50 card, fight) | 193816 / 720896 (2.8 GB) | 16.8 M (4.88 M) | 5.41 M | 2.11 M |
| movie COLOSSUSEYE (GOW_MOVIE) | 215361 / 786432 (4.5 GB) | 17.1 M (2.78 M) | 5.20 M | 2.17 M |

Every run reached gameplay (state 11). The reach is fullcheck's (start-locator cards `port/fullcheck/cards/st_<L>.ps2`, the
same ones the fc10 suite PASSED with against PCSX2); the logs do not name the level, so the level is the card's.

**Tees (port/gen/tee.sh, 121 shots, GS worker on, no RAWCPU unless marked):**

| tee | flags | result |
|---|---|---|
| tee_cpu2z | none (control) | shots 121 nonzero 0, stale 0 |
| tee_cpu2d | GOW_GS_DRAWCACHE=1 | shots 121 nonzero 0, stale 0 |
| tee_cpu2w | GOW_W1_SETUP=1 | shots 121 nonzero 0, stale 0 |
| tee_cpu2v | GOW_VIF_PLAN=1 | shots 121 nonzero 0, stale 0 |
| tee_cpu2o | GOW_GSOUT_REF=1 | shots 121 nonzero 0, stale 0 |
| tee_cpu2all | all four =1 (DRAWCACHE, W1_SETUP, VIF_PLAN, GSOUT_REF) | shots 121 nonzero 0, stale 0 |
| tee_cpu2allr | all four =1 + GOW_GS_HW_RAWCPU=1 | shots 121 nonzero 0, stale 0 |

**Verdict.** DRAWCACHE, W1a and VIF-a are exact on every route (they are exact by construction, and their check modes
agree). **OREF survives**: 0 bad in 466391 (fight) + 3.21 M (13 routes) compared packets. Its assumption is that guest RAM under a by-reference
PATH2 packet is not rewritten between the worker's push and the stage's process. That is **verified only on the routes
tested**: the fight route of port/gen/run.sh (Rhodes card, arena fights, 330 s), the levels RHOD10, ISLE20, BOG80,
PEGA50, PAL17, SPIR40, ATLAS230 and ZEUS10, the fights Colossus of Rhodes, Kraken, Theseus and Zeus / Blade of Olympus,
and the movie COLOSSUSEYE. It is not exact by construction: a route that rewrites a chain block early would show as
`[gs-out-ref] BAD`. Run the =2 check first on any new route class. Not tested: GOW_CHAIN_INPLACE=0 (the ref count should
then be ~0) and RAWCPU with each flag alone. **All four flags may be used =1 for the GEN session.**
Also noted: VIF-a's hit ratio is low on every route (15 % of spans on the fight, 12-29 % on the other routes; misses 57-76 %), so
its gain will be at the low end of the estimate unless the slot keying is improved (most spans are seen with a new
address or CYCLE).

## One profile for everything: yes, one console session, two arms per route

The flags are runtime env switches, so the instrumented package (PS2X_PGO=GEN) contains both the items' code and the
code they bypass. A profiling build with the flags forced on would leave the flags-off paths untrained, and the
control (flags off) would then run on cold code: the PGO gain and the items' gain would not separate. So each route is
run **twice in the same session, arm ON (all flags on) and arm OFF**, and the eight runs' .gcda are merged with equal
weights (`port/cpu2/merge.sh`, gcov-tool). Both paths get counts; shared code gets both arms' counts.

**Control = the same USE package with the flags off** (the flags are env, so the item build and the control are one
binary): `update_cpu2` flags off vs `update_irxfix` (old profile) = the new profile's gain; `update_cpu2` flags on vs
off = the items' gain. No second USE build is needed. (If the coordinator wants a control binary without the items'
code at all, it cannot use this profile: every function the items changed would fail `-Werror=coverage-mismatch`, as
update_comb10's USE build did on the old profile; it would need its own GEN session. The env-flag control is the only
clean one for a single session.)

Only if a GEN run crashes or an item's flag changes the picture would a second session be needed (a GEN re-run of the
failing arm after the fix): the session layout is per arm, so it can be repeated for one arm.

## Routes (sess_gen.sh, handheld, console_hw_c10.sh's default clocks for GEN as comb10's session)

| run | route | phase / card | length | GOW_PGO_DUMP_AT |
|---|---|---|---|---|
| f1_on / f1_off | fight 1: sw-ab3's fight (hw_test.mcd pad-script save, then the fight) | `1x` | ~330 s | 150,300 |
| f2_on / f2_off | fight 2: the CMBT11 arena (bonus arena, Load + stay, the stay attacks) | `3`, `st_CMBT11.ps2`, LOAD_STAY 180 | ~275 s | 100,250 |
| r_on / r_off | Rhodes Load: gameplay + the Zeus / Blade of Olympus in-engine cutscene | `3`, `st_RHOD50.ps2`, LOAD_STAY 150 | ~245 s | 100,220 |
| x_on / x_off | exploration: Bog of the Forgotten (BOG80, light shafts, mip) | `3`, `st_BOG80.ps2`, LOAD_STAY 150 | ~245 s | 100,220 |

Arm ON env: `GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1` (`ARM_ON` overrides); arm OFF: none.
8 runs, ~40 min of game + ~5 min per run of install / pull / restore: **~80-90 min hold**. The instrumented build runs
slower (comb10gen: ~37 fps in the fight), which is fine for counts.

## Scripts (all prepared, none run)

| script | what | when |
|---|---|---|
| `build_bg.sh` PGO=GEN `update_cpu2gen` | instrumented package (whole ps2_runtime), overlay `/root/cpu2g-ov` over `/root/irxfix-ov` + gow2-comb9's pair | coordinator's go (heavy) |
| `sess_gen.sh` | the GEN console session above | coordinator's go, after sw-clk3's queue |
| `merge.sh <run dirs>` | merge into `/root/pgo-data-cpu2` (`/root/pgo-data` = update_comb10's profile stays) | after the session |
| `build_bg.sh` PGO=1 `update_cpu2` | worker-only PGO USE with the new profile, overlay `/root/cpu2-ov` | coordinator's go (heavy) |
| `runcon.sh` | = port/comb10/runcon.sh with output in port/cpu2 | used by sess_gen.sh |
| PC: `port/cpu1/pcbuild.sh` + `checks.sh` | DRAWCACHE tee (0 / 121); a cpu2 PC build + the items' check modes come with the items | after the user stops playing |

## Heavy builds: estimates (not measured on this branch)

| build | what recompiles | estimated time (JOBS 4, nice 19) | estimated WSL peak RAM |
|---|---|---|---|
| GEN `update_cpu2gen` | the whole ps2_runtime instrumented (~63 C++ objects, as update_comb10gen: 63 steps) + link | ~45-70 min (comb10gen ran -j1; the VU1 core TU alone is the long pole, ~15-20 min) | ~6-8 GB (4 jobs, the VU1 core TU ~3-3.5 GB of it; trim1's -j1 build peaked at 3.6 GB) |
| USE `update_cpu2` | the two PGO TUs + the items' changed files (+ every generated unit if item 1 changes `gs_mesh.h`) + link | ~20-30 min; **~2-3 h** if gs_mesh.h changes (full generated-code rebuild) | ~4-5 GB (~8 GB with the generated units at -j4) |
| PC DRAWCACHE exe (`port/cpu1/pcbuild.sh`, MSVC -m:1) | gs_hw_backend.cpp + link | ~15-25 min (gsl1: one backend TU) | ~3-6 GB (comb10's PC build peak 5.6 GB) |
Peaks are logged by build_bg.sh in `peak_<name>.txt` (WSL used MB, 20 s samples).

## GEN build, profile session, USE build (agent cpu2-gen, 2026-12-25)

**GEN `update_cpu2gen`** (`PGO=GEN bash port/cpu2/build_locked.sh update_cpu2gen` = build_bg.sh under the heavy build
lock, JOBS 4, nice 19; ext gow2-cpu2 1d6b2d0): EXIT 0, main md5 **e0c73390e89ebc82dc77d92a88d2deec**, ELF
`/root/elf_update_cpu2gen.elf` (text 72.5 MB), overlay /root/cpu2g-ov 1.4 GB; ~40 min (06:3x-07:14). Windows free RAM
touched 5 GB once near the end (the link); no pause was needed. prune_elf.sh before the build freed 5 GB in WSL.

**Profile session** (handheld, FTP, console_hw_c10.sh, default GEN clocks EMC / GPU max as comb10's GEN session). Each
run took ~15-19 min with install / counter pull / store pull / restore, so 8 runs would have been ~2.2 h in one hold: the
session was split into **two holds, one arm each** (`sess_gen_arm.sh` = sess_gen.sh with `ARMS`; hold 1 arm ON 07:15-08:21
via sess_gen.sh stopped after x_on, hold 2 `ARMS=off` 08:21-09:24, 3748 s). Every run: test main installed and read back
e0c73390, **ACCEPT ok**, LOADCHK ok (the three Load routes), 2 dumps, **57 of 57 .gcda pulled**, the default restored and
read back 61d8e6a8 after the run, SD at the end `log_prev.txt log.txt users lang` (x_off/final_ls.txt), no store / pgo
folder left. Montages (looked at, all correct): `port/cpu2/{f1,f2,r,x}_{on,off}_montage.jpg`.

| run | route | result | montage |
|---|---|---|---|
| f1_on / f1_off | sw-ab3 fight (1x) | ACCEPT ok / ok | menu, save, arena fight: correct |
| f2_on / f2_off | CMBT11 arena, Load + 180 s | ACCEPT + LOADCHK ok / ok | **the arena stays on the challenge text box (needs triangle); Kratos stands, no fight**: correct rendering, but the route trains a static arena scene, not combat |
| r_on / r_off | RHOD50 Load + 150 s | ACCEPT + LOADCHK ok / ok | gameplay, then the Zeus in-engine cutscene, ends on the FMV: correct |
| x_on / x_off | BOG80 Load + 150 s | ACCEPT + LOADCHK ok / ok | light shafts room, Kratos attacks in place: correct |

Arm ON counters (f1_on log): `[vif-plan] .. bad 0` (hit 6.4 M of 45.1 M spans), `[gs-drawcache] .. bad 0 bad_lookup 0`.
Store pulls (`ftp_tree.py gettree`) timed out on several runs (a TimeoutError traceback in the run log, harmless: the
store is only kept for inspection); they cost most of the per-run overhead.

**Merge** (`port/cpu2/merge_all.sh` = merge.sh over the 8 run dirs, paths with spaces quoted; equal weights, gcov-tool):
8 runs x 57 .gcda -> **`/root/pgo-data-cpu2` 57 files, 924 KB** (ps2_vu1_core.gcda 315 KB, ps2_vif1_interpreter.gcda
16 KB); `/root/pgo-data` (update_comb10's profile) untouched. Log port/cpu2/merge.txt.

**Profile caveat (manager, 2026-12-25):** route f2 (CMBT11 arena) stayed on the challenge text box the whole 180 s, so
its quarter of the profile is a static arena scene, not combat; the combat counts come from f1 (and the in-place attacks
of x). If the A/B of update_cpu2 against the rebuilt control shows a **combat regression**, suspect this profile first
(re-run f2 with the text box dismissed, then merge again) before the items' code.

**USE `update_cpu2`** (`PGO=1 bash port/cpu2/build_locked.sh update_cpu2`: worker-only PGO USE on `/root/pgo-data-cpu2`,
PGO sources ps2_vu1_core.cpp + ps2_vif1_interpreter.cpp, overlay /root/cpu2-ov 1.3 GB over /root/irxfix-ov): EXIT 0, no
coverage-mismatch warning, main md5 **52eea99dda1a1bbb92ad05d99216d26f** (`port/switch/out/update_cpu2`, ELF
/root/elf_update_cpu2.elf, text 70.2 MB). The build was paused (SIGSTOP of the one remaining compiler, the VU1 core TU,
RSS 3.2 GB) 09:32-09:49 while Windows free RAM sat at 5.6-5.7 GB (< the manager's 6 GB rule; the rest was other
processes), then resumed on the manager's one-time exception (stop only < 4 GB free or < 6 GB free commit; not hit).
Not done here (separate steps): the A/B pairs (update_cpu2 flags on vs off vs update_irxfix), the WSL cleanup of the GEN
intermediates (/root/cpu2g-ov 1.4 GB, /root/elf_update_cpu2gen.elf, port/switch/out/update_cpu2gen) and D: moves.
OREF stays verified only on the routes tested (PC gate section); the GEN session ran it =1 on the four console routes
above without a check mode.

## Console A/B of update_cpu2 (agent sw-cpu2ab, 2026-12-25): fight at 1785 done; HANDOFF
Scripts `port/cpu2ab/` (sess.sh one hold = one block, queue*.sh, console_hw_ab.sh = c8 copy without the save-store
pulls and with the launch check, ab.py = per-run loads + protocol verdicts, manifests `f17.lst` / `f10.lst`). Arms:
A = update_irxfix (installed default, run as test package), B = update_cpu2 flags off, C = update_cpu2 +
`GOW_GS_DRAWCACHE=1 GOW_W1_SETUP=1 GOW_VIF_PLAN=1 GOW_GSOUT_REF=1`; `GOW_DK_GPU_TIME=1` in all. ~10 min per fight run.
Results: docs/performance.md "cpu2 A/B 2026-12-25". **Fight at 1785, 4 pairs each: C vs B FAIL (worker +0.96 ms/f per
1000 VU runs; raw +0.34), B vs A PASS (parity, no grey zone).** C's flags are active (counters bad 0 on the console).
OREF stays verified only on the routes tested (PC gate section; on the console only this fight ran it, no check mode).

**Handoff (state at stop, 2026-12-25 ~12:50):**
- Coordinator's plan now: finish 1785 = **Rhodes r17, two holds `bash port/cpu2ab/sess.sh r17 ABCCBA` then `r17 CBAABC`**
  (or `queue2.sh` minus its f10 line). The **1020 part is dropped until after the fair** (r13_f10_A ran before the
  change; it is in f10.lst but has no pair). Delete `port/cpu2ab/stop.req` first (it stops every session).
- **Launch check (new, in console_hw_ab.sh, NOT yet run on the console):** before A on the tile the first tile must be
  GoW II (shotcheck.py tile vs ref/tile_gow2.jpg); the picker's 5th card must be "Claude" (shotcheck user) before its A,
  else B + stop; then title = 0100D0D0600C0000 and the boot log.txt (< 300 KB) must carry `[switch] saves: GOW_MC0=<test
  card> (env.txt)`; any failure HOME-closes whatever runs (restore now closes any title, not only GoW II) and sess.sh
  stops the session. Calibrated on 13 tiles / 13 pickers of this session (diff <= 5.1 / 9.8) and synthetic negatives
  (GoW 1 / hbmenu tile 60-62, other cards 32-45; threshold 20). Open risk: the boot log may not be flushed 10 s after
  launch (then the check fails safe and stops); watch the first run.
- Console at stop (~13:25): **no lock held**, installed main read back **61d8e6a8 = update_irxfix (the default)**,
  switch/gow2 = log_prev.txt log.txt users lang, no title running, no env.txt. Queue processes stopped (queue2.sh /
  sess.sh killed while waiting for the lock); `port/cpu2ab/stop.req` is still there.
- SD report (sd_report.py: SD listing, leftovers, CFW tools, free space): **got no answer**. It was killed after ~45 min
  without output (the recursive LISTs over sys-ftpd hang or crawl; its stdout is buffered, so nothing was saved).
  Re-run it without the recursive sizes (only `-`/`+` arguments) and with `python -u`.
- Read-only save backup (coordinator task): `port/cpu2ab/save_gap.sh` / `save_backup.py` / `sd_report.py`, output
  save_gap2.out (local). GoW II users (2 files), GoW 1 exefs (2 files) done with md5 x2; GoW 1 users and
  switch/gow env.txt / lang failed on sys-ftpd resets (10054): re-run those two lines of save_gap.sh (the retry loop
  in save_backup.py is new) in a gap, holding the lock.

## Parked (coordinator, 2026-12-25 ~13:00): update_cpu2 rejected, Rhodes 1785 skipped; restart after 14 Jan
- **Decision:** update_cpu2 is rejected (fight 1785: C vs B FAIL on the worker, B vs A parity, docs/performance.md
  "cpu2 A/B 2026-12-25"); the default stays **update_irxfix (61d8e6a8)**. Rhodes r17 at 1785 is **not run** (removed
  from the queue; `queue2.sh` must not be started again), the 1020 part stays deferred.
- **Saved:** ext branch `gow2-cpu2` head **1d6b2d0** (ext/PS2Recomp-cpu2 worktree, clean), annotated tag
  `cpu2-parked-2026-12-25` on it; master tag `cpu2-parked-2026-12-25` on adf1c9b (the cpu2 docs / scripts / results).
  Local only, nothing pushed. **Keep** the update_cpu2 package and its WSL overlay `/root/cpu2-ov` (and the cpu2 profile)
  until the restart: do not prune them.
- **Restart point (after the fair, 14 Jan):** single-flag A/B runs, one flag per arm against update_cpu2 flags off (B),
  same protocol and session scripts (port/cpu2ab/sess.sh: add arms per flag, e.g. `C=GOW_VIF_PLAN=1` only).
  Order: **GOW_VIF_PLAN first** (the main suspect: VIF-a plans recorded at a ~14 % hit rate), then GOW_W1_SETUP,
  GOW_GSOUT_REF (OREF), GOW_GS_DRAWCACHE. Fight at 1785 first (4 pairs, ABCCBA / CBAABC), then Rhodes as guard route.
  The launch check runs from the first run (see below).
- **Read-only save backup: done 2026-12-25 13:00-13:12** (port/cpu2ab/save_one.py / save_one.sh: one file per FTP
  connection, up to 3 tries with 20 / 60 s pauses, unbuffered output through redact_run.py in filter mode).
  `D:\Claude Archive\GoW-Saves-Backup\` (PROTECTED, GoW1 docs/storage.md): GoW1\2026-12-25_1259 = the 3 uid folders
  of switch/gow/users (3 user.txt, 2 play.mcd) + the old switch/gow/play.mcd, 6 files 25.95 MB; gow1-installed\
  2026-12-25_1310\switch_gow = env.txt; both downloaded twice, md5 equal, manifest.txt. lang/ (732 files, 1.24 GB of
  regenerable game data) only as a LIST manifest (`switch_gow_lang_list\list_manifest.txt`): all 732 sizes equal the
  local copies (GoW1 dist/.../data/lang, port/switch/nsp/out/lang_nx2). A full download was started and stopped
  (~30 s per file with the resets = hours); its partial folder is `gow1-installed\2026-12-25_1259_INCOMPLETE_stopped`.
  The earlier GoW2\2026-12-25_1223 and gow1-installed\2026-12-25_1223\exefs copies stay valid; GoW1\2026-12-25_1223 is
  incomplete (no manifest). **FTP behaviour:** every failure was 0 bytes received (451, 10054 reset or 30 s timeout) on
  the first try of a fresh connection, on different files (user.txt, play.mcd, env.txt, lang files, a LIST), and every
  retry succeeded with identical md5s: sys-ftpd (banner "220 Hello!", SYST UNIX L8, uptime 651 h) refusing connections
  that come too fast after the last one, not SD read errors.
- **SD report (shallow, port/cpu2ab/sd_shallow.sh -> sd_shallow.out / sd_shallow2.out):** SD free / total: not
  available over sys-ftpd (no AVBL, STAT has no space). Our leftovers: switch/gow fight.rec / menu.rec / vu1ship.rec
  (66.9 MB each), prof_fight.txt (28.6 KB), bench.txt (3 KB); root ram_PAND03E / ATHN01E / ATHN01D / ARENA27 .bin
  (33.5 MB each, GoW1 test dumps); empty folders mc0/, mc1/, Of/. Nothing deleted.
  CFW tools: atmosphere/contents with boot2.flag: 00FF0000636C6BFF (sys-clk), 010000000000000D, 010000000000bd00
  (MissionControl), 420000000000000B, 420000000007E51A (tesla / nx-ovlloader), 0000000000534C56 (SaltyNX), 420000000000000E
  (sys-ftpd), **430000000000000B (the bot) boot2.flag present**; 054e4f4558454000 has an empty flags/ (not started at
  boot); 0100000000001013 / 1000 / 1007 romfs mods; 0100D0D0600A0000 / 0100D0D0600C0000 = GoW 1 / GoW II exefs.
  switch/.overlays: FPSLocker, ovlEdiZon, ovlmenu, ovlSysmodules, ReverseNX-RT, Status-Monitor, sys-clk-overlay,
  DNS-MITM_Manager, Quick-Reboot, QuickNTP, sys-patch-overlay. SaltySD: core + bootstrap, plugins/FPSLocker.
  config/sys-clk/config.ini (73 bytes). switch/gow2 = log.txt, log_prev.txt, users (2 uids), lang (default state).
- **Launch check, first console run (r14_f17_A, 13:20-13:25, update_irxfix as the test package, group f17; the run is
  NOT in f17.lst):** check 1 (closed app none), 2 (first tile = GoW II, diff 4.5) and 3 (picker 5th card = "Claude",
  diff 0.1) passed and the screenshots confirm them (r14_f17_A/run1b/0_tile.jpg, 0_user.jpg); the title after A was GoW
  II. **Check 4 failed safe: "boot log not readable"**: three FTP RETRs of switch/gow2/log.txt 10 s after launch got
  `450 failed to open file`. Cause: the running game holds log.txt open for writing (at boot it had already rotated the
  old log.txt (562963 bytes) to log_prev.txt and created the new one), and Horizon's fs does not let sys-ftpd open a file
  another process has open for write; every harness reads log.txt only after closing the game (finish()). So check 4
  can never pass while GoW II runs. The game was HOME-closed, default restored, md5 read back 61d8e6a8, env.txt removed,
  SD = log_prev.txt, log.txt, users, lang; the session stopped. **Not bypassed; needs the coordinator's choice:** (a)
  move the save-path test to finish() (log pulled after close; a mismatch marks the run invalid and stops the session;
  checks 1-3 + title still guard the launch), or (b) a runtime change that writes a small status file opened / closed
  per line (new build). `port/cpu2ab/stop.req` is back in place.

## Coordinator decisions 2026-12-25 afternoon (agent sw-cpu2ab)
- **Launch check = option (a)** (console_hw_ab.sh): before any key past the tile, the closed app, the first tile (GoW II),
  the picker card ("Claude") and, after A, the running title id are checked from screenshots / the bot; the save-path test
  (`[switch] saves: GOW_MC0=<env.txt card> (env.txt)`) runs in `savepath_check` inside finish(), on the log pulled after
  close. A wrong or missing path prints `LAUNCH CHECK FAIL: save path ...` and sess.sh stops the session (the run gets
  no manifest line). Checked offline: r12_f17_C (hw_test.mcd) and clk1 r14_irxfix_rh (hw_mig.mcd) pass, r14_f17_A (no
  log) fails.
- **User-save read-back after every session** (sess.sh EXIT trap -> `port/cpu2ab/save_verify.sh`, NOLOCK inside the
  session; standalone it takes the lock): GoW II switch/gow2/users and GoW 1 switch/gow/users + play.mcd are listed and
  downloaded once (save_one.py `VERIFY=<manifest>`), size + md5 compared with the protected manifests (GoW2\2026-12-25_1223,
  GoW1\2026-12-25_1259); a new, missing or different file prints `USER SAVES CHANGED`, sets stop.req and the caller
  stops. First standalone read-back 13:40: both UNCHANGED. save_one.py's walk now enters only the kept top-level names.
- **sys-clk** (`sdmc:/config/sys-clk/config.ini`, 73 bytes, read only): only a `[values]` section with
  `gpu_dvfs=2`, `reversenx_sync=1`, `uncapped_clocks=1`, `gpu_dvfs_offset=0`. No title sections (neither
  0100D0D0600C0000 nor 0100D0D0600A0000) and no global clock values, handheld or docked: sys-clk sets no clocks for our
  games; the runtimes' own clock requests apply.
- **SD leftovers deleted** (port/cpu2ab/sd_clean.sh, each `deleted`, re-listed after): switch/gow/vu1ship.rec (GoW1
  docs/vu1-native-flags.md:177 `GOW_VU1N_RECORD=sdmc:/switch/gow/vu1ship.rec`, docs/vu1-hle.md:12 / 508),
  switch/gow/fight.rec + menu.rec (GoW1 docs/native-render-study.md:270-284: our 2000-record VU1 recordings, same
  GOW_VU1N_RECORD format and size as vu1ship.rec), switch/gow/bench.txt (GoW1 docs/benchmark.md:35, written by
  tools/switch_bench.sh:26), SD root ram_PAND03E / ATHN01E / ATHN01D / ARENA27.bin (GoW1 tools/switch_sweep.py:406
  `GOW_RAM_DUMP=g45:sdmc:/ram_{zone}.bin`). **Kept, origin not documented:** switch/gow/prof_fight.txt (28629 bytes,
  lines `<hex address> <n> <n>`, looks like a VU1 address profile, but no doc or script names it). mc0/, mc1/, Of/
  (empty) untouched. switch/gow now: log_prev.txt, log.txt, env.txt, prof_fight.txt, play.mcd, lang/, users/.
- **Long run part 1 (r15_r17_A, 13:39-14:40, update_irxfix as the test package = installed md5, Rhodes st_RHOD50 card
  copy, profile Claude, LOAD_STAY 3000 (300 attack / shot cycles, 3655 s run, 3461 s game time), env GOW_DK_GPU_TIME=1
  GOW_PWR_LOG=1):** launch check ok (tile / Claude / title before keys, save path hw_mig.mcd after close), ACCEPT ok,
  LOADCHK ok, handheld 1785 / 1600 / 460.8, default read back 61d8e6a8, env.txt removed, SD = log_prev, log, users, lang;
  user-save read-back after the session: GoW II 2 files and GoW 1 6 files UNCHANGED.
  **Temperatures were NOT logged: update_irxfix has no power meter** (it accepts the env line but prints no
  `[switch-power]` lines; the meter is in update_pwr1 / gow2-pwr, docs/performance.md "GOW_PWR_LOG=1"). Checking the
  installed build first would have caught this. So the temperature / battery / charger limits could not be checked
  (`python -I port/cpu2ab/longrun.py port/cpu2ab/r15_r17_A/run3 300 180` -> LIMITS FAIL: not logged).
  fps per 5 min (game time): 0-5 35.5 (min 30.2), 5-10 39.7 (30.2; menus, load, arena fight and the story scenes),
  then 58.1-59.8 every bucket to 60 min (min windows 53.4-58.4): **no progressive fps drop**; fps < 25 for 60 s: never.
  Play: the attack presses moved the story on from the arena into a climbing section where Kratos dies about every
  2-4 min; `death_watch.py` (ref/death_it.jpg) + `death_loop.sh` press A on the "you died" screen (17 presses), the
  game reloads from the checkpoint: 15 loads (state 9 -> 11), 14 deaths (11 -> 14 -> 9), all fine; the first death
  sat ~4 min on the screen before the loop was started. Twice the "switch to Easy?" prompt came up and was answered "No"
  (the default). No OUT OF BUFFERS / allocation errors in the 4.6 MB log. Montage port/cpu2ab/r15_r17_A_montage.jpg looked
  at: picture correct throughout. The load-heavy second half is in effect also a death / continue load test.
  Part 2 not started (part 1 not judged on temperature): needs the coordinator's choice of a build with the meter.
- **Is update_pwr1 representative of update_irxfix for temperatures? (desk check, 2026-12-25, no console)** Both
  branch off gow2-comb10 **3bffa1f** and use the same recipe (worker-only PGO USE on the comb10 profile, inputs-ee2, release
  deko3d). update_pwr1 = ext gow2-pwr **ad96bcc** = 3bffa1f + 5a1415d (meter GOW_PWR_LOG + governor GOW_DYNCLK, both off
  by default) + ad96bcc (governor change): ps2_switch_power.inl (new, 762 lines), ps2_switch_runtime.cpp (clock keeper:
  waits on stop / wake events, ticks every 250 ms when the meter or governor is on, 2 s otherwise; clocks re-applied
  every 2 s as before), ps2_runtime.cpp (+4: a per-frame `ps2xSwitchFrameDone` hook, a no-op when both are off).
  No game, VU1, GS or IOP code differs. update_irxfix = 3bffa1f + b2878a4 + 6947872, only
  ps2xIOP/src/native/iop_native_snd989_set.cpp: SMPD 0x4ac8 with bank 0 / -1 (error 0x14) and 0x5584's stream eviction
  / OUT OF BUFFERS path made native (before, these rare sound RPCs were lost results; a few dozen cycles each when
  hit; docs/iop-native.md "SMPD 0x4ac8"). **So pwr1 with only `GOW_PWR_LOG=1` (GOW_DYNCLK off) runs the same game
  load as irxfix**, apart from those rare sound error paths and the meter's own cost (~10 IPC calls per 5 s + 4 i2c reads
  per s on the keeper thread: negligible heat). Caveats: pwr1 lacks the irxfix sound fixes (the Rhodes boss's
  OUT OF BUFFERS items were among them; RHOD50's opening is not that fight), and a different link can shift code layout
  slightly (fps parity comb10 vs irxfix was measured, sw-clk1). Exact alternative: a merge gow2-irxfix + gow2-pwr (no
  conflicts expected: disjoint files), a light build (2-3 objects + the IOP file).

## Fair long runs: part 2 and heat (agent sw-cpu2ab successor, 2026-12-25 evening) - HANDOFF
- Part 2 done (r18, accepted by the manager); heat: trial r19 ok, 15-min r20 stopped the plan (PCB 46.6 C still
  rising, 48 C predicted ~min 27); results in docs/performance.md "Long runs for the fair" and GoW1
  docs/fair-readiness.md section "GoW II long runs and heat". prof_fight.txt moved to GoW1 port/swvu1 and deleted from
  the SD.
- Console state at stop: default update_irxfix 61d8e6a8 read back, no env.txt, switch/gow2 = log_prev / log / users /
  lang, user saves of both games UNCHANGED (last standalone read-back after prof_del), lock free, stop.req absent.
- Tools: reload_cycle.sh / cycle.cfg (Rhodes reload cycles, STAY_CMD hook of console_hw_ab.sh), menu_sel.py (pause
  menu / Yes-No cursor from a shot), cal.sh (hand calibration), load_report.py; heat: sess_heat.sh (arm P =
  update_irxpwr1 + GOW_PWR_LOG=1, group h17 = phase 1 arena fight with HPH phases), console_hw_heat.sh /
  runcon_heat.sh, reload_cycle_heat.sh + cycle_heat.cfg, heat_check.py, pwr_curve.py, hang_watch.py.
  **Never edit a .sh while a session runs it** (bash reads scripts as it goes; copies were made for that reason).
- Open, waiting for the coordinator: walking between levels (do not start without the go); what to do about heat
  (e.g. retry from a cold start, a lower clock, or accept with the restart-at-breaks rule). update_irxpwr1 package and
  /root/irxpwr-ov kept for a rerun (cleanup line in port/irxpwr/build_sw.sh).

## Thermal stop, launch check, level walk (agent sw-cpu2ab, fair-long2 successor, 2026-12-25 evening) - HANDOFF
- Test package **update_irxpwr2** (ext gow2-irxpwr2 0fe51e6, main 22184cad, NOT a default): thermal stop + tskin in the
  meter lines (docs/performance.md "Thermal stop"). Build: `bash port/irxpwr/build_sw_locked.sh update_irxpwr2 gow2-irxpwr2`.
- Sessions: `port/cpu2ab/sess_walk.sh` (arm T = irxpwr2 + GOW_PWR_LOG=1 + GOW_THERM_STOP_C=$THERM_C; groups t / w / h),
  console_hw_walk.sh = console_hw_heat.sh + the r22 launch-check fixes (log.txt deleted before launch, gamecheck.py
  title-menu check before any key, GOW_RUN_NONCE in env.txt checked in the pulled log, no HOME-close when the game
  ended itself). Examples: auto-stop test `THERM_C=44 HSECS=1200 bash port/cpu2ab/sess_walk.sh h T`; 60-min heat run
  (user-approved 52 / 52 / 38, cold console only) `THERM_C=52 HSECS=3600 bash port/cpu2ab/sess_walk.sh h T`; level walk
  `WCARD="$PWD/port/fullcheck/cards/st_<LEVEL>.ps2" THERM_C=48 bash port/cpu2ab/sess_walk.sh w T` then drive with
  `bash port/cpu2ab/drive.sh <tokens>` (L<x>,<y>,<s> stick holds, clicks; prints a 640 px shot path) and end with
  `touch port/cpu2ab/walk.end`. Timeline: `python -I port/cpu2ab/walk_report.py <run dir> [sector threshold]`
  (the RHOD50 scene streams ~2000 sectors / 5 s: use a higher threshold to spot zone loads).
- Runs: r21 (t, 44 C) no stop (max PCB 43.9); r22 INVALID (hbmenu under GoW II's title id; 90DNS Testing Utility ran).
  User saves UNCHANGED after both; default restored.
- Open: auto-stop proof (group h at 44), level walk, the cold 60-min run. Console use only on the coordinator's go.

## fair-heat4 (fair-heat3 successor, 2026-12-25 night) - HANDOFF
- Step 1 hbmenu cause: launch probe lp1 (port/cpu2ab/launch_probe.sh, 10 launches, 5 with `pad pro` right before):
  10 / 10 title menu, cause NOT found (docs/performance.md "Launch probe lp1"). Bug fixed on the way: B() / F() retry
  loops clobbered the caller's `k` (game_check judged shot 1 ten times -> r24 false LAUNCH CHECK FAIL); now `local k`.
- Auto-stop proven: r23 (PCB 44.1, t=239), r26 = auto-stop + next-boot Load of the save written before it: fnv equal,
  9 -> 11 (group h with `HPH="1 2" LOAD2_PLAIN=1 LOAD2_MOVES=0 LOAD2_ENV=...`; the Load menu opens on the newest save).
- Level walk: closed by the manager after r27 / r28 / r29 (st_ cards give no control; New Game fight not winnable
  blind). A PC-only agent owns the fair-readiness.md "level walk NOT VERIFIED" note: do not edit that part.
- Cold hour (manager-approved, 52 / 52 / 38, update_irxpwr2): "cold" = idle until the board stops falling, checked by
  temperature probes `QGAP=30 bash port/cpu2ab/sess_walk.sh tp T` (phase Tp: boot to the title ~65 s, meter lines,
  close; at most 4 probes, then start anyway and record the start temperature). Hour:
  `THERM_C=52 HSECS=3600 EST=4200 bash port/cpu2ab/sess_walk.sh h T` + `python port/cpu2ab/hang_watch.py <run dir>
  <run log> 4500`; analyse with pwr_curve.py / walk_report.py. Report items: start / max / steady temps + minute,
  SoC-board gap over time, tskin vs fan bands, clocks, fps, charging, SoC drop at equal load (PTM settling).
- Manager addition, AFTER the cold hour and cooling: one session (max 20 min): Rhodes card
  (port/pcsx2cmp/cards/rhodes.ps2) + env.txt `GOW_WARP=RHOD16`, then walk off the ledge into RHOD15 (PC run
  port/cpu2/fc/runs/tr_r16w, docs/fullcheck.md "Level-to-level walking probe"), back and forth 3-4 times if safe; prefer
  the installed update_irxfix if it takes the warp, else update_irxpwr2 (say which); report min fps in loads, memory,
  errors (the warp's own "989 ERROR" lines apart). No GOW_TEST_GOD. Warp on the Switch is unverified: docs/native-
  inventory.md:309 says GOW_WARP is PC-only, GoW1 fair-readiness.md:106 says the hook is not behind a build flag
  (ext/PS2Recomp-irxfix/ps2xRuntime/src/runner/gow2_overrides.cpp:1096-1146) - the log shows which. Needs a session
  shape: group w with WCARD=rhodes.ps2 and XENV="GOW_WARP=RHOD16" (sess_walk.sh appends XENV to the env; check the
  Load picks slot 1 of that card).
- **Probe 1 done (r30_tp_T, 22:56, after ~40 min idle; 1 of max 4):** boot reading t=5 SoC 35.1 / PCB 39.2 / battery
  31.4 C (t=80 at the title: 37.5 / 40.6). Same as r27's boot after only a 7-min gap (34.9 / 39.1): ~39 C board at
  boot looks like this console's idle floor on the charger. Next: probe 2 ~15 min after 23:03 (console idle since the
  probe closed ~22:59); if PCB at t=5 drops < 0.5 C vs 39.2, start the hour. Default 61d8e6a8 read back, SD = log /
  users / lang, both games' user saves UNCHANGED, lock free. NOTE: in this shell `sleep` once returned at once; use
  `python -c "import time; time.sleep(N)"` for waits.

## fair-heat5 (fair-heat4 successor, 2026-12-25/26 night) - HANDOFF
- Probe 2 r31 (23:15): boot PCB 39.1 vs 39.2 -> idle floor reached, hour started.
- **Cold hour r32** (23:24-00:30, update_irxpwr2, 52/52/38): 60 min continuous, plateau from min ~10-15, max SoC 45.6 /
  PCB 46.8 / tskin 42.8 / battery 33.7, gap 1.9-2.5, 1785/460.8/1600, fps mean 53.2 (5-s min 38.2), no stop / hang.
  pwr_curve.py fixed for the tskin field (adds a tskin column). docs/performance.md "Cold hour r32".
- **GPU 768 r35** (15 min arena, 48/48/38, `XENV="GOW_GPU_MHZ=768"`): identical to r32 at equal minutes (PCB max 46.4,
  fps 54.1): GPU not the limit in this handheld scene. Marked INVALID in h.lst only because the clock check expects 460.8.
  Full hour at 768 NOT started (coordinator: report first).
- **Warp**: r33 (update_irxfix) / r34 (update_irxpwr2) no warp (hook absent from Switch builds, cause in
  docs/fullcheck.md "Warp on the Switch"); **r36 update_irxwarp1** (port/cpu2ab/sess_walk_w.sh arm W): warp works
  (RHOD16 in 0.6 s, 56-59 fps), but Kratos only turns with the stick on RHOD16's platform: no crossing. Open: why
  stick holds do not translate Kratos there (PC fwdwalk `lup` pushes did); next idea = replay fwdwalk.py's exact pad
  script timings on the console.
- After every session: default 61d8e6a8 read back, SD = log / users / lang, both games' user saves UNCHANGED.

## irxp1 (bot left stick test package, 2026-12-26, PC only) - HANDOFF
- Build guard first (manager): tools/switch/inputs_guard.sh, run by build_switch.sh before the snapshot copy: manifest
  tools/switch/manifests/inputs-ee2.md5 + gow2_overrides.cpp = port/overrides 7e454d3 + EE-native include + only the
  patches in GOW2_OVR_PATCHES (warp builds: port/irxwarp/warp_hook.patch). docs/frozen-source-audit.md "Build guard".
- **update_irxp1** (NOT installed): ext gow2-irxwarp-p1 ef35a63 = update_irxwarp1 + env `GOW_PAD_P1_ONLY=1` -> P1 (No1,
  the bot) only, handheld Joy-Cons ignored (ps2_pad.cpp:64-74). main md5 be76f513bd719bd89e521861a915f824,
  port/switch/out/update_irxp1, recipe port/irxp1/build_sw_locked.sh. Next: console r37 probe with the flag (env.txt),
  then without it in the same package; details docs/fullcheck.md "Bot left stick". Kept in WSL: /root/elf_update_irxp1.elf
  only.

## Restart 2026-12-26 (agent perf-cpu2s): desk findings, the session plan and its decision rule
Back on the main line after the fair work (goal order of 2026-12-24: item 0, IRX audio + the boss recheck, is done:
the SMPD 0x4ac8 paths are native in the default and console r41-r43 ran the four audio items with 0 IRX / audio
errors, docs/fullcheck.md; item 1 = this line).
- **Why update_cpu2 lost: VIF_PLAN thrashes.** r03_f17_C (fight, 1785): ~4500 spans walked per frame against 1024
  direct-mapped slots; per frame 600 hits, 3220 misses; 221 M steps recorded vs 56 M replayed (4 : 1). Every miss
  records, so as built it is pure cost. **VIF_PLAN dropped** (coordinator OK); a fix would need >= 8x the slots (MBs
  of table, defeating the prefetch) or a second-sighting admission, and stays unwritten. W1a fires as designed (98 %
  of armed set-ups go to the record), drawcache hits 95 %.
- **Worst scene = SPIR37 / SPIR38 crowd fights** (r42 / r43, update_irxp1, 1785 / 460.8 / 1600, per frame in the 40-44
  fps stretches): GS worker 19.5-21.3 ms/f at 2200-2440 VU runs/f, GS thread 15-23 (fence wait 1-8), GPU 15.6-17.6,
  GameThread 14-15. The worker is the limit and scales with the VU1 runs (more enemies), so per-run worker cost is the
  lever. GPU there: draw time is most of it (r43 window: draw 609 of 685 ms busy; clear / upload / shuffle / scale
  small); by the earlier A0 split (docs/performance.md "A0 at stage A clocks") the draw time is mostly per-pixel
  fragment work (~10-13 of ~16 ms/f at 307.2) with the mesh vertex side ~5-7, which matters for docked 1080p
  (2.25x the pixels at 1.67x the GPU clock: the fragment share does not transfer).
- **Arms** (port/cpu2ab/sess.sh, group **g17** = f17's fight at 1785, own manifest g17.lst): B = update_cpu2 flags
  off, **T = GOW_W1_SETUP=1 GOW_GSOUT_REF=1 GOW_GS_DRAWCACHE=1**, W / O / D = one of them each.
- **Order (coordinator 2026-12-26):** (1) `g17 BTTB` (2 pairs); (2) if T gains on the worker, split W / O / D to
  find the carrier; if even or worse, one pair W (`g17 BW`) and one pair O (`g17 OB`), then close the line if
  nothing emerges.
- **Decision rule, fixed before the runs.** Metric = ab.py's primaries (worker per 1000 VU runs x the reference's
  runs/f; GS thread CPU per draw x draws/f), `python -I port/cpu2ab/ab.py port/cpu2ab/g17.lst T-B`. A gain counts only
  if the mean primary is <= -max(2 x |B1 - B2|, 0.5 ms/f) (B1, B2 = the two B runs' value of the same normalised
  metric), both pairs have the gain's sign, and the cross-check `python -I port/cpu2ab/ab_res.py port/cpu2ab/g17.lst`
  (residual vs the pooled f17 A/B fit, worker ~= 5.01 + 5.73 ms per 1000 runs/f; the per-run normalisation
  over-corrects because the worker has a fixed per-frame part) agrees in sign. Guards: fps mean >= -3, min 5-s window
  >= -5, GameThread and GPU primaries <= +0.5 ms/f, no new error lines. GPU ms/f is recorded in every run (handheld 460.8).
  For scale: on f17 the A/B residual SD is ~0.3 ms/f; the expected gains are worker -0.3..-0.5 (W1a) and -0.2..-0.35
  (OREF), GS thread -0.2..-0.35 (drawcache) at 1785, so T alone may sit inside the spread.
- **Worst-scene package (prepared, not built): update_cpu2w** = ext **gow2-cpu2w 4993086** (gow2-cpu2 1d6b2d0 + merge
  of gow2-irxwarp-p1 ef35a63: power meter, thermal stop, GOW_PAD_P1_ONLY; clean merge, only ps2_runtime.cpp touched by
  both, disjoint hunks) + the warp hook patch, update_cpu2's recipe and PGO profile (the PGO sources are unchanged
  by the merge): `bash port/cpu2w/build_sw_locked.sh update_cpu2w` (JOBS 2, own overlay over /root/cpu2-ov; only on a
  build slot from the coordinator). Use: B and T arms in this one package on SPIR38 (`GOW_WARP=SPIR38`, Rhodes card,
  as r43), so the worst scene is judged with the same code layout in both arms.

## Closed 2026-12-27 (coordinator): guadagno non dimostrato, sotto il rumore del metodo
The cpu2 line is closed. Wording on purpose: **guadagno non dimostrato, sotto il rumore del metodo** (gain not
demonstrated, below the method's noise), not "useless". g17 BTTB (r47-r50, docs/performance.md "cpu2 restart") gave
T vs B worker +0.40 ms/f with pairs +0.92 / -0.13: the two pairs disagree by ~1 ms/f, while the expected gains
(W1a -0.3..-0.5, OREF -0.2..-0.35, drawcache -0.2..-0.35 on the GS thread) are 0.2-0.5 ms/f. A fight scene is not
repeatable enough to see them, so neither a gain nor its absence is shown. The W / O pairs were not run; update_cpu2w
stays unbuilt. Branch gow2-cpu2 / gow2-cpu2w and the code stay as they are (W1a, OREF, drawcache all pass the PC gate)
and can be re-judged once a bench with launch-to-launch spread < 0.2 ms/f exists (perf-bench, docs/performance.md
"Repeatability bench").
