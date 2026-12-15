# Spec Delta

## Purpose

Defines how a V4.1 streamed decode layer's GPU work is split into committed
command buffers, and the evidence a new split needs.

## ADDED Requirements

### Requirement: A new decode split needs a measured idle gap
A change to how a streamed decode layer is split into command buffers SHALL
be preceded by a timeline measurement on the current checkpoint showing the
GPU idle time it removes. It SHALL NOT be ported when that idle time is
below 1% of the decode span.

#### Scenario: Gate closed
- **WHEN** the gap at the transition the split targets is below 1% of the decode span
- **THEN** no runtime code changes, and the upstream commit's line records the measured share

### Requirement: An adopted split keeps the output bitwise and is switchable
If an attention-first split is adopted, it SHALL leave logits, Engram history
and KV state bitwise equal, and an environment switch SHALL restore the
previous batches.

#### Scenario: Switch test
- **WHEN** `make test-deepseek41-decode-switch SWITCH=DS4_METAL_DISABLE_V41_ATTENTION_SUBMIT` runs
- **THEN** it reports bitwise equality
