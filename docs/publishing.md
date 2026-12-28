# Publishing (GitHub)

What of this repo is public, where, and what is kept out.

## Where

- Public repo: https://github.com/Waffle565/God-Of-War-II-Native-Port (first published 2026-12-28).
- Only the main working branch `master` is published. Work branches (`eenat/*`, `perf/*`, the ext/ PS2Recomp
  clones and their branches) are not.
- Commit identity: Waffle565 <lovascodaniele@gmail.com> (the chosen public identity).

## What the repo holds

Docs, scripts, tools and measurement output (console / PC run logs, fps summaries, PGO .gcda profiles, run
montages and screenshots). The recompiler and runtime sources live in `ext/` (not in this repo). No game data:
the disc, ISO, ELF, IRX and PAK files are ignored (`.gitignore`), the game is owned by the user and read from
`disc/` at run time.

## Kept out, and why

| What | Why | How |
|---|---|---|
| Switch account / profile folder ids (32 hex, under `users/` and in session summaries) | personal data of the console's accounts | replaced by `<uid>` in the whole published history (git filter-repo `--replace-text`); new files write `<uid>` |
| Native save stores of runs (`port/**/store/`, `port/**/store_after/`: `BASCUS-97481GOWII` save, `icon.sys`, `static.ico`) | game save data and the game's save icon | removed from the whole published history, ignored |
| Switch title icons (`port/switch/icons/`) | made from game artwork | removed from the published history, ignored (same rule as GoW1) |
| GS chain bench captures (`*.gswb`, `port/gswb/cap/`) | captured game frames / textures | never committed, ignored |
| Switch packages (`port/switch/nsp/romfs/`, `exefs_bak/`, built NSP / exefs) | game data and builds | ignored |
| Console address and FTP login | network credentials | never committed: scripts read them from GoW1's local, ignored `port/switch/ftp_cred.txt` / `bot_ip.txt` |

## Real ids live in gitignored local files

Tools that need the real Switch account folder ids read them from local files that git ignores, never from tracked
files: `port/cpu2ab/save_verify.sh` compares against the protected backup manifest
`D:\Claude Archive\GoW-Saves-Backup\GoW2\<date>\manifest.txt` (outside the repo) and GoW1's gitignored
`port/g1long/manifests.local/gow1_users_play_<date>.txt` (`GOW2_MANIFEST` / `GOW1_MANIFEST` override them); GoW1's
g1long scripts read `port/g1long/ids.local.sh` (GoW1 docs/publishing.md). Tracked files, session summaries and docs
write `<uid>`; console tool output goes through `port/hw/redact_run.py`. Never commit a real id, also not in a file
name (`*.local.sh`, `*.local.txt`, `manifests.local/` are ignored in both repos).

## Audit before a push

The 2026-12-28 publish was audited over the full history (every blob and commit message): console / LAN
addresses, FTP login, tokens and keys, account ids, game-data paths and extensions, files over 50 / 100 MB, e-mail
addresses and home paths. Result after the clean: none left (the only home path is the devkitPro build path inside
libnx debug info; the only e-mail in file contents is the commit identity in install scripts). Re-run the same
checks before every later push; files over 50 MB must not be committed (GitHub's hard limit is 100 MB).

## Local repo vs published history

The published history is a filtered copy, so its commit ids differ from the local repo's history before
2026-12-28. The local `master` was re-based on the published history on 2026-12-28 (bundle backup
`D:\Claude Archive\GoW-Archive\git-bundles\gow2-pre-rebase-2026-12-28.bundle`; the commits after the snapshot 9fbf527
replayed onto the published tip; the removed icons and save stores kept on disk as ignored files). Remote `native` =
the public repo; push `master` normally. The worktree branches (`eenat/*`, `perf/*`) still sit on the old,
unfiltered history: never push them; move them with `git rebase --onto <published commit> 9fbf527 <branch>` first.
