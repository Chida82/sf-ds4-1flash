# server-replay Specification

## Purpose

When a request may continue the live session, and how the end of a generation
is reported to each API's client.

## Requirements

### Requirement: Tool results continue only the history they came with
A request that carries conversation history SHALL continue the live session
through its tool-call ids only when that history matches the live one.

#### Scenario: Compacted history
- **WHEN** the client replaces older messages with a summary and keeps the last tool call and its result
- **THEN** the model receives the summary and none of the replaced messages

#### Scenario: Unchanged history
- **WHEN** the client replays the same history, with or without the hidden reasoning, and adds a tool result
- **THEN** only the new tokens are evaluated

#### Scenario: Results only
- **WHEN** the request carries tool results and no history
- **THEN** the live session continues as before

### Requirement: The end of a generation is reported as the API defines it
`/v1/messages` SHALL report a failed generation as an error and a matched stop
sequence as `stop_sequence` with its text. `/v1/responses` SHALL report an
answer cut by the token limit with the reason `max_output_tokens`.

#### Scenario: Generation fails
- **WHEN** decoding fails during a `/v1/messages` request
- **THEN** a non-streaming client gets an HTTP error and a streaming one an `error` event, not `end_turn`

#### Scenario: Stop sequence and token limit
- **WHEN** a client stop sequence matches, or a Responses answer reaches its limit
- **THEN** the streaming and the full response both name that cause
