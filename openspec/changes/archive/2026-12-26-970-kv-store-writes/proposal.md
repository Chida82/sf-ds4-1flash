# Proposal

## Why

The disk KV cache saves a session's state so a conversation does not have to
be prefilled again. Four problems, all present in this tree:

1. **A client that disconnects during prefill deletes a good checkpoint.**
   Any nonzero result of the sync discards the file the request resumed from,
   a cancellation included (#1410).
2. **Every checkpoint is written twice**, first to `/tmp`, then copied to the
   cache directory (#1471). In the service, 18.0 GiB of checkpoints meant
   about 36 GiB written; the largest, 1.5 GiB, took 0.63 s.
3. **Nothing forces the data out before the rename** (#1358). After a kernel
   panic or a power loss the file can exist with missing data, and the rows
   have no checksum: the session would resume from wrong state.
4. **Compressed rows take twice the space they need.** They hold FP4 values
   with a block scale, exact in 16-bit floats, and are kept in 32 (#1279).
   They are 5120 of the 6404 bytes a token costs.

## What Changes

- S1: a cancelled prefill keeps the checkpoint. Real failures still discard.
- S2: the checkpoint is written once, in the cache directory.
- S3: a write barrier before the rename.
- S4, gated: compressed rows in fp16, in memory and on disk. A checkpoint
  shrinks by 40% (1511 -> about 910 MiB at 245K tokens) and the 256K context
  of the service by 640 MiB. Old checkpoints still load.

S4 stores the same values exactly. It is not a quantization of the cache, but
the rule is close enough that the owner should confirm it.

## Capabilities

### New Capabilities
- `kv-store`: what a disk checkpoint guarantees and what writing it costs.

### Modified Capabilities
None.

## Impact

- Code: S1-S3 `ds4_server.c`, `ds4_kvstore.c`, `ds4.c` (S2 removes more than
  it adds). S4 `ds4.c`, `ds4_metal.m`, about 130 lines.
- S1-S3 do not touch the compute path. S4 does and follows the full rule:
  bitwise output and an A/B.
