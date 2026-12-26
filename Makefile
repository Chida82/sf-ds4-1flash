ifneq ($(shell uname -s),Darwin)
$(error sf-ds4-1flash builds on macOS only)
endif

# sf: child identity (SPEC.md §E). Everything else below is upstream's.
BIN ?= sf-ds4-1flash
SF_DEFS := -DSF_DEFAULT_MODEL='"deepseek-v4.1-flash.gguf"' -DSF_DEFAULT_PORT=8002 \
           -DSF_HOME='".sf/ds4-1flash"' -DSF_LOCK_FILE='"/tmp/sf-ds4-1flash.lock"'

CC ?= cc
NATIVE_CPU_FLAG ?= -mcpu=native
SAMPLING_TEST := tests/test_sampling

DEBUG_FLAGS ?= -g
CFLAGS ?= -O3 -ffast-math $(DEBUG_FLAGS) $(NATIVE_CPU_FLAG) -Wall -Wextra -std=c99
OBJCFLAGS ?= -O3 -ffast-math $(DEBUG_FLAGS) $(NATIVE_CPU_FLAG) -Wall -Wextra -fobjc-arc
QUALITY_CFLAGS ?= -O3 $(DEBUG_FLAGS) $(NATIVE_CPU_FLAG) -Wall -Wextra -std=c11
CFLAGS += $(SF_DEFS)
OBJCFLAGS += $(SF_DEFS)

