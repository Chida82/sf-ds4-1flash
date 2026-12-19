# prefill-expert-delivery Specification

## Purpose

Defines when V4.1 short prompts, tails and appends under SSD streaming share
one SSD pass, which routed experts such a pass delivers, and what it may
change.

## Requirements

### Requirement: Short tails share the sweep's pass
On a single box under SSD streaming, a remainder of 32-255 rows after full
2048-row tiles SHALL be computed in the same layer pass as those tiles, with
the kernels the token-by-token path uses.

#### Scenario: A 2300-token prompt
- **WHEN** the bench prefills a cold 2300-token prompt
- **THEN** the prefill profile shows one pass of 40 layers, and the time to first token is lower than with the tail switch off

### Requirement: Short prompts read each expert once per layer
A prompt or append of 64-255 rows, not served faster by the warm decode
cache, SHALL route every row of a layer before reading, and read each
selected expert at most once per layer.

#### Scenario: A 150-token append
- **WHEN** the bench appends 150 tokens after 5000
- **THEN** the append's expert reads count each distinct selected expert once per layer

### Requirement: One-tile sweeps deliver only selected experts
A one-tile sweep of at most the selective limit SHALL deliver to each layer
only the experts its rows selected, plus at most 256 guessed experts per
layer if guesses are adopted.

#### Scenario: A 300-token append
- **WHEN** the bench appends 300 tokens after 5000 with the prefill profile on
- **THEN** each layer reports fewer GiB read than with the limit at `0`

### Requirement: Every step keeps the output bitwise
Each step SHALL leave KV state, Engram history and logits bitwise equal to
the schedule before this change, and SHALL have a switch that restores that
schedule.

#### Scenario: Switch tests
- **WHEN** the model-backed comparison runs each step against its switch off, over a cold 2300-token prompt, appends of 150, 300, 512 and 1000 tokens, and 64 decode steps
- **THEN** every comparison point is bitwise equal
