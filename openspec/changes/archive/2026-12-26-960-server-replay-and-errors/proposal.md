# Proposal

## Why

An agent sends the whole conversation at each turn. When the last message is
a tool result, the Anthropic and Responses endpoints recognise the call id and
continue from the live session. They compare **only the id**, not the history
before it (`slot_probe_reuse_locked`).

If the client has summarised or edited older messages and kept the last call
with its result, the server ignores the new history. The model keeps answering
from the old one, and the context the client wanted to shorten keeps growing
(upstream PR #1175). Coding agents do this when they compact a session.

Three smaller defects tell the client something false:

- `/v1/messages` reports a failed generation as a normal end, `end_turn`
  (#1417);
- `/v1/messages` never says that a stop sequence matched (#1161);
- `/v1/responses` gives `max_tokens` where the API defines
  `max_output_tokens`, so a client cannot see a cut answer (#1162).

## What Changes

- S1: the tool-output tiers are used only when the history in the request
  matches the live one. A request that carries only results keeps working as
  today. On a mismatch the ordinary path runs.
- S2: the three responses follow their API.

## Capabilities

### New Capabilities
- `server-replay`: when a request may continue the live session, and how the
  end of a generation is reported.

### Modified Capabilities
None.

## Impact

- Code: `ds4_server.c` only. #1175 is about 850 lines with tests; the port
  covers DeepSeek V4.1 alone and should be smaller.
- Speed: an unchanged history keeps its reuse. The check compares text, no
  model work. An edited history costs a prefill, which is the correct price.
