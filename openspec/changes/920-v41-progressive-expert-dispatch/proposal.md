# Proposal

## Why

Upstream's last three V4.1 Metal commits (`a804790`, `a6de644`, `f231d4e`,
2026-12-17) make a decode layer with SSD misses start work earlier: the
missing expert's gate/up runs as soon as those two matrices are read, while
down is still on its way, and down itself starts on the resident experts in
router order before the first missing slot. Upstream measured decode +2.5%
and a further 0.39 ms per token on its tree. The sync to `3ac9b79` records
them as candidates; they are not in this child.

This child already has part of it. Since `145` a layer with even one miss runs
the resident experts' gate/up in their own stage while the miss loads
(`use_stream_expert_split_deferred`, +0.5% decode), which is upstream's "first
submission". What it still serialises after the read:
- the CPU waits for the resident command buffer before encoding the missing
  stage (`ds4_gpu_wait_pending_command_buffers`, "streaming expert split
  resident"), because the two stages share the gate/up/mid scratch;
- the missing expert's gate/up starts only after its whole expert, down
  included, has arrived;
- down runs once for all six slots at the end.

The ceiling from `145`'s figures (about 4 miss layers per token, 1.09 missing
experts each, 18 us gate/up and 11 us down per expert, a 32 ms token) is about
73 us per miss layer, roughly 0.3 ms or 0.9% of a token, plus whatever the
removed CPU wait costs. That is near the harness's resolution, so the change
is gated on a measured ceiling first and on an A/B after.

## What Changes

- S0, a gate with no runtime change: the current miss profile on 1214 at the
  `82GB` cache (miss layers per token, missing experts per layer, the time of
  the resident wait, gate/up and down GPU time) from the probes the tree
  already has. The port starts only if the ceiling is at least 0.5% of decode.
- Progressive dispatch for the split-deferred decode path (`a804790`): the
  pread pool publishes a slot once its gate and up reads have both finished;
  the encoder submits every ready slot with the child's masked pair kernel,
  in router slots, without a CPU wait between submissions; the cache entry is
  installed only after down arrives. Switch `DS4_METAL_DISABLE_V41_STREAM_PAIRS`
  (upstream's name).
- Early down on the resident router prefix (`a6de644`): down runs for the
  slots before the first missing one and saves each lane's running sum, then
  resumes at that slot once the rest is ready, so the final sum is the same
  arithmetic in the same order. Under the same switch, or a second one if S2
  measures it separately.
- The regression test and profiler counters (`f231d4e`): groups submitted and
  early-down slots per layer under `DS4_METAL_STREAMING_EXPERT_SPLIT_PROFILE`;
  a model-backed target that compares every logit with the switch on and off
  and requires the new path to have run.
- Output unchanged, bit for bit. Decode only: prefill sweeps do not take this
  path; the token-major tails do.

## Capabilities

### New Capabilities
- `decode-miss-overlap`: how a decode layer with SSD misses overlaps the
  reads with GPU work, and the invariant that the output does not depend on
  read completion order.

### Modified Capabilities
None.

## Impact

- Code: `ds4_metal.m` (pread pool completion bookkeeping, the split-deferred
  branch of `ds4_gpu_routed_moe_one_tensor`), `metal/moe.metal` (the masked
  down kernel's resume point), `ds4_env.def` (the new switch), `Makefile`
  (the model-backed target), `tests/test_metal_ssd_experts.c`. A rewrite on
  this child's addr-table masked kernels, not a cherry-pick: upstream's code
  sits on the `slots6` pipelines this child's decode does not use.
- Docs: `AGENTS.md` decode switch list, `docs/upstream-prs.md` verdicts,
  `speed-bench/perf-record.md` (S0, the A/B, or a rejected-ideas row).
- Machine: S0 about 30 minutes, the A/B about 3 hours; both are timing runs
  and wait for the owner's go.
