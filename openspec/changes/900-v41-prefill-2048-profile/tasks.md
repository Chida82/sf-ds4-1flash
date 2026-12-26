# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- Timing runs need the owner to say the machine is free.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never edit or build a tree while a run uses it.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Setup

- [x] 1.1 Trees: this worktree at `main`, `up-f9d70f7` built (`ds4-bench`). Verify: both bench binaries; the commits written here. Result: `900` at `efc64178`, upstream at `dd23541` (newer than `f9d70f7`).
- [x] 1.2 Probe check: one 2048 run per build with `DS4_METAL_CB_TIMES=1`; list the lines that carry a layer index and the read counters each build prints. Verify: the line formats written here. STOP if either build prints no per-layer timing: report which probe would be needed. Result: `DS4_METAL_GRAPH_PREFILL_PROFILE` prints map/engram/encode/drain/seed per layer in both; `DS4_METAL_STREAMING_PREFILL_LAYER_PREAD_PROFILE` the read time per layer in ds4.

## 2. Runs (timing: ask first)

- [x] 2.1 Unprobed pair: both builds, `ds4-bench`/`sf-ds4-1flash-bench` at 2048 and 4096, three runs each from D1's start state. Verify: the 2048 gap reproduces (expected -5..-6%); STOP if it is under 2%. Result: -12.6% at 2048, +8.7% at 4096 (four runs each).
- [x] 2.2 Probed runs: the same with `DS4_METAL_CB_TIMES=1` and `snap.py` around the measured prompt. Result: two probed runs per build; resident GiB of the GGUF taken before every run instead of `snap.py` around the prompt.
- [x] 2.3 Table: per layer and in total, expert delivery wait, GPU compute, decoder suffix, bytes read, for both builds at 2048 and 4096. Result: perf-record "900".

## 3. Verdict

- [x] 3.1 D4: the step that holds the gap, or "accepted". Result: the expert reads: 248 ms a layer against 270, from the file cache.
- [x] 3.2 `speed-bench/perf-record.md` section `## 900 one-tile prefill against upstream (<date>)`; `docs/upstream-prs.md`: `86800a7` and `008c516` from "candidate, 850 S2 deferred" to their verdict. Result: done.
- [x] 3.3 If a step holds the gap: a one-paragraph proposal for its change (the commit to port or the mechanism to change), here. No code in this change. Result: `990-v41-prefill-file-cache`.
- [x] 3.4 Report to the owner. Result: done.
