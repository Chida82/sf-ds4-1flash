# Tasks

Rules: never commit or push without the owner's request.

## 1. Gate

- [x] 1.1 Capture the scores of 256 sampled tokens from four prompts (one model run), then time today's sampler and #1469's on the CPU. Verify: medians here, at temperature 1 and 2. STOP below D1's limit and record the figures. Synthetic scores only: 560 to 54 us per token at temperature 1 and 2, 710 to 419 at 8. Real scores need the model. 2026-12-25, GPU: 256 rows of one decode, not four prompts: 487 to 53 us at temperature 1 and 2.

## 2. Code

- [x] 2.1 Port to `sample_full_vocab`. Verify: `make`, `make cpu`, no new warning. Result: branch `sf/980-sparse-min-p`; both build without warnings.
- [x] 2.2 Test against the scalar path: the spec's scenario, 10000 random rows. Verify: count line in `make test`. Result: 10000 rows, 0 differ; two mutations are caught.

## 3. Check and record

- [x] 3.1 Sampled generation with a fixed seed, 512 tokens, before and after. Verify: same text. 2026-12-25, GPU: same text.
- [x] 3.2 `docs/upstream-prs.md`; `perf-record.md` with the CPU figures. Result: on `sync/dd23541`.
- [x] 3.3 Report to the owner.
