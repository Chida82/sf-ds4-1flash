# Proposal

Follows `870-v41-upstream-f9d70f7-comparison`, which writes the verdict table
of the range; this change fills its steering rows.

## Why

Upstream now steers V4.1 itself. Five commits of `2c2efba..f9d70f7`:

- `dd8d342`: `--dir-steering-file` works on V4.1 on one GPU, SSD streaming
  included. The direction is projected out of each of the four post-FFN
  residual streams, at the same point in decode, layer-major prefill and the
  batched step. The startup refusal this child quotes word for word is gone
  from upstream. The same commit captures the post-FFN activations, so
  `dir-steering/tools/build_direction.py` builds a V4.1 direction.
- `b9ff4b1`: `--inject TEXT` opens every reply with a given text, in one-shot
  and interactive runs.
- `861af30`: `--dir-steering-fade N` lowers the FFN strength linearly to zero
  over the first N generated tokens of each reply.
- `17fe560`, `f9d70f7`: the docs, and a ready-made 1214 vector published next
  to the GGUFs (`steering/v41-flash-1214.f32`, 819200 bytes).

This child steers V4.1 only through a profile, at another site: the weighted
HC attention-input fold (`401`). Its CLI keeps upstream's raw options and
refuses them with upstream's old message. That message no longer exists
upstream, so "upstream's refusal, word for word" now describes nothing.

Taking the commits restores the rule the refusal stood for: the raw options
behave as upstream's. They are off by default and run on this machine.
They also give two things the profile path does not have: a reply opening,
and a vector upstream built for 1214 that can be measured against this
child's own.

## What Changes

- `ds4.c`: the V4.1 graph gets upstream's FFN site (`ds41_after_ffn`), loaded
  at session creation from a raw `--dir-steering-file`. The startup check
  admits the file on single-box Metal; an attention scale or TP is refused
  with upstream's message "V4.1 supports FFN steering on a single GPU only".
  The general refusal takes upstream's new text.
- Live FFN strength is per session (`/steer`), as upstream. With no raw
  vector loaded a nonzero value is still an error.
- A raw vector and a profile stay mutually exclusive (the existing error).
- `ds4_cli.c`, `ds4_help.c`: `--inject` and `--dir-steering-fade`, without
  the speculative-decoding lines, which this child does not have.
- Capture: `graph_dump_last_ffn` and the `deepseek-v4.1-flash` profile of
  `build_direction.py` with `--ssd-streaming`; `run_sweep.py`'s fade option.
- The server and the eval are unchanged: no raw steering options (`620`).
- Docs: `dir-steering/README.md`, `README.md`, `AGENTS.md`,
  `tests/parity_prompts.txt` (its comment explains the refusal).
- Optional, measurement only: upstream's 1214 vector on the screening ids,
  against the `sf-ds4-1flash-candor` profile.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `directional-steering`: a raw direction file is admitted for the FFN site
  on single-box Metal; the CLI gains a reply opening and a per-reply fade.

## Impact

- Code: `ds4.c` about 130 lines (the Qwen refactor half of `dd8d342` is not
  here), `ds4_cli.c` about 80, `ds4_help.c`, the two Python tools.
- Output: unchanged without the options. With a file at scale 0, or with a
  zero row for a layer, the layer is skipped: bitwise the unsteered model.
- Speed: one float compare per layer when off. Opt-in, so no harness run and
  no parity run of its own.
- Persistence: a session with a raw vector loaded counts as steered for the
  payload and snapshot refusal.
- Tests: upstream's `tests/test_deepseek41_steering.py`, the `--inject` lines
  of `tests/test_deepseek41_cli.c`, and a model-backed bitwise check of the
  off state.
