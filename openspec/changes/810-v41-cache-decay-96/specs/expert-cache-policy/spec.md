# Spec Delta

## Purpose

Defines how the V4.1 streaming expert cache ranks and ages experts in decode
and after a prefill seed.

## ADDED Requirements

### Requirement: Aging and seed weight are chosen by measurement
The decode hotness decay interval and the weight given to experts seeded by a
prefill SHALL be the values the harness kept on the current checkpoint, and
the decay interval SHALL remain overridable per run by
`DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS`.

#### Scenario: Override restores the old interval
- **WHEN** a run sets `DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS=16`
- **THEN** routes decay every 16 decode tokens, as before this change

### Requirement: Cache policy keeps the output bitwise
A change to the decay interval or to the seed weight SHALL NOT change any
logit.

#### Scenario: Decode switch test
- **WHEN** `make test-deepseek41-decode-switch SWITCH=DS4_METAL_STREAMING_EXPERT_HOTNESS_DECAY_TOKENS` decodes with a decay every token against the new default
- **THEN** logits, Engram history and KV state are bitwise equal

### Requirement: The policy does not lose on the typical mix
The kept policy SHALL NOT have any harness headline (decode 2048, decode 8192,
first token after a sweep, guard decode 2500) with its pooled 95% interval
wholly below zero against the 1214 start row's build.

#### Scenario: Harness verdict
- **WHEN** the harness runs `decode,append` and the guard `guard-decode` with `--cache-policy-change --bitwise`
- **THEN** the target metric's interval lies above zero and no other headline's interval lies wholly below zero
