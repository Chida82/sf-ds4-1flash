# Spec Delta

## ADDED Requirements

### Requirement: A PR is adopted on evidence from this tree
A verdict that takes an open upstream PR SHALL name the site in this tree
that has the defect or the cost, and a verdict that leaves one out SHALL give
the reason and, when one exists, the condition that reopens it.

#### Scenario: The defect does not occur here
- **WHEN** a PR fixes a defect that a test or the code shows absent in this child
- **THEN** its registry line says so and no change is opened

#### Scenario: Another change already covers it
- **WHEN** a PR speeds up a path this child replaced
- **THEN** its line names the change and the measurement that cover it
