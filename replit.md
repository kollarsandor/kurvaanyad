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

### 2026-01-08 - Critical Bug Fixes
1. **src/core/tensor.zig**: Removed restriction preventing 0-D (scalar) tensors
   - Previously: `if (shape.len == 0) return Error.EmptyInput` blocked scalar tensors
   - Now: Scalar tensors allowed, enabling argmax on 1-D inputs to return proper scalar results
   
2. **src/tokenizer/mgt.zig**: Fixed token validation
   - Fixed `validateTokens` to use `next_token_id` instead of `vocab_size` (capacity)
   - `vocab_size` remains at 50000 as maximum capacity for dynamic token growth
   - `next_token_id` tracks actual vocabulary count for bounds validation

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
