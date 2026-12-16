# Design

## Context

`deepseek4_vision_weights_bind` checks three strings of the encoder GGUF:
the architecture, `deepseek4-vision.checkpoint_variant` and a fixed
`general.source.revision`. The revision is the first release's. Upstream
replaced it with a comparison against the language GGUF once a second
checkpoint with a retrained tower existed.

Read from the files in use (`head -c` of each header):

| File | `general.source.revision` |
|---|---|
| `DeepSeek-V4.1-Flash-1214-IQ2_XXS-Q2_K-imatrix.gguf` | `8108c1f477ea07125394e8be834696f6f9b13cfe` |
| `DeepSeek-V4.1-Flash-Vision.gguf` | `df42c109f1defefcbfcedbe7d905718a12266e40` |

## Goals / Non-Goals

**Goals:**
- a mismatched encoder cannot load;
- every place that names the encoder names the 1214 one.

**Non-Goals:**
- encoders for older checkpoints (`vision-1017`, `vision-original`);
- the converters under `gguf-tools/`, which are not in this child;
- any change to how an image is encoded.

## Decisions

**Compare revisions at engine open, as upstream.** The bind function keeps
the architecture and variant checks and still requires a revision string; the
`--vision` branch of `ds4_engine_open_internal` compares it with the language
model's. Alternative: a table of accepted pairs in the child. Rejected: it is
a second source of truth that goes stale at the next checkpoint, which is how
this mismatch happened.

**Upstream's message, word for word.** The refusal reads "DeepSeek vision
sidecar does not match the language checkpoint", already the bind function's
text.

**One `vision` target.** `download.sh main` fetches only 1214, so `vision`
fetches only its encoder. An older checkpoint passed with `-m` needs its own
encoder passed with `--vision`; the refusal says why a wrong one fails. A
target per old release is one `case` line each if it is ever needed.

## Risks / Trade-offs

- The 1214 encoder is not in the cache yet -> the mismatch refusal would stop
  the service if serve were synced before the download. Mitigation: the sync
  procedure downloads components first; the task order here is download,
  then code.
- An older language GGUF with the original encoder keeps working (the
  revisions match); with any other encoder it now refuses. Intended.

## Migration Plan

`./download.sh vision`, then the code. Rollback: revert the commit; the
original encoder is still linked in `gguf/` as long as nobody removes it.
