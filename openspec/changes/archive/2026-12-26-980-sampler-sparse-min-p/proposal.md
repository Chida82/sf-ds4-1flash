# Proposal

## Why

A request that sets no sampling option runs at temperature 1, top-k off,
top-p 1, min-p 0.05. For each token the CPU then scans the 129280 scores
three times, although min-p leaves only a few candidates. The GPU waits.

Upstream PR #1469 (`ec14154`) scans 16 scores at a time with NEON and skips a
block whose maximum is already below the cutoff. On an M5 Ultra it measured
332 -> 101 us per token on real scores, with the same tokens and random state.
Here, at about 30 ms per token, that would be up to 0.7% of decode.

## What Changes

- The two loops of `sample_full_vocab` on the min-p path use NEON, with the
  scalar loop as the fallback above 256 candidates.
- Same token, same random state, for every input.

## Capabilities

### New Capabilities
- `token-sampling`: a faster sampler draws the same tokens.

### Modified Capabilities
None.

## Impact

- Code: `ds4.c`, about 70 lines, one test.
- Greedy decoding is not affected, and the harness decodes greedily: the gate
  uses a CPU measurement on captured scores.
