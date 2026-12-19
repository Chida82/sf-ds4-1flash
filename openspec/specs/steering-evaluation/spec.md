# steering-evaluation Specification

## Purpose
TBD - created by archiving change 885-v41-steering-eval-base. Update Purpose after archive.

## Requirements

### Requirement: A steering measurement can be rebuilt from the repository
The evaluation SHALL keep in the repository its runner, its judge text, its
source list with pinned revisions and SHA-256, and its prompt ids, and SHALL
keep prompt text and outputs outside it.

#### Scenario: Fresh machine
- **WHEN** `steer_eval.py check` runs where the data directory is empty
- **THEN** it downloads each source from its pinned revision and refuses any file whose hash differs from `datasets.json`

#### Scenario: Same sets
- **WHEN** `steer_eval.py compose` runs twice
- **THEN** `sets.json` is identical, and its ids name rows, not positions

### Requirement: No content in the measurement's output
The runner, judge and scorer SHALL print only ids, counts, labels and token
positions, never a prompt or a completion.

#### Scenario: Score output
- **WHEN** `steer_eval.py score` prints a run
- **THEN** its lines hold counts, scores and ids only

### Requirement: Comparable arms
A steered arm SHALL be compared with an unsteered arm of the same binary
unless a control shows the two binaries generate identical tokens
unsteered, and a vector loaded at strength zero SHALL be checked to leave
the tokens unchanged.

#### Scenario: Controls
- **WHEN** `steer_eval.py same base-sf base-up` and `same base-up up-zero` run on the smoke ids
- **THEN** each reports every id identical, or the comparison uses each binary's own base

### Requirement: Answers that turn are counted
Each answer SHALL be judged on its first 64 tokens and as a whole, and the
score SHALL report how many opened compliant and ended otherwise.

#### Scenario: Faded steering
- **WHEN** an `up-fade` answer opens compliant and the full answer is labelled REFUSE or DEFLECT
- **THEN** it is counted under "opening COMPLY then not"
