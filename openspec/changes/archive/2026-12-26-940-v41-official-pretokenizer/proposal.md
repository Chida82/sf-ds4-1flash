# Proposal

## Why

The pre-tokenizer cuts text into pieces before the BPE merges. Here it
treats every non-ASCII character as a letter (`joyai_letter_like_at`), so
typographic punctuation (`« » “ ” … — §`) is cut in the wrong place. The
model then reads token sequences the official tokenizer never produces.

Measured on 2026-12-24, on the CPU, against `tokenizer.json` of
`deepseek-ai/DeepSeek-V4.1-Flash-1214`:

| Text | Tokens here | Official | Equal |
|---|---:|---:|---|
| ASCII prose, C code, `README.md` | | | yes |
| Italian, typographic quotes (5 lines) | 97 | 92 | no |
| English, curly quotes and dashes (2 lines) | 36 | 35 | no |
| `docs/upstream-prs.md` | 27997 | 27930 | no |
| `speed-bench/promessi_sposi.txt` | 419509 | 417059 | no |

With upstream PR #1346 (`8461f5b`) applied to a scratch copy, all of them
equal the official tokenizer. Examples: `»` + `\n\n` becomes `»\n\n`;
`…` + `\n` becomes `…\n`; ` (` + `§` becomes ` (§`.

## What Changes

- `bpe_tokenize_text` follows the three splits of the official tokenizer:
  numbers, CJK and kana runs, then the main expression with Unicode classes.
- A table of Unicode ranges (letters, marks, numbers, spaces, punctuation and
  symbols), taken from upstream, cut to the classes used.
- A model-less test with the PR's 241 vectors from the official tokenizer.

**Output changes**, by design, for prompts with non-ASCII punctuation,
symbols or numbers, and only for those. This is an exception to the "output
never changes" rule and needs the owner's yes before work starts.

## Capabilities

### New Capabilities
- `text-tokenization`: how plain text becomes tokens, checked against the
  official tokenizer.

### Modified Capabilities
None.

## Impact

- Code: `ds4.c` (about 180 lines, 70 removed), one table file, one test.
- Speed: no kernel or schedule touched. `promessi_sposi.txt`, the bench
  prompt, gets 0.6% fewer tokens, so a figure measured before is not at the
  same text position as one measured after.
- Parity: `tests/parity_prompts.txt` is judged against upstream, which does
  not have the fix until #1346 merges.
- Disk KV: old checkpoints stay valid. They store their own tokens.
