# Status

## CURRENT CONSOLE DEFAULT (single source of truth)
CURRENT_DEFAULT: update_gpu25b main_md5=1d250fb67839c92d6cefd08ace993cad source=gow2-switch f2b7e91 (= 734b420 + gow2-gpu25 e7b95ac: base-instance pulled segments + run ring, GOW_GS_HW_RING default on; tree identical to e7b95ac, the commit update_gpu25b was built from) on inputs-ee2 (update_ee2b's generated code, lang patch / overlay), port/gpu20/build_sw.sh (BRANCH=gow2-gpu25); console check c2 (M + 1b, RAWCHECK=4) ACCEPT ok, 83.7 M pulled triangles / 365.6 M GPU fetches 0 bad; timing t1 (1b Pb Pb 1b) vs update_gpu20m ACCEPT ok, fight GSThread -2.5 ms/f (-22 %), fps unchanged; approved by the user 2026-11-21. Previous default: update_gpu20m (md5 4514d018, gow2-switch 734b420).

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

### GPU work (open branches, none merged yet)
| Area | Ext branch (worktree) | State | Next | Owner doc |
|---|---|---|---|---|
| Native object renderer + the other VU1 kinds on the GPU mesh path (framework gow2-gpu16 and kinds gow2-gpu17 merged, both kept as history) | `gow2-gpuk` (`ext/PS2Recomp-gpu17`), agent gpu-tee3 (after gpu-tee2, gpu-tee, gpu-strip) | PC only. On the GPU, exact: Skin 5 / Lit 4 (stage 2), kinds 2 / 3 cb / 15 / 16, wind 13 / 14 (family 11), the clip-path runs without the clipper (kinds 10 / 11 / 17, wind 8 / 9), kind 12 (family 12), and now kind 6's strip-clip runs (Skin28 + output 0x2320 = family 13, `GOW_GPU_MESH` 0x2000; position-only pass + strip test on the worker). Use 0x3F35. PC checks (t7 inputs): CHECK 0 bad, KEYCHK 0, VSTATE only the old 931 / 933 / 934, VCHK 31.8 M vertices 0 bad, SETCHK 0 bad (native-render.md section 17). **Tee root cause found + fixed (gpu-tee3, ext 830d454)**: the NVIDIA GL compiler miscompiled the mesh vertex stage (family 8's gl_Position.x wrong) with a meshOut call in every family's function once meshStrip28's body was in the text; one meshOut call site in meshKind (kindOut / kCull, gs_mesh_kinds.cpp) compiles right; the CPU side was right. New `GOW_GPU_MESH_VCHK=3` checks the real compile by transform feedback: 45.7 M vertices 0 bad (all lanes), VCHK 0 bad. Tee 0x3F35: 120 / 121 and 119 / 121 shots 0 px (was 50-60 teal); left: 1-2 shots per run with max 2 on <= 0.17 % of the pixels, moving between runs (mesh 0: 121 / 121 0 px), cause open. deko3d table regenerated (e9a0974). Carry to gow2-gen: native-render.md section 17 part 3 | the residual max-2 tee shots; then strip-clip kinds 33 / 7 (Ee4T + output 0x2250; bits 0x4000 / 0x8000), each checked with VCHK=3 + tee; generic 22 / 31 / 32 moved to agent gpu-gen (gow2-gen), particles to gpu-gs3. Family bits taken: 13 (0x2000) only. Then the milestone console check (`console_hw.sh M M 1 2 3 1b Pb Pb 1b`, mesh on, 0x3F35). PC build / runs / tee: `port/gpu17/{pcbuild,run,tee}.sh` | [native-render.md](native-render.md) sections 11-16, [gpu-mesh.md](gpu-mesh.md) |
| GS thread on the GPU (pulled runs are in the default) | `gow2-gpu25` (`ext/PS2Recomp-gpu20`, e7b95ac) | base-instance segments + step 2 run ring done; exact on PC and console (c2, update_gpu25b: 83.7 M triangles / 365.6 M GPU fetches 0 bad, ACCEPT ok); timing t1 vs default: fight GSThread 8.7-9.1 vs 11.0-11.8 ms/f (-22 %), fps / GSWorker unchanged (agent gpu-gs2); **update_gpu25b is the default** (user-approved 2026-11-21, gow2-switch f2b7e91 = merge of e7b95ac) | step 3 (PACKED decode on the GPU: packed parts, gs-gpu.md "Packed runs", ext 00ccdc4): exact on PC and console (c3, update_gpu25c: 335 M GPU fetches 0 bad, ACCEPT ok), but t2 vs the default: fight +3 fps, **gameplay -6 fps** (GSThread +3.5 ms/f) -> **stays out of the default** (coordinator 2026-11-21, agent gpu-gs3); no further step-3 work for now. Switch build: `BRANCH=gow2-gpu25 port/gpu20/build_sw.sh <name>`; PC: `port/gpu25/{pcseed,pcbuild,run}.sh` (gpu-gs handoff, history/status-2026-11.md) | [gs-gpu.md](gs-gpu.md) |
| Particles on the GPU mesh path (family 16 = `GOW_GPU_MESH` bit 0x10000) | `gow2-part` (`ext/PS2Recomp-part`, off gow2-gpuk 4e8da71), agent gpu-part (after gpu-gs3) | PC only. Step A (ext 22e589d): each run's element packets as one mesh command. **Step B (ext 7f4a431, deko3d table 0320f3b): sprite 0x1488 / strip1 0x1db0 corners computed on the GPU** from per-element records (worker: key / track part + cull test; exact replay of the last element per packet buffer). PC: CHECK 1.71 M elements 0 bad, VSTATE 43 k particle runs 0 diffs, VCHK 8.2 M vertices 0 bad, tee (0x10000) 121 shots 0 px; worker kind 255 -32 % per run | axes / point / streak stay on the CPU (reasons in section 18); milestone console check together with gow2-gpuk's (coordinator). PC: `port/part/{pcbuild,run,tee}.sh` | [native-render.md](native-render.md) section 18 |
| Generic divide loops on the GPU mesh path (families 17 / 18 = `GOW_GPU_MESH` 0x20000 / 0x40000) + worker census | `gow2-gen` (`ext/PS2Recomp-gen`, off gow2-part 0320f3b), agent gpu-int (after gpu-skin, gpu-gen) | PC only. **gow2-gpuk e9a0974 merged (gpu-int, ext b0cd625 + table f4dd2e5)**: the tee fix's one meshOut call site, all families (16 / 17 / 18 too) through kindOut, VCHK=3. Checks 0x73F35 (default + t7 inputs, section 22): VCHK=3 73.3 M vertices real compile 0 bad, SETCHK 0, CHECK 0 bad every family, KEYCHK 0, VSTATE only k4 / k5 931 / 933 / 934, FAMCHK=6 1.90 M runs 0 diffs, tee 120 / 121 (one max-2 shot, 0.0013 %) + t7 121 / 121 0 px. Earlier: loop0f46 (run kind 28) and loop3ee4 Div (run kinds 34 / 35, 35 on the clip path) on the GPU: CHECK 0 bad (3.6 M vertices), VSTATE 0, KEYCHK 0, VCHK 82.4 M vertices 0 bad, tee t1 (0x60000) 121 shots 0 px; all families `0x73F35`. **The ~46 k "plain" kind 6 runs / 10 s were strip-clip runs**: the header bit 14 test (`int16(vi10 + vi10) < 0`) was miscompiled in the PC build (false for 0x7d00), so they declined as kClipPath and ran on runFamily; now `(vi10 & 0x4000)` (ext 9f21c68, A/B `GOW_VU1PKT_BIT14=0`), all on family 13 (no new bit). FAMCHK (new: typed vs runFamily) 1.64 M k6 runs 0 diffs; CHECK family 13 68 M vertices 0 bad, KEYCHK 0, VSTATE k6 0, VCHK 74.3 M vertices 0 bad, SETCHK 0, tee t2 (0x2000 alone) 121 shots 0 px. Fight worker k6 789 -> 561 ms / 10 s, kick 158 -> 6.5 MB / 10 s, all kinds 3173 -> 2951 ms (section 21). All VU 16-bit sign extensions now arithmetic, no int16 cast (ext daea32c; checks again 0) | the milestone console run measures the fight's k6 time / kick bytes on the Switch (did clang have the same fault?); per-run cost of k6 (strip test on the worker) and of the converted kinds = later optimisation. gow2-gpuk's later commits (gpu-k33: kinds 33 / 7) to merge again when done. PC: `port/gen/{pcbuild,run,tee,int_checks}.sh` | [native-render.md](native-render.md) sections 19-22 |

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
