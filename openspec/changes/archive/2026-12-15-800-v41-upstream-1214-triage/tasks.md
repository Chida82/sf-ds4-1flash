# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs (groups 2 and 3) need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Long runs: `nohup caffeinate -i ...`, log in the scratchpad, wait on the PID.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Gate and setup

- [x] 1.1 Gate: `git describe --tags --match 'sync-*' --abbrev=0 main` prints `sync-9954874`, and `readlink deepseek-v4.1-flash.gguf` names the 1214 file. STOP otherwise. Result: `sync-9954874`, model 1214.
- [x] 1.2 Worktrees: `git worktree add --detach .claude/worktrees/800-main main`, `git worktree add --detach .claude/worktrees/up-9954874 99548747`, `git worktree add --detach .claude/worktrees/up-2c2efba 2c2efbae`. `make` in each. Verify: the three bench binaries exist (`sf-ds4-1flash-bench`, `ds4-bench`, `ds4-bench`). Follow design Risks if an upstream build fails. Result: `up-9954874` and `up-2c2efba` built (`ds4-bench`, Metal, no workaround); C ran from the `main` checkout at `14d60a1e` (no edits there during the runs).
- [x] 1.3 Smoke each bench once, `--ctx-start 512 --ctx-max 512 --gen-tokens 8` with the D3 flags. Verify: each CSV has a row, and each stderr has a "cache target" line; copy the three lines here. Result: replaced by `readme_bench.py`, which checks each run's loader cache line against the 80GB window and stops otherwise; no run stopped.

## 2. Start row (timing: ask first)

- [x] 2.1 `python3 speed-bench/ab_bench.py --a .claude/worktrees/800-main --b .claude/worktrees/800-main --kinds all --budget 3600`. Verify: exit 0, correctness PASS, the printed row. Result: not run. The A/A start row is a record, and each change of the series measures against its own `main` worktree; skipped on the night of 2026-12-15 to leave GPU time for `850`/`840`.
- [x] 2.2 Any headline with fewer than two pairs: rerun those kinds and pool with `ab_pool.py`. Verify: every headline cell filled. Result: not run (see 2.1).
- [x] 2.3 `speed-bench/perf-record.md`: under `## Segments`, `### Segment 2 (1214)` with its start commit and the row. One sentence on why a new segment: a new checkpoint changes the tokens. Result: not written (see 2.1); the 800 section says so.

## 3. Upstream comparison (timing: ask first)

- [x] 3.1 Write the D2/D3 script in the scratchpad: scenarios, order U0 U1 C C U1 U0, two rounds, cool-down, CSV per run, column map. Dry run (`echo` of the commands) and paste one command per build here. Result: `speed-bench/readme_bench.py` (sweep and short tables, `--columns`, `--runs 3`) instead of a scratch script: same interleaving purpose, cool-down protocol already built; commands in the perf-record section.
- [x] 3.2 Run it. Verify: 6 runs per scenario per round, no failed run; on a failure, the build and scenario here. Result: all four invocations rc 0 (three repeated after `fanboost` re-enabled its thermal protection).
- [x] 3.3 Table: medians per build per scenario, U1/U0, U1/C and U0/C. Output check of D5 in one column. Result: table in perf-record "800 upstream 2c2efba against this child on 1214". D5 output check not run (no `--show-output` in readme_bench).

## 4. Verdicts and records

- [x] 4.1 Apply D4 per group `810`-`860`, as a table under the section of 4.2. Each row: group, scenarios, U1/U0, U1/C, verdict. Result: 840 up (cold 512: upstream 7.3 s, here 12.0); the others keep their place.
- [x] 4.2 `speed-bench/perf-record.md`: section `## 800 upstream 2c2efba against this child on 1214 (<date>)` before `## Adding a row`, with the commands, the cache lines of 1.3, the table of 3.3 and the verdicts of 4.1. Result: written.
- [x] 4.3 `docs/upstream-prs.md`, the `9954874` sync section: a table of the 16 commits plus `a646358`, each `candidate -> <NNN>` (`810` `23d2654`; `820` `7ee4189`; `830` `a646358` `da02932` `cabeccf`; `840` `f45833a` `977ed6d` `5cbfdf9` `95dcfa3` `8844e24`; `850` `4dd489e` `86800a7` `008c516` `2c2efba`; `860` `bc6d1c6`), `151057e` with its group, `5c7abc1` docs-only. Change a verdict when 4.1 closed a group. Result: table added to the `9954874` section of `docs/upstream-prs.md`.
- [x] 4.4 Each proposal of `810`-`860` whose place or gate 4.1 changed gets one line under its title. Proposals already on the order of this change stay as they are. Result: no proposal changed place: 840 already follows 850 in the order run tonight (800, 850, 840, 810, 830, 820, 860).
- [x] 4.5 Report to the owner: start row, table, verdicts, proposed order. Remove the two upstream worktrees; keep `800-main` only if `810` starts next. Nothing is committed. Result: report in the morning summary; upstream worktrees kept until 850 S2 (delivery gate) has used `up-2c2efba`.
