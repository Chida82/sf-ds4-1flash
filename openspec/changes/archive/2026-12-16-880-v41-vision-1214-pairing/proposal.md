# Proposal

## Why

Upstream moved from `2c2efba` to `f9d70f7` (40 commits). Six of them pair the
V4.1 vision encoder with its language checkpoint: `f966b23` (merged as
`c7a1aa4`), `9280e4e`, `66a8d7b`, `ff83efc`, `812770d`. Their reason, from
`9280e4e`: the 1214 release retrained the vision tower, so "its vision GGUF
pairs only with a 1214 language GGUF".

This child has served 1214 since the `9954874` sync with the encoder of the
original release:

- `gguf/DeepSeek-V4.1-Flash-1214-IQ2_XXS-Q2_K-imatrix.gguf` carries
  `general.source.revision` `8108c1f4...` (1214);
- `gguf/DeepSeek-V4.1-Flash-Vision.gguf` carries `df42c109...` (the first
  release);
- `deepseek4_vision_weights_bind` (`ds4.c`) accepts only `df42c109...`, so it
  admits the wrong encoder and would refuse the right one;
- `sfctl/sf-ds4-1flash.conf` passes the same file to the service.

Images therefore go through a tower the language model was not trained with.
Nothing fails: the shapes are identical in all three releases.

## What Changes

- `ds4.c`: the encoder's fixed revision goes. Engine open compares the
  encoder's `general.source.revision` with the language GGUF's and stops with
  upstream's message, "DeepSeek vision sidecar does not match the language
  checkpoint", when they differ (upstream `f966b23`).
- `download.sh vision` fetches `DeepSeek-V4.1-Flash-1214-Vision.gguf`
  (970555552 bytes), the encoder of the checkpoint `download.sh main` fetches
  (upstream `66a8d7b`). No targets for the 1017 and original encoders: this
  child's `main` is 1214 only.
- `sfctl/sf-ds4-1flash.conf`, `AGENTS.md`, `docs/MODELS.md`,
  `tests/vision-fixtures/glm53/README.md` and `tests/test_model_download.py`
  name the 1214 encoder.
- `AGENTS.md` gains the rule `812770d` writes for upstream's releases, in this
  child's terms: when `download.sh main` changes checkpoint, `vision` changes
  with it.
- `docs/upstream-prs.md`: the vision rows of the `870` table, and the
  `9954874` row no longer says the encoder is unchanged.
- Not reachable: `gguf-tools/deepseek41_metadata.py` and
  `deepseek41_vision.py` (`9280e4e`, `ff83efc`), which this child does not
  carry.

## Capabilities

### New Capabilities
- `vision-pairing`: which vision encoder a language checkpoint accepts, and
  where the encoder's name is written.

### Modified Capabilities
None.

## Impact

- Code: `ds4.c`, about 15 lines in `deepseek4_vision_weights_bind` and the
  `--vision` branch of `ds4_engine_open_internal`. Nothing runs without
  `--vision`.
- Model data: one 0.90 GiB download into the shared Hugging Face cache. The
  original encoder stays in the cache; the mismatch test uses it.
- Service: the conf names a new component. The serve worktree changes only
  through "sync sfctl" after the merge, with the owner's go.
- Output: text-only requests are untouched. Image requests change, since they
  read different encoder weights.
- Speed: none measured; no harness run and no parity run of its own (the
  default path is unchanged). The parity oracle runs once, with `890`.
