# Design

## Context

The README sweep measures each context size in its own process after a
cool-down: `prefill 2048` is a fresh 2048-token prompt on an empty session,
with the expert cache holding what earlier runs of the same build left
(steady state, `AGENTS.md`). The figure is prompt tokens over the time
until the prompt is processed, so it holds one SSD sweep of 40 layers and
the decoder suffix.

What each build does at one full tile (2048 rows, from reading):

| Step | This child | Upstream `f9d70f7` |
|---|---|---|
| Expert delivery | two explicit locked layer buffers, `F_NOCACHE` preads, 16 KiB aligned (`100`, `268`) | two reusable Metal layers (`86800a7`) |
| Experts already cached | copied from the decode cache by blit (`100`) | skipped (`008c516`) |
| Selection | whole layers above 1024 rows (`840`) | whole layers above 1024 rows for Q2 (`2c2efba`) |
| Decoder suffix | from 2048-row tiles, rows the last token needs (`60`) | its own suffix rule |
| Cache seed for decode | from the last whole tile (`840` S1) | from the layer present (`94b8881`, ROCm form, Metal unchanged) |

## Decisions

**D1. Same start state for both.** Before each run: the GGUF evicted and
the statics warmed (`speed-bench/residency/touch.py <gguf> evict .`, then
`warm`), then one 2048 prompt of the same build to fill the expert cache,
then the measured prompt. Steady state is what counts here; the cold case is
reported beside it, not instead.

**D2. Per-layer timing from existing probes.** `DS4_METAL_CB_TIMES=1`
(both trees, upstream's variable) gives each command buffer's encode,
queue-wait and GPU time; the layer is read from the buffer label. Where a
build prints the streamed-expert timing summary, it is taken too. No new
probe lands; if one is needed it lives in a scratch copy.

**D3. Bytes read.** `speed-bench/residency/snap.py` before and after the
measured prompt gives the GGUF pages that came in (upstream's mmap reads
show there; this child's `F_NOCACHE` reads do not, so its own read counter
on stderr is used instead). The two figures are compared per layer only if
both are available; otherwise in total.

**D4. Verdict rule.** The step whose difference explains at least half of
the gap names the proposal. A difference under 3% of the sweep, or spread
across steps, is recorded as accepted, with the table.

## Risks / Trade-offs

- Probes change timing -> each probe run is compared with an unprobed run
  of the same build; the gap must survive in the unprobed pair.
- Labels differ between the trees -> the per-layer table uses the layer
  index each tree prints, not buffer names.
