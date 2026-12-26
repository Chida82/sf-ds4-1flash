# kv-store Specification

## Purpose

What a disk KV checkpoint guarantees to the request that loads it, and what
writing one costs.

## Requirements

### Requirement: A cancelled prefill keeps its checkpoint
A checkpoint SHALL NOT be deleted because the request that loaded it was
cancelled. It SHALL still be deleted when the prefill after it fails.

#### Scenario: Client disconnects during prefill
- **WHEN** a request resumes from a checkpoint and its client disconnects before the prompt is done
- **THEN** the file is still there and the repeated request resumes from it

### Requirement: A checkpoint is written once
Storing a checkpoint SHALL write its payload to disk one time, in the cache
directory.

#### Scenario: Large session
- **WHEN** a session is stored
- **THEN** no file is created outside the cache directory and the bytes written equal the final file's size

### Requirement: A visible checkpoint has its data
The data of a checkpoint SHALL be ordered on the drive before the rename that
makes it visible, and a failure to do so SHALL fail the store.

#### Scenario: The barrier fails
- **WHEN** the barrier reports an error
- **THEN** the temporary file is removed and no checkpoint appears

### Requirement: Checkpoints of both row formats load
A change of the row format SHALL keep earlier checkpoints loadable, with the
same logits and tokens as before.

#### Scenario: Older checkpoint
- **WHEN** a checkpoint with 32-bit rows is loaded by a build that keeps 16-bit rows
- **THEN** the session continues with bitwise identical logits
