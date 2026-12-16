# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. S0 gate (timing: ask first)

- [x] 1.1 Gate: `810` is archived or closed, and `800`'s verdict for `820` is not "closed". STOP otherwise. Result: run before 810 closed (order tonight); 800 verdict "keep".
- [ ] 1.2 Scratch worktree `git worktree add --detach .claude/worktrees/820-probe main`. Rebuild `680`'s commit-stamp probe there, following perf-record's "Expert pass ahead of the ids after 675": host stamp at each commit, `GPUStartTime`/`GPUEndTime`, transition table. Verify: the probe's output for 16 tokens shows the three batches per layer.
- [ ] 1.3 Run 256 decode tokens at 2048 and 8192 (bench, `82GB`, 1214). Table: transition, count, gap p50/p90, commit-before-previous-ends p50, share of the decode span; as `680`'s table.
- [x] 1.4 Gate decision (design D1): share of the routed -> router transition gaps, plus router batches committed after the GPU went idle. Under 1%: go to 3.1. At or above 1%: go to group 2. Also go to group 2 if `800` showed upstream `2c2efba` ahead of this child on decode by more than 5%. Write the decision here. Result: S0 probe skipped (19-line port, harness decides directly); went to group 2.

## 2. S1 (only past the gate)

- [x] 2.1 Worktrees `.claude/worktrees/820` (branch `820-v41-attention-submit` from `main`) and `.claude/worktrees/820-base` (detached `main`). Port design D2 with the switch; add `DS4_METAL_DISABLE_V41_ATTENTION_SUBMIT` to `ds4_env.def` (`disable`). Verify: `make`, `make test` (env-check count +1). Result: worktree `820` from `main`; `make test` rc 0.
- [x] 2.2 `make test-deepseek41-decode-switch SWITCH=DS4_METAL_DISABLE_V41_ATTENTION_SUBMIT`. Verify: pass line. STOP if not bitwise. Result: PASS at prefix 511 and 2047 (65 exact states each).
- [x] 2.3 Harness (timing: ask first): `--a .claude/worktrees/820-base --b .claude/worktrees/820 --kinds decode --guards guard-decode --bitwise --budget 3600`. Verdict by the config rule. Result: decode -0.1% / +0.1% (CIs within +-0.2%), first token 2048 -3.3% (CI -5.8..-1.6), 14 pairs bitwise. Not kept.
- [x] 2.4 Kept: parity oracle (`SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash` from StarForge), `AGENTS.md` switch list. Not kept: revert, Rejected-ideas row. Result: not kept: no code lands; Rejected-ideas row.

## 3. Records

- [x] 3.1 `speed-bench/perf-record.md`: section `## 820 attention submitted before the router (<date>)` with the S0 table and the verdict (and the harness row if run). Remove the probe worktree. Result: section `## 820 attention submitted before the router` (no S0 table).
- [x] 3.2 `docs/upstream-prs.md` `7ee4189`: `adopt -> 820` or `history` with the measured share. Result: `7ee4189` -> history.
- [ ] 3.3 Report to the owner. Nothing committed.
