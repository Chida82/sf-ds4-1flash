# Spec Delta

## MODIFIED Requirements

### Requirement: Unsupported active-site diagnostics
On V4.1 the CLI SHALL keep upstream's `--dir-steering-file`, FFN/attention options and live FFN API, and SHALL admit a raw direction file for the post-FFN site on single-box Metal, as upstream. Requests the site cannot serve SHALL be refused, never reported as success without an edit. The server and eval SHALL NOT accept these options.

#### Scenario: Legacy file-only default
- **WHEN** a V4.1 CLI invocation supplies `--dir-steering-file` without a profile, with or without `--dir-steering-ffn`
- **THEN** the engine opens and each layer whose row is not zero projects the direction out of its four post-FFN residual streams

#### Scenario: Raw file with an attention scale or under TP
- **WHEN** the invocation also supplies a nonzero `--dir-steering-attn`, or runs under tensor parallelism
- **THEN** startup prints upstream's message "V4.1 supports FFN steering on a single GPU only" and exits 1

#### Scenario: Live FFN change
- **WHEN** a V4.1 session that loaded a raw vector receives a live FFN steering request
- **THEN** the strength changes for that session only and tokens already cached stay as they were

#### Scenario: Live FFN change without a raw vector
- **WHEN** a V4.1 session with no raw vector receives a nonzero live FFN steering request
- **THEN** it returns an error and does not claim to change steering

#### Scenario: Server and eval have no raw options
- **WHEN** `--dir-steering-file`, `--dir-steering-ffn` or `--dir-steering-attn` is passed to the server, or `--dir-steering-file` to the eval
- **THEN** it is rejected as an unknown option and the binary exits 2

## ADDED Requirements

### Requirement: The raw FFN site off is the unsteered model
With a raw file loaded, a scale of zero SHALL leave every logit, the Engram
history and the KV state bitwise equal to a run without the file, and a
layer whose row is all zeros SHALL be skipped at any scale.

#### Scenario: Scale zero
- **WHEN** the same prompt is decoded with `--dir-steering-file F --dir-steering-ffn 0` and with no steering option
- **THEN** logits, Engram history and KV state are bitwise equal

#### Scenario: Sweep and token-by-token agree
- **WHEN** a steered prompt runs under two prefill schedules that are bitwise equal unsteered
- **THEN** they are bitwise equal steered

### Requirement: Per-reply fade of the raw FFN strength
`--dir-steering-fade N` SHALL start each reply at the selected FFN strength
and lower it linearly to zero over the first N generated tokens, SHALL
restore the selected strength for the next turn, and SHALL be refused without
`--dir-steering-file`.

#### Scenario: Three-token fade
- **WHEN** the strength is 0.6 and the fade is 3
- **THEN** the generated tokens are evaluated at 0.6, 0.4, 0.2 and then 0

#### Scenario: Fade without a file
- **WHEN** `--dir-steering-fade` is passed without `--dir-steering-file`
- **THEN** the CLI prints that the option requires the file and exits nonzero

### Requirement: Reply opening
`--inject TEXT` SHALL place the text immediately after the assistant marker
of every reply, in one-shot and interactive runs, SHALL print it once, and
SHALL let the model continue from it. It SHALL work with or without steering.

#### Scenario: Opening inside the reasoning
- **WHEN** `--inject` is used with `--think`
- **THEN** the text opens the reasoning, and a profile slot gated to the think phase is active on the tokens that follow

#### Scenario: Opening of the answer
- **WHEN** `--inject` is used with `--nothink`
- **THEN** the text opens the visible answer

### Requirement: A raw vector and a profile are exclusive, and a raw vector is steering
The engine SHALL refuse a raw direction file together with a steering
profile, and a session that loaded a raw vector SHALL be treated as steered
by the payload and snapshot refusal.

#### Scenario: Snapshot with a raw vector
- **WHEN** a session that loaded a raw vector is asked to save or load a snapshot
- **THEN** the request is refused before any session mutation
