# Spec Delta

## Purpose

Defines when V4.1 streamed decode guesses the next layer's routed experts and
hints their reads, and what that may change.

## ADDED Requirements

### Requirement: A guess never decides a route
Read-ahead SHALL only start or hint reads; every expert the layer computes
SHALL come from the real router's selection, so logits, Engram history and
KV state SHALL be bitwise equal with read-ahead on and off.

#### Scenario: Forced on against off
- **WHEN** the decode switch test runs with `DS4_METAL_V41_SSD_LOOKAHEAD=1` against `DS4_METAL_DISABLE_STREAMING_EXPERT_READAHEAD=1`
- **THEN** it reports bitwise equality

### Requirement: Read-ahead runs only where reads are disk-bound
Read-ahead SHALL be on only when recent physical reads per token are above
the gate's threshold, and SHALL be off in quality mode, under tensor
parallelism and for vision positions.

#### Scenario: Warm decode pays nothing
- **WHEN** decode runs with a warm expert cache whose physical reads stay under the threshold
- **THEN** no forecast router dispatch is issued

### Requirement: Adopted only with a measured gain
Read-ahead SHALL be ported only if upstream's forced read-ahead gains at least
2% decode on this machine at `82GB`. After the port, the harness SHALL show
the decode target metric's interval above zero and no headline wholly below
zero.

#### Scenario: Gate closed
- **WHEN** upstream's read-ahead forced on gains less than 2% against forced off
- **THEN** no runtime code changes and the three commits are recorded as `history` with that number
