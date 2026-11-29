# God of War II (PS2) → native port

These documents are the single source of truth for this project: every session starts by reading them and ends by
updating them.

Goal: static recompilation of God of War II (PS2, USA, SCUS-97481) into a native executable with the same pipeline
as the God of War I port (`C:\Users\lovas\Claude\God Of War`: PS2Recomp-kl, native IOP/sound/pad/memory card,
native GS renderer, native VU1, then the Nintendo Switch build). The user owns the games. Game data is read from the
extracted files in `disc/`, never from the ISO at run time.

The GoW1 repo is a **read-only reference** from here: copy from it, never modify it.

## Documents
| File | Contents |
|---|---|
| [status.md](status.md) | Current state: the CURRENT_DEFAULT line (read by scripts), what is open per area (branch, worktree, next step), rules. **Read first.** |
| [play.md](play.md) | Playability on PC: scripted play tests, what was verified, where the card lives, the save-menu debug hook, audio clipping, frame clock / pacing, movies in real time. |
| [disc.md](disc.md) | Disc images found, layout (LSNs, layers), SYSTEM.CNF, IRX modules, extraction. |
| [elf.md](elf.md) | SCUS_974.81 facts: sections, libraries, comparison with GoW1, function map, survey scripts. |
| [fmv.md](fmv.md) | Movies: the game's player and state machine, movie sound path (SPU ADPCM via 989snd), fixes, diagnostics. |
| [vu1.md](vu1.md) | VU1: captures, compiled programs, native blocks (default, bit-exact on all recordings) and GoW1's hand-written families (on, PC and Switch; A57 costs from the aarch64 harness), recording / replay checks and fixes, hardware MAX/MINI switch, speed, clip timing, green-layer result; native VU1 (gow2-nat): what still runs on generated blocks / emulated VU state, the fight packet formats and carried state a native packet path needs; native packet path (gow2-pkt, gow2-pkt2): per-kind carried-state map, carried input regions, 3d0d1206 (incl. multi-tag) / 7ab32108 / b45e3bab / 9ffe612e from the VIF stream (bit-exact), and since gow2-pkt3 every run (the other families on the explicit carried state, the particle program's carried registers) as the game's VU1 path (GOW_VU1PKT), tools/vu1/pkt (pktcheck, reccheck); typed batch inputs and the vertex kernels on stream views (gow2-nat21, path 19: sv::BatchIn / StreamDesc for a GPU consumer). |
| [history/](history/) | Moved unchanged, for reference: [status-2026-11.md](history/status-2026-11.md) (every agent handoff 2026-11-08 .. 11-17), the setup plan [plan.md](history/plan.md) (how the GoW1 pipeline was reused, phase order), the retired GPU studies [gpu-vertex.md](history/gpu-vertex.md) (per-vertex GPU path, gow2-gpu1/2) and [gpu-vu1.md](history/gpu-vu1.md) (VU1 vertex work steps 1-4), both measured slower and superseded by gpu-mesh.md / native-render.md. |
| [gpu-mesh.md](gpu-mesh.md) | Meshes on the GPU (study, 2026-11-15): the mesh vertex data is static (WAD VIF packets sent by DMA REF / CALL), static GPU vertex + index buffers per mesh, per-frame constants only, per-family mapping (skin, lit, colDiv, clip, winding, particles), GS-side mesh command, hazards, cost estimate per thread and GPU, phased plan (`GOW_GPU_MESH`); phase 0 census results (`GOW_MESH_CENSUS`, OUTPOISON replay; go for phase 1, design corrections); phase 1 Skin on the GPU, console A/B, same-frame tee check, fail-pass bug causes (shader precision, ftoi4 saturation, batch split) and why the Skin path cannot buy worker time (section 9); the fights' frame gap (FINISH round trip through the GS stage, EE pacing lead, in-place chain streaming, empty mesh batches: section 17); the CPU-fallback census and grouped two-pass parts with their exactness hunt (section 28: residual fixed, exact, no console gain, off). |
| [gs-gpu.md](gs-gpu.md) | GS thread (deko3d backend) CPU cost on the Switch: where its time goes in fights, raw-vertex batches (GS vertices converted in the vertex shader, bit-exact Z / position / UV, `GOW_GS_HW_RAWVTX`, `GOW_GS_HW_RAWBULK`, check mode `GOW_GS_HW_RAWCHECK`), CLUT load cache, console A/B.; census of the primitives still converted on the CPU (`GOW_GS_HW_PRIMCEN`, gpu-spr) |
| [native-render.md](native-render.md) | Native object renderer (feasibility, gow2-gpu15): VU1 runs replaced by GPU draws at the worker (run skip keyed by in-place REF segment addresses), the EE packet-buffer API and the chain builders (virtual draw methods), what is static / per frame, GS order / passes / Z, clipping per kind, tee status, expected GSWorker saving per kind, plan; section 10 the mesh framework hooks for the other kinds (gow2-gpu16), section 11 those kinds (gow2-gpu17: kind 2 on the GPU, checks); section 25 the particle axes on the GPU with integer VU arithmetic in the shader (gow2-part2); section 26 GS sprites / lines (point / streak / dot) expanded in the mesh vertex stage with integer IEEE arithmetic (gow2-part2); section 27 the particle step-B fault = NVIDIA GL link-time miscompile of the mesh vertex stage, fix (fragment variants keep every varying) and GOW_GPU_MESH_VCHK=4 (gow2-glow). |
| [threads.md](threads.md) | Threads and cores on the Switch: placement / priorities / env knobs (GOW_CORE_, GOW_PRIO_), core 3, and why GSWorker's VU1 runs cannot be split exactly over the idle cores (helper on shared VU memory, two executors with replicated memory by object, data-parallel loops: measured, not built). |
| [iop-native.md](iop-native.md) | IOP, memory card and hardware access: what is native (pad / card / LIBSD services), what still runs as compiled IRX code on the IOP run loop (989snd, SMPD, the kernel HLE), the IOP interpreted share and the EE / IOP hardware-access inventory, the remaining order. |
| [native-audit.md](native-audit.md) | Hardware-model audit of the shipped path: which register / DMA / timer / GS / SIF / CDVD / pad paths are still reached and how often (`GOW_IO_HIST`), what became direct native calls (boot DMA set-up, the engine's scratchpad copies, the movie IPU accesses), the oracle switches (`GOW_DIRECT_*`, `GOW_SPR_CHECK`), what is left and whose it is. |
| [gs.md](gs.md) | GS renderer: GoW II's gameplay frame (shadow pass, shuffles, fog, bloom chain), the green-layer and sky-polygon fixes, PCSX2's GoW II GS fixes checked (2x fog outlines and bloom fixed, sea band explained), the native texture store (upload records instead of the GS memory image), GS diagnostics. |
| [prior-work.md](prior-work.md) | Existing GoW II projects (ps2-web-recomp, PS3 HD recomp), symbols/prototypes, PCSX2 fixes/patches, format tools, takeaways. |
| [patches.md](patches.md) | PCSX2 pnach files at run time (`GOW_PNACH`): which GoW II patches apply, why code patches need a recompile. |
| [saves.md](saves.md) | Saves: the native save store (libmc2 calls on plain host files per account, `play.saves/`), its layout, the automatic read-only migration from `play.mcd`, safety (tmp + rename, session `.bak`), `GOW_NATIVE_MC2=0` oracle, PC verification, `tools/mc2store.py`. |
| [switch.md](switch.md) | Nintendo Switch build: how GoW II joins GoW1's Switch pipeline (own tree, title ID, SD/save folder), build and packaging, first console test plan (handheld only), emulator test result, Switch button icons (A/B/X/Y prompts via a disc overlay), risks. |
| [texts.md](texts.md) | Texts, languages and controls on the Switch: the USA disc is English only (how the language follows the console, fallback), where the text lives (R_PERMA `MSGS_TXT`), the Switch wording of the save / load / controller messages and the + / - prompts (`tools/texts/gow2_texts.py`, applied in the `en_en_nx` overlay), PC checks (`tools/texts/run_pc.sh`), the audit table, open items. |
| [lang-audio.md](lang-audio.md) | Dubbed voices and movie sound from the European disc: how it stores them (VA1-VA5 / VP1-VP5 next to each VAG / VPK, six sound tracks per PSS), language numbers and the tables both executables and SMPD use, how the overlay serves them to the USA game (TOC repoint, `GOWDUB2` movie dubs). |
| [profile.md](profile.md) | Switch console profile of the default build (fight + gameplay, default and max clocks): per-thread ms per frame, critical path, EE hot functions (top 50), VU1 / GPU / IOP cost, ranked optimization candidates, how to rerun (port/prof1/prof.sh, tools/switch/profsum.py / eeprof.py / eeinline.py). |
| [ee-native.md](ee-native.md) | Hand-written native C++ for hot EE game functions (gow2-ee1): rules for exact rewrites, GOW_EE_NATIVE A/B and check mode (the recompiled function as the oracle on dry runs), the functions done and the candidates; register locals (gprcache.py, then in the recompiler for all functions, gow2-ee2), the per-function A/B, direct calls / the dispatch call cache, console results of update_ee2a / ee2b. |
| [pcsx2-compare.md](pcsx2-compare.md) | Visual comparison of the PC build against PCSX2 (external picture reference only): tooling in `port/pcsx2cmp/` (private PCSX2 copy driven without focus, PINE, shared .ps2 card, montages / scores), the compared moments, the ranked real differences (Rhodes start hall shell, missing menu brazier fires, GPU mesh family 8 on the menu braziers, menu haze), what is explained and what was not compared. |
| [fullcheck.md](fullcheck.md) | Full check of the game (port/fullcheck/): inventory of every level / boss fight / movie / cut-scene camera from the game data, how each is reached (start-locator cards, the GOW_WARP / GOW_MOVIE test hook = the game's own LoadForWarp / Warp builtins and movie queue), the per-item checks (crash / hang / unreached / PCSX2 diff / tees / counters), the report (port/fullcheck/report.md + index.html), regression use (--quick); findings (bloom As / FIX > 128 and RT-clamp fixes on ext gow2-full to merge, the RHOD50 VIF hang = runtime RPC pools inside game RAM, fixed c9f467b); final table of the full run (all 190 items + 8 tees). |
| [credits.md](credits.md) | Outside work used (ps2-web-recomp, PCSX2 patches) and what was taken from it. |
| [storage.md](storage.md) | What lives where (repo, `iso/`, `disc/`, the D: archive) and what is kept out of git. |
| [wsl.md](wsl.md) | The WSL disk (ext4.vhdx on C:): why it only grows, `port/hw/wsl_compact.ps1` (busy check, cleanup, shutdown, resize, compact, sparse), measured sizes and the proposed max size. |

## Project layout
    God Of War II/
      docs/            this documentation
      iso/             empty: the ISOs are in D:\Claude Archive\GoW-Archive\gamedata\gow2\iso (storage.md)
      disc_eu/         extracted PAL disc (dubbed voices / movie sound for the language overlay, gitignored)
      disc/            all disc files extracted + .disc_layout/.disc_meta (gitignored)
      port/            functions.csv (function map), sdk_map.csv (GoW1 SDK bindings → GoW II addresses)
      port/recomp.toml recompiler config (recomp-analyzer.toml = raw analyzer output); port/output/ generated C++
      port/overrides/  gow2_overrides.cpp: the GoW II game hooks (copied into the runner by sync_runner)
      tools/           switch/ (Switch build + deko3d shaders), pad_icons/ (Switch button icons: FLP patch + disc overlay), texts/ (Switch wording of the message table), vu1/ (VU1 tools; harness/: replay harness, x86 + aarch64/qemu; pkt/: native packet path checks), iso_extract.py, mc2store.py (save store / card image list + compare), find_functions.py, sync_runner.sh/.py, run.sh + shot.ps1 (test run), iop/ (IOP
                       native generator), all from GoW1; survey/ (ELF survey scripts, sigfind.py: GoW1 -> GoW II)
      ext/PS2Recomp/   PS2Recomp clone (own git repo, gitignored here; branches in status.md); ext/PS2Recomp-<x>/ its worktrees (storage.md)
      port/<agent>/    each agent's scripts (committed); run output gitignored, cleaned when the agent is done

## Rules
- Update the relevant doc in the same step as a discovery or code change; mark unverified facts as such.
- Commit locally only (identity Waffle565), never push, no remote.
- Generic fixes go into PS2Recomp, game-specific code only into the GoW II overrides file (once it exists).
