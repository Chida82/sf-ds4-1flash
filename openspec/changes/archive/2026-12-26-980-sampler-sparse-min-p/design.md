# Design

## Decisions

**D1. Measure before porting.** A scratch program times today's
`sample_full_vocab` on real scores. The expected saving must be at least
0.1 ms per token (0.3% of decode); below that the change stops there.

**D2. Order preserved.** Candidates are summed in vocabulary order with the
same `expf`, so the sum and the draw have the same bits.

**D3. Non-finite scores.** The build uses `-ffast-math`; the vector test for
NaN and infinity compares bits, as the PR does.

**D4. #1422 stays out.** It speeds up top-k, which requests here do not set.

## Risks

- Flat distributions get slower (PR: 690 -> 717 us) -> rare with min-p 0.05;
  measured in task 1.1 at temperature 2.
