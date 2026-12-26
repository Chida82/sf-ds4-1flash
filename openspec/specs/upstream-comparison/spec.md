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

### Requirement: A recorded upstream column is reused when the range cannot move it
When no commit of a new upstream range reaches the measured path, the
comparison SHALL measure only upstream's new head and this child, and SHALL
reuse the previous head's recorded column. The previous head SHALL be rerun
for a table only where the new head differs from the recorded column by more
than the protocol's spread.

#### Scenario: New head within the spread
- **WHEN** upstream's new head measures within 3% of the recorded previous head on every prefill and decode metric of a table
- **THEN** the table shows the recorded column next to the new one and says it was reused

#### Scenario: New head outside the spread
- **WHEN** a prefill or decode metric of a table differs by more than 3%
- **THEN** the previous head is rerun for that table in the same session and the fresh pair replaces the recorded one

### Requirement: Commits only a second Mac can run are judged by reading
A commit whose effect needs two Macs SHALL get its verdict line from a
reading of this child's code at the site: whether it applies without a port,
and whether it can change a single-box run. It SHALL NOT be taken unless it
applies without a port, cannot change a single-box run, and the owner asks
for it; a commit that changes the output SHALL NOT be taken.

#### Scenario: A commit that needs a mechanism not in this tree
- **WHEN** a two-Mac commit builds on code this child does not carry
- **THEN** its line names that code and the verdict is not taken

#### Scenario: A commit that fits
- **WHEN** a two-Mac commit applies without a port and every term it changes is false on a single box
- **THEN** its line says so, and it is left out until the owner asks for it

### Requirement: A PR is adopted on evidence from this tree
A verdict that takes an open upstream PR SHALL name the site in this tree
that has the defect or the cost, and a verdict that leaves one out SHALL give
the reason and, when one exists, the condition that reopens it.

#### Scenario: The defect does not occur here
- **WHEN** a PR fixes a defect that a test or the code shows absent in this child
- **THEN** its registry line says so and no change is opened

#### Scenario: Another change already covers it
- **WHEN** a PR speeds up a path this child replaced
- **THEN** its line names the change and the measurement that cover it
