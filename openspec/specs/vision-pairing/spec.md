# vision-pairing Specification

## Purpose

Defines which vision encoder a V4.1 language checkpoint accepts and where the
encoder's file name is written.

## Requirements

### Requirement: Encoder and language checkpoint share a source revision
With `--vision`, engine open SHALL compare the encoder's
`general.source.revision` with the language GGUF's and SHALL refuse to start
when they differ or either is missing, with upstream's message "DeepSeek
vision sidecar does not match the language checkpoint".

#### Scenario: Matching pair
- **WHEN** the 1214 language GGUF is opened with `--vision` naming the 1214 encoder
- **THEN** the engine opens and an image request is answered

#### Scenario: Encoder of another release
- **WHEN** the 1214 language GGUF is opened with `--vision` naming the original release's encoder
- **THEN** the engine prints the message and exits nonzero before any session exists

#### Scenario: No encoder
- **WHEN** the engine is opened without `--vision`
- **THEN** no revision is compared and the run is unchanged

### Requirement: The default encoder follows the default checkpoint
`download.sh vision` SHALL fetch the encoder built from the same release as
the file `download.sh main` fetches, and the service configuration and the
docs SHALL name that encoder.

#### Scenario: Download targets agree
- **WHEN** `./download.sh main` and `./download.sh vision` have both run
- **THEN** the two linked files carry the same `general.source.revision`

#### Scenario: Service components
- **WHEN** `sfctl/sf-ds4-1flash.conf` is read
- **THEN** its `vision` component and its `--vision` argument name the file `download.sh vision` links
