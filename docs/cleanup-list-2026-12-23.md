# Lista pulizia 2026-12-23 (agente disk-list, SOLO LISTA: niente cancellato o spostato)

Per la chat di gestione del PC. Regola dell'utente: su C: e in WSL resta solo la versione in corso e l'ultima buona per
gioco; gli output rigenerabili delle versioni superate vanno via; D: tiene solo ciò che può davvero servire. Mai: immagini
disco, salvataggi, file dell'utente, cose uniche o dubbie (quelle sono in "Dubbio").

Fonti: [storage.md](storage.md) (passaggi fino a disk-c4 682d3c8, disk-d1 c22ea6c, gow2-shuf faa9f9f), gli handoff in
fondo a [history/status-2026-11.md](history/status-2026-11.md), [status.md](status.md) (CURRENT_DEFAULT = update_comb8),
le misure del gestore e pochi `du` / `ls` mirati (WSL `/root`, `port/`, `port/switch/out`). Dalle 15:40 circa niente più
misure (test GTA sul PC, RAM stretta): le voci "da misurare" vanno misurate prima di agire. Al momento del controllo
nessuna build WSL era in corso (nessun processo make / aarch64, file pid vecchi).

Da tenere (non in lista): gow2-comb10 (ext/PS2Recomp-comb10 + out, `/root/comb10-ov`, `comb10g-ov` = overlay su
`/root/src-comb9` + `comb9-switch-build`, `/root/src-pgo` + `pgo-switch-build` + `pgo-data`, update_comb10a / 10gen +
ELF, port/comb10), gow2-trim (ext/PS2Recomp-trim, port/trim), la fullcheck comb8 sospesa (port/fullcheck incl. state.json
e bin_comb8, port/comb8/bin, bin_noirx, port/pcq3, port/comb4/runs, i riferimenti PCSX2 `port/pcsx2cmp/runs/FC_*`),
gow2-snd (port/snd, ext/PS2Recomp-snd/out), comb9 passo 5 (port/comb9/bin), l'ultima buona update_comb8 (+ ELF, NSP base /
control, lang_eu3), `ext/PS2Recomp/out` (runner di tools/run.sh + ps2_recomp), `port/vu1rec`, `/root/g2sw/inputs` +
`inputs-ee2` + `iopn-gen`. GoW1: dips40s (default), update_g1pb1 / update_g1base + `/root/elf_g1pb1.elf`, `elf_g1base.elf`,
ext/PS2Recomp-g1pb, `/root/src-mlang` (input di g1pb), lang_nx2, iso-usa / disc / dist (hard link). Non GoW, non toccati:
`/root/.cache` (7.8 GB, uv dell'utente), `/root/jarvis-piper`, `/root/jarvis-wake`.

## Cancello
| Percorso | GB | Motivo |
|---|---|---|
| `ext/PS2Recomp-comb9/out` | 8.6 | comb10 è già seminato da qui (port/comb10/seed.sh); l'exe del passo 5 è copiato in port/comb9/bin; rigenerabile (port/comb9/seed.sh + pcbuild.sh), branch gow2-comb9 in ext |
| `ext/PS2Recomp-gen/out` | 7.3 | seme vecchio (linea comb4 / mile); nessuno script vivo lo usa (comb10 / trim seminano da comb9 / comb10); rigenerabile, branch gow2-gen |
| `ext/PS2Recomp-comb8/out/build_noirx` | ~6 (da misurare) | copia dell'exe in port/comb8/bin_noirx (tenuta); l'handoff comb8 lo dà da cancellare dopo la coda PC (fatta) |
| `port/gen/shots/*` (tee_c4c8*, tee_c4c9*, tee_c4pp*, tee_pq2*, shuf_tee*) | 0.86 | foto tee ppm di controlli finiti (pcq comb8 / comb9, ppart PASS, shuf fermato); risultati nei doc |
| `port/pcsx2cmp/bin_c4a`, `bin_c4c8`, `bin_c4c9` | 0.45 | copie exe (comb4 / comb8 / comb9) di controlli finiti; originali in port/comb8/bin, port/comb9/bin; nessuno script li nomina |
| `port/pcsx2cmp/shots/tee_mc_bin_*` | ≤0.26 (da misurare) | foto tee di agenti finiti (c3a, c4a, c5a, cmp3, cmp4, combb); `af/`, `more/` da guardare prima |
| `port/ppart/bin` | 0.15 | ppart PASS, unito in comb10; rigenerabile (port/ppart/seed.sh) |
| `port/iopnat3/bin` | 0.15 | iopnat3 unito in comb10; rigenerabile (port/iopnat3/seed.sh + pcbuild.sh) |
| WSL `/root/elf_update_{comb3,comb7,pgow1,comb9,iopnat3,snd1}.elf` | 5.9 | ELF di pacchetti non default (comb10 = comb9 + iopnat3 + snd + ppart + PGO); servono solo a simbolizzare log console; i pacchetti vanno su D (sotto) |
| WSL `/root/vu1h`: i 165 binari > 20 MB (pktcheck_, reccheck_, pkbench_, g*, kself*, gv3g ...) | 4.1 | binari harness novembre, rigenerabili (tools/vu1/harness/build.sh, ~10 min); vifnat chiuso; log / .txt restano |
| WSL `/root/gow2-switch-build` + `/root/src-gow2` | 4.6 | coppia base del 2026-11-12 (tools/switch/build_private.sh), superata dalla coppia comb9; si ricrea con `cp -a` |
| WSL `/root/src-gow2-iop` | 0.18 | gow2-iop fermo dal 2026-11-17, la sua build è già stata cancellata (disk-c4); sorgenti sul branch ext gow2-iop |
| WSL `/root/g2sw/stage.nLJzhO` | 0.2 | avanzo mktemp di un build_switch.sh interrotto (12-23 13:52); cancellabile se nessuna build gira (ricontrollare) |
| worktree ext senza out di branch finiti / uniti: `-c3 -rz -shuf -tex -cmp -part -wk -iopnat -iopnat3 -vu1vis -pgo -ppart -pg -af` | da misurare (0.03-0.18 l'uno) | `git worktree remove` dopo `git status` pulito; i branch restano (`git worktree add` li ricrea) |
| D: `gow2\ext-bins\*` tranne `PS2Recomp-part2` | ~0.75 | runner exe di branch uniti (part, wk, gpu17, cmp, iop-noirx), rigenerabili dai branch |

Totale Cancello: ~40 GB (C: ~24.3, WSL ~14.9, D: ~0.75) + le voci da misurare (worktree).

## Sposto su D
| Percorso | GB | Motivo |
|---|---|---|
| `port/switch/out/update_{comb3,comb7,comb9,iopnat3,pgow1,snd1}` | 0.27 | pacchetti superati / non default (ultima buona = comb8, in corso = comb10); piccoli, per A/B su console; stesso percorso in `gow2\port\switch\out\` |
| WSL `/root/g2sw/inputs-{nat26,nat30,nat31,nat33,nat34,nat35}` | 1.1 | input di novembre di branch nat mai uniti; come tar.gz in `wsl\gow2\` (precedente: g2sw-inputs-old-20261130, 2.2 GB -> 209 MB) |
| WSL `/root/g2rec` | 0.47 | registrazioni del 2026-11-09 (possibili dati di gioco per replay): tar.gz in `wsl\gow2\` |
| `port/mile/*` non tracciati (run dk1, dk2, c1, b1, b2, m5, t1, t5 ...) | 0.36 | gow2-mile finito; script tracciati restano (precedente disk-d1) |
| `port/pgo/*` non tracciati (m1-m3, k1, p1-p3) | 0.38 | gow2-pgo / pgo2 chiusi, numeri in optimize-plan.md s. 7 |
| GoW1 `port/switch/nsp/out/update_dips40`, `update_dips41` | 0.06 | superati da dips40s (default GoW1) |

Totale Sposto su D: ~2.6 GB liberati su C: / WSL (su D occupano ~1.5 GB, i tar comprimono).

## Dubbio (chiedere all'utente)
| Percorso | GB | Motivo |
|---|---|---|
| `ext/PS2Recomp-comb8/out/build` | ~6 (da misurare) | fullcheck comb8 sospesa: exe già copiati (port/fullcheck/bin_comb8, port/comb8/bin), serve solo se un fix chiede di ricompilare comb8 |
| `port/gen/bin` | 0.15 | exe gow2-mile, ma è il BIN di default di port/gen/run.sh, che port/comb4/checks.sh chiama (gow2-trim pcq lo usa) se PCBIN non è dato |
| `ext/PS2Recomp-iop/out` | 4 | status.md dice ancora "ogni build PC si semina da qui (tenere)"; oggi i semi vengono dalla catena comb |
| `ext/PS2Recomp-gstex/out` | 3.9 | fallback del runner di tools/texts/run_pc.sh (strumento testi) |
| GoW1 `ext/PS2Recomp-kl/out/build-pc` | 3.7 | unica build PC della linea default GoW1 (oracolo); g1pb ha la sua build-pc; GoW1 solo Switch |
| WSL `/root/g2sw/inputs-{hw,iop,iopn6}` | ~0.6 | input vecchi ma nominati dagli script tools/switch |
| D: `gow1\port\switch\nsp\...\base_20261018_v0.nsp` | 8.2 | primo NSP base GoW1, superato; immagine d'installazione non riproducibile |
| D: `gow1\port\natiop2..9\*` | ~5 | prove dei gate IOP nativo GoW1 (ottobre, mix.raw); i doc GoW1 le citano |
| D: `gow1\natvu1-2026-10-24\`, `natvu1-2026-10-25\` | 2.7 | registrazioni VU1 (dati per replay) |
| D: `gow2\port\switch\out\update_*` (vecchi) | 0.6 | pacchetti superati, non riproducibili esattamente |
| D: `wsl-backup\ubuntu-20261023.tar` | 9.2 | unico backup della distro, vecchio (l'ambiente si ricrea con port/switch/env_setup.ps1) |
| D: `gow1\ext\PS2Recomp-kl-*` (30 worktree archiviati il 2026-11-21), `gow1\repo`, `gow1\scratchpad` | da misurare | copie di worktree / repo GoW1 di ottobre-novembre: controllare se i branch sono tutti nel repo ext |

Totale Dubbio: ~44 GB + le voci da misurare.

## Stato
- Fase 1 (C: / D:, approvata dal gestore) fatta il 2026-12-23: dettaglio in [storage.md](storage.md) "disk-list phase 1".
  Liberati: C: +15.0 GB (misura disturbata dalla build comb10), D: +0.76 GB. `ext/PS2Recomp-comb9/out` cancellato dopo i controlli
  PC di comb10 (C: +7.9 GB). Non fatti: worktree `-shuf` (modifica non committata) e `-cmp` (WT di default di
  port/fullcheck/pcbuild.sh).
- Fase 2 fatta: WSL "Cancello" + src-pgo / pgo-switch-build / pgo-data-c7 / comb10gen (secondo via), tutto "Sposto su D"
  con md5 verificato ([storage.md](storage.md) "disk-list phase 2"). WSL -35.2 GB, C: +23.0 GB, D: -1.3 GB.
- Fase 3 (approvata dal gestore per l'utente): cancellati `ext/PS2Recomp-comb8/out/build`, `-iop/out`, `-gstex/out`
  (run_pc.sh ora usa port/comb10/bin), GoW1 `ext/PS2Recomp-kl/out/build-pc` spostato su D (md5 ok). C: +18.0 GB, D: -3.4 GB.
