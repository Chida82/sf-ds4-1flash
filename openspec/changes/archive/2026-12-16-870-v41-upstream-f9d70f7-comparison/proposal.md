# Proposal

## Why

Upstream moved from `2c2efba`, the head `800` measured, to `f9d70f7`: 40
commits. `main` moved too: since `800`'s table it took the 96-token cache
decay (`810`), the row tail (`840` S1) and the last tile in the same pass
(`850`). The only table that sets this child against upstream, perf-record
"800 upstream 2c2efba against this child on 1214", describes neither side
any more.

Two questions come before any port from the range:

- how much faster upstream became on this machine since `2c2efba`;
- where `main`, as merged so far, stands against upstream's new head.

Reading the 40 commits gives an expectation for the first: none reaches
single-box Metal streaming. They are ROCm (16), CUDA and Spark (3), the agent
(2), two-Mac Metal TP (8, each under `tp_world == 2` or resident-only), the
vision pairing (6) and steering with two CLI options (5, off by default). So
upstream's column should not move. A run confirms it, or finds an interaction
the reading missed.

The same change writes the verdict line every commit of the range needs
(`upstream-comparison`), including the two-Mac commits, which no run here
can exercise.

## What Changes

- Three columns on the 1214 Q2 GGUF, README protocol
  (`speed-bench/readme_bench.py`, `sweep` and `short`):
  - U1, upstream `2c2efba`: the column `800` recorded, reused;
  - U2, upstream `f9d70f7`: measured;
  - C, `main` as merged when the change runs: measured in the same
    invocations. If `840`'s S2/S3 are not merged yet, its tree is a fourth
    column of the `short` table.
- U1 is rerun only for a table where U2 leaves the recorded U1 by more than
  the protocol's spread.
- `speed-bench/perf-record.md`: section `## 870 upstream f9d70f7 against this
  child on 1214`, with U2/U1 and C against U2, and the scenarios the README
  tables do not cover (partial tiles) cited from their own harness sections.
- `docs/upstream-prs.md`: the table for `2c2efba..f9d70f7`. Vision ->
  `880`, steering and CLI -> `890`, two-Mac Metal as in `design.md`, the rest
  not reachable.
- No runtime code.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `upstream-comparison`: an upstream column already recorded is reused when
  the range holds nothing that reaches the measured path; a commit only a
  second Mac can run gets its verdict by reading.

## Impact

- Code: none. One upstream worktree, `.claude/worktrees/up-f9d70f7`, removed
  at the end.
- Machine: two README-protocol invocations (about two hours with their
  cool-downs), one model process at a time. They need the machine free.
- Docs: `speed-bench/perf-record.md`, `docs/upstream-prs.md`. The README
  tables are not rewritten: they compare against the merge-base, which has
  not moved.
