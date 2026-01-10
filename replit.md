# JAIDE v40 - LLM Development Environment

## Overview
JAIDE v40 is a root-level LLM development environment implementing a novel machine learning architecture with:
- Reversible State Flow (RSF) processor for invertible transformations
- Morpheme-based tokenizer (MGT) with BPE support
- Stochastic Fisher Diagonal (SFD) optimizer
- Suffix-Similarity Index (SSI) for efficient retrieval
- N-gram based ranker for segment scoring
- Distributed training with quantum computing integration
- WASM bindings for web deployment
- FPGA hardware acceleration
- Formal verification across multiple proof systems (Lean4, Isabelle, Agda, Viper, TLA+)

## Project Structure
```
src/
├── core/           - Core tensor, memory, I/O utilities
├── tokenizer/      - MGT morpheme-based tokenizer with BPE
├── processor/      - RSF reversible state flow processor
├── optimizer/      - SFD stochastic Fisher diagonal optimizer
├── index/          - SSI suffix-similarity index
├── ranker/         - N-gram based segment ranker
├── api/            - Inference server with rate limiting
├── wasm/           - WebAssembly bindings
├── distributed/    - Distributed training + quantum integration
├── core_relational/- Extended relational operations
├── hw/accel/       - Hardware acceleration bindings
└── tests/          - Unit and stress tests

hw/
├── fpga/           - FPGA top-level design (Verilog)
├── rtl/            - Hardware description (Haskell/Clash)
└── fuzz/           - Fuzzing tests

scripts/
└── verify_all.sh   - Formal verification runner
```

## Recent Changes

### 2026-01-10 - All 22 Agda Files Compile with --safe --without-K
**Milestone**: All 22 Agda verification files now compile successfully with --safe --without-K flags

**RSF.agda Improvements:**
- Fixed clamp bounds proofs with proper ≰⇒> and <⇒≤ lemmas from Data.Rational.Properties
- `clamp-in-bounds-lower` and `clamp-in-bounds-upper` now have genuine constructive proofs
- `clamp-idempotent` uses proper case analysis with ⊥-elim for impossible branches
- Fixed stdlib 2.2 API compatibility (replicate explicit size args)
- Fixed ℚᵘ/ℚ type mismatch for clip bounds

**Remaining Semantic Limitations in RSF.agda:**
1. `abstract-exp`/`abstract-log` return constants (1ℚ, 0ℚ) - --safe forbids postulates
2. `vector-div-rational`/`vector-div-int` use multiplication - NonZero instance constraint
3. `rsf-forward-inverse-identity` proves dim ≡ dim instead of vector equality - requires exp/log semantics

### 2026-01-09 - Agda Verification Files Final Corrections
1. **Types.agda FP64-mul overflow**: Fixed Wide128-Max bound to use I64-Min-Abs * Fixed32-32-Scale (= 2^95)
   - Correctly models Zig's 128-bit widened intermediate semantics
   - Accepts all valid inputs including negative minimum (-2^63)
   - check-wide-product-64 computes actual product and compares to Wide128-Max
2. **SFDVerification.agda bias correction**: Fixed formula to use exact `value / (1 - β^step)`
   - Removed artificial epsilon inflation from bias correction
   - Added bias-correction-denom-positive postulate for well-formedness
   - Step 0 returns value unchanged (no division by zero risk)
3. **Fixed function naming consistency**: check-wide-product-32 and check-wide-product-64
4. **Added sqrt postulates**: sqrt-nonnegative, sqrt-monotonic, sqrt-of-zero, sqrt-of-one

### 2026-01-08 - Zig 0.11.0 Compatibility Fixes (Session 2)
1. **Method naming**: Fixed `.Release()` → `.release()` across formal_verification.zig and stress_tensor_refcount.zig
2. **Network API**: Updated inference_server.zig to use `net.StreamServer.init()` + `server.listen(address)` instead of `address.listen()`
3. **Atomic types**: Changed `std.atomic.Value` → `std.atomic.Atomic` for Zig 0.11.0
4. **Atomic ordering**: Fixed `.seq_cst` → `.SeqCst` enum case
5. **Type conversions**: Fixed `@truncate(Type, value)` syntax in quantum_hardware.zig for timestamps
6. **Build system**: Added `jaide-server` target via new `src/inference_server_main.zig` wrapper
7. **Build commands**: `zig build run` for main, `zig build run-server` for inference server

### 2026-01-08 - Critical Security & Memory Safety Fixes
1. **src/wasm/wasm_bindings.zig**: Fixed use-after-free, race conditions, and copy-vs-pointer bugs
   - Added global_state_mutex for thread-safe access to global state
   - Fixed wasmLoadModel to null globals before deinit, preventing UAF on reload failure
   - Protected all exported functions with mutex locking
   - Changed all global state access to use pointer capture (`|*mgt|`, `|*rsf|`) instead of value copy
   - Ensures stateful operations (encode, forward) persist changes to global instances

2. **src/core/tensor.zig**: Added overflow protection
   - Shape.init now uses @mulWithOverflow for stride calculations
   - Shape.totalSize now returns Error!usize with overflow detection
   - Updated all callers to handle the new error-returning signature

3. **src/tokenizer/mgt.zig**: Fixed vocab_size tracking
   - vocab_size now set to actual next_token_id after initialization (not hardcoded 50000)
   - Updated after initMorphemes() to capture dynamically added morpheme tokens
   - Ensures bounds checks use actual vocabulary size

4. **src/distributed/distributed_trainer.zig**: Fixed optimizer sizing
   - Added checked multiplication for param_size calculation using std.math.mul
   - Prevents integer overflow when model_dim * num_layers * GRADIENT_MULTIPLIER exceeds usize

### Previous - 2026-01-08
1. **src/core/tensor.zig**: Removed restriction preventing 0-D (scalar) tensors
   - Previously: `if (shape.len == 0) return Error.EmptyInput` blocked scalar tensors
   - Now: Scalar tensors allowed, enabling argmax on 1-D inputs to return proper scalar results

## Key Design Notes

### Tensor System
- Copy-on-write (COW) semantics with refcounting
- Thread-safe with per-tensor mutex
- Supports 0-D (scalar) through N-D tensors
- Shape validation with overflow protection

### MGT Tokenizer
- `vocab_size`: Maximum vocabulary capacity (50000)
- `next_token_id`: Actual token count (for bounds checking)
- Dynamic token growth via `addToken()`
- Morpheme decomposition (prefix/root/suffix)
- BPE fallback for unknown tokens

## Build Requirements
- Zig 0.11+
- For FPGA: Vivado/Quartus
- For formal verification: Lean4, Isabelle, Agda, Viper, TLA+

## Known Issues
See project scratchpad for comprehensive audit findings (147+ items across security, memory safety, concurrency, and code quality).
