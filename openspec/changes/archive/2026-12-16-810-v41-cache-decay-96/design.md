# Design

## Context

The child's decay interval is `DS4_METAL_STREAM_EXPERT_HOTNESS_DECAY_TOKENS`
(`ds4_metal.m`, 16), read per call through the env variable of `230`. The
seed after a prefill sweep is `ds41_prefill_seed` (`ds4.c`). It ranks the
sweep's selections by frequency, with the last 32 rows weighted, and gives
each a priority from `metal_graph_streaming_builtin_hotness(target - n,
target)` = 1..32. Upstream's `23d2654` sets 96 through a new setter, only for
V4.1 streaming, and replaces the seed priority with `1 + 7 * (target - n) /
target` = 1..8.

## Goals / Non-Goals

Goals: decide 96 and the 1..8 seed weight on 1214, each on its own.

Non-goals: no new setter API (this child is V4.1-only), no other policy.
Global LRU is a rejected idea (perf-record, Rejected ideas). No change to the
preload hotlist, which still uses the built-in hotness.

## Decisions

**D1. Interval first, with no code.** `--b-env
DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=96` on the same tree measures
the interval exactly as upstream sets it. `230` measured 128 at 16 on 1017,
and 96 sits between the replay's two best values. If S1's decode 8192 is
below zero, S2 is still run: it targets that loss.

**D2. Seed weight on top.** S2 changes one line in `ds41_prefill_seed` and
runs B (S2 tree, env 96) against A (start tree, env 96). The two steps are
then judged separately, as the config requires.

**D3. Default by constant.** A kept S1 changes the enum value. A kept S2 keeps
its line. The env variable's `ds4_env.def` description names the default.

**D4. Metrics.** Kinds `decode,append,short`, guard `guard-decode`, plus
`--cache-policy-change` (hits and misses are expected to differ) and
`--bitwise`. The target metric is decode 8192 for S2, and decode 2048/8192
together for S1. The first token after a sweep is a headline the harness
already prints (`first token`).

## Risks / Trade-offs

- [A replay tuned on 1017 traces may not hold on 1214] → this is why S1 runs
  on the harness and not on the replay.
- [Longer decays help long answers and hurt a topic change] → `guard-decode`
  (2500 tokens) covers the long answer. `append` after decode covers the turn
  change.
