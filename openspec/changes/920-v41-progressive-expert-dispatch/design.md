# Design

## Context

See proposal.md for why. The facts the design rests on, read in this tree:

- Decode routes IQ2 experts through the addr-table masked kernels
  (`kernel_mul_mv_addr_iq2_xxs_pair_swiglu_masked_f32`,
  `kernel_mul_mv_addr_q2_K_sum6_masked_f32`) with a
  `ds4_gpu_stream_expert_split_args { active_mask, accumulate }`. Upstream's
  `a804790` sits on the `slots6` pipelines instead, which this child's decode
  does not use, so its encoder code does not apply as written.
- The masked pair kernel writes gate, up and mid at the slot's own row
  (`idx * ne0`), so stages over disjoint masks write disjoint rows.
- The masked down kernel keeps a per-lane `sumf` over the active slots, then
  one `simd_sum` and an optional `accumulate` add. Two passes with
  `accumulate` would round differently from one pass, so a partial down needs
  the lane sums saved and resumed, as `a6de644` does.
- The pending load (`ds4_gpu_stream_expert_pending_load`) issues each missing
  expert as a gate/up/down triple of pread tasks (`tasks[3 * n]`, `260`), on
  the same pool and condition variable upstream hooks.
- The split-deferred branch submits the resident pair stage, loads the
  misses synchronously (`ds4_gpu_stream_expert_cache_load_selected_missing`),
  waits on the CPU for the resident command buffer
  (`ds4_gpu_wait_pending_command_buffers`), then encodes the missing pair and
  one down pass over all six slots.

## Goals / Non-Goals

**Goals:**
- Start each missing expert's gate/up when its two input reads are done,
  with no CPU wait for the GPU between stages.
- Start down on the resident slots before the first missing one, with the
  same final arithmetic.
- Keep logits bitwise identical, and keep a switch back to today's path.

**Non-Goals:**
- Prefill sweeps, the TP path, MXFP4 or Q4 expert tables: this child decodes
  the Q2 IQ2 release single-box; other gates stay as they are.
- Changing how misses are read (sizes, pieces, the second drive): `145`,
  `260` and `270` settled those.
- Prefetching or predicting misses (`170` was rejected).

## Decisions

**D1. Gate first, port second.** S0 measures the miss profile on 1214 at
`82GB` with `DS4_METAL_STREAMING_EXPERT_TIMING_SUMMARY` and
`DS4_METAL_STREAMING_EXPERT_SPLIT_PROFILE` (miss layers per token, missing
experts per layer, the resident wait, the missing wait) and the encoder
timeline for gate/up and down GPU time. The ceiling is the GPU time that can
move under the read plus the resident wait, per token. Below 0.5% of a decode
token the change stops with a rejected-ideas row. Reason: `145` measured its
own split at +0.5%, and the harness's pooled intervals are 0.5-1% wide.

**D2. Pair readiness in the pread pool, as upstream.** Add `pair_started` and
`pair_ready` masks to the pending load; a worker that finishes a gate or up
task of a selected triple sets the slot's bit once both are done and signals
the pool condition. Only the encoding thread touches cache entries. This is
upstream's mechanism and it maps onto this child's identical task layout.

**D3. Progressive stages on upstream's `slots6` kernels, no CPU wait.** When
a decode layer misses, the encoder binds the resident slots' cache buffers and
the missing slots' pending-load buffers directly (no addr table, which holds
only installed entries), then, while reads remain, waits on the pool condition
for newly ready pairs and encodes `kernel_mul_mv_slots6_iq2_xxs_pair_swiglu_f32`
over the ready slots (`slots` list at index 19), committing each group without
waiting for the GPU. The stages write disjoint rows and one queue orders them.
Cache entries are installed after all reads, as before. This is `a804790`
cherry-picked: the child already builds and dispatches the `slots6` pipelines,
so the port carries upstream's code as written instead of a masked-kernel
rewrite (decided at apply; the S0 plan named the masked kernel). The only
conflict was the `"prefetched"` ids branch, already cut here (`sf-ablate(glm)`),
whose flush tweak has nothing to attach to.

**D4. Early down with saved lane sums.** `a6de644` cherry-picked: when slot 0
is resident and reads remain, a `kernel_mul_mv_slots6_q2_K_sum6_f32` pass over
the resident prefix (slots before the first missing one, in router order)
writes each lane's running sums to the MoE down scratch (640 KiB) instead of
reducing; the final pass starts from them at the first missing slot and
reduces once. The prefix is empty when slot 0 misses; then the ordinary
addr-table down runs. Rejected: running down per expert with `accumulate`,
because it changes the rounding.

**D5. One switch, upstream's name.** `DS4_METAL_DISABLE_V41_STREAM_PAIRS`
turns off D3 and D4 together, as upstream's does. If S2 shows D4 alone below
resolution, D4 is dropped rather than given its own switch.

**D6. Tests.** `f231d4e`'s counters go under the existing split profiler; a
model-backed target (`make test-v41-ssd-pairs`, upstream's name) decodes with
a small cache so layers miss, compares every logit with the switch on and
off, and fails if no layer used the progressive path.
`make test-deepseek41-decode-switch SWITCH=DS4_METAL_DISABLE_V41_STREAM_PAIRS`
adds the KV and Engram state comparison.

## Risks / Trade-offs

- Gain at the edge of resolution. Mitigation: D1's gate, and the intake rule
  (small change, measurable end to end) decides after the A/B.
- Extra command buffer commits per miss layer. Each was about 100 us of
  restart in `132` when the GPU waited on it; here they land while the GPU
  would otherwise idle on the read. The A/B is the judge.
- A race between pool workers and the encoder on the pending load. Mitigation:
  the masks are read and written under the pool mutex only, and the cache
  entry install stays on the encoder after all reads, as today.
- Scratch reuse for lane sums. 640 KiB in upstream; it must not alias a
  buffer the resident stage still reads. Checked by the bitwise test with a
  poisoned scratch, as `840` did for undelivered experts.

## Open Questions

None that change what gets built: S0 decides whether it is built at all.
