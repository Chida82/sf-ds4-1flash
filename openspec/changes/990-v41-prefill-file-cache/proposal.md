# Proposal

## Why

`900` found why ds4 is faster on a one-tile prompt (2048 tokens: 197 t/s
against 172): the GPU work is the same, but ds4 finds part of each layer in
the file cache. Its `F_NOCACHE` reads are not page-aligned, and such reads
leave about a quarter of their range behind. `268` ended the same leak here,
because the pages it left pushed the static weights out of memory. Since
`760` the statics are locked, so that reason is gone, and about 15 GiB of
memory that holds nothing useful can hold experts.

A sweep waits for the drive on every layer: 270 ms to read it, 100 to
compute it. Every byte that comes from memory shortens it.

## What Changes

- Prefill sweeps read a fixed share of every layer's experts through the
  file cache and the rest uncached, as now. The share is the same for every
  layer: a layer read faster than it computes gains nothing.
- `DS4_METAL_V41_PREFILL_CACHED_GIB` sets its size; 0 restores today's reads.
- Output bitwise identical: the same bytes reach the same addresses.
- The pages stay reclaimable: nothing is locked, and the system takes them
  back when another program needs memory.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `prefill-expert-delivery`: a share of the experts is read through the file
  cache.

## Impact

- Code: `ds4.c` (the explicit prefill reader, about 25 lines), `ds4_env.def`.
- Not with a second-drive copy: its split between the drives is tuned for
  uncached reads.
- Risk: the pages compete with the decode misses the file cache serves today
  (20-28% of them, `225`). The gate measures decode and appends too.
