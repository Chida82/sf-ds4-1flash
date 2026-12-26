# Design

## Decisions

**D1. Take #1346's structure, not its files.** The PR extends
`ds4_qwen4_unicode.inc`, deleted here. The child gets one file with the five
classes the split needs, generated ranges unchanged, and no Qwen name in it.

**D2. The official tokenizer is the oracle, not upstream.** The vectors come
from the official `tokenizer.json`. The V4.1 1214 pre-tokenizer uses the same
three expressions the PR implements (read on 2026-12-24).

**D3. Special tokens are out of scope.** `special_token_at` and the literal
ranges of `510` run before the split and do not change.

**D4. KV payload ABI unchanged.** A stored checkpoint is a token list plus its
state, consistent with itself. A conversation resumed from one keeps its old
tokens and continues with new ones, which is what the model saw anyway.

**D5. Perf segments.** The change compares nothing across the cut: `ab_bench`
pairs that span it need `--output-change`, and the next performance change
starts a new segment.

## Risks

- A character class wrong for one script -> the vectors cover CJK, kana,
  marks, numbers, symbols; a corpus check adds whole files.
- Slower tokenization -> class lookup is a binary search on non-ASCII only;
  measured on the bench text (task 2.3).
- Upstream merges a different fix -> the oracle decides, not the diff.
