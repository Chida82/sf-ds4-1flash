# Spec Delta

## ADDED Requirements

### Requirement: A partial tile after full tiles shares the sweep's SSD pass
On a single box under SSD streaming, when a wide sweep's row count is not a
whole number of 2048-row tiles and the remainder has at least 256 rows, the
remainder SHALL be computed in the same layer pass as the full tiles. Its
decoder pruning and matrix partitions SHALL be bounded at the full-tile
prefix, so that every bit equals the two-pass schedule.
`DS4_METAL_DISABLE_V41_LAST_TILE_PASS=1` SHALL restore the two passes.

#### Scenario: A 10000-token prompt
- **WHEN** the bench prefills a cold 10000-token prompt with the prefill profile on
- **THEN** the profile shows one pass of 40 layers, and the time to first token is lower than with the switch set

#### Scenario: Bitwise against two passes
- **WHEN** the model-backed comparison prefills 10000 tokens, decodes 64 tokens, and appends 2500 more, once with the switch and once without
- **THEN** state spans, Engram history and logits are bitwise equal at every point
