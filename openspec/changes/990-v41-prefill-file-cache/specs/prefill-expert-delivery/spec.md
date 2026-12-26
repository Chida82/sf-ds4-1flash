# Spec Delta

## ADDED Requirements

### Requirement: File-cached share of prefill reads
A prefill sweep SHALL be allowed to read a fixed share of each layer's
experts through the file cache, SHALL produce output bitwise identical to
uncached reads, and SHALL NOT lock those pages.

#### Scenario: Second sweep
- **WHEN** a sweep runs after another one left the share in memory
- **THEN** those experts are not read from the drive again

#### Scenario: Share disabled
- **WHEN** `DS4_METAL_V41_PREFILL_CACHED_GIB=0`
- **THEN** every expert is read uncached
