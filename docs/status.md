# Status

## CURRENT CONSOLE DEFAULT (single source of truth)
CURRENT_DEFAULT: update_gpu20m main_md5=4514d018bf0b79baeaa15851b3ae8dc1 source=gow2-switch 734b420 (= 1645c95 + gow2-gpu20 17435db: pulled runs, GOW_GS_HW_PULL default on) on inputs-ee2 (update_ee2b's generated code, lang patch / overlay), port/gpu20/build_sw.sh (BRANCH=gow2-switch); rebuilt main identical to the checked candidate update_gpu20a (same md5); gow2-gpu20 full check f1 (max, M M 1 2 3 1b Pb Pb 1b) + f2 (default clocks, 1b Pb Pb 1b) vs update_iopn42c all ACCEPT ok, raw / pull check 0 bad; fight GSThread -0.5 / -0.9 ms/f, fps unchanged. Previous default: update_iopn42c (md5 c7b02ddd, gow2-switch 1645c95).

LANG_OVERLAY (sdmc:/switch/gow2/lang/, gow2-lang3 2026-11-15, not restored by restore scripts): gow2-lang2's texts + dubbed voices and movie sound from the PAL disc (docs/lang-audio.md); source port/switch/out/lang_eu3/ (make_overlay.py disc <out> --eu disc_eu --movie-langs it,fr,de,es), all 149 files' md5 in port/lang3/lang_eu3.md5. English unchanged (GODOFWAR_nx.toc fbce1a14, R_PERMA_nx.WAD 5edcf418, R_SHELLA_nx.WAD f8a47f69, en_en_nx.layout 50994eae); WADs as before (R_PERMA_<l>_nx.WAD it be946644 fr 1f11e40b de 9a41ebd0 es 664f697b ru ed8c764b, R_SHELLA_ru_nx.WAD 08b439d2); new TOCs GODOFWAR_<l>_nx.toc it fcc1a00d fr 39287b5d de da55629e es fc4af640 ru 88ba5c67, layouts <l>_<l>_nx.layout it 2b59aa84 fr c84686a9 de 14185360 es db672613 ru 4007d551, VOICE_<l>_nx.bin it 1ade8eef fr fe0f8539 de 622b317a es f9974bdc ru d0494e05, <l>_mov/ (31 GOWDUB2 movie dubs each, it fr de es; played only by builds with ext gow2-lang3 3c113e2, older builds keep English movies); before: gow2-lang2's set (port/lang3/con1/lang_before/).

Restore scripts read ONLY this line (`grep '^CURRENT_DEFAULT:' docs/status.md`). The agent that installs a new
default replaces this line (and commits it) before installing. The older "THE console default now" lines in agent
sections are history, not chronological; never pick the default from them.

Acceptance (coordinator rule, 2026-11-12, after update_iopn15b shipped without the master overrides): a build may
become the default only if its console log.txt contains both `[mc2] native save store` and
`[gow2-hw] direct hardware calls: on`. Both come from `port/overrides/gow2_overrides.cpp`; every Switch build must
copy that file into its inputs' `runner/` first (port/hw/build_sw.sh does; a build from an inputs snapshot alone gets
an old copy). `port/hw/console_hw.sh` prints `ACCEPT ok` / `ACCEPT MISSING ...` after every test-build run.

## Where things stand (2026-11-21)
The game runs natively on PC and on the Switch (console default above): native IOP / sound / pad / save store, native
GS renderer (deko3d on the Switch), native VU1, EE hot functions hand-written, all languages with dubbed audio. The
user's order since 2026-11-17: move every VU1 kind and GS stage to the GPU first, optimize later, with few console
runs (all agents paused 2026-11-17, user out of tokens). Every agent's handoff (2026-11-08 to 11-17) is in
[history/status-2026-11.md](history/status-2026-11.md), moved unchanged; its "THE console default now" lines are
history, only the CURRENT_DEFAULT line above counts.

