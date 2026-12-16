# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never edit a tree while `ab_bench.py` is running on it: it rebuilds.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. S0: ceiling (timing: ask first)

- [x] 1.1 Gate: `820` is archived or closed. Upstream `2c2efba` worktree built (`800`'s, or `git worktree add --detach .claude/worktrees/up-2c2efba 2c2efbae` and `make`). Result: `820` not closed yet (order changed tonight); `up-2c2efba` built.
- [x] 1.2 Upstream forced on/off (design D1): `ds4-bench` decode sweep (`--ctx-start 2048 --ctx-max 8192 --step-incr 6144 --gen-tokens 256`, harness flags), `DS4_METAL_V41_SSD_LOOKAHEAD=1` vs `=0`, order A B B A twice, cool-down between runs. Verify: 8 CSVs, a table of decode t/s per run and the median ratio here. Result: 8 CSVs; median on/off 0.980 at 2048, 0.976 at 8192 (perf-record, 830).
- [ ] 1.3 This child's physical reads per decode token at 2048 and 8192 (scratch print of `ri_diskio_bytesread` per token in a throwaway worktree, never landed). Verify: mean and p90 MiB per token here, against upstream's 64/128 band.
- [x] 1.4 Gate decision (design D2): ratio of 1.2 below 1.02 → go to 4.1 (close). Otherwise group 2. Write the decision here. Result: below 1.02: close (4.1).

## 2. S1: port

- [ ] 2.1 Worktrees `.claude/worktrees/830` (branch `830-v41-decode-readahead` from `main`) and `.claude/worktrees/830-base` (detached `main`). `make`, `make test`: baseline counts.
- [ ] 2.2 Read before writing: `ds41_moe_partial`, the `210` mailbox publish and readback, `145`'s split-deferred miss path; upstream's `ds41_forecast_router`, `ds41_should_forecast`, `ds4_gpu_stream_expert_readahead_range`, `ds4_gpu_stream_expert_pending_load_matches` at `2c2efba`. Result: where the guess's ids are published and read (design D3), with `file:line`. STOP if they need a second readback.
- [ ] 2.3 Port: forecast fields on `ds41_gpu_graph`, the gate, the forecast router after the FFN input, ids through the mailbox, `F_RDADVISE` for up to four uncached guesses after the required reads start; `cabeccf`'s widening to token-major steps; switches in `ds4_env.def` (`DS4_METAL_V41_SSD_LOOKAHEAD` tuning, `DS4_METAL_DISABLE_STREAMING_EXPERT_READAHEAD` disable). Verify: `make`, `make test` (env-check +2), `make cpu` builds.
- [ ] 2.4 Bitwise: `make test-deepseek41-decode-switch SWITCH=DS4_METAL_DISABLE_STREAMING_EXPERT_READAHEAD`, and a run with `DS4_METAL_V41_SSD_LOOKAHEAD=1` set on both sides of the same test (forced on vs forced off). Verify: pass lines. STOP if not bitwise.
- [ ] 2.5 Short review against `AGENT.md`.
- [ ] 2.6 Harness (timing: ask first): `--a .claude/worktrees/830-base --b .claude/worktrees/830 --kinds decode,append --guards guard-decode --bitwise --budget 3600`; if 1.3 showed the gate would not fire, also a run with `--b-env DS4_METAL_V41_SSD_LOOKAHEAD=1`. Verdict by the config rule.

## 3. S2: thresholds (only if the default gate never fires and the forced run gains)

- [ ] 3.1 Thresholds from 1.3's rates (design D4), one constant pair. Harness against S1. Verdict.

## 4. Close or land

- [x] 4.1 Closed at the gate or not kept: revert, Rejected-ideas row ("GPU route forecast with read-ahead hints", the numbers of 1.2 and 2.6). Result: closed at the gate; Rejected-ideas row "GPU route forecast with read-ahead hints in decode". Nothing to revert.
- [ ] 4.2 Kept: final review pass over the touched region, parity oracle (`SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash` from StarForge), `AGENTS.md` decode paragraph and switch list.
- [x] 4.3 `speed-bench/perf-record.md` section `## 830 decode read-ahead (<date>)`; `docs/upstream-prs.md` lines for `a646358`, `da02932`, `cabeccf`. Result: section `## 830 decode read-ahead`; `a646358`, `da02932`, `cabeccf` -> history.
- [ ] 4.4 Report to the owner. Nothing committed.
