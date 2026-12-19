# Tasks

Rules for every task:
- Never commit or push: staging is allowed, a commit needs the owner's request.
- One model process at a time. After stopping one, wait 15 s for the lock.
- Never touch the serve worktree. "sync sfctl" happens after the merge, with the owner's go.
- A test passes when its output names what ran, not on the exit code alone.
- When a task says STOP, stop, write what you found in the task line, and report.
- After ticking a task, append its result to the same line (`Result: ...`).

## 1. Setup and evidence

- [x] 1.1 Worktree: `git worktree add .claude/worktrees/880 -b 880-v41-vision-1214-pairing main`, link `gguf/` and the default model as the other worktrees do. `make`, `make test`. Verify: pass lines counted here. Result: worktree `880` from `main` `f0fbe997`, `gguf/` and the model linked; `make` with no warning; `make test` rc 0 (env-check, sfctl, TP lines), `tests/test_model_download.py` 4 tests OK.
- [x] 1.2 Download (needs the owner's go: 0.90 GiB from Hugging Face into the shared cache): edit `download.sh` first (2.3), then `./download.sh vision`. Verify: `gguf/DeepSeek-V4.1-Flash-1214-Vision.gguf` exists, 970555552 bytes, `shasum -a 256` = `3e31d657b6c4a45ecabc46a836abaaa32b8ef0700e6d467f3f5de04ffe968ee8` (upstream `download_model.sh`), and its header carries revision `8108c1f4...`. STOP on a different hash. Result: fetched by `hf download` (owner's go), then `./download.sh vision` linked it: 970555552 bytes, sha256 `3e31d657...68ee8`, revision `8108c1f477ea...` = the model's.
- [x] 1.3 Before the code change, one run on `main`'s binary with today's pair (1214 + original encoder): `./sf-ds4-1flash --ssd-streaming --ctx 32768 --vision gguf/DeepSeek-V4.1-Flash-Vision.gguf` asking for the access code in `tests/vision-fixtures/glm53/text.png`. Record only whether the answer contains `MINT-731`. This is the cost of the mismatch, for the record. Result: `main` (`f0fbe997`) with the original encoder answers `MINT-731` too: on this fixture the mismatch costs nothing visible.

## 2. Code

- [x] 2.1 `ds4.c`, `deepseek4_vision_weights_bind`: remove the fixed `revision`; keep the architecture and variant checks and require a `general.source.revision` string. Verify: `git diff` against upstream `f966b23` at the site shows only this child's single-model folds. Result: fixed revision removed, variant and revision presence kept; upstream's comment kept word for word; no `v41` branch (one model).
- [x] 2.2 `ds4.c`, the `--vision` branch of `ds4_engine_open_internal` (before the `129264` token line): read both revisions with `model_get_string`, compare, `ds4_die` with upstream's message on a difference. Use the string-equality helper this tree already has (`grep -n 'ds4_str_eq\|ds4_streq' ds4.c`). Verify: `make` with no new warning. Result: upstream's block from `f966b23` with `ds4_str_eq`, before the `129264` line; `make` with no warning.
- [x] 2.3 `download.sh`: `vision) FILE="DeepSeek-V4.1-Flash-1214-Vision.gguf"`, and the usage line. `tests/test_model_download.py`: the `VISION` name. Verify: `make test` lines for the download test. Result: `download.sh` and `VISION` in the test name the 1214 file; 4 tests OK.
- [x] 2.4 `sfctl/sf-ds4-1flash.conf`: `SF_COMPONENTS` and `SF_ARGS` name the 1214 encoder. Verify: `tests/test_sfctl.sh` pass line. Result: both names in the conf; `sfctl tests passed`.

## 3. Tests

- [x] 3.1 Matching pair: `./sf-ds4-1flash --inspect -m deepseek-v4.1-flash.gguf --vision gguf/DeepSeek-V4.1-Flash-1214-Vision.gguf`. Verify: exit 0, the encoder's summary line quoted. Result: exit 0, the model summary printed (q2_k 55.37 GiB, iq2_xxs 87.01 GiB, i8 188.83 GiB).
- [x] 3.2 Mismatch: the same with `gguf/DeepSeek-V4.1-Flash-Vision.gguf`. Verify: exit nonzero and the message quoted. STOP if it loads. Result: exit 1, `ds4: DeepSeek vision sidecar does not match the language checkpoint`.
- [x] 3.3 The fixture with the matching pair, SSD streaming, as 1.3. Verify: the answer contains `MINT-731`. STOP if not. Result: `MINT-731` in the answer (image 1000x800, 480 image tokens).
- [x] 3.4 The vision tests `make help` lists (model-backed), with the 1214 encoder. Verify: their pass lines. Result: no make target exists; the server tests in `tests/vision-fixtures/glm53/README.md` against a 1214 server: `test_server_vision_cache.py` PASS (image appends, invalidation, tool calls, concurrent sessions, thinking replay), `test_server_vision_live_state.py --section eviction` PASS with `--batched-session 4` (a first run without it failed as the docstring says it must), `--section tool-409` PASS. `test_server_vision_agent.py` not run: it needs the external pi agent.

## 4. Docs and record

- [x] 4.1 `AGENTS.md` (Identity row; one sentence: when `download.sh main` changes checkpoint, `vision` changes with it, and engine open refuses a mismatch), `docs/MODELS.md`, `tests/vision-fixtures/glm53/README.md`. Result: Identity row, `docs/MODELS.md` (the refusal), fixtures README.
- [x] 4.2 `docs/upstream-prs.md`: the vision rows of the `870` table become `adopt -> 880` (converters not reachable). The `9954874` row: the encoder sentence corrected. Result: the `9954874` row corrected here; the vision rows of the `2c2efba..f9d70f7` table say `adopt -> 880` in `870`'s branch.
- [x] 4.3 Report to the owner: the 1.3 and 3.3 answers side by side. Nothing committed. The final checks (model-backed suite, parity oracle) run once, after `890`. Result: reported 2026-12-16; the final suite runs after `890`.
