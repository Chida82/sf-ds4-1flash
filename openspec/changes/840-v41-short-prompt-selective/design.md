# Design

## Context

This child's schedule (`ds41_prefill_count`, AGENTS.md "SSD streaming is not
optional"):
- 2048-row tiles;
- the medium sweep for 2049-8191-row remainders whose last tile has 256 rows
  or more;
- the short sweep of `60`;
- `770`'s 256-row warm minimum.

A remainder under 256 rows runs token by token. Explicit layer buffers
(`100`) receive all 384 experts per layer, blitted from the decode cache or
read with the pread pool, through `ds41_prefill_expert_read_start` and
`ds4_gpu_stream_prefill_copy_cached`. `790`'s design.md holds the analysis
of the third shape (kernel addressing, seed, the poison test), and it stays
valid. Upstream `2c2efba` builds the same three shapes on its own
`ds4_gpu_stream_layers` (`86800a7`), which this child does not have. The port
targets this child's buffers, not upstream's API.

## Goals / Non-Goals

Goals: the three shapes, one step each, bitwise, each with its switch.

Non-goals: upstream's `ds4_gpu_stream_layers` API (that is `850`'s question).
Changes to 2048-row-tile arithmetic. MXFP4 limits.

## Decisions

**D1. Steps in order of certainty.**
- S1, tails: the code is local to the schedule and the sweep loop.
- S2, short grouping: a new path for prompts that today never sweep.
- S3, selective delivery: it touches the buffers and the seed.

Each step is measured against the previous one, as the config requires.

**D2. Bitwise by construction, checked by test.** S1 and S2 dispatch the
single-token kernels (`ds41_graph_layer` per row, as `977ed6d` keeps them).
What changes is when each layer's experts are present. A new mode of
`tests/test_deepseek41_graph.c`, modelled on `check_decoder_suffix`, compares
each step's switch on and off over these comparison points:
- a cold 2300-token prompt;
- 5000 tokens, then appends of 150, 300, 512 and 1000;
- 64 decode steps;
- a cold 200-token prompt.

S3 adds `790`'s poison pass (undelivered experts overwritten).

**D3. Where S2 reads.** `977ed6d` routes every row of a layer, then reads the
union of selections once. Here, the union goes through the same masked read
as S3, so S2 and S3 share the mask plumbing. S2's first task builds it and
S3 reuses it. Warm appends under 192 rows that the decode cache serves stay
token by token (`95dcfa3`'s exception). The exact cut is measured, starting
at upstream's.

**D4. Guesses last.** `f45833a`'s next-layer guesses add reads that may lose
on one drive. They are an S3b step, kept only if they beat S3 alone on
`append +300` and `short`.

**D5. Kinds.** `tail` (frontier 2300) and `append-small` (5000, 5150) are
added to `ab_bench.py` as S0's tool step. That step claims no speed, and its
check is an A/A run on the start tree.

## Risks / Trade-offs

- [Row-by-row kernels in a layer-major loop need per-row state carried across
  layers (carry buffer)] → `5cbfdf9` bounds this by `carry_cap`. The S1 read
  task checks this child's carry capacity and refuses the tail path when it
  does not fit.
- [Seeding changes when the tail joins the pass] → the cache state differs,
  not the bits. Use `--cache-policy-change` only if the harness drops pairs
  for it, and say so.
- [`790`'s risks] → they stand: seed with frequency 0, kernels walking
  unselected experts. They are checked again in S3's read tasks.
