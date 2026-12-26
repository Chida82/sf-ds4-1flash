# Spec Delta

## ADDED Requirements

### Requirement: A gap upstream holds is profiled before a port
When the README protocol shows upstream ahead of this child on a scenario
by more than 3% and no commit in the compared range explains it, the gap
SHALL be profiled per step on both builds from the same start state before
any port is proposed.

#### Scenario: One-tile prefill
- **WHEN** upstream leads `prefill 2048` and trails from 4096
- **THEN** a per-layer table of both builds at 2048 and 4096 names the step that holds the difference, or records the gap as accepted
