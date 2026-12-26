# Proposal

## Why

Four defects and one slow kernel on the path of a request with images, all
present in this tree:

1. **Slow encoder.** Attention re-reads every key and value from memory for
   each row and head. PR #1274 measured, on an M5 Max, 10.6 -> 1.77 s for an
   image of 8400 patches, attention being 94% of the encoder.
2. **The image is lost after a bad tool call.** The error text is appended
   through the text-only sync, which drops the session: the whole prompt is
   prefilled again, and by reading the code the image rows are then computed
   as plain tokens (#1446).
3. **An image request discards the text conversation it replaces.** The
   store before eviction is skipped for multimodal requests, so the next turn
   of that conversation prefills from an older checkpoint or from zero
   (#1322).
4. **Grounding markers come back as text.** `<｜box｜>`, `<｜ref｜>`,
   `<｜point｜>`, `<｜polygon｜>` and their closers are single tokens
   (129271-129278). When the client sends the answer back, they are encoded
   as ordinary text (#1442).
5. **A non-finite image row would poison the session.** Nothing checks the
   encoder's output (idea of upstream `dd23541`).

## What Changes

- S1: check the encoder's rows; a non-finite value fails the request.
- S2: the invalid-tool-call continuation keeps the request's images.
- S3: an image request stores the text conversation it evicts, and may load
  or store the text before its first image.
- S4: the eight markers are recognised in assistant history only.
- S5: the tiled attention kernel for the DeepSeek encoder.

S5 changes the low bits of the image embedding (PR: relative RMS 1.4e-6), so
answers about images may change; text-only output does not. It needs the
owner's yes, as `d7b0b31` did.

## Capabilities

### New Capabilities
- `image-requests`: what the server and the encoder guarantee for a request
  with images.

### Modified Capabilities
None.

## Impact

- Code: `ds4_server.c`, `ds4.c`, `ds4_metal.m`,
  `metal/deepseek4_vision.metal`; about 350 lines with tests.
- Text-only requests: S3 is the only step they meet, as the conversation
  being saved.
