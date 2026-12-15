# Proposal

Gated on `850-v41-prefill-sweep-port` (order of `800`). Last in the order
because it touches the wired-memory budget (`270`, `760`).

## Why

At `82GB` the expert cache gets 74.40 GiB, and 7.12 GiB are kept as the
prefill reserve. That reserve is the explicit layer buffers of `100`. It is
idle during decode, which is most of a typical turn's time (answers of
200-2000 tokens).

Upstream `bc6d1c6` ("Lend the idle V4.1 Metal prefill reserve to the decode
cache") lends it out during scalar decode:
- extra cache slabs are allocated lazily, in separate Metal buffers from the
  permanent slots;
- before the next sweep their entries are dropped and their pages unlocked;
- prefill policy and seeding still see the original limit;
- the permanent cache survives even a one-token follow-up.

This child tried the idea in `230` S1 and rejected it (perf-record, Rejected
ideas). That version allocated one 767-slot slab at the end of each sweep and
released it before the next. Decode gained +0.6%/+2.3%, with CIs touching
zero. But the first token after an 8192 prefill went from 753 to 1208 ms: the
200 ms allocation sat at the end of the sweep, and the shrink dropped 767
entries per sweep. The rejection row says a retry needs the allocation off
the critical path and a slab that survives sweeps.

Upstream's version meets the first condition (lazy slabs, allocated as decode
fills them) but not the second (it releases on every sweep). So it is worth
measuring, against the rejected row's numbers.

## What Changes

- S0 (reading): the life of this child's explicit buffers and of the reserve
  between sweeps. When are they allocated and freed? Are their pages wired
  while idle? How does the `760` wired plan count them? Gate: if the reserve's
  memory stays allocated or wired between sweeps, lending it needs a
  different design. STOP and report.
- S1: the lend as upstream does it, adapted to this child's lock-ahead
  (`270`: every permanent slot locked at engine open). Borrowed slots are
  mlocked lazily, in their own slabs, and released before a sweep binds its
  buffers. Switch `DS4_METAL_DISABLE_V41_DECODE_RESERVE_LEND`.
- The harness judges decode, the first token after a sweep (the metric that
  rejected `230` S1), appends (the release cost lands at the next sweep) and
  peak wired memory against the 108.8 GiB user wire limit.

## Capabilities

### New Capabilities
None (`expert-cache-policy` is created by `810`; if `810` closes without
landing, this change creates it).

### Modified Capabilities
- `expert-cache-policy`: adds the rule for borrowing the prefill reserve in
  decode.

## Impact

- Code: `ds4_metal.m` (cache budget, slab allocation, the lend/return entry
  point, the memcpy path's autorelease pool), `ds4_gpu.h`, `ds4.c`
  (`ds41_graph_step` borrows, the sweep returns), `ds4_env.def`,
  `tests/test_metal_ssd_experts.c`. Upstream's version is about 120 lines.
- Output: bitwise (where bytes come from, not what they are).
- Memory: peak wired must stay under the `760` plan. Measured with
  `vm_stat`, as `270`/`760` did.
- Docs: `AGENTS.md` (cache paragraph, switch list),
  `speed-bench/perf-record.md`, `docs/upstream-prs.md` (`bc6d1c6`), and the
  Rejected-ideas row of `230` S1 (cross-reference either way).
