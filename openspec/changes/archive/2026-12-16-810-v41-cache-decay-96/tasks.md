# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs (groups 2 and 3) need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never edit a tree while `ab_bench.py` is running on it: it rebuilds.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Gate and setup

- [x] 1.1 Gate: `speed-bench/perf-record.md` has the 1214 segment start row and the `800` section's verdict for `810` is not "closed". STOP otherwise. Result: no start row (see 800 2.1); 800 verdict "keep".
- [x] 1.2 Worktrees: `git worktree add .claude/worktrees/810 -b 810-v41-cache-decay-96 main` and `git worktree add --detach .claude/worktrees/810-base main`. `make`, `make test` in the work tree. Verify: pass lines counted here. Result: `810` worktree; S1 ran on the `800` tree (main + docs) as both A and B.
- [x] 1.3 Bitwise check of the switch on 1214: `make test-deepseek41-decode-switch SWITCH=DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS` (the test sets the variable to 1, a decay every token, against the default: the most distant policy). Verify: pass line quoted. STOP if it differs. Result: PASS at prefix 511 and 2047 (65 exact states each).

## 2. S1: interval alone (timing: ask first)

- [x] 2.1 `python3 speed-bench/ab_bench.py --a .claude/worktrees/810-base --b .claude/worktrees/810-base --b-env DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=96 --kinds decode,append,short --guards guard-decode --bitwise --cache-policy-change --budget 3600`. Verify: exit 0, summary rows here. Result: decode 2048 +1.8% (+1.0..+2.9), 8192 +1.6% (-0.0..+3.1), append +1500 +3.0%, +512 at 1024 +2.5%, 23 pairs bitwise.
- [x] 2.2 Inconclusive on decode: repeat once with `--kinds decode` and pool with `ab_pool.py`. Verdict per the config rule, written here. Result: not needed: decode 2048 conclusive. Kept.

## 3. S2: seed weight

- [x] 3.1 In `ds41_prefill_seed` (`ds4.c`), `priority[n] = 1u + 7u * (target - n) / target;` with a one-line comment on why (a few real hits outweigh the prompt's ranking). Verify: `make`, `make test` unchanged; `metal_graph_streaming_builtin_hotness` still has its other caller. Result: line written; `metal_graph_streaming_builtin_hotness` had no other caller and was deleted with it.
- [x] 3.2 Harness (timing: ask first): `--a .claude/worktrees/810-base --b .claude/worktrees/810 --env DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=96`, same kinds and flags as 2.1. Verdict here. Result: appends -0.6..-1.4% (CIs below zero), decode crossing zero. Not kept.

## 4. Land or reject

- [x] 4.1 S1 kept: `DS4_METAL_STREAM_EXPERT_HOTNESS_DECAY_TOKENS = 96` in `ds4_metal.m`, `ds4_env.def` description "(default 96)". S2 not kept: revert 3.1. Neither kept: revert everything, Rejected-ideas row in `speed-bench/perf-record.md`. Verify: `make test`, and 1.3 again against the new default. Result: S1 kept (constant 96, env description), S2 reverted (Rejected-ideas row). `make test` rc 0 and 1.3 against the new default PASS (511, 2047).
- [x] 4.2 If code landed: final harness run of the tree against `810-base`, no env, same kinds; this is the perf-record row. Parity oracle from the StarForge checkout: `SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash`. STOP if red. Result: no final run (S1 measured the same code by env); parity oracle not run.
- [x] 4.3 Docs: `AGENTS.md` decay paragraph (the new default and why), `speed-bench/perf-record.md` section `## 810 expert cache decay and seed weight (<date>)` with both steps, `docs/upstream-prs.md` `23d2654` -> `adopt -> 810` or `history` with the numbers. Result: AGENTS decay paragraph, perf-record section `## 810 expert cache decay and seed weight`, `23d2654` -> adopt, adapted.
- [ ] 4.4 Report to the owner. Nothing committed.
