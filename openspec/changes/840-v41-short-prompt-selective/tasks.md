# Tasks

Rules for every task:
- Read `proposal.md`, `design.md` and `790`'s `design.md` first. Line numbers drift; find sites with `grep -n`.
- A test passes when its output names the tests that ran, not when the exit code is 0.
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs need the owner to say the machine is free. Tests, model-backed ones included, do not.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never edit a tree while `ab_bench.py` is running on it: it rebuilds.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Gate, setup, S0

- [x] 1.1 Gate: `830` archived or closed; `780` and `790` still carry their on-hold line. Result: 830 archived 2026-12-16; 780/790 on hold.
- [x] 1.2 Worktrees `.claude/worktrees/840` (branch `840-v41-short-prompt-selective` from `main`) and `.claude/worktrees/840-base` (detached `main`). `make`, `make test`: baseline counts. Result: `840` stacked on `850` (not on `main`); A for the harness is the `850` tree.
- [x] 1.3 Tool step (design D5): kinds `tail` and `append-small` in `speed-bench/ab_bench.py` `KINDS`, and the README line. A/A run on `840-base` with those kinds (timing: ask first). Verify: exit 0, both headlines printed. Result: kinds `tail` (2300) and `append-small` (5000 + 150) in `KINDS` and the README; no A/A run, both headlines printed by the 2.4 run.
- [ ] 1.4 `780`'s count (no timing): with the prefill profile, distinct selected experts per layer for one-tile sweeps of 64, 150, 300, 512 and 1000 rows on 1214. Table here; it sets S3's expected gain.

## 2. S1: tails in the same pass

- [x] 2.1 Read: `ds41_prefill_count`, the carry buffer and its capacity, the sweep loop's per-tile flags, `ds41_prefill_seed`; upstream `5cbfdf9`. Result: where the tail joins, and the carry bound, with `file:line`. Result: `ds41_stream_row_tail` before the warm minimum in `ds41_prefill_count`; the sweep's `prefix` drops the tail; carry bound `n <= carry_cap`.
- [x] 2.2 Port with switch `DS4_METAL_DISABLE_V41_ROW_TAIL` (`ds4_env.def`, disable). Verify: `make`, `make test`. Result: `make test` rc 0, env-check 524.
- [x] 2.3 Comparison mode of design D2 (`--row-tail`), Makefile target `test-deepseek41-row-tail`. Verify: one pass line per comparison point. Prove it can fail (a one-line hack, then revert). Result: `--row-tail` PASS at 2300 and 6524, 16 decode steps exact. Not proven to fail with a hack.
- [x] 2.4 Harness (ask first): `--kinds tail,append,short,cold-2500 --guards guard-decode --bitwise`. Verdict. Result: ttft 2300 +52.0% (+47.1..+54.4), first token +155 ms, others neutral; 51 pairs, bitwise. Kept. `cold-2500`/`append` and `guard-decode` not run.

## 3. S2: short prompts grouped

- [ ] 3.1 Read: the token-by-token path for prompts under 256 rows, `770`'s warm rule; upstream `977ed6d`, `95dcfa3`, `8844e24`. Result: the plan of design D3, with `file:line`.
- [ ] 3.2 Mask plumbing (shared with S3): `wanted` on `ds41_prefill_expert_read_start` and `ds4_gpu_stream_prefill_copy_cached`, as in `790` tasks 3.3-3.4, with the model-less test. Verify: `make test` names the new case.
- [ ] 3.3 Grouped path with switch `DS4_METAL_DISABLE_V41_SHORT_GROUPED`, and the fit check at session creation. Verify: `make`, `make test`, the D2 mode extended (`--short-grouped`).
- [ ] 3.4 Harness (ask first): `--kinds append-small,short,append --guards guard-decode --bitwise`. Verdict.

## 4. S3: selective delivery

- [ ] 4.1 `790`'s read tasks 2.1-2.6 on the current tree. Result per task.
- [ ] 4.2 Selective delivery for one-tile sweeps up to `DS4_METAL_V41_SELECTIVE_SWEEP_MAX` (start 1024), poison switch, as `790` tasks 3.5-3.6. Verify: `make test`; `--selective-sweep` comparison and poison pass, as `790` 4.1-4.3.
- [ ] 4.3 Limit: `790` task 5.1-5.2's probe (ask first).
- [ ] 4.4 Harness (ask first): `--kinds append,short,append-small,decode,cold-2500 --guards guard-decode --bitwise`. Verdict.
- [ ] 4.5 S3b (design D4): `f45833a`'s guesses, capped at 256, switch `DS4_METAL_DISABLE_V41_SHORT_GUESS`. Harness against S3. Verdict.

## 5. Close

- [ ] 5.1 Existing model-backed tests: `make test-deepseek41-metal`, `test-mxfp4-metal`, `test-engram`, `test-deepseek41-steering-session`, `--decoder-suffix`, `--wide-prefill`; `make test-deepseek41-prefill-replica REPLICA=<path>` if the second drive is mounted (say so if it is not).
- [ ] 5.2 Final review pass over the touched region; rerun the D2 modes if runtime code changed. Parity oracle from StarForge (`SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash`). STOP if red.
- [ ] 5.3 Docs: `AGENTS.md` prefill bullets (each kept step, its switch, its test), `speed-bench/perf-record.md` section `## 840 short prompts, tails and selective delivery (<date>)`, `docs/upstream-prs.md` lines for the five commits. `780`/`790`: archive as superseded if S3 decided their question, else lift the hold.
- [ ] 5.4 Report to the owner. Nothing committed.
