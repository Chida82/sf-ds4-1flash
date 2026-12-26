# Tasks

Rules: never commit or push without the owner's request; timing runs wait for
the owner's go; one model process at a time.

## 1. Fixes (S1-S4)

- [x] 1.1 S1: check in the encode path, exponent-bit test, unit test with one NaN and one infinity. Verify: both refused, a normal image accepted. Result: `f32_all_finite`, tested; branch `sf/950-image-requests`.
- [x] 1.2 S2: pass the request to `append_rendered_suffix_to_live_session` and use the multimodal sync. Verify: server test on the images passed. Result: passes, and fails with the image sync removed.
- [x] 1.3 S3: read how the store treats a session with images (D3), written here; then port #1322. Verify: its test, plus a session with images refused. Result: tests in `tests/test_server_text_encoding.c`.
- [x] 1.4 S4: the eight ids looked up as optional; allowed only in assistant content. Verify: model-less test for assistant, user and tool messages. Result: ids checked on the real vocabulary; the test fails with the marker handling removed.
- [x] 1.5 `make test`, `make cpu`. Verify: test names in the output. So far without a GPU: `make`, `make cpu`, server, text encoding, session state, images, sampling. The Metal entries are left. 2026-12-25, GPU: full `make test` passes on the branch and on all branches merged.

## 2. Encoder (S5)

- [x] 2.1 Owner's yes to the embedding change. Without it, skip section 2. Adopted 2026-12-25.
- [x] 2.2 Port #1274's kernel and its test; remove the scalar kernel if unused. Verify: the PR's row counts, relative RMS written here. Ported on branch `sf/950-vision-attention`, separate so it can be dropped. The pipeline compiles (28672 of 32768 bytes of threadgroup memory); the numeric test has not been dispatched. 2026-12-25, GPU: rms at most 1e-6 on rows 1 to 777.
- [x] 2.3 Largest absolute activation per layer on the fixture images and one 4K screenshot (temporary probe). Verify: margin to 65504 written here; above half of it, add #1440. 2026-12-25, GPU: largest query, key or value 13.75 over six images, 3840x2160 included; #1440 not needed.

## 3. Model-backed

- [x] 3.1 Fixture images before and after: answers and encoder time. Verify: D5. 2026-12-25, GPU: encoder 2.0x to 5.4x faster; four of five answers identical, one reworded, which the old kernel also does under a 5e-7 perturbation. Embeddings move 1.2-3.1%, the same as under that perturbation.
- [ ] 3.2 Server sequence: text chat, image request, chat again; image request with a malformed tool call. Verify: cache source and tokens evaluated in the log. 2026-12-25, GPU: chat, image, chat: 11 tokens evaluated instead of 1800. The malformed tool call after an image was tested only without the model.
- [x] 3.3 A text-only prompt, bitwise before and after. 2026-12-25, GPU: the text requests of the server script give the same answers as `main`.

## 4. Record

- [x] 4.1 `docs/upstream-prs.md` lines, `AGENTS.md` (names that lie: the vision kernel), encoder time in `perf-record.md`. Result: `AGENTS.md` on the branch, the rest on `sync/dd23541`.
- [x] 4.2 Report to the owner.
