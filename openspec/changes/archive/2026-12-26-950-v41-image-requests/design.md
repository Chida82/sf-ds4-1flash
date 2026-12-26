# Design

## Decisions

**D1. The guard comes first.** S5 keeps keys and values as `half`, and the
existing `kernel_glm53_mul_mm_bf16_f32` already uses `half` tiles: a value
above 65504 becomes infinite. #1440 saw that on a Mistral encoder. S1 turns
such a case into an error, and its test on real images says whether V4.1
comes near the limit. If it does, #1440's F32 tiles join this change.
The check reads the exponent bits: the build uses `-ffast-math`, which can
fold `isfinite` to true.

**D2. Markers in assistant content only.** Since `510` message content is
literal text. The eight markers are the one exception, and only where the
model itself writes them. In user text and tool results they stay text.

**D3. S3 stores only text.** A live session that holds images must still be
refused by the store: the disk key is text and cannot name an image. Check
that refusal in this tree before removing the `!multimodal` condition. The
store selects the directory by steering setting (`650`), unchanged.

**D4. S5 replaces, no switch.** The old kernel goes if nothing else
dispatches it. The comparison test keeps a scalar reference on the CPU.

**D5. Gate for S5.** Encoder time at least 2x faster on a 1024-token image,
kernel relative RMS at most 1e-5, and the same answers on the fixture images.
Otherwise S1-S4 land without it.

## Risks

- S3 writes to disk where nothing was written -> one store per eviction, as
  for text requests.
- S4 changes the tokens of image chats sent back by the client -> only when
  a marker is present.
