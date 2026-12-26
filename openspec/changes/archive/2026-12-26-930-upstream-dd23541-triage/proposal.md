# Proposal

## Why

`upstream/main` moved from `3ac9b79` to `dd23541` (4 commits, all Mistral 5),
and the PR registry had no full review since 2026-09-26. This change records
the review of 2026-12-24: what is taken, by which change, and what is not.

## What Changes

- The sync to `dd23541`: a merge that keeps this child's tree for all four
  commits. No runtime change.
- `docs/upstream-prs.md`: a section for the range and one line per PR read,
  from the tables in `design.md`.
- Five changes come out of it, each independent of the others:

| Change | Content | Kind |
|---|---|---|
| `940-v41-official-pretokenizer` | #1346 | quality; tokens change on text with non-ASCII punctuation |
| `950-v41-image-requests` | #1274, #1446, #1322, #1442, idea of `dd23541` | image quality and encoder speed |
| `960-server-replay-and-errors` | #1175, #1417, #1161, #1162 | correctness of agent sessions |
| `970-kv-store-writes` | #1410, #1471, #1358, #1279 | no lost checkpoint, fewer SSD writes |
| `980-sampler-sparse-min-p` | #1469 | CPU time of a sampled token |

`900` and `910` keep their place in the performance queue.

## How they land

One branch and one PR per change, not one per upstream commit and not one for
all: a red test then points to one cause, and a change can be dropped alone.
Each passes three gates, in this order:

1. **CPU**: the change's own test, which fails without the change, and the
   model-less suite.
2. **Quality, on the GPU**: bitwise or token-identical output where nothing
   should change; the change's own oracle where something should.
3. **Speed**: harness A/B only for a change that reaches the compute path
   (`970` S4, `980`, encoder time for `950`).

| Order | Change | CPU gate | Left |
|---|---|---|---|
| 1 | `970` S1-S3 | done, staged on `sf/970-kv-store-writes` | `make test`, a store and reload |
| 2 | `940` | done, staged on `sf/940-official-pretokenizer` | owner's yes, parity, eval |
| 3 | `960` | not started | all |
| 4 | `950` | not started | all |
| 5 | `970` S4, `980` | not started | all, with A/B |

The first two branches both add a line to the `test` rule of the `Makefile`:
the second to land has that conflict to resolve.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `upstream-comparison`: open PRs are reviewed by verified reachability.

## Impact

- Docs and a merge commit. No timing run, no GPU.
