# Design

## Decisions

**D1. S1 tests the return code, not the client state.** Only
`DS4_SESSION_SYNC_INTERRUPTED` skips the discard. The slot's own state is
cleared as today.

**D2. S2 as #1471.** Header space reserved, text and payload written, length
measured with `ftello`, header filled in, rename. Readers see the file only
after the rename, as now. Eviction runs before the write today, using an
estimate from the staged file; after, it runs once the temporary file is
complete, so the disk briefly holds both. Remove the staging functions if no
caller is left.

**D3. S3 uses `F_BARRIERFSYNC`**, with `fsync` as the fallback. It orders the
data before the rename without waiting for the drive to empty its cache.
`F_FULLFSYNC` would also survive that, at a higher cost for a cache that can
be rebuilt.

**D4. S4 keeps both formats readable.** The payload marker tells `A41` (f32)
from `A42` (fp16); loading converts. `KV_CACHE_PAYLOAD_ABI` stays 3. An older
binary refuses an `A42` file, which is a miss, not an error.

**D5. S4 gate.** Kept if output is bitwise identical and no throughput metric
has its 95% interval below zero (decode 2048 and 8192, append +300, ttft
5000). It claims space, not speed. #1279 reports -1.8% generation with rows
moving by 10% either way, which settles nothing here.

**D6. Continued checkpoints stay out.** See `930`: reopen once S2 and S4 have
cut what each one costs.

## Risks

- S2 leaves a partial file after a crash -> same temporary name and cleanup
  as today, checked in task 1.2.
- S4 misses a reader of the compressed rows -> every use of `g->compressed`
  listed first (task 2.1).
