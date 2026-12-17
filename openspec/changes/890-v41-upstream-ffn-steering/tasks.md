# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Steering runs: never read prompts or completions. Counts and regex only.
- A test passes when its output names what ran, not on the exit code alone.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Setup

- [ ] 1.1 Worktree: `git worktree add .claude/worktrees/890 -b 890-v41-upstream-ffn-steering <880 branch or main>`, link `gguf/` and the default model. `make`, `make test`. Verify: pass lines counted here.
- [ ] 1.2 Read before editing: `ds41_steering_profile_open` (what it writes into `directional_steering_file{,2}`), the predicate behind the payload and snapshot refusal, and every per-row caller of `ds41_graph_after_moe` against `DS41_PREFILL_ROWS`. Write the three findings here. STOP if a profile leaves `steering_profile_path` unset.

## 2. FFN site (`dd8d342`)

- [ ] 2.1 `ds4.c`: `graph_load_steering` and `graph_dump_last_ffn` as upstream (the Qwen callers are not here), graph fields `steer_dirs`, `steer_ffn_scale`, `steer_layer[]`, `dump_prompt_rows`, freed in `ds41_graph_free`.
- [ ] 2.2 `ds41_after_ffn` at the three places of `design.md`. Verify: `git diff` against upstream at each site shows only this child's differences.
- [ ] 2.3 Engine open: the support check admits a raw file; the general refusal takes upstream's new text; the FFN-only refusal added. Session creation loads the vector only without a profile, and adds its bytes to `allocation_bytes`.
- [ ] 2.4 `ds4_session_directional_steering_ffn` and `ds4_session_set_directional_steering_ffn`: the graph's scale when a raw vector is loaded, the `401` error otherwise. `/steer` help line in `ds4_cli.c`.
- [ ] 2.5 The persistence predicate includes a loaded raw vector.
- [ ] 2.6 `make`, `make test`, `make env-check`. Verify: pass lines; no new `DS4_*` name unclassified.

## 3. CLI (`b9ff4b1`, `861af30`)

- [ ] 3.1 `--inject`: `ds4_cli.c`, `ds4_help.c`, the lines of `tests/test_deepseek41_cli.c`. Verify: the CLI test's pass line.
- [ ] 3.2 `--dir-steering-fade`: `eval_generated` and its callers, the restore after a chat turn, the "requires --dir-steering-file" check, `ds4_help.c`. The two speculative hunks are skipped.
- [ ] 3.3 `dir-steering/tools/build_direction.py` (profile `deepseek-v4.1-flash`, `--ssd-streaming`, without the ROCm env line) and `run_sweep.py` (fade).

## 4. Tests (model-backed)

- [ ] 4.1 Off state: a zero-scale run against a run with no option, bitwise (logits, Engram history, KV), in decode and after a sweep. Extend `make test-deepseek41-steering-session` or the graph test; whichever already compares two sessions. Prove it can fail: a hook that ignores the zero scale must turn it red, then revert. Verify: pass line, and the red run's line.
- [ ] 4.2 A nonzero scale changes the logits, and two schedules that are bitwise equal unsteered stay equal steered (`check_schedule_switch` with a vector, one frontier above 256 rows). STOP on a difference: the site is not the same in sweep and decode.
- [ ] 4.3 Upstream's `tests/test_deepseek41_steering.py` with this child's binary name and `--ssd-streaming`. Verify: its pass lines.
- [ ] 4.4 `--inject` with `--think` under the `sf-ds4-1flash-candor` profile: the think-gated slot is active after the opening (numeric trace only). `make test-deepseek41-steering-session` still passes.
- [ ] 4.5 Refusals, each quoted: attention scale with a raw file; raw file with a profile; fade without a file; snapshot with a raw vector loaded; server and eval reject the raw options (exit 2).

## 5. Upstream's 1214 vector (optional; needs the owner's go)

The steering evaluation harness (`eval/`: runner, judge, prompt sets, manifests) was never tracked and was deleted on 2026-10-28; the candor numbers in `com-steering/result.md` are `1017` results and no manifest is left to reuse. Group 5 therefore starts by rebuilding a harness, and its comparison needs the candor profile and the unsteered model run on `1214` too.

- [ ] 5.1 `hf download antirez/deepseek-v4.1-flash-gguf steering/v41-flash-1214.f32` into a scratch directory (819200 bytes). Not added to the repository.
- [ ] 5.2 A minimal harness in the scratchpad: the screening ids, greedy, think and non-think, counts C/D/R by the scoring rule of `com-steering/result.md`, fully refused ids listed. Never read prompts or completions.
- [ ] 5.3 Three arms on `1214`: unsteered, `sf-ds4-1flash-candor`, upstream's vector at 0.65 with fade 12 (non-think) and 32 (think), without `--inject` (an opening is a separate intervention). Counts written here.

## 6. Docs and record

- [ ] 6.1 `dir-steering/README.md`: the two admissions (the table of `design.md`), the raw options as upstream documents them with this child's binary and `./download.sh`-style paths, the opening and the fade. `README.md`, `AGENTS.md` (Identity steering row), `tests/parity_prompts.txt` (the comment on the refusal).
- [ ] 6.2 `docs/upstream-prs.md`: `dd8d342`, `b9ff4b1`, `861af30` -> `adopt -> 890`; `17fe560`, `f9d70f7` docs. Group 5's counts if it ran.
- [ ] 6.3 Final checks, once for the stack (`840`, `880`, `890`): `make test`, the model-backed list of `AGENTS.md`, then after the merge the parity oracle from the StarForge checkout, `SF_PARITY_FLAGS=--ssd-streaming tools/parity-check.sh sf-ds4-1flash`. STOP if red.
- [ ] 6.4 Report to the owner. Nothing committed.
