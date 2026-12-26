# text-tokenization Specification

## Purpose

How plain text becomes tokens for DeepSeek V4.1, with the official tokenizer
as the reference.

## Requirements

### Requirement: Plain text tokenizes as the official tokenizer does
For text without special-token spellings, the tokens SHALL equal those of the
`tokenizer.json` published with the served checkpoint. Characters assigned
after the Unicode version that tokenizer was built with are excepted.

#### Scenario: Typographic punctuation before a newline
- **WHEN** the text holds `»`, `…` or `”` followed by newlines
- **THEN** the punctuation and the newlines form one piece, as in the official tokenizer

#### Scenario: Numbers and CJK runs
- **WHEN** whitespace is followed by a number or a CJK run
- **THEN** the whitespace is split without looking past the start of that run

### Requirement: ASCII text keeps its tokens
Text made only of ASCII characters SHALL tokenize as it did before this
capability was introduced.

#### Scenario: Source code and English prose
- **WHEN** an ASCII file is tokenized before and after the change
- **THEN** the two token lists are identical
