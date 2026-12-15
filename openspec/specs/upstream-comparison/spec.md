# upstream-comparison Specification

## Purpose

Defines how this child's speed is compared with upstream ds4 on the current
checkpoint, and where the result is kept.

## Requirements

### Requirement: Each checkpoint has its own segment
When the default checkpoint changes, the perf record SHALL open a new segment
whose start row is an A/A harness run on the `main` commit that first uses
the checkpoint, before any speed change is judged on it.

#### Scenario: 1214 start row
- **WHEN** the `9954874` sync is on `main` and the root GGUF symlink points at the 1214 Q2 file
- **THEN** `speed-bench/perf-record.md` has a segment whose start row names that commit, that GGUF and every headline kind, with the correctness gate passed

### Requirement: Upstream comparison on the same checkpoint
Before upstream commits that rework a hot path are ported, this child and
upstream SHALL be measured on the same GGUF, with the same streaming flags,
fixed cache and prompt, on the scenarios the harness measures, both before and
after those upstream commits.

#### Scenario: Three builds, same scenarios
- **WHEN** the comparison runs
- **THEN** the perf record has one table with decode at 2048 and 8192, cold prefill at 2500, 5000 and 10000, appends of 300 and 1500 tokens after 5000, short prompts of 512 to 1536, and the first token after a sweep, for upstream at the sync base, upstream at the new head and this child's `main`

#### Scenario: Output recorded
- **WHEN** the three builds generate at the same frontier
- **THEN** the table states whether their greedy tokens are equal

### Requirement: Every new upstream commit has a verdict line
Every upstream commit after the last sync that touches code reachable from
V4.1 on Metal SHALL have a line in `docs/upstream-prs.md` that names its
change or its reason not to port.

#### Scenario: The 16 commits
- **WHEN** this change ends
- **THEN** `docs/upstream-prs.md` has a line for each commit of `99548747..2c2efbae` and for `a646358`
