# image-requests Specification

## Purpose

What the server and the V4.1 vision encoder guarantee for requests that carry
images.

## Requirements

### Requirement: Non-finite image rows are refused
The encoder SHALL fail an image whose embedding holds a NaN or an infinity,
before the embedding is cached or used.

#### Scenario: One bad value
- **WHEN** one value of an encoded image is not finite
- **THEN** the request ends with an error, the image is not cached and the next request works

### Requirement: Images survive an invalid tool call
When the server appends a tool error and lets the model try again, the session
SHALL keep the request's images and evaluate only the appended tokens.

#### Scenario: Malformed call in an image request
- **WHEN** the model writes a malformed tool call in a request with an image
- **THEN** the prompt is not prefilled again and the next request reuses the live session

### Requirement: An image request saves the text conversation it replaces
A text-only live session SHALL be stored on disk before an image request
replaces it, under the conditions that apply to a text request. A session that
holds images SHALL NOT be stored.

#### Scenario: Photo between two chat turns
- **WHEN** a long text conversation is followed by an unrelated image request and then by its next turn
- **THEN** the next turn resumes from the stored conversation

### Requirement: Grounding markers round-trip in assistant history
A grounding marker in an assistant message SHALL encode to its single token.
In any other message it SHALL stay ordinary text.

#### Scenario: Answer sent back by the client
- **WHEN** the client replays an answer holding `<｜box｜>`
- **THEN** the prompt holds token 129276 there, and a user message with the same spelling does not
