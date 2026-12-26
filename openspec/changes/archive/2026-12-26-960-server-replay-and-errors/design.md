# Design

## Decisions

**D1. Reproduce first.** A model-less test sends an edited history with the
same last call id and shows the live tier selected. Read from the code, not
yet run.

**D2. What proves the history.** The slot already remembers the visible
transcript of the last turn for the visible tiers (text with image markers
masked, and image offsets). The tool-output tier compares the request's
rendered prefix with it. No second record if that one is enough.

**D3. Hidden reasoning is not a mismatch.** Clients often do not send the
reasoning back. The comparison uses the visible form, where it is absent on
both sides. Getting this wrong would turn every agent turn into a full
prefill, so it is the main thing the tests cover.

**D4. No proof, no reuse, with one exception.** A results-only request has no
history to compare and depends on the live state: unchanged. A full request
without a remembered transcript takes the ordinary path.

**D5. Steering and literal ranges stay.** The checks of `640` and the ranges
of `510` apply before and after.

## Risks

- Lost reuse on valid turns -> D3, and a replay test of an agent session that
  counts evaluated tokens before and after.
- A client that relied on `end_turn` after an error -> it now sees the error.
