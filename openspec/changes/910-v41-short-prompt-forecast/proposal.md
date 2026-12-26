# Proposal

## Why

On a cold 512-token prompt upstream `f9d70f7` still answers first: 7.4 s
against 8.1 here with `840` (`870`, README protocol). It is the last
short-prompt scenario where upstream leads.

Since `840`, a sweep of up to 1024 rows reads only the experts its rows
route to (`ds41_selective_deliver`): the router of layer `il` runs, the CPU
reads the selected ids, and only then do the reads for that layer start.
Upstream `f45833a` hides part of that wait: after layer `il`'s FFN input is
ready, it runs layer `il+1`'s router on it as a forecast and starts reading
the predicted experts (up to `64 + rows/8`, capped at 256) before the
current routed computation. The real router still decides; a wrong guess
costs reads, never arithmetic.

`840` left this out as S3b, recording that it "needs `a646358`'s forecast
router". Reading `f45833a` again, the prefill forecast uses only batch
kernels this tree already has (`ds41_norm_batch`, `ds41_matmul_batch`,
`ds4_gpu_router_select_batch_tensor`). `a646358` is the decode read-ahead
that `830` measured at 0.98x on upstream's own build; it is not needed and
stays out.

## What Changes

- In a selective sweep, after layer `il`'s router, run layer `il+1`'s
  forecast router on the current FFN input and add its guesses to the next
  layer's wanted set, read early by the explicit buffers.
- Guesses capped as upstream (`64 + rows/8`, at most 256 per layer);
  switch `DS4_METAL_DISABLE_V41_SHORT_FORECAST`.
- Applies only where `840`'s selective delivery applies (one-tile sweeps up
  to 1024 rows, including `840` S2's short first prompts). Decode, wide
  sweeps and the token-by-token path are untouched.
- Output bitwise identical by construction (the true selection is always
  read and used); checked by the selective-sweep test with the switch on
  and off.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `prefill-expert-delivery`: a selective sweep may start the next layer's
  reads from a forecast.

## Impact

- Code: `ds4.c` (forecast and wanted-set merge, about 60 lines), maybe
  `ds4_metal.m` if the explicit-buffer reader needs a second wanted mask;
  `ds4_env.def` (one switch); the selective-sweep test.
- Measured with the harness: short-96/128/150, ttft 512, append +300 and
  +512, append-tiny; and the README `short` table against `f9d70f7`.
- Risk: on one drive the extra reads may cost more than they hide; the
  gate below decides.
