# Proposal

Gated on `830-v41-decode-readahead` (order of `800`). Replaces the plan of
`790-v41-append-route-first-reads` and absorbs `780`'s count. Both are on
hold until this change decides.

## Why

Three prompt shapes pay for an SSD pass they could share:

| Shape | Today | Cost |
|---|---|---|
| Prompts and appends under 256 tokens | token by token at the decode rate | about 31 ms per token plus its misses |
| A tail of 32-255 tokens after the 2048-row sweeps | token by token after the sweep | a 2300-token prompt ends with about 250 decode-rate steps, about 8 s |
| One-tile sweeps of 256 to about 1000 rows | read all 384 experts of each layer | 6.0-6.7 s whatever the length (`770`) |

`780`/`790` planned the third shape only, with this child's buffers.

Upstream covers all three in five commits:

- **`977ed6d`.** For 96-255 rows (64 since `95dcfa3`), it runs attention, the
  router and the experts with the original single-token kernels. It collects
  the real selections before reading, so the SSD fetches each expert at most
  once per layer. Tiny and warm appends stay on the decode path.
- **`5cbfdf9`.** A 32-255-row tail after full 2048-row tiles runs with the
  same single-token kernels while its layer is still loaded, so the model is
  not traversed a second time.
- **`f45833a`.** For short batches, it reads the selected experts while
  ranking the next layer's router predictions. It starts those reads before
  the current routed pass. The real selection is always checked in full.
- **`2c2efba`.** The Q2 limit is 1024 rows. Speculative reads are capped at
  256 experts per layer.
- **`8844e24`.** At session creation, it checks that a layer fits the
  two-buffer budget. Without the direct staging buffers, short prompts keep
  scalar reads.

Upstream checks identical state, snapshot replay and next-token scores on
both 1214 models for the first two. They keep the reduction order of the path
this child already runs (the single-token kernels), so they can be bitwise
against this child's current schedule. The third shape changes only which
bytes are delivered, not which kernels run, and is bitwise by `790`'s
argument.

## What Changes

- S0 (tool): two harness kinds for the shapes no kind measures today:
  - `tail`: a cold 2300-token prompt;
  - `append-small`: 5000 tokens, then an append of 150.

  Plus `780`'s count of distinct selected experts per layer for 64-1024-row
  sweeps on 1214, to set the expected gain.
- S1: tails in the same pass (`5cbfdf9`), on this child's sweep and buffers.
- S2: short prompts and appends of 64-255 rows grouped (`977ed6d`,
  `95dcfa3`), with the `8844e24` fit check.
- S3: selective delivery for one-tile sweeps up to the limit. This is `790`'s
  core with `2c2efba`'s Q2 limit as the starting point. Add `f45833a`'s
  next-layer guesses, capped at 256, only if they win over the plain
  selection as a separate step.
- Each step has a switch that restores today's schedule bitwise. Each is
  judged on its own by the harness.

## Capabilities

### New Capabilities
- `prefill-expert-delivery`: which routed experts a prefill pass delivers and
  when short prompts, tails and appends share one SSD pass. (Shared with
  `780`/`790`; this change's requirements supersede `790`'s if it lands.)

### Modified Capabilities
None.

## Impact

- Code: `ds4.c` (`ds41_prefill_count`, `ds41_graph_prefill_sweep`,
  `ds41_moe_batch`/`ds41_moe_partial`, `ds41_prefill_seed`,
  `ds4_session_create`), `ds4_metal.m` and `ds4_gpu.h` (mask on the explicit
  buffer reads and the cache copy), `ds4_env.def`,
  `tests/test_deepseek41_graph.c`, `speed-bench/ab_bench.py` (two kinds).
  Upstream's five commits are about 340 lines on its own buffers. The port
  should be in that range.
- Output: bitwise against today's schedule, checked per step.
- Speed: `tail`, `append-small`, `append +300`, `short`; `cold-*` and decode
  must not move.
- Docs: `AGENTS.md` prefill paragraph, `speed-bench/perf-record.md`,
  `docs/upstream-prs.md`; `780`/`790` archived as superseded or resumed.
