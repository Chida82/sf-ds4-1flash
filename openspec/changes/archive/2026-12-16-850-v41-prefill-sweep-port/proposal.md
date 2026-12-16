# Proposal

Gated on `840-v41-short-prompt-selective` (order of `800`).

## Why

Four upstream commits rework long prefill under SSD streaming.

**`4dd489e`** ("Keep the last V4.1 Metal prefill batch in the same SSD pass")
targets a cost this child still pays. A prompt above 8192 rows runs as a
wide sweep of whole 2048-row tiles, then a second sweep for the partial tile.
`ttft 10000` is 8192 + 1808, so it traverses the model twice: two times
about 6 s of expert delivery for 40 layers. Upstream carries the partial tile
through each layer after the full prefix, while the layer's experts are
still mapped. It bounds decoder pruning and the matrix partitions at the old
sweep boundary, so the arithmetic is that of two passes. It reports Q2
10,000 code tokens at 308 -> 486 t/s, with identical frontier logits and 16
forced continuations. The same holds for every prompt above 8192 whose tail
is not a whole tile: the `guard-16896` kind, and appends that cross 8192.

**`86800a7`** (two reusable layer buffers read through the uncached
descriptor) and **`008c516`** (reuse cached experts during prefill: skip
the GGUF ranges the cache holds, copy them in parallel with the remaining
reads) are upstream's version of what this child built in `100` and `268`:
- two explicit layer buffers inside the 7.12 GiB reserve;
- next-layer reads overlapping the current layer;
- `F_NOCACHE` reads aligned to 16 KiB;
- about 44% of a layer blitted from the decode cache.

The question there is which is faster, not whether to have it.

**`2c2efba`** is mostly MXFP4. Its Q2 part (a 1024-row selective limit) is
`840`'s.

## What Changes

- S1: `4dd489e` on this child's sweep. Prompts and appends above 8192 rows
  whose remainder has at least 256 rows keep the partial tile in the same
  pass, with the prefix's partitions, and for the medium-sweep cases with
  this child's warm minimum. Switch `DS4_METAL_DISABLE_V41_LAST_TILE_PASS`.
  Bitwise against the two-pass schedule.
- S2: a gate for the delivery question. Compare per-layer delivery time
  (seconds a layer waits for its experts) between upstream `2c2efba` and this
  child on the same 5000- and 10000-token cold prompts, from each build's
  prefill profile. Port `86800a7`/`008c516`'s delivery only if upstream's
  median per-layer wait is lower by more than 10%. Otherwise record both as
  `history` with the numbers.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `prefill-schedule`: adds the requirement that a partial tile after full
  tiles shares the sweep's SSD pass.

## Impact

- Code (S1): `ds4.c` (`ds41_prefill_count`, `ds41_graph_prefill_sweep`: the
  prefix bound for decoder pruning and partitions), `ds4_env.def`,
  `tests/test_deepseek41_graph.c` (a comparison mode). Upstream's version is
  about 50 lines.
- Code (S2): none unless the gate opens, and then a separate design pass
  before any edit.
- Output: bitwise (S1 by construction, checked by test).
- Speed: `cold-10000`, `guard-16896`, `append-medium`; `cold-2500`/`5000`
  and decode must not move.
- Docs: `AGENTS.md` prefill bullets, `speed-bench/perf-record.md`,
  `docs/upstream-prs.md` (four lines).