### Console default: build, check, install
- Source: ext branch `gow2-switch` (worktree `ext/PS2Recomp-switch`) on the inputs `/root/g2sw/inputs-ee2`.
  Build: `BRANCH=gow2-switch port/gpu20/build_sw.sh <name>` (WSL copies `/root/src-gpu20` + `/root/gpu20-switch-build`,
  [storage.md](storage.md)); the ELF stays as `/root/elf_update_<name>.elf`.
- Console run / acceptance: `port/hw/console_hw.sh` (`ACCEPT ok` needed, rule above); handheld only, ask the user
  before using the console ([switch.md](switch.md)).

### GPU work (open, three branches, none merged yet)
| Area | Ext branch (worktree) | State | Next | Owner doc |
|---|---|---|---|---|
| Native object renderer (VU1 runs replaced by GPU draws at the worker) | `gow2-gpu16` (`ext/PS2Recomp-gpu7`) | PC only; gpu23: tee 0 (121 / 121 shots 0 px, Skin mesh), stage 2 (later tags' set-up in the vertex stage) checks 0 bad, timing open | gpu23's next: skip deferring the last tag (`t + 1u < nTags`), re-time; tee with `GOW_GPU_MESH=5` + stage 2. PC build / tee: `port/gpu23/{pcbuild,run,tee_ab}.sh` | [native-render.md](native-render.md) sections 12-14 |
| Other VU1 kinds on the GPU mesh path | `gow2-gpu17` (`ext/PS2Recomp-gpu17`, on gow2-gpu16's framework) | PC only; milestone "all kinds exact on PC" not reached | particles (census + design: native-render.md section 11), then wind 13 / 14 / 8 / 9 (gpu24: family 11 is still sent to the CPU path; find that gate first), 3's NoDiv form, 33 / generic; kinds 22 / 31-33: main decides the owner. Then the milestone console check (`console_hw.sh M M 1 2 3 1b Pb Pb 1b`, mesh on). PC build: `port/gpu17/pcbuild.sh` | [native-render.md](native-render.md) section 11, [gpu-mesh.md](gpu-mesh.md) |
| GS thread on the GPU (pulled runs are in the default) | `gow2-gpu25` (`ext/PS2Recomp-gpu20`, WIP 0346c0e, **does not build yet**) | base-instance segments half done | rewrite `drawPulled` (one `DrawArraysInstancedBaseInstance` per segment), `pullFirst` flag, `pullGpuCheck` (gpu25 handoff). Switch build: `BRANCH=gow2-gpu25 port/gpu20/build_sw.sh <name>`; the PC build dir was removed by the tidy pass (rebuild: `port/gpu20/pcseed.sh` + `pcbuild.sh`) | [gs-gpu.md](gs-gpu.md) |

Every PC build is seeded from `ext/PS2Recomp-iop/out/build` (keep it). Earlier GPU approaches (per-vertex GPU path,
VU1 steps 1-4) were measured slower and retired: [history/gpu-vertex.md](history/gpu-vertex.md),
[history/gpu-vu1.md](history/gpu-vu1.md).

### Other areas (done or parked)
- IOP: no IRX code left in the shipped build; ext `gow2-iop` holds the IOP files, merged into gow2-switch by file
  (last: 1645c95 with gow2-iop 6342f6d). Open items: [iop-native.md](iop-native.md).
- VU1 on the CPU: native blocks, the default; the multi-core split (`gow2-par1`) was measured, not kept
  ([vu1.md](vu1.md), [threads.md](threads.md)).
- EE: hand-written hot functions and register locals in the default ([ee-native.md](ee-native.md)); console profile
  [profile.md](profile.md).
- Languages / texts / saves / button icons: done ([lang-audio.md](lang-audio.md), [texts.md](texts.md),
  [saves.md](saves.md), [switch.md](switch.md)); the overlay is the LANG_OVERLAY line above.
- Workspace layout, what was cleaned and where the archive is: [storage.md](storage.md).

### Rules for the next agents
- A new handoff goes at the end of [history/status-2026-11.md](history/status-2026-11.md) (or a new month file);
  keep this file short: update the table / list above in the same commit.
- A new default: replace the CURRENT_DEFAULT line (one line, a single main md5 field) and commit it before installing.
- Clean your own run folders, bins and WSL copies when your branch is done ([storage.md](storage.md)).
