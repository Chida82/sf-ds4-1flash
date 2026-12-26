# Spec Delta

## ADDED Requirements

### Requirement: Forecast reads in selective sweeps
A selective sweep SHALL be allowed to start the next layer's expert reads
from a forecast of its router, SHALL always read and use the true
selection, and SHALL produce output bitwise identical to the sweep without
the forecast.

#### Scenario: Wrong forecast
- **WHEN** every forecast expert of a layer differs from the true selection
- **THEN** the true selection is read before compute and the output equals the run with `DS4_METAL_DISABLE_V41_SHORT_FORECAST=1`

#### Scenario: Outside selective sweeps
- **WHEN** a sweep reads whole layers, or tokens run one by one, or the model decodes
- **THEN** no forecast router runs
