# Design

## Context

Child decode loop: `ds41_graph_step` (`ds4.c`) commits every queued layer
(`flush_layers`) and drains at the last layer. Inside a layer, `132`/`210`
commit the router batch (attention, HC mix, router, mailbox publish) on its
own, with the shared expert. The CPU then waits on the mailbox, handles
misses and commits the routed batch. `680`'s S0 probe (perf-record, Expert
pass ahead of the ids after 675) measured each transition. Upstream's
`7ee4189` inserts `ds4_gpu_flush_commands()` between `ds41_attention` and
the HC mix in `ds41_graph_before_moe`, only for single-box streamed IQ2
decode, and drops its own periodic flush there.

## Goals / Non-Goals

Goals: decide with one measurement whether the split can help here.
Non-goals: changing the router/shared/routed split of `132`.

## Decisions

**D1. Gate on the timeline, not on the harness.** `680`'s probe (commit
stamps next to `GPUStartTime`/`GPUEndTime`) is a temporary patch: rebuild it
in a scratch worktree, never landed. Measure 256 decode tokens at 2048 and
8192 on 1214. The ceiling is the idle time between the end of a routed batch
and the GPU start of the next router batch, summed over the span. The
attention split can remove at most that, plus whatever the router batch's
own encoding delays inside it, which is zero when the batch is committed
before the GPU reaches it (p50 208 us early on 1017).

**D2. If past the gate, port as upstream.** The flush goes between attention
and the HC mix in scalar streamed decode, single box, Q2. The end-of-layer
flush stays, since this child's loop needs it for the routed batch. Switch
`DS4_METAL_DISABLE_V41_ATTENTION_SUBMIT`.

## Risks / Trade-offs

- [An extra commit per layer costs CPU time (40 per token)] → the harness
  decides; the switch test checks bits.
- [The 1017 timeline does not hold on 1214] → that is why S0 re-measures
  instead of quoting `680`.
