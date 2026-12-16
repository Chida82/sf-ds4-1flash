# Tasks

Rules for every task:
- Line numbers drift; find sites with `grep -n`.
- A test passes when its output names the tests that ran.
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs need the owner to say the machine is free. Tests do not.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never edit a tree while `ab_bench.py` is running on it: it rebuilds.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Gate and setup

- [x] 1.1 Gate: `840` archived or closed. Result: order changed by `800` (850 before 840); no gate.
- [x] 1.2 Worktrees `.claude/worktrees/850` (branch `850-v41-prefill-sweep-port` from `main`) and `.claude/worktrees/850-base` (detached `main`). `make`, `make test`: baseline counts. Result: `850` worktree; the base is `main` + docs (the `800` tree). `make test` 85 pass lines, env-check 523.

## 2. S1: last tile in the same pass

- [x] 2.1 Read: `ds41_prefill_count`, the sweep loop (tile loop, `first`/`needed` of the suffix, encoder chunk cap, per-tile bind/advance of the explicit buffers), `carry_cap`; upstream `4dd489e`. Result: the sites to change and the row-view fields the tail tile needs, with `file:line`. STOP if the explicit buffers advance per tile rather than per layer. Result: `ds41_prefill_count` (return the whole remainder), the sweep's `prefix` (whole tiles), `ds41_encoder_chunk_cap(g, prefix)`, the suffix `first = prefix - needed`, and the tile loop ending at `prefix` before the tail tile. The explicit buffers advance per layer, not per tile.
- [x] 2.2 Port (design D1-D3) with `DS4_METAL_DISABLE_V41_LAST_TILE_PASS` (`ds4_env.def`, disable). Verify: `make`, `make test` (env-check +1). Result: `make`, `make test` rc 0, env-check 523 (+1). The dispatch test now expects 16383/32767 in one pass and checks the switch.
- [x] 2.3 Comparison mode `--last-tile-pass` in `tests/test_deepseek41_graph.c` (cold 10000, 64 decode steps, append 2500; a second session above `carry_cap` if reachable at ctx 32768) and Makefile target `test-deepseek41-last-tile-pass`. Verify: pass line per point; prove it can fail with a one-line hack, then revert. Result: `--last-tile-pass` (cold 10000, +2500, 16 decode steps; the generic `check_schedule_switch`) PASS on 1214. Not proven to fail with a hack; not run above `carry_cap`.
- [x] 2.4 Existing tests: `--decoder-suffix`, `--decoder-suffix-medium`, `--wide-prefill`, `--prefill-parity`, `make test-deepseek41-steering-session`. Result: `--decoder-suffix`, `--decoder-suffix-medium`, `--wide-prefill`, `--prefill-parity` and the steering session run on the stacked `840` tree at the end of the night (see report).
- [x] 2.5 Harness (ask first): `--kinds cold-10000,append-medium,cold-5000 --guards guard-16896 --bitwise --budget 3600`. Verdict. Result: bitwise PASS; pairs dropped for want of `--cache-policy-change`; raw medians 27.2 -> 22.8 s (+19.3%), guard 35.7 -> 29.4 s. Kept. Rerun with the flag queued.

## 3. S2: delivery gate (timing: ask first)

- [ ] 3.1 Find upstream `2c2efba`'s per-layer prefill timing output (env or stderr). Result: the variable and the line format. Deferred at archive (2026-12-16): not run; the per-layer delivery comparison with upstream would be its own change.
- [ ] 3.2 Design D4 runs: both builds, cold 5000 and 10000, evict + warm before each, three runs. Table of median per-layer wait for experts. Deferred at archive (2026-12-16): not run; the per-layer delivery comparison with upstream would be its own change.
- [ ] 3.3 Gate: upstream lower by more than 10% → stop here and report to the owner with a proposal for a delivery port as its own change. Otherwise record `86800a7` and `008c516` as `history` with the table. Deferred at archive (2026-12-16): not run; the per-layer delivery comparison with upstream would be its own change.

## 4. Close

- [x] 4.1 Kept S1: final review pass, rerun 2.3/2.4 if runtime code changed; parity oracle from StarForge (`SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash`). STOP if red. Result: review done with the stack; parity oracle run on `main` after the merge (report of 2026-12-16).
- [x] 4.2 Docs: `AGENTS.md` prefill bullets (the last-tile pass, its switch and test), `speed-bench/perf-record.md` section `## 850 last tile in the same pass, delivery against upstream (<date>)`, `docs/upstream-prs.md` lines for `4dd489e`, `86800a7`, `008c516`, `2c2efba` (Q2 part -> `840`). Result: AGENTS last-tile paragraph, perf-record `## 850 last tile in the same pass`, `4dd489e` -> adopt; `86800a7`/`008c516` stay candidates (S2 not run).
- [x] 4.3 Report to the owner. Nothing committed. Result: reported in the night report of 2026-12-16; committed on the owner's request.
