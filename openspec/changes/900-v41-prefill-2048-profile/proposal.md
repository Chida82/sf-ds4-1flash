# Proposal

## Why

`870` measured this child behind upstream on one scenario of the README
sweep: a 2048-token prompt, 181.4 t/s against 192.6 (-5.8%). `800` had the
same gap (-5.4% against `2c2efba`), and no upstream commit in either range
reaches the path, so it predates both and nobody has looked at where it
comes from. From 4096 tokens this child leads by 21-47%: whatever upstream
does better at 2048 is either hidden by the larger sweeps or specific to one
tile.

At 2048 rows both builds read every expert of every layer (upstream reads
sequentially above 1024 rows for Q2, `2c2efba`'s commit message; this child
since `840` too). The difference is how the layers arrive and what is
skipped. Two upstream commits that `850` deferred touch exactly that:
`86800a7` (two reusable Metal layers, `ds4_gpu_stream_layers`) and
`008c516` (experts already in the decode cache are not read again during
prefill). This child has its own forms of both (`100`'s two explicit
buffers, `268`'s aligned reads, `100`'s cache blit). Which one costs the
5.8% is unknown.

## What Changes

- A measurement, no runtime change: one 2048-token prompt, both builds,
  same start state, per-layer timing from the probes both trees already
  have (`DS4_METAL_CB_TIMES`, the streamed-expert timing summary) plus the
  bytes each build reads per sweep (`speed-bench/residency/snap.py`,
  no root).
- The same at 4096 as a control, where this child leads.
- A verdict: which part of the sweep (expert reads, wait for the next
  layer, compute, the decoder suffix, the first token) holds the gap, and
  one proposal for a change, or the gap recorded as accepted.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `upstream-comparison`: a scenario where upstream leads is profiled before
  any port is proposed.

## Impact

- Code: none landed. Probes only through existing variables; a temporary
  counter, if one is needed, stays in the scratch tree.
- Machine: timing runs, about one hour; they wait for the owner's go.
- Closes `850`'s deferred S2 (`86800a7`, `008c516`) with a measurement.
