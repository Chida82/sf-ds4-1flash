# token-sampling Specification

## Purpose

How the CPU draws a token from the model's scores.

## Requirements

### Requirement: A faster sampler draws the same tokens
A vectorised sampling path SHALL return the same token and leave the same
random state as the scalar path, for every input.

#### Scenario: Real and adversarial scores
- **WHEN** both paths sample the same scores and seeds, including ties, NaN, infinities, and more than 256 candidates
- **THEN** tokens and random states are identical
