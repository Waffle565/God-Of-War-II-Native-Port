EDITS = [
('C:/Users/lovas/Claude/God Of War II/docs/profile.md',
'''## Not measured
''',
'''## 14. Re-profile on update_iopn35b, after the mixer lanes (agent gow2-nat34, 2026-11-15)
Same session type as sections 8-10 (`port/nat34/prof.sh` / `runprof.sh` = nat33's, console tools through
port/hw/redact_run.py; default clocks, handheld, the installed default, card copy); runs b1 (plain) and s1 (sampler on
GameThread / GSWorker / GSStage / GSThread), logs `port/nat34/p1/` (not in git), symbols
`port/nat34/syms_update_iopn35b.txt.gz` (`mksyms.sh`, now `nm -C --defined-only -n`: eeprof.py needs the sorted, defined
list), per-symbol tables `port/nat34/symprof.py`, guard loads `port/nat34/ldar.sh`.

| thread (core) | fight b1: 39.5 fps, 25.33 ms, 2033 runs/f | fight s1 (sampler): 42.5 fps, 23.52 ms, 2031 runs/f | gameplay b1: 50.2 fps |
|---|---|---|---|
| **GSWorker (2)** | **24.28 ms/f (96 %)**, 11.94 us/run (vu 10.39, vif 1.56), idle 1.10 | 21.82 (93 %), 10.75 us/run, idle 1.73 | 15.72 (79 %) |
| GameThread (1) | 16.72 (66 %) = ee 15.60 + iop 1.12; guest_wait 8.62 | 17.03 (72 %); guest_wait 6.50 | 13.92 (70 %) |
| GSThread (0) | 17.22 (68 %) | 19.01 (81 %) | 13.04 (65 %) |
| GSStage (3) | (no sampler) | ~15 ms/f work: processGIFPacket 9.59, vertexKick 1.28, memmove 1.43; poll loop 3.74, condvar 3.10 | |

**The fights are GSWorker-bound alone** (96 % in b1; the same build's fight per run varies 10.75-11.94 us with the
content). iopn35's mixer lanes took the IOP off the frame: GameThread's IOP time 1.12 ms/f (section 9: 3.5), its
guest_wait 6.5-8.6 ms/f is the VBlank pacing wait in `EeScheduler::processDueDeadlines` (svc 0x1c from there: 5.92 ms/f
in s1), i.e. GameThread has ~30 % spare in fights; IOP per 5 s in fights: `[IOP:native]` total 158-164 ms, SoundMix
worker 172-280 ms, mixer waits 0. GSThread is next (17-19 ms/f), GSStage has ~30 % of core 3 free. In s1 the worker also
waited for a full GS stage (`[gs-stage] full_ms` 62 ms per 5 s, none in b1: the sampler's own cost on core 3).

GSWorker (s1, fight, ms/f): tagT<Skin> 2.09, memmove 1.49, tagT<Lit> 1.35, clipTagsT 1.23, tpart::run 1.22, tset::tagT
1.19, verticesColDiv 0.87, pathA 0.86, d3::vertices 0.73, Ad23T 0.60, walk 0.58, pro 0.57, vu1pktGameRun 0.52, windTag
1.02 (both), unpackFastT ~1.4, condvar 1.27. **Guarded statics on the run path**: 2.0 % of the worker's samples sit on
LDAR (the acquire load of a function-local static's guard: vu1pktGameRun's typedOn / statsOn / n30, tagCheckedA /
proChecked / pathAChecked's tvOn / kcheckOn, carryPoisonOn, tv2Mask, game(), the stage's stage()), and the out-of-line
accessors themselves (tvOn, tv2Mask, svStatsOn, stats(), gifDirectBuffer, ps2_gs_stage::running / directBuffer / stage)
are another 0.41 ms/f, before the spills they cause in their callers. -> gow2-nat34 change 1 (status.md).
GameThread (s1): EE code 11.73 ms/f, memmove 1.71 (the VIF1 chain copy), dispatchGuestBranch 1.07, sendDmaChain 0.91,
IOP 0.86 (SoundEngine::controlVoice 0.25, Engine::r8 0.18), condvar 5.92. GSThread: submitKicks 3.72, addVertexC 2.77,
memmove 2.78, draw 2.41, BeginTransfer 0.62, CLUT ~1.4. GSStage: vertexKick's guards 1.6 % of core 3 (not limiting).

## Not measured
'''),
]
