# Design

## Context

See proposal.md - Why. Where memory gets wired in a streaming V4.1 engine:
- cache slabs, mlocked at open (`270` lock-ahead) and placed in
  `g_stream_slab_residency_set` on the queue;
- static weights, mlocked on the GGUF mapping (`760`), released by `munmap`
  in model close;
- narrow decode copies (`ds41_narrow_*`), mlocked, in their own residency set
  (`DS4_METAL_DISABLE_V41_NARROW_RESIDENCY`);
- the prefill reserve's two explicit buffers (`100`), locked while bound;
- the model residency set (`g_model_residency_set`).

`ds4_gpu_cleanup` removes the slab residency set, nils the slabs and zeroes
the lock flags. It never calls `munlock` on slab slots: dropping an
`MTLBuffer` frees its pages only once nothing else retains it.

## Goals / Non-Goals

Goals: close leaves the wired total where open found it; a test that fails
safely if it does not.

Non-goals: freeing Metal pipelines or the device (a reopen reuses them; they
are not wired memory of note). Multi-engine concurrency, which is not a
supported mode.

## Decisions

**D1. Measure before fixing.** The probe reads `host_statistics64`
(`HOST_VM_INFO64`, `wire_count` × page size) after open, after a 256-token
prefill plus 16 decode tokens, and after close, over three cycles at 16 GiB.
In a scratch build it then switches off one holder at a time, to name the
retained bytes per holder:
- `DS4_METAL_DISABLE_STREAMING_SLAB_RESIDENCY`;
- `DS4_METAL_DISABLE_V41_NARROW_RESIDENCY`;
- `DS4_METAL_DISABLE_STREAMING_CACHE_LOCK_AHEAD`;
- `DS4_METAL_DISABLE_STREAMING_STATIC_LOCK`;
- an explicit `@autoreleasepool` around close.

No root is needed, and 16 GiB keeps three leaked cycles under 75 GB.

**D2. Unlock, then drop.** The fix unlocks each locked slot (the existing
`ds4_gpu_stream_expert_slab_unlock_slot` path) before the slab is dropped. It
removes every residency set it added from the queue, and wraps the cleanup in
`@autoreleasepool`. Each holder D1 names gets its release at the place that
created it, not a sweep at the end.

**D3. The test asserts, the docs stop warning.** `--engine-reopen` in
`tests/test_deepseek41_graph.c` runs D1's cycle with assertions:
- wired after each close is within 1 GiB of the baseline;
- the logits of 64 decode tokens are equal across cycles;
- the slot count is equal across cycles.

The `AGENTS.md` caveat becomes a pointer to the test.

**D4. The next open waits for the release (added after the second freeze).**
`ds4_test`'s two-engine entries open the next engine as soon as the first
closes. The machine's wired counter (`host_statistics64`) catches up 0.8-1.6 s
after a close. A trace showed the statics, which `munmap` releases
synchronously, appearing in that counter 0.8 s late, so part of this is the
counter's own lag. During that window the second engine's lock-ahead met the
first engine's cache. With the automatic cache (75 GiB) the machine froze
again on 2026-12-15. `ds4_engine_open` records the wired count before it locks
anything. `ds4_engine_close` hands that value to the next open in the process,
which waits, at most 5 s, until the counter is back within 1 GiB of it. A
process that exits after close pays nothing (CLI, bench, eval). A wait that
times out prints a warning. An earlier version waited inside `ds4_gpu_cleanup`
for 80% of the cache bytes to leave the counter. The lagging static release
satisfied that, so it exited early: rejected.

**D5. Lock-ahead refuses a cache that does not fit.** The `760` plan
compares the engine's own total with `vm.global_user_wire_limit` and ignores
memory other processes hold: a lingering engine, an sfctl service, anything
wired. Before allocating, lock-ahead checks that the full cache fits in
`limit - wired - 6 GiB (760's GPU margin) - prefill headroom`. Here `wired`
is the count before open plus the statics this engine locked, which the
counter would not show yet. If the cache does not fit, the open fails, and
the error names both sides. Engines run one at a time, so a second engine
gets an error instead of a smaller cache that would shrink both. A first
version shrank the cache to the room left; the owner preferred the refusal.
`DS4_METAL_TEST_WIRE_LIMIT_GIB` (test) replaces the sysctl value, so a test
can trigger the refusal with a 16 GiB engine and no real pressure. At `82GB`
or the automatic cache the margin is about 7 GiB, so neither is refused; a
manual `90GB` is.

## Risks / Trade-offs

- [The probe leaks if the hypothesis is wrong] → 16 GiB per cycle, three
  cycles: about 75 GB at worst with the statics, under the 108.8 GiB limit.
  Nothing else runs model processes meanwhile (sfctl services stopped).
- [`wire_count` is machine-wide, and other processes move it] → read it
  around each step with the machine idle. The 1 GiB tolerance covers the
  noise of the probe's own runs. A probe with no engine (open nothing, sleep)
  measures that noise first.
- [Unlocking 75 GiB at close costs time] → it runs once per process exit or
  reopen; measured in D1, reported, not gated.
