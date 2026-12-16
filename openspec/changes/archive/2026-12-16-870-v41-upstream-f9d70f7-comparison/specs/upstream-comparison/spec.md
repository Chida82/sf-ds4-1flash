# Spec Delta

## ADDED Requirements

### Requirement: A recorded upstream column is reused when the range cannot move it
When no commit of a new upstream range reaches the measured path, the
comparison SHALL measure only upstream's new head and this child, and SHALL
reuse the previous head's recorded column. The previous head SHALL be rerun
for a table only where the new head differs from the recorded column by more
than the protocol's spread.

#### Scenario: New head within the spread
- **WHEN** upstream's new head measures within 3% of the recorded previous head on every prefill and decode metric of a table
- **THEN** the table shows the recorded column next to the new one and says it was reused

#### Scenario: New head outside the spread
- **WHEN** a prefill or decode metric of a table differs by more than 3%
- **THEN** the previous head is rerun for that table in the same session and the fresh pair replaces the recorded one

### Requirement: Commits only a second Mac can run are judged by reading
A commit whose effect needs two Macs SHALL get its verdict line from a
reading of this child's code at the site: whether it applies without a port,
and whether it can change a single-box run. It SHALL NOT be taken unless it
applies without a port, cannot change a single-box run, and the owner asks
for it; a commit that changes the output SHALL NOT be taken.

#### Scenario: A commit that needs a mechanism not in this tree
- **WHEN** a two-Mac commit builds on code this child does not carry
- **THEN** its line names that code and the verdict is not taken

#### Scenario: A commit that fits
- **WHEN** a two-Mac commit applies without a port and every term it changes is false on a single box
- **THEN** its line says so, and it is left out until the owner asks for it
