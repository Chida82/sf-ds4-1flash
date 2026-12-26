# Design

## Context

`ds41_selective_deliver` (`840` S3) builds a `wanted[]` mask of the
experts the sweep's rows select in layer `il` and reads them into one of
the two explicit layer buffers; the other buffer holds the layer being
computed. The selection is known only after layer `il`'s router has run
and the CPU has read the ids, so each layer's reads start late by one
router plus one CPU readback.

Upstream `f45833a` on `86800a7`'s stream layers:
`ds41_prefill_forecast` normalises the current FFN input with the next
layer's `ffn_norm`, runs its `ffn_gate_inp` and the batch router select
into the HC `mix` scratch (room for six ids per row), and
`ds4_gpu_stream_layers_select` receives the true selection of `il` and the
forecast for `il+1` in one call.

## Decisions

**D1. Port the forecast, not the stream layers.** The forecast kernels are
the ones the sweep already uses. The guesses join this child's own
delivery: the next layer's `wanted[]` is seeded with the forecast and the
read starts at once; when the true selection of `il+1` arrives, only the
experts the forecast missed are read before compute. `86800a7` stays out
(`900` decides on it).

**D2. Same cap as upstream.** `64 + rows/8`, at most 256 guesses per layer,
ranked by forecast weight across rows. A different cap is a measured
variant, not the default.

**D3. Scratch.** The forecast writes into a scratch the HC block no longer
needs at that point, as upstream's `mix`; check in this tree which buffer
is free between the router and the routed computation before reusing it
(the fusions of `70` share buffers upstream does not).

**D4. Gate.** Harness A/B against `main`, bitwise. Kept if ttft 512 or
the short-N prompts gain at least 3% with no scenario losing more than 1%
(appends included); otherwise recorded as a rejected idea with the figures.

## Risks / Trade-offs

- Extra reads on one drive -> the cap and the gate; a measured lower cap
  as a variant if the default loses on appends.
- A forecast buffer shared with a fused kernel -> D3, and the
  selective-sweep test compares states bitwise at every frontier.
