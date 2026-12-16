# Design

## Context

`ds41_prefill_count` (`ds4.c`) returns:
- the remainder itself for a medium sweep (2049-8191 rows, last tile of 256
  rows or more);
- whole tiles for a wide sweep from 4096 rows (`count - count % 2048`).

So a 10000-row prompt sweeps 8192 rows, then 1808. `ds41_graph_prefill_sweep`
runs the decoder suffix (`60`: layers 20-39 compute only the rows the last
token depends on, below 8192 rows) and the explicit buffers of `100`.
Upstream `4dd489e` sets `prefix = total - total % 2048` for streamed sweeps
of 8192 rows or more. It runs the encoder chunking and decoder pruning on
`prefix`, then loops tiles up to `prefix` and the remainder after it, all
inside one layer iteration. Its schedule returns the whole remainder when
`remaining % 2048 >= 256` (and `>= 1024` with a large warm cache). In this
child that rule must keep `770`'s 256 minimum.

## Goals / Non-Goals

Goals: one pass for prompts above 8192 with a partial tile, bitwise. A
measured answer on delivery.

Non-goals: upstream's `ds4_gpu_stream_layers` API in S1. A change to tile
size or to the medium-sweep rule below 8192.

## Decisions

**D1. Port the prefix bound, not the API.** S1 keeps this child's explicit
buffers. The tail tile only needs the layer's experts to stay bound one tile
longer, which they already do for every tile of the layer (AGENTS.md: "a slot
stays bound through every tile of its layer").

**D2. Carry capacity.** The pass holds `total_count` rows of carried state.
`g->carry_cap` bounds it. A prompt above `carry_cap` keeps today's
schedule, and the comparison test covers both sides of the bound.

**D3. Warm appends.** Upstream raises its warm minimum to 1024 for the tail
with a large cache. This child measured 256 (`770`), so the tail joins the
pass from 256 rows, and S1's harness run includes `append-medium` to see
whether that holds.

**D4. S2 is a measurement before any design.** Both builds print per-layer
prefill timing: `DS4_METAL_GRAPH_PREFILL_PROFILE` here, and upstream's
equivalent read in S2's first task. Same GGUF, cold 5000 and 10000, after an
`evict` of the GGUF (`speed-bench/residency/touch.py`) and a statics `warm`,
three runs each.

## Risks / Trade-offs

- [The suffix pruning boundary is subtle] → `401` found a row copy of the
  graph that re-aimed only some fields (AGENTS.md). The comparison mode
  checks logits and state after 10000 and after an append crossing the next
  tile, and S1's first task lists every field the tail tile's row view needs.
- [The decode cache seed changes when the tail joins] → state differs, bits
  do not. `--cache-policy-change` only if the harness drops pairs for it.
