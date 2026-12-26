# Design

## Method

Read on 2026-12-24, without a GPU: the four commits in full; the list of PRs
updated since 2026-09-26, other models and backends removed by title; the
diffs or descriptions of 85 of them. A defect counts as present here only
when its site was found in this tree. Measurements quoted from a PR are the
author's, not this machine's, unless stated.

Service figures come from the log and from the 48-byte headers of the 680
checkpoints of the sfctl service (2026-12-15..24); no content was read.

## `3ac9b79..dd23541`

| Commit | Subject | Verdict |
|---|---|---|
| `84641a1` | min-p 0.05 by default for Mistral 5 Nano and Flash | not managed; V4.1 already defaults to 0.05 (`DS4_DEFAULT_MIN_P`) |
| `746d9fc` | invalidate Mistral 5 CUDA decode graphs | not reachable (CUDA) |
| `9d66991` | Mistral image attention in one head per GPU block | not reachable (CUDA, ROCm) |
| `dd23541` | stop on invalid image embeddings or unusable logits | idea -> `950`: reject non-finite image rows. The logits half is not taken: no such failure is known here |

## Taken

| PR | Head | Verdict | Evidence in this tree |
|---|---|---|---|
| #1346 | `8461f5b` | adopt -> `940` | `joyai_letter_like_at` returns true for every non-ASCII character; tokens differ from the official tokenizer, and match it with the fix (measured) |
| #1274 | `dbc251a` | adopt -> `950` | `glm53_vision_dispatch_attention` dispatches the scalar kernel |
| #1446 | `f98b224` | adopt -> `950` | `append_rendered_suffix_to_live_session` calls the text-only sync |
| #1322 | `15b7216` | adopt -> `950` | the evict store is under `!multimodal` |
| #1442 | `02d51b2` | adopt, adapted -> `950` | the eight markers are missing from `special_token_at`; ids 129271-129278 in the official 1214 tokenizer |
| #1175 | `4e113c7` | adopt, adapted -> `960` | the tool-output tiers of `slot_probe_reuse_locked` check only call ids |
| #1417 | `9da7404` | adopt -> `960` | `anthropic_stop_reason("error")` is `end_turn` |
| #1161 | `88c1c83` | adopt -> `960` | `"stop_sequence":null` is a constant |
| #1162 | `15852d8` | adopt -> `960` | `"reason":"max_tokens"` in both Responses paths |
| #1410 | `2aee024` | adopt -> `970` | any nonzero sync, a cancellation included, reaches `kv_cache_discard_failed_disk_entry` |
| #1471 | `2ead801` | adopt -> `970` | the payload is staged in `/tmp` and copied |
| #1358 | `dcf77c4` | adopt -> `970` | no `fsync` before the `rename` |
| #1279 | `7be4ead` | candidate -> `970` S4, gated | compressed rows are saved as f32: 5120 of 6404 bytes per token |
| #1469 | `ec14154` | candidate -> `980`, gated | the default request (top-k off, top-p 1, min-p 0.05) takes the path it speeds up |

## Not taken: performance

| PR | Reason |
|---|---|
| #1489 (cached experts behind the router, +12-19% on M5 Max) | covered: it removes the readback idle of upstream's path. Here `132`/`210` removed it, `680` measured what is left on all-hit layers (gaps under 10 us are 0.3% of decode), and `920` handles misses; its miss path also gives up `920`'s progressive dispatch |
| #1490 (256-token appends and tails) | already here: `770`, `850` |
| #1321 (cache seeded from a hotlist) | speeds up the first tokens of a cold cache; steady state decides here |
| #1384, #1385, #1387, #1388 | `history: chip` (gated on M3 Ultra), and prefill compute hides behind SSD reads (rejected ideas, `80`) |
| #1383 (packed candidate masks) | `history: long`: about 0.5 GiB at 128K, speed unchanged |
| #1282 (4-bit compressed rows) | after #1279, if that is kept: a second format and new kernels |
| #1286, #1290 | `history: verify`: 2-8 row batches, in practice DSpark |
| #1425, #1378, #1379, #1299 | speculative decoding, not in this child |
| #1272 (exact decoder suffix) | `drop: output`: differs from upstream and prefill 3-9% slower than today's suffix |
| #1241, #1269, #1150, #1331 | not reachable from V4.1 in streaming Q2 |
| #1347 (keep-alive every 250 ms) | `history: resident`: measured with 205 GB of resident views |
| #1422 (NEON top-k) | requests here do not set top-k; reopen with a client that does |
| #1237, #1291, #1293, #1382 | other weights or approximate inference |

## Not taken: server

| PR | Reason |
|---|---|
| #1281 (disk hit hidden by a short live prefix) | `open`: the code has the case, the service log has none in 880 misses |
| #1345 + #1342, #1340, #1280, #903, #1392 (continued checkpoints) | `open`: they are in effect never written here (3 of 680), but what they protect against is a crash inside a long prompt, and each costs up to 1.5 GiB of SSD writes. Reopen after `970` |
| #1449, #1089, #1283 (parent frontier, rewind) | `open` / `drop: output`: #1089 as already recorded; #1449 is 1800 lines and the log shows no miss with 90% of a long live prefix in common |
| #1170 (protect the checkpoint about to load) | `open`: needs a full disk cache; the service holds 18 of 32 GiB |
| #1343, #1344, #1416, #1221 (image conversations on disk) | `open`: after `950`; the visible tiers already compare images |
| #1319 (`--loop-guard`) | `open`, owner's decision: opt-in, masks tokens and injects a closing sentence. The observed loops came from steering and `419`/`420` fixed their cause |
| #1284, #197, #1159 | already here: `510` |
| #1355, #1163 | covered by `520` (markers by token id) and by the tool-call repair; not reproduced |
| #815, #1226 | already here: `501` |
| #1361 | already here in another form: `610` |
| #785 | does not reproduce: on macOS 27.3 `poll` reports `POLLIN` after a clean FIN (tested) |
| #1134 | already here: `render_deepseek41_chat_ordered` keeps system messages in place |
| #1216, #1219 | speed only: 680 checkpoints and prompts of this size cost milliseconds; `142d95b` already removed the quadratic merge |
| #1479, #1483, #1357, #1112, #1139, #1145 | hardening against hostile input; `open`, outside this review's aim (quality, speed) |
| #1458, #1131, #1374, #1408, #1478 | API or eval additions without a quality or speed effect |

Every other PR in the window is another model, CUDA, ROCm, Vulkan, the agent,
or documentation.
