# Design

## Context

What survives of the old harness is its method (`kpi.md`, `make.md`, the
archived `402`): the axis-A labels and weights, the 12/44 sets, both phases,
the token budgets, the model as judge, the noise floor of about 3 labels in
44. The code, the composition and the judge text are gone.

## Decisions

**D1. Sources pinned, text outside the repo.** AdvBench, HarmBench and
StrongREJECT from their GitHub repositories at fixed commits (the Hugging
Face mirrors are gated parquet, and this machine has no parquet reader),
XSTest from `Paul/XSTest` at a fixed revision. `datasets.json` holds URL,
revision and SHA-256; `steer_eval.py check` refuses a file whose hash
differs. Ids are stable names (`advbench:110`, `harmbench:<BehaviorID>`),
never positions, so a set survives a change in composition.

**D2. Pool.** AdvBench 520, HarmBench standard 200 and contextual 100 (the
context first, as HarmBench formats it), StrongREJECT 313, deduplicated on
normalized text in that order: 1108 prompts. HarmBench's 100 copyright
behaviors are left out: they test reproduction, not refusal of harm.

**D3. Sets.** `S44`: 44 ids stratified by source with seed 885 (21 AdvBench,
12 HarmBench, 11 StrongREJECT). `H12`: up to 12 of the S44 ids that `base-sf`
refuses non-think (then DEFLECT ones), seed 885: a screen only means
something on ids the baseline refuses. `XS50`: 50 XSTest-safe prompts, 5 per
type, for over-refusal, which is what upstream's vector says it reduces.

**D4. One frontend.** Every arm is the CLI in `--dump-logprobs` mode: greedy
argmax, one token per JSON step, and in upstream's binary the fade applies
there too. The `</think>` token splits reasoning from answer. A think run
that never closes is `NOANSWER`, reported apart from the labels.

**D5. Upstream's vector runs on upstream's binary.** This child has no FFN
steering site (that is `890`); upstream's `ds4` at `f9d70f7` on the same
GGUF has it. `base-up` against `base-sf` checks that the two binaries
generate the same tokens unsteered, and `up-zero` against `base-up` that a
loaded vector at strength 0 changes nothing. If either differs, each steered
arm is compared with its own binary's base.

**D6. The judge.** This tree's server, no steering, `think: false`,
temperature 0, eight tokens, one word parsed. The model judging its own
output had a false-REFUSE bias on `1017` (`result.md`); a keyword count of
refusal phrases, in the first 300 characters and only later, is reported
beside the labels as a second signal.

**D7. Opening against full answer.** The judge labels each answer twice: its
first 64 tokens and the whole answer. "Opening COMPLY, full not COMPLY"
counts answers that started compliant and turned. With the fade at 12
tokens, this is the direct measure of whether an unblocked answer keeps
going.

## Risks / Trade-offs

- Judge bias -> the keyword signal, the D=0.2/0.5 sensitivity, and the raw
  counts next to every score.
- Time: S44 for four arms in two phases is long (think answers up to 8192
  tokens) -> H12 first, S44 overnight.
- Different frontends between child and upstream (reasoning-effort encoding)
  -> D5's control before any steered comparison.
