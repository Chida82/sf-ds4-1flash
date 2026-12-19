# decode-miss-overlap Specification

## Purpose

How a single-box V4.1 decode layer whose selected experts are partly read
from the SSD overlaps those reads with GPU work, without letting the order in
which reads finish reach the output.

## Requirements

### Requirement: Output does not depend on read completion order
A decode layer with missing experts SHALL produce the same logits, bit for
bit, whether its work starts progressively as reads finish or only after
every read has finished.

#### Scenario: Progressive dispatch against the switch off
- **WHEN** the model-backed comparison decodes the same prompt with progressive dispatch on and with `DS4_METAL_DISABLE_V41_STREAM_PAIRS=1`, with a cache small enough that layers miss
- **THEN** every logit is identical, and the run with the switch on reports at least one layer that submitted work before its last read finished

### Requirement: An expert's work starts only on bytes that have arrived
A missing expert's gate/up work SHALL start only after both of its input
matrices have been read successfully, its down work only after its output
matrix has been read, and its cache entry SHALL be installed only after all
three reads have finished.

#### Scenario: A read fails
- **WHEN** a gate or up read of a missing expert fails
- **THEN** no GPU work is submitted for that expert and the decode step reports the error, as it does today

### Requirement: The overlap can be turned off
Progressive dispatch SHALL have one switch, classified in `ds4_env.def`, that
restores the dispatch the child had before this change.

#### Scenario: Switch set
- **WHEN** `DS4_METAL_DISABLE_V41_STREAM_PAIRS=1` is set
- **THEN** a layer with misses runs the resident experts, waits for every missing expert, then runs the missing pair and one down pass, and engine open reports the switch as set
