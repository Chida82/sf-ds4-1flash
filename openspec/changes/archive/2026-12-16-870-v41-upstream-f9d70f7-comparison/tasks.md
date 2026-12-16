# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs (group 2) need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Long runs: `nohup caffeinate -i ...`, log in the scratchpad, wait on the PID.
- Never edit a tree while a bench is running on it.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Setup

- [x] 1.1 Gate: `git describe --tags --match 'sync-*' --abbrev=0 main` prints `sync-9954874`, `git rev-parse --short upstream/main` prints `f9d70f7b`, and `readlink deepseek-v4.1-flash.gguf` names the 1214 file. STOP otherwise. Result: `sync-9954874`, `f9d70f7b`, the 1214 file.
- [x] 1.2 Worktrees: `git worktree add --detach .claude/worktrees/870-main main` (link `gguf/` and the default model) and `git worktree add --detach .claude/worktrees/up-f9d70f7 f9d70f7b`. `make` in each. Verify: `sf-ds4-1flash-bench` and `ds4-bench` exist; the `main` commit written here. STOP if upstream does not build; do not patch it. Result: `870-main` at `9a3bc422`, `up-f9d70f7` built (`ds4-bench`, `sf-ds4-1flash-bench`).
- [x] 1.3 Check by `git diff 2c2efbae f9d70f7b --stat -- ds4.c ds4_metal.m metal/` that the Metal-side changes are the ones `design.md` lists. Verify: every hunk of `ds4_metal.m` and `metal/` named here with its commit. STOP on a hunk the table does not explain. Result: only `12dc2fe`, `add43a8`, `e8a00e4` touch `ds4_metal.m` (RoPE table gated `!streaming`, TP shared expert); every `ds4.c` Metal hunk gated `tp_world == 2` or `!streaming`.

## 2. Runs (timing: ask first)

- [x] 2.1 From `870-main`: `python3 speed-bench/readme_bench.py sweep --ds4 .claude/worktrees/up-f9d70f7 --columns ds4,sf --runs 3`. Verify: exit 0, both columns filled, each run's cache line inside the 80GB window (the script checks). Result: exit 0, both columns, 21:12-21:37.
- [x] 2.2 The same with `short`. If `840`'s S2/S3 are not on `main`: from the `840` worktree, `short --columns sf --runs 3`, as a fourth column. Result: exit 0; `840` column from its tree (S2/S3 not on `main` then).
- [x] 2.3 D1: compare U2 with `800`'s recorded U1, metric by metric. Within 3% on prefill and decode: write "U1 reused" here. Otherwise: `git worktree add --detach .claude/worktrees/up-2c2efba 2c2efbae`, `make`, rerun that table with `--columns ds4`, and use the fresh pair. Result: prefill 4096 +7.4% and decode 32768 -4.8% against `800`'s U1: U1 rerun from `up-2c2efba` (22:09); the table uses the fresh pair.

## 3. Record

- [x] 3.1 `speed-bench/perf-record.md`, before `## Adding a row`: `## 870 upstream f9d70f7 against this child on 1214 (<date>)` with the commands, the table (U1, U2, C, U2/U1, C vs U2), the reuse note of 2.3, and one paragraph: where C is ahead, where U2 is, what changed since `800`'s table on each side. Result: section written; C ahead from 4096 and in decode (+21-47%), U2 ahead at 2048 (-5.8%) and ttft 512 (-38%, `840` -9%).
- [x] 3.2 The rows D3 cites: ttft 2300 and ttft 10000 for C from the `840` and `850` sections, marked "harness, not this protocol"; upstream blank. Result: cited under the tables (ttft 2300 12.6 s, ttft 10000 22.8 s).
- [x] 3.3 Optional (timing: ask first): upstream's `ds4-bench` at 2300 and 10000 tokens (`--ctx-start N --ctx-max N`), three runs each after the cool-down, to fill 3.2's blanks. Skip if the bench cannot take the sizes; say so here. Result: skipped (optional, not asked).
- [x] 3.4 `docs/upstream-prs.md`: after the `9954874..2c2efba` table, the table for `2c2efba..f9d70f7` from `design.md` (groups and the seven two-Mac rows), with one closing sentence from 3.1. Result: table and closing sentence after the `9954874..2c2efba` table.
- [x] 3.5 If U2 beats C on a scenario by more than 3%: name the commit group behind it and write a one-line proposal for a change here. No code in this change. Result: two scenarios. ttft 512 (8.1 s with `840` against 7.4): `f45833a`'s next-layer forecast, which needs `a646358` (840 S3b) -> proposal: port `a646358`+`f45833a` as one change, measured on short-512 and append. Prefill 2048 (-5.8%, -5.4% at `800`): no commit in either range; the gap predates both -> proposal: a profile of one 2048 sweep, C against U2, before any code.

## 4. Close

- [x] 4.1 Remove `up-f9d70f7`, `870-main` and, if created, `up-2c2efba`. Result: `870-main`, `up-2c2efba` (and `840-base`) removed; `up-f9d70f7` kept: `885` runs its `ds4`, `890` ports from it.
- [x] 4.2 Report to the owner: the table, U2/U1 in one sentence, where C stands, and the order proposed for `880` and `890`. Nothing committed. Result: reported 2026-12-16.
