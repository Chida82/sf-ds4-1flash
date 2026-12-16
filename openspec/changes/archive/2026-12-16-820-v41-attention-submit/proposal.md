# Proposal

Gated on `810-v41-cache-decay-96` (order of `800`). The S0 of this change can
close it without any code.

## Why

Upstream `7ee4189` ("Submit Q2 attention while encoding the V4.1 Metal
router") commits a streamed Q2 decode layer's attention as soon as it is
encoded, before the CPU encodes the HC mix and the router. This replaces
upstream's periodic end-of-layer flush. The GPU then starts attention while
the CPU is still encoding, instead of after the router batch is committed.

This child already schedules decode differently:
- `30` queues each layer;
- `132` commits the router batch on its own;
- `210` has the CPU poll a mailbox for the ids;
- the decode loop commits every layer as soon as it is encoded
  (`DS4_METAL_DISABLE_V41_DECODE_FLUSH`).

The `680` probe on 1017 timed every commit. The next router batch is committed
208 us (p50) before the routed batch ahead of it finishes, and the GPU starts
it 0.5 us after. In this child the GPU does not wait for the router batch's
encoding, which is the wait `7ee4189` removes. The gaps that remain, over
400 us and 9.4% of the decode span, are expert-miss waits.

So the expected gain is near zero. The change records why, and runs the A/B
only if `800` shows upstream ahead of this child on decode, or if `680`'s
transition table no longer holds on 1214.

## What Changes

- S0: from `680`'s probe method, re-measure on 1214 the gap at the "routed
  batch -> next router batch" transition and how early the router batch is
  committed. Gate: the gap's share of the decode span must exceed 1% for S1 to
  run.
- S1 (only past the gate): commit attention on its own in scalar streamed
  decode, before the HC mix and the router, with
  `DS4_METAL_DISABLE_V41_ATTENTION_SUBMIT=1` to restore today's batches.
  Harness A/B on decode, bitwise.
- Closed at the gate: `docs/upstream-prs.md` `7ee4189` -> `history`, with
  the measured share.

## Capabilities

### New Capabilities
- `decode-submission`: how a streamed decode layer's GPU work is split into
  committed command buffers.

### Modified Capabilities
None.

## Impact

- Code: none at the gate. Past it, `ds4.c` (`ds41_graph_before_moe`,
  `ds41_graph_step`), `ds4_env.def`. About 15 runtime lines.
- Output: bitwise (scheduling only).
- Speed: decode 2048/8192, guard decode.
- Docs: `speed-bench/perf-record.md`, `docs/upstream-prs.md`; `AGENTS.md`'s
  switch list if S1 lands.