LDLIBS ?= -lm -pthread
METAL_SRCS := $(wildcard metal/*.metal)
DS4_TEST_MODEL ?= deepseek-v4.1-flash.gguf

METAL_LDLIBS := $(LDLIBS) -framework Foundation -framework Metal
CORE_OBJS = ds4.o ds4_image.o ds4_distributed.o ds4_tp.o ds4_ssd.o ds4_metal.o ds4_engram.o
CPU_CORE_OBJS = ds4_cpu.o ds4_image.o ds4_distributed.o ds4_tp.o ds4_ssd.o

.PHONY: all help clean cpu test test-metal-session-batch

.PHONY: metal-decode-schedule-bench metal-prefill-variant-bench session-concurrency-bench check-mxfp4-half-lut
.PHONY: test-metal-moe-prefill test-metal-dense-mpp test-v41-indexer-score

all: $(BIN) $(BIN)-server $(BIN)-bench $(BIN)-eval

help:
	@echo "sf-ds4-1flash build targets:"
	@echo "  make              Build the four Metal binaries ($(BIN), -server, -bench, -eval)"
	@echo "  make cpu          Build the four CPU-reference binaries ($(BIN)-cpu*)"
	@echo "  make test         Build and run the model-less tests (env-check first)"
	@echo "  make env-check    Check that ds4_env.def classifies every DS4_* name the sources read"
	@echo "  make metal-decode-schedule-bench  Build the balanced Metal decode schedule benchmark"
	@echo "  make session-concurrency-bench    Build the concurrency x context serving benchmark"
	@echo "  make metal-prefill-variant-bench  Build the balanced Metal prefill variant benchmark"
	@echo "  make check-mxfp4-half-lut  Verify the checked-in MXFP4 half LUT matches the generator"
	@echo "  make test-mxfp4-metal  Check the MXFP4 half LUT, then run Metal MXFP4 exactness tests"
	@echo "  make test-deepseek41-metal  Run the DeepSeek V4.1 Metal kernel tests"
	@echo "  make test-deepseek41-decode-switch SWITCH=VAR  Decode bitwise with and without a switch"
	@echo "  make test-v41-ssd-pairs  Progressive expert dispatch against its switch, bitwise (920)"
	@echo "  make test-deepseek41-steering-session  Steering off with a profile loaded == no profile, bitwise"
	@echo "  make test-deepseek41-last-tile-pass  Partial tile after 8192 rows in the same SSD pass == two passes"
	@echo "  make test-deepseek41-row-tail  32-255-row tail inside the sweep == token by token after it"
	@echo "  make test-deepseek41-selective-sweep  selected-expert delivery == whole layers, poisoned"
	@echo "  make test-deepseek41-engine-reopen  Close gives back wired memory: three engines in turn"
	@echo "  make test-engram         Run the Engram store tests"
	@echo "  make clean        Remove build outputs"

$(BIN): ds4_cli.o ds4_help.o ds4_prompt_prefix.o linenoise.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ ds4_cli.o ds4_help.o ds4_prompt_prefix.o linenoise.o $(CORE_OBJS) $(METAL_LDLIBS)

$(BIN)-server: ds4_server.o ds4_help.o ds4_kvstore.o rax.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ ds4_server.o ds4_help.o ds4_kvstore.o rax.o $(CORE_OBJS) $(METAL_LDLIBS)

$(BIN)-bench: ds4_bench.o ds4_help.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ ds4_bench.o ds4_help.o $(CORE_OBJS) $(METAL_LDLIBS)

$(BIN)-eval: ds4_eval.o ds4_eval_cases.o ds4_help.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ ds4_eval.o ds4_eval_cases.o ds4_help.o $(CORE_OBJS) $(METAL_LDLIBS)

gguf-tools/quality-testing/score_official: gguf-tools/quality-testing/score_official.c ds4.h ds4_distributed.h ds4_tp.h $(CORE_OBJS) rax.o
	$(CC) $(QUALITY_CFLAGS) -I. -o $@ gguf-tools/quality-testing/score_official.c $(CORE_OBJS) rax.o $(METAL_LDLIBS)

tests/test_metal_session_batch.o: tests/test_metal_session_batch.c ds4.h
	$(CC) $(CFLAGS) -I. -c -o $@ tests/test_metal_session_batch.c

tests/test_metal_session_batch: tests/test_metal_session_batch.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

tests/test_v41_indexer_score.o: tests/test_v41_indexer_score.c ds4_gpu.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_v41_indexer_score: tests/test_v41_indexer_score.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

test-v41-indexer-score: tests/test_v41_indexer_score
	./tests/test_v41_indexer_score

tests/test_metal_tp_cancel: tests/test_metal_tp_cancel.c ds4.h ds4_tp.h $(CORE_OBJS)
	$(CC) $(CFLAGS) -I. -o $@ $< $(CORE_OBJS) $(METAL_LDLIBS)

test-metal-session-batch: tests/test_metal_session_batch
	DS4_TEST_MODEL="$(DS4_TEST_MODEL)" ./tests/test_metal_session_batch

speed-bench/metal_decode_schedule_bench.o: speed-bench/metal_decode_schedule_bench.c ds4.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

speed-bench/metal_decode_schedule_bench: speed-bench/metal_decode_schedule_bench.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

metal-decode-schedule-bench: speed-bench/metal_decode_schedule_bench

speed-bench/metal_prefill_variant_bench.o: speed-bench/metal_prefill_variant_bench.c ds4.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

speed-bench/metal_prefill_variant_bench: speed-bench/metal_prefill_variant_bench.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

metal-prefill-variant-bench: speed-bench/metal_prefill_variant_bench

speed-bench/session_concurrency_bench.o: speed-bench/session_concurrency_bench.c ds4.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

speed-bench/session_concurrency_bench: speed-bench/session_concurrency_bench.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

session-concurrency-bench: speed-bench/session_concurrency_bench

tests/test_mxfp4_metal.o: tests/test_mxfp4_metal.c ds4_gpu.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_mxfp4_metal: tests/test_mxfp4_metal.o ds4_metal.o ds4_image.o
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

check-mxfp4-half-lut:
	python3 metal/generate_mxfp4_half_lut.py --check

test-mxfp4-metal: check-mxfp4-half-lut tests/test_mxfp4_metal
	./tests/test_mxfp4_metal

tests/test_metal_moe_prefill.o: tests/test_metal_moe_prefill.c ds4_gpu.h
	$(CC) $(CFLAGS) -fno-fast-math -I. -c -o $@ $<

tests/test_metal_moe_prefill: tests/test_metal_moe_prefill.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

test-metal-moe-prefill: tests/test_metal_moe_prefill
	./tests/test_metal_moe_prefill

tests/test_metal_slab_residency: tests/test_metal_slab_residency.m ds4_metal.m ds4_gpu.h ds4_image.o $(METAL_SRCS)
	$(CC) $(OBJCFLAGS) -I. -o $@ $< ds4_image.o $(METAL_LDLIBS)

.PHONY: test-metal-slab-residency
test-metal-slab-residency: tests/test_metal_slab_residency
	MTL_DEBUG_LAYER=1 ./tests/test_metal_slab_residency

tests/test_metal_ssd_experts.o: tests/test_metal_ssd_experts.c ds4_gpu.h
	$(CC) $(CFLAGS) -fno-fast-math -I. -c -o $@ $<

tests/test_metal_ssd_experts: tests/test_metal_ssd_experts.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

.PHONY: test-metal-ssd-experts
test-metal-ssd-experts: tests/test_metal_ssd_experts
	./tests/test_metal_ssd_experts
	./tests/test_metal_ssd_experts --q4
	./tests/test_metal_ssd_experts --mxfp4

tests/test_metal_command_memory: tests/test_metal_command_memory.c ds4_gpu.h $(CORE_OBJS)
	$(CC) $(CFLAGS) -I. -o $@ $< $(CORE_OBJS) $(METAL_LDLIBS)

.PHONY: test-metal-command-memory
test-metal-command-memory: tests/test_metal_command_memory
	MTL_DEBUG_LAYER=1 ./tests/test_metal_command_memory buffers
	MTL_DEBUG_LAYER=1 ./tests/test_metal_command_memory
	MTL_DEBUG_LAYER=1 ./tests/test_metal_command_memory row
	MTL_DEBUG_LAYER=1 ./tests/test_metal_command_memory session
	MTL_DEBUG_LAYER=1 ./tests/test_metal_command_memory batch
	MTL_DEBUG_LAYER=1 ./tests/test_metal_command_memory big

tests/test_deepseek41_metal.o: tests/test_deepseek41_metal.c ds4_gpu.h ds4_deepseek41_gpu.h
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -I. -c -o $@ $<

tests/test_deepseek41_metal: tests/test_deepseek41_metal.o $(CORE_OBJS)
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -o $@ $^ $(METAL_LDLIBS)

.PHONY: test-deepseek41-metal
test-deepseek41-metal: tests/test_deepseek41_metal
	./tests/test_deepseek41_metal

# Decode with SWITCH set against decode without it: logits, Engram history and
# KV state bitwise over 65 steps after 511- and 2047-token prefixes.
SWITCH ?= DS4_METAL_DISABLE_V41_DECODE_FLUSH
# sf: 630 steering off with a profile loaded is the unsteered model, bitwise.
.PHONY: test-deepseek41-steering-session
test-deepseek41-steering-session: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --steering-session sf-ds4-1flash-candor speed-bench/promessi_sposi.txt

# sf: 850 a partial tile after 8192 rows in the same SSD pass == two passes, bitwise.
.PHONY: test-deepseek41-last-tile-pass
test-deepseek41-last-tile-pass: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --last-tile-pass speed-bench/promessi_sposi.txt

# sf: 840 a 32-255-row tail inside the sweep == token by token after it, bitwise.
.PHONY: test-deepseek41-row-tail
test-deepseek41-row-tail: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --row-tail speed-bench/promessi_sposi.txt

# sf: 840 one-tile and 64-255-row sweeps delivering only the selected experts (the rest
# poisoned) == whole-layer delivery, bitwise. Again with every guess of the next layer wrong (910).
.PHONY: test-deepseek41-selective-sweep
test-deepseek41-selective-sweep: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --selective-sweep speed-bench/promessi_sposi.txt
	DS4_METAL_TEST_V41_WRONG_FORECAST=1 ./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --selective-sweep speed-bench/promessi_sposi.txt

# sf: 795 three engines opened and closed in turn: close gives back what the
# engine wired (16 GiB cache each), and every cycle decodes the same logits.
.PHONY: test-deepseek41-engine-reopen
test-deepseek41-engine-reopen: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --engine-reopen speed-bench/promessi_sposi.txt

# sf: 920 progressive expert dispatch against its switch, every decode logit
# bitwise; a cold 16 GiB cache makes layers miss, and the split profiler must
# show the progressive path ran. The logs stay in the printed mktemp dir.
.PHONY: test-v41-ssd-pairs
test-v41-ssd-pairs: $(BIN)-bench
	@set -e; dir=$$(mktemp -d); echo "test-v41-ssd-pairs: logs in $$dir"; \
	for mode in reference progressive; do \
	    unset DS4_METAL_DISABLE_V41_STREAM_PAIRS; \
	    if test "$$mode" = reference; then export DS4_METAL_DISABLE_V41_STREAM_PAIRS=1; fi; \
	    DS4_METAL_STREAMING_EXPERT_SPLIT_PROFILE=1 DS4_BENCH_DECODE_LOGITS_HASH=1 \
	    DS4_BENCH_DECODE_LOGITS_DUMP="$$dir/$$mode.bin" ./$(BIN)-bench -m deepseek-v4.1-flash.gguf \
	        --ssd-streaming --ssd-streaming-cold --ssd-streaming-cache-experts 16GB \
	        --ctx-start 64 --ctx-max 64 --gen-tokens 16 --teacher-forced-decode \
	        --prompt-file speed-bench/promessi_sposi.txt \
	        --csv "$$dir/$$mode.csv" 2>"$$dir/$$mode.log" || { cat "$$dir/$$mode.log"; exit 1; }; \
	    test "$$(grep -c '^ds4-bench: decode-hash ' "$$dir/$$mode.log")" -eq 16; \
	done; \
	grep -q 'Metal V4.1 streaming pairs' "$$dir/progressive.log" || { echo "Progressive path was not exercised"; exit 1; }; \
	! grep -q 'Metal V4.1 streaming pairs' "$$dir/reference.log" || { echo "The switch did not turn the progressive path off"; exit 1; }; \
	echo "pairs: $$(grep -c 'Metal V4.1 streaming pairs' "$$dir/progressive.log") layers, $$(grep 'Metal V4.1 streaming pairs' "$$dir/progressive.log" | grep -vc 'down_prefix=0') with early down"; \
	cmp "$$dir/reference.bin" "$$dir/progressive.bin" && echo "test-v41-ssd-pairs: PASS (16 decode logits bitwise)"

.PHONY: test-deepseek41-decode-switch
test-deepseek41-decode-switch: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --decode-switch speed-bench/promessi_sposi.txt $(SWITCH)

# DS4_METAL_PREFILL_REPLICA against the model alone, bitwise; REPLICA is a copy
# of the GGUF on a second drive.
.PHONY: test-deepseek41-prefill-replica
test-deepseek41-prefill-replica: tests/test_deepseek41_graph
	./tests/test_deepseek41_graph deepseek-v4.1-flash.gguf --prefill-replica $(REPLICA) speed-bench/promessi_sposi.txt

tests/test_deepseek41_graph.o: tests/test_deepseek41_graph.c ds4.c ds4_gpu.h ds4_engram.h
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -Wno-unused-function -I. -c -o $@ $<

tests/test_deepseek41_graph: tests/test_deepseek41_graph.o $(filter-out ds4.o,$(CORE_OBJS))
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -o $@ $^ $(METAL_LDLIBS)

tests/test_deepseek41_prefill.o: tests/test_deepseek41_prefill.c ds4.c ds4_gpu.h ds4_engram.h
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -Wno-unused-function -I. -c -o $@ $<

tests/test_deepseek41_prefill: tests/test_deepseek41_prefill.o $(filter-out ds4.o,$(CORE_OBJS))
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -o $@ $^ $(METAL_LDLIBS)

tests/test_metal_tp_bulk: tests/test_metal_tp_bulk.c ds4_gpu.h ds4_tp.h $(CORE_OBJS)
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -I. -o $@ $< $(CORE_OBJS) $(METAL_LDLIBS)

tests/test_deepseek41_cli.o: tests/test_deepseek41_cli.c ds4_cli.c ds4.h
	$(CC) $(CFLAGS) -Wno-unused-function -I. -c -o $@ $<

tests/test_deepseek41_cli: tests/test_deepseek41_cli.o ds4_help.o ds4_prompt_prefix.o linenoise.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

tests/test_metal_dense_mpp.o: tests/test_metal_dense_mpp.c ds4_gpu.h
	$(CC) $(CFLAGS) -fno-fast-math -I. -c -o $@ $<

tests/test_metal_dense_mpp: tests/test_metal_dense_mpp.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

test-metal-dense-mpp: tests/test_metal_dense_mpp
	./tests/test_metal_dense_mpp

# The CPU-reference build gets its own four names. Upstream links it over the
# default names, which make cannot tell apart from a Metal link: a plain `make`
# afterwards relinks nothing and the next model run dies with "requires Metal".
# Separate names make that state unreachable instead of documented (AGENTS.md).
cpu: ds4_cli_cpu.o ds4_server_cpu.o ds4_bench_cpu.o ds4_eval_cpu.o ds4_eval_cases.o ds4_help.o ds4_prompt_prefix.o ds4_kvstore.o linenoise.o rax.o $(CPU_CORE_OBJS)
	$(CC) $(CFLAGS) -o $(BIN)-cpu ds4_cli_cpu.o ds4_help.o ds4_prompt_prefix.o linenoise.o $(CPU_CORE_OBJS) $(LDLIBS)
	$(CC) $(CFLAGS) -o $(BIN)-cpu-server ds4_server_cpu.o ds4_help.o ds4_kvstore.o rax.o $(CPU_CORE_OBJS) $(LDLIBS)
	$(CC) $(CFLAGS) -o $(BIN)-cpu-bench ds4_bench_cpu.o ds4_help.o $(CPU_CORE_OBJS) $(LDLIBS)
	$(CC) $(CFLAGS) -o $(BIN)-cpu-eval ds4_eval_cpu.o ds4_eval_cases.o ds4_help.o $(CPU_CORE_OBJS) $(LDLIBS)

ds4.o: ds4.c ds4.h ds4_ssd.h ds4_distributed.h ds4_gpu.h ds4_gpu_tp.h ds4_deepseek41_gpu.h ds4_engram.h
	$(CC) $(CFLAGS) -c -o $@ ds4.c

ds4_image.o: ds4_image.c ds4_image.h third_party/iris/jpeg.h third_party/iris/png.h
	$(CC) $(CFLAGS) -c -o $@ ds4_image.c

ds4_ssd.o: ds4_ssd.c ds4_ssd.h
	$(CC) $(CFLAGS) -c -o $@ ds4_ssd.c

ds4_engram.o: ds4_engram.c ds4_engram.h
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -c -o $@ ds4_engram.c

ds4_cli.o: ds4_cli.c ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h ds4_prompt_prefix.h linenoise.h
	$(CC) $(CFLAGS) -c -o $@ ds4_cli.c

ds4_distributed.o: ds4_distributed.c ds4_distributed.h ds4.h ds4_ssd.h
	$(CC) $(CFLAGS) -c -o $@ ds4_distributed.c

ds4_tp.o: ds4_tp.c ds4_tp.h ds4.h ds4_ssd.h ds4_gpu.h ds4_gpu_tp.h
	$(CC) $(CFLAGS) -c -o $@ ds4_tp.c

ds4_help.o: ds4_help.c ds4_help.h
	$(CC) $(CFLAGS) -c -o $@ ds4_help.c

ds4_prompt_prefix.o: ds4_prompt_prefix.c ds4_prompt_prefix.h ds4.h
	$(CC) $(CFLAGS) -c -o $@ ds4_prompt_prefix.c

ds4_server.o: ds4_server.c ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h ds4_kvstore.h rax.h
	$(CC) $(CFLAGS) -c -o $@ ds4_server.c

ds4_bench.o: ds4_bench.c ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h
	$(CC) $(CFLAGS) -c -o $@ ds4_bench.c

ds4_eval.o: ds4_eval.c ds4_eval_cases.h ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h
	$(CC) $(CFLAGS) -c -o $@ ds4_eval.c

ds4_eval_cases.o: ds4_eval_cases.c ds4_eval_cases.h
	$(CC) $(CFLAGS) -c -o $@ ds4_eval_cases.c

ds4_kvstore.o: ds4_kvstore.c ds4_kvstore.h ds4.h ds4_ssd.h
	$(CC) $(CFLAGS) -c -o $@ ds4_kvstore.c

ds4_test.o: tests/ds4_test.c ds4_server.c ds4.h ds4_image.h ds4_ssd.h ds4_distributed.h ds4_help.h ds4_kvstore.h rax.h
	$(CC) $(CFLAGS) -Wno-unused-function -c -o $@ tests/ds4_test.c

rax.o: rax.c rax.h rax_malloc.h
	$(CC) $(CFLAGS) -c -o $@ rax.c

linenoise.o: linenoise.c linenoise.h
	$(CC) $(CFLAGS) -c -o $@ linenoise.c

ds4_cpu.o: ds4.c ds4.h ds4_ssd.h ds4_distributed.h ds4_gpu.h ds4_gpu_tp.h
	$(CC) $(CFLAGS) -Wno-unused-function -DDS4_NO_GPU -c -o $@ ds4.c

ds4_cli_cpu.o: ds4_cli.c ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h ds4_prompt_prefix.h linenoise.h
	$(CC) $(CFLAGS) -DDS4_NO_GPU -c -o $@ ds4_cli.c

ds4_server_cpu.o: ds4_server.c ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h ds4_kvstore.h rax.h
	$(CC) $(CFLAGS) -DDS4_NO_GPU -c -o $@ ds4_server.c

ds4_bench_cpu.o: ds4_bench.c ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h
	$(CC) $(CFLAGS) -DDS4_NO_GPU -c -o $@ ds4_bench.c

ds4_eval_cpu.o: ds4_eval.c ds4_eval_cases.h ds4.h ds4_ssd.h ds4_distributed.h ds4_help.h
	$(CC) $(CFLAGS) -DDS4_NO_GPU -c -o $@ ds4_eval.c

ds4_metal.o: ds4_metal.m ds4.h ds4_gpu.h ds4_gpu_tp.h ds4_deepseek41_gpu.h ds4_image.h $(METAL_SRCS)
	$(CC) $(OBJCFLAGS) -c -o $@ ds4_metal.m

tests/test_deepseek4_vision_image.o: tests/test_deepseek4_vision_image.c ds4_image.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_deepseek4_vision_image: tests/test_deepseek4_vision_image.o ds4_image.o
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_image_decode.o: tests/test_image_decode.c ds4_image.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_image_decode: tests/test_image_decode.o ds4_image.o
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_ssd_cache: tests/test_ssd_cache.c ds4_ssd.c ds4_ssd.h
	$(CC) $(CFLAGS) -I. -o $@ tests/test_ssd_cache.c ds4_ssd.c

.PHONY: test-ssd-cache
test-ssd-cache: tests/test_ssd_cache
	./tests/test_ssd_cache

tests/test_engram: tests/test_engram.c ds4_engram.c ds4_engram.h
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -I. -o $@ tests/test_engram.c ds4_engram.c $(LDLIBS)

.PHONY: test-engram
test-engram: tests/test_engram
	./tests/test_engram

tests/test_deepseek41_gguf.o: tests/test_deepseek41_gguf.c ds4.c ds4.h ds4_engram.h
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -Wno-unused-function -DDS4_NO_GPU -I. -c -o $@ $<

tests/test_deepseek41_gguf: tests/test_deepseek41_gguf.o ds4_engram.c $(filter-out ds4_cpu.o,$(CPU_CORE_OBJS))
	$(CC) $(filter-out -ffast-math,$(CFLAGS)) -I. -o $@ $^ $(LDLIBS)

.PHONY: test-deepseek41-gguf
test-deepseek41-gguf: tests/test_deepseek41_gguf
	./tests/test_deepseek41_gguf

ds4_cpu_test_hooks.o: ds4.c ds4.h ds4_image.h ds4_gpu.h
	$(CC) $(CFLAGS) -Wno-unused-function -DDS4_NO_GPU -DDS4_TEST_HOOKS -c -o $@ ds4.c

tests/test_joyai_pretokenizer.o: tests/test_joyai_pretokenizer.c tests/joyai_pretokenizer_vectors.inc ds4.c ds4.h ds4_gpu.h ds4_image.h ds4_tp.h
	$(CC) $(CFLAGS) -Wno-unused-function -DDS4_NO_GPU -I. -c -o $@ $<

tests/test_joyai_pretokenizer: tests/test_joyai_pretokenizer.o $(filter-out ds4_cpu.o,$(CPU_CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_sampling.o: tests/test_sampling.c ds4.h
	$(CC) $(CFLAGS) -fno-finite-math-only -DDS4_TEST_HOOKS -I. -c -o $@ $<

tests/test_sampling: tests/test_sampling.o ds4_cpu_test_hooks.o ds4_image.o ds4_distributed.o ds4_tp.o ds4_ssd.o
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_session_state.o: tests/test_session_state.c ds4.c ds4.h ds4_gpu.h ds4_image.h ds4_tp.h
	$(CC) $(CFLAGS) -Wno-unused-function -DDS4_NO_GPU -I. -c -o $@ $<

tests/test_session_state: tests/test_session_state.o $(filter-out ds4_cpu.o,$(CPU_CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_session_state_gpu.o: tests/test_session_state.c ds4.c ds4.h ds4_gpu.h ds4_image.h ds4_tp.h
	$(CC) $(CFLAGS) -Wno-unused-function -I. -c -o $@ $<

tests/test_session_state_gpu: tests/test_session_state_gpu.o $(filter-out ds4.o,$(CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(METAL_LDLIBS)

tests/test_tp_commands.o: tests/test_tp_commands.c ds4_tp.c ds4_tp.h ds4.h ds4_gpu_tp.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_tp_commands: tests/test_tp_commands.o $(filter-out ds4_tp.o,$(CPU_CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_tp_rdma.o: tests/test_tp_rdma.c ds4_tp.c ds4_tp.h ds4.h ds4_gpu_tp.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_tp_rdma: tests/test_tp_rdma.o $(filter-out ds4_tp.o,$(CPU_CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_tp_link.o: tests/test_tp_link.c ds4_tp.h ds4.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_tp_link: tests/test_tp_link.o $(CPU_CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

tests/test_tp_tcp.o: tests/test_tp_tcp.c ds4_tp.c ds4_tp.h ds4.h ds4_gpu_tp.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_tp_tcp: tests/test_tp_tcp.o $(filter-out ds4_tp.o,$(CPU_CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

.PHONY: test-session-state
test-session-state: tests/test_session_state tests/test_session_state_gpu tests/test_tp_commands tests/test_tp_rdma tests/test_tp_tcp
	./tests/test_session_state
	./tests/test_session_state_gpu --steering-switch
	./tests/test_tp_commands
	./tests/test_tp_rdma
	./tests/test_tp_tcp

ds4_test: ds4_test.o ds4_help.o ds4_kvstore.o rax.o $(CORE_OBJS)
	$(CC) $(CFLAGS) -o $@ ds4_test.o ds4_help.o ds4_kvstore.o rax.o $(CORE_OBJS) $(METAL_LDLIBS)

tests/test_kvstore_write: tests/test_kvstore_write.c ds4_kvstore.c ds4_kvstore.h ds4.h
	$(CC) $(CFLAGS) -Wno-unused-function -o $@ tests/test_kvstore_write.c $(LDLIBS)

tests/test_prompt_prefix.o: tests/test_prompt_prefix.c ds4_prompt_prefix.h
	$(CC) $(CFLAGS) -I. -c -o $@ $<

tests/test_prompt_prefix: tests/test_prompt_prefix.o ds4_prompt_prefix.o
	$(CC) $(CFLAGS) -o $@ $^

# The real V4.1 renderer and rendered-chat tokenizer in one unit, model-less.
tests/test_server_text_encoding.o: tests/test_server_text_encoding.c ds4.c ds4.h ds4_server.c ds4_tool_text.h ds4_kvstore.h rax.h
	$(CC) $(CFLAGS) -Wno-unused-function -Wno-unused-parameter -DDS4_NO_GPU -I. -c -o $@ $<

tests/test_server_text_encoding: tests/test_server_text_encoding.o ds4_help.o ds4_kvstore.o rax.o $(filter-out ds4_cpu.o,$(CPU_CORE_OBJS))
	$(CC) $(CFLAGS) -o $@ $^ $(LDLIBS)

q4k-dot-test: tests/test_q4k_dot.c
	$(CC) -O2 -Wall -Wextra -std=c99 -o tests/test_q4k_dot tests/test_q4k_dot.c -lm -pthread
	./tests/test_q4k_dot

mxfp4-dot-test: tests/test_mxfp4_dot.c
	$(CC) -O2 -Wall -Wextra -std=c99 -o tests/test_mxfp4_dot tests/test_mxfp4_dot.c -lm
	./tests/test_mxfp4_dot

# Every DS4_* switch the sources read is classified in ds4_env.def.
.PHONY: env-check
env-check:
	@perl tests/env_check.pl ds4_env.def ds4*.c ds4*.m tests/*.c

# `make test` is the seconds-long, model-less check that runs after every
# ablation batch (SPEC.md §F.2).  Only the --server subset of ds4_test is
# model-less: the full run opens a GGUF and belongs to the model-backed phase,
# with DS4_TEST_MODEL set.
test: env-check ds4_test $(BIN)-eval q4k-dot-test mxfp4-dot-test test-session-state test-engram \
	tests/test_deepseek4_vision_image tests/test_image_decode \
	tests/test_prompt_prefix tests/test_kvstore_write tests/test_server_text_encoding $(SAMPLING_TEST) $(BIN) $(BIN)-server $(BIN)-bench \
	tests/test_joyai_pretokenizer tests/test_metal_slab_residency tests/test_deepseek41_prefill tests/test_deepseek41_graph
	./$(BIN)-eval --validate-cases
	./$(BIN)-eval --self-test-extractors
	./ds4_test --server
	./tests/test_prompt_prefix
	./tests/test_kvstore_write
	./tests/test_server_text_encoding
	./tests/test_sampling
	./tests/test_joyai_pretokenizer
	./tests/test_deepseek4_vision_image
	./tests/test_image_decode
	MTL_DEBUG_LAYER=1 ./tests/test_metal_slab_residency
	./tests/test_deepseek41_prefill --dispatch
	./tests/test_deepseek41_graph --prefill-expert-discard
	./tests/test_deepseek41_graph --prefill-expert-stream
	./tests/test_deepseek41_graph --candidate-mask
	sh tests/test_sfctl.sh

.PHONY: test-sfctl
test-sfctl:
	sh tests/test_sfctl.sh

.PHONY: test-download-model
test-download-model:
	python3 tests/test_model_download.py

.PHONY: test-quality-api
# Only the scorer's JSON parser is needed; discard the unused engine entry point.
test-quality-api: tests/test_quality_api.c gguf-tools/quality-testing/score_official.c
	$(CC) $(QUALITY_CFLAGS) -I. -ffunction-sections -fdata-sections -o tests/test_quality_api tests/test_quality_api.c -Wl,-dead_strip -lm
	./tests/test_quality_api
	python3 tests/test_collect_official.py

ds4.o ds4_cpu.o ds4_server.o ds4_server_cpu.o ds4_test.o \
ds4_cpu_test_hooks.o tests/test_session_state.o \
tests/test_session_state_gpu.o: ds4_tool_text.h

ds4.o ds4_cpu.o ds4_cpu_test_hooks.o tests/test_session_state.o tests/test_session_state_gpu.o \
tests/test_deepseek41_gguf.o tests/test_deepseek41_graph.o tests/test_deepseek41_prefill.o tests/test_joyai_pretokenizer.o: ds4_env.h ds4_env.def ds4_unicode.inc

clean:
	rm -f $(BIN) $(BIN)-server $(BIN)-bench $(BIN)-eval \
	      $(BIN)-cpu $(BIN)-cpu-server $(BIN)-cpu-bench $(BIN)-cpu-eval \
	      ds4_cpu ds4_native ds4_server_test ds4_test \
	      gguf-tools/quality-testing/score_official gguf-tools/quality-testing/score_official.o \
	      speed-bench/metal_decode_schedule_bench speed-bench/metal_prefill_variant_bench \
	      speed-bench/session_concurrency_bench speed-bench/*.o \
	      tests/test_q4k_dot tests/test_mxfp4_dot tests/test_mxfp4_metal \
	      tests/test_metal_session_batch tests/test_metal_moe_prefill tests/test_metal_dense_mpp \
	      tests/test_metal_ssd_experts tests/test_metal_command_memory tests/test_metal_slab_residency \
	      tests/test_metal_tp_cancel tests/test_metal_tp_bulk \
	      tests/test_deepseek41_metal tests/test_deepseek41_gguf tests/test_deepseek41_graph \
	      tests/test_deepseek41_cli tests/test_deepseek41_prefill \
	      tests/test_deepseek4_vision_image tests/test_image_decode tests/test_prompt_prefix tests/test_kvstore_write \
	      tests/test_server_text_encoding tests/test_sampling tests/test_joyai_pretokenizer tests/test_quality_api \
	      tests/test_ssd_cache tests/test_engram \
	      tests/test_session_state tests/test_session_state_gpu \
	      tests/test_tp_commands tests/test_tp_rdma tests/test_tp_link tests/test_tp_tcp \
	      tests/*.o *.o
	rm -rf *.dSYM tests/*.dSYM
