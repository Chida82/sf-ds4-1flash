# Proposal

Before `800-v41-upstream-1214-triage`.

## Why

`ds4_engine_close` does not give back the memory a streaming engine wired.
AGENTS.md has recorded this since 2026-10-13:
- a test that opened three 32 GiB engines in turn measured 47, 72 and 98 GB
  wired;
- the same test at 64 GiB froze the machine at its second open.

The workaround was a rule ("a test that reopens the engine in one process
uses 32 GiB at most"), not a fix. On 2026-12-15 the rule failed: `ds4_test
--metal-tensor-equivalence` with `DS4_TEST_SSD_STREAMING=1` and the automatic
cache closed its reference engine and opened the candidate, as it should. The
second engine's lock-ahead (`270`) then went on top of the first cache, which
was still wired, and the Mac froze and rebooted. The suite passed again only
with `DS4_TEST_SSD_STREAMING_CACHE_GB=20`.

Engines are expected to exist one at a time. Close must therefore return
their memory, so that a second open starts from the same wired total as the
first. This is the failure mode StarForge rule 18 says to remove rather than
describe.

What the cleanup does today (`ds4_gpu_cleanup`, `ds4_metal.m`):
- it calls `ds4_gpu_stream_expert_cache_clear_all`, which sets the slab
  `MTLBuffer`s to `nil` and zeroes the per-slot lock flags without
  `munlock`;
- it clears the slab residency set.

Whether the pages stay wired depends on who still holds those buffers. The
candidates:
- the queue's residency sets (slabs, model, narrow copies);
- autorelease pools that a plain C caller never drains (upstream `bc6d1c6`
  notes this about `-contents`);
- the prefill reserve's explicit buffers and the narrow copies' own locks.

The first step measures which one.

## What Changes

- S0: a probe that opens and closes a streaming engine three times in one
  process at a safe size (16 GiB cache), reads the machine's wired page count
  after each open and each close, and names what still holds memory after
  close.
- S1: the fix in the close path, so that after `ds4_engine_close` the wired
  total returns to within 1 GiB of its value before the open:
  - `munlock` every locked slab slot before dropping it;
  - remove each residency set from the queue;
  - drain an autorelease pool around the cleanup;
  - free the explicit buffers and the narrow copies.
- A model-backed test, `make test-deepseek41-engine-reopen`: three open/close
  cycles with a 16 GiB cache, asserting the wired total after each close. Its
  size keeps a failure from freezing the machine.
- Docs: the "32 GiB at most" rule and the `48/72/98 GB` paragraph in
  `AGENTS.md` become one sentence naming the test.
- `ds4_test` in streaming defaults to a 32 GiB cache when none is given.
  With the automatic cache, one engine of its two-session entries wires
  about 100 GiB, at the edge of the user wire limit (found by 3.4).
  `DS4_TEST_SSD_STREAMING_CACHE_GB` still picks another size.

## Capabilities

### New Capabilities
- `engine-lifecycle`: what an engine gives back when it closes.

### Modified Capabilities
None.

## Impact

- Code: `ds4_metal.m` (`ds4_gpu_cleanup`, `ds4_gpu_stream_expert_cache_clear_all`,
  the narrow-copy and model residency sets), `ds4.c` (`ds4_engine_close`,
  `ds41_narrow_free`), `tests/test_deepseek41_graph.c` (reopen mode),
  `Makefile`. Expected under 80 runtime lines.
- Output: unchanged. Close runs after the last token.
- Speed: none in steady state. A server or CLI opens one engine per process.
- Docs: `AGENTS.md` (streaming section), `docs/upstream-prs.md` if the fix
  meets an upstream line.
