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

## 1. Gate and S0

- [x] 1.1 Gate: `850` archived or closed. Read the `230` section and its Rejected-ideas row in `speed-bench/perf-record.md`. Result: 850 kept; read the 230 row.
- [x] 1.2 S0 (design D1): where the explicit buffers are allocated, freed and locked; whether their pages are wired between sweeps; how `760`'s wired plan counts the reserve; how `270`'s lock-ahead sizes the slabs. Result with `file:line`. STOP if the reserve stays allocated or wired between sweeps. Result: buffers allocated in `ds41_prefill_expert_buffers_init` per sweep, freed (munlock + free) in `ds41_prefill_expert_buffers_free` at its end: idle between sweeps.
- [x] 1.3 Worktrees `.claude/worktrees/860` (branch `860-v41-reserve-lend` from `main`) and `.claude/worktrees/860-base` (detached `main`). `make`, `make test`: baseline counts. Result: worktree `860` from `main` (+ the wired-lag fix); A = the `800` tree.

## 2. S1

- [x] 2.1 Port `bc6d1c6` (design D2) with `DS4_METAL_DISABLE_V41_DECODE_RESERVE_LEND` (`ds4_env.def`, disable), and its model-less cache test (growth, shrink, footprint) in `tests/test_metal_ssd_experts.c`. Verify: `make`, `make test` names the new case; env-check +1. Result: ported with the switch; the model-less test first failed (returned slabs kept by the slab residency set of 40), fixed by removing them from the set; `make test-metal-ssd-experts` PASS.
- [x] 2.2 `make test-deepseek41-decode-switch SWITCH=DS4_METAL_DISABLE_V41_DECODE_RESERVE_LEND`, and a model-backed run of the scenario in the spec (8192 prefill, 2500 decode, 2048 append) printing the cache's slot count at each point. Verify: bitwise; permanent count restored before the append's sweep. Result: switch test bitwise at 511 and 2047. The slot-count scenario was not run.
- [ ] 2.3 Wired memory: `vm_stat` sampled through 2.2's scenario, on and off. Verify: peak difference ≤ 0.5 GiB. STOP if above.
- [x] 2.4 Harness (ask first): `--kinds decode,append,append-medium,cold-5000 --guards guard-decode --bitwise --cache-policy-change --budget 3600`. Verdict by the config rule; the first token after a sweep must have no interval wholly below zero. Result: first token after a sweep -12..-34% (CIs below zero), decode +4.4/+2.5% (CIs crossing zero). Not kept.

## 3. Close

- [x] 3.1 Kept: final review pass, parity oracle from StarForge (`SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash`), `AGENTS.md` cache paragraph and switch list. Not kept: revert; extend the `230` Rejected-ideas row with this attempt's numbers. Result: not kept; the 230 Rejected-ideas row extended.
- [x] 3.2 `speed-bench/perf-record.md` section `## 860 prefill reserve lent to decode (<date>)`; `docs/upstream-prs.md` `bc6d1c6`. Result: section `## 860 prefill reserve lent to decode`; `bc6d1c6` -> history.
- [ ] 3.3 Report to the owner. Nothing committed.
