# Proposal

Gated on `800-v41-upstream-1214-triage`: it starts from that change's 1214
start row and its verdict for this group.

## Why

Upstream `23d2654` ("Keep frequently reused V4.1 Metal experts across longer
decode gaps") makes two changes to the streaming expert cache, for V4.1 only:
- route counts are halved every 96 decode tokens instead of every 16;
- a prefill seed ranks its experts at 1-8 instead of 1-32, so a few real
  decode hits outweigh the prompt's ranking.

Its message reports fewer logical misses on replayed 512-token traces.

This child measured the first half itself in `230`. In the replay, 64 and 128
were the best intervals. The harness at 128 against 16 gave:
- decode 2048: +0.6%;
- decode 8192: -0.5%, with a CI touching zero;
- first token after an 8192 prefill: 1175 -> 378 ms.

The default stayed 16 because that run judged decode alone (perf-record,
Expert cache growth after 225). The seed's weight is the part `230` never
tried, and it is the part aimed at the decode 8192 loss: a seed ranked at 32
keeps a prompt's experts ahead of decode's real routes for many decays.

The change is small: an interval constant, one line in the seed, no new
kernel. The cache policy changes, the arithmetic does not.

## What Changes

- Step S1 (no code): the harness runs `DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=96`
  on B against 16, to see the interval alone on 1214.
- Step S2: the seed's priority becomes `1 + 7 * (target - n) / target`, as
  upstream, on top of the interval. A/B against S1's interval alone.
- If a step is kept, the default interval becomes the kept value (this child
  serves only V4.1, so the constant changes rather than a per-model setter),
  and the env variable stays as the override.
- If neither step is kept: no code change, a Rejected-ideas row, and
  `23d2654` recorded as `history` with the numbers.

## Capabilities

### New Capabilities
- `expert-cache-policy`: how the streaming expert cache ranks and ages
  experts in decode and after a prefill seed.

### Modified Capabilities
None.

## Impact

- Code: `ds4_metal.m` (`DS4_METAL_STREAM_EXPERT_HOTNESS_DECAY_TOKENS`),
  `ds4.c` (`ds41_prefill_seed`, one line), `ds4_env.def` (the description of
  the decay variable names the new default). Under 10 runtime lines.
- Output: bitwise. The cache decides where an expert's bytes come from, not
  what they are.
- Speed: decode 2048 and 8192, the first token after a sweep, and the guard
  decode of 2500 tokens. The harness needs `--cache-policy-change`.
- Docs: `AGENTS.md` (the `230` paragraph on the decay interval),
  `speed-bench/perf-record.md`, `docs/upstream-prs.md` (`23d2654`).
