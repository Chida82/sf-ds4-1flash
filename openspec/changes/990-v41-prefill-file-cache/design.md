# Design

## Decisions

**D1. A fixed range of expert ids, the same in every layer.** A set that
changed with the workload would be read again at each change. Experts already
in the decode cache are copied from there and are not read, so in a warm
server part of the range is not needed; measured, not assumed (D3).

**D2. Size.** Candidates 8, 14 and 20 GiB at the A/B's cache, then the
smallest within 1% of the best.

**D3. Gate.** Harness A/B against `main`, bitwise: kept if the cold prompts
(2048-10000) gain at least 3% and neither decode nor appends lose more than
1%. Then a server run, one process, different 2000-token prompts: the first
use after opening is not the steady state that counts (`AGENTS.md`).

## Risks / Trade-offs

- Less file cache for decode misses -> decode and append kinds in the gate.
- A machine with less free memory -> the pages are reclaimed and the sweep
  reads from the drive as today, plus the cost of filling the cache again.
