# JEAD - JAIDE v40 Exhaustive Architectural Documentation

## Overview

This document provides comprehensive 15-sentence descriptions for every source file in the JAIDE v40 project, covering implementation details, algorithms, data structures, integration points, and design decisions.

---

## Core Module (`src/core/`)

### `src/core/tensor.zig`

This file implements the fundamental tensor data structure that serves as the backbone for all numerical computations in JAIDE v40. The Shape struct manages multi-dimensional array dimensions and strides with overflow-protected calculations using @mulWithOverflow. Tensor initialization validates shape dimensions and allocates memory with zero-initialization for safety. Copy-on-write (COW) semantics are implemented through a shared refcount and cow flag, enabling efficient memory sharing. Atomic operations ensure thread-safe reference counting with @atomicRmw using AcqRel ordering. The mutex field provides per-tensor locking for concurrent access protection during operations. Mathematical operations including matmul, transpose, and element-wise arithmetic are implemented with bounds checking. The ensureWritable method handles COW by copying data when modifications are needed on shared tensors. Broadcast compatibility checking follows NumPy-style broadcasting rules for shape alignment. The contiguity check verifies that strides match row-major layout expectations for optimization. Error handling uses a comprehensive Error union type covering overflow, shape mismatch, and allocation failures. Random initialization methods support uniform and normal distributions with configurable seeds for reproducibility. The fill method provides efficient bulk value assignment with proper COW handling. Integration with the SFD optimizer and RSF processor relies on this tensor abstraction for all weight and gradient storage. Memory deallocation in deallocate properly frees data, shape, refcount, cow flag, and mutex resources.

### `src/core/types.zig`

This file defines the fixed-point arithmetic types essential for deterministic computation across platforms. FixedPoint16 uses 8 fractional bits (scale 256) for compact 16-bit representation with overflow-checked operations. FixedPoint32 employs 16 fractional bits (scale 65536) for higher precision in intermediate calculations. FixedPoint64 utilizes 32 fractional bits (scale 4294967296) for maximum precision in critical computations. Each type provides fromFloat and toFloat conversions with explicit overflow detection for safe type boundaries. Arithmetic operations (add, sub, mul, div) use widened intermediate types to prevent precision loss during computation. Multiplication uses shifts to preserve fractional bits after the widened product is computed. Division checks for zero denominators and uses left-shifted numerators for proper fractional handling. The Fixed32_32 type provides high-precision representation suitable for the SFD optimizer's Fisher diagonal accumulation. PRNG implements a Xorshift-based pseudo-random number generator for reproducible random sequences. BitSet provides compact bit vector storage with set, clear, and test operations for the ranker's LSH tables. Error types are consolidated into a single Error enum covering all possible failure modes. The file exports type aliases used throughout the codebase for consistency. These types ensure deterministic behavior essential for formal verification and cross-platform reproducibility. Integration with Tensor uses these types for element storage and mathematical operations.

### `src/core/memory.zig`

This file implements arena-based memory allocation and secure memory handling for the JAIDE system. The Arena struct provides bump-pointer allocation from a pre-allocated buffer with mutex protection for thread safety. Memory alignment is handled through power-of-two validation and forward alignment calculations. The secureReset method uses volatile writes to zero memory, preventing compiler optimization of sensitive data erasure. ArenaAllocator wraps Arena to implement the std.mem.Allocator interface for compatibility. Pool allocators manage fixed-size block allocation with free lists for efficient reuse. SlabAllocator provides multi-size-class allocation suitable for variable-sized objects. Memory configuration constants define page sizes, cache line sizes, and default buffer dimensions. Overflow-checked arithmetic using @addWithOverflow and @mulWithOverflow prevents allocation size vulnerabilities. The PooledBuffer type manages a collection of pre-allocated buffers for high-throughput scenarios. SecureAllocator wraps other allocators with automatic zeroing on deallocation for security-critical data. Memory statistics tracking provides visibility into allocation patterns for debugging and optimization. The file integrates with the tensor system for efficient workspace allocation during matrix operations. Lock-free pool options use atomic operations for wait-free allocation in hot paths. Error handling propagates allocation failures with clear error types for proper recovery.

### `src/core/io.zig`

This file provides memory-mapped file I/O and secure file operations for model loading and checkpointing. The MMAP struct wraps OS-level mmap with proper protection flags for read-only or read-write access. File size validation prevents loading files exceeding configured limits (default 1GB max). Empty file handling either returns an error or expands the file for writable mappings. The stableHash function provides deterministic hashing using Blake2b for content-addressable storage. Runtime seed generation uses cryptographic random bytes for secure hash initialization. Secure zero functions use volatile pointers to ensure memory clearing cannot be optimized away. IoConfig defines buffer sizes, path length limits, and security-related constants. Mixed hashing with prime multipliers provides avalanche properties for uniform hash distribution. FlushGuard ensures data is written to disk with proper synchronization semantics. Path validation prevents directory traversal attacks and rejects invalid path characters. The BufferedReader provides efficient streaming reads with configurable buffer sizes. CRC32 integration enables data integrity verification for checkpoint files. Error types cover file operations, memory mapping failures, and access permission issues. The file integrates with model_io for serialization of RSF, MGT, and Ranker models.

### `src/core/model_io.zig`

This file handles serialization and deserialization of complete JAIDE models including RSF, MGT, and Ranker components. The MAGIC_HEADER "JAIDE40\x00" identifies valid model files with version checking for compatibility. ModelMetadata captures configuration parameters including layer counts, dimensions, and vocabulary sizes. JSON serialization for metadata uses proper escaping for special characters and control codes. The ModelFormat struct aggregates optional RSF, MGT, and Ranker components with shared allocator. Import functions validate checksums and magic headers before loading component weights. Export functions write components sequentially with size prefixes for efficient loading. Tensor weight serialization uses compact binary format with shape metadata for reconstruction. Vocabulary export serializes token-to-ID mappings and BPE merge rules. Checksum calculation uses xxHash for fast integrity verification on load. Error handling covers corrupted data, version mismatches, and missing required components. The importModel function returns a complete ModelFormat ready for inference or continued training. Memory management ensures proper cleanup on partial load failures using errdefer. Integration with the inference server loads models from paths specified in configuration. The freeLoadedModel function properly releases all allocated resources for each component.

---

## Processor Module (`src/processor/`)

### `src/processor/rsf.zig`

This file implements the Reversible State Flow processor, the core neural architecture of JAIDE v40. RSFLayer encapsulates spectral (s) and temporal (t) weight matrices with corresponding bias vectors. Xavier initialization scales weights based on fan-in and fan-out for proper gradient flow. The forward pass applies affine transformations with clipping to prevent numerical overflow. Coupling between x1 and x2 streams enables information mixing while maintaining invertibility. Gradient tensors are pre-allocated alongside weights for efficient backpropagation without reallocation. The inverse function recovers inputs from outputs using the coupling structure's mathematical properties. Clipping bounds (default -5.0 to 5.0) prevent exponential blowup in deep stacks. The RSF struct manages a stack of layers with configurable depth and dimension. Forward propagation chains layers sequentially, each receiving outputs from the previous. Backward propagation reverses through layers, accumulating gradients with proper chain rule application. The computeJacobian method calculates the determinant for normalizing flow applications. Layer configuration allows per-layer clip bounds and seed offsets for varied initialization. Integration with the SFD optimizer receives gradients for parameter updates. The file exports utilities for parameter counting and memory estimation for deployment planning.

---

## Tokenizer Module (`src/tokenizer/`)

### `src/tokenizer/mgt.zig`

This file implements the Morpheme-based Generative Tokenizer with BPE fallback for subword handling. Special tokens [PAD], [UNK], [BOS], [EOS] occupy IDs 0-3 for consistent sequence handling. Vocabulary initialization copies tokens with ownership tracking via allocated_strings ArrayList. Morpheme decomposition separates prefixes, roots, and suffixes using linguistic pattern matching. The initMorphemes function populates prefix and suffix maps with common English affixes. BPE merge pairs store token ID and priority for ordered application during encoding. Anchor tokens are tracked separately for positional weighting in the SSI index. The encode function tokenizes input text using vocabulary lookup with BPE fallback for unknowns. Decoding converts token ID sequences back to text with proper spacing reconstruction. The addToken method dynamically expands vocabulary during training with bounds checking. The vocab_size field is set to next_token_id after initialization for accurate bounds verification. Unicode handling supports basic Latin characters with extensibility for other scripts. Integration with the Ranker uses token sequences for segment scoring. The file exports token statistics for monitoring vocabulary coverage. Memory cleanup frees all allocated strings to prevent leaks on tokenizer destruction.

---

## Optimizer Module (`src/optimizer/`)

### `src/optimizer/sfd.zig`

This file implements the Stochastic Fisher Diagonal optimizer for adaptive gradient updates. The SFD struct maintains Fisher diagonal, momentum, and velocity buffers as 1D tensors. Configurable hyperparameters include beta1, beta2, epsilon, clip threshold, and warmup steps. Initialization validates parameter ranges and allocates optimizer state with ones for Fisher diagonal. The update method applies Adam-style momentum with Fisher diagonal preconditioning. Bias correction for momentum and velocity uses step-dependent beta powers for unbiased estimates. Warmup scaling linearly increases effective learning rate during initial steps. Fisher diagonal estimation uses gradient squared with exponential moving average. Gradient clipping normalizes updates when Fisher-adjusted magnitude exceeds threshold. The estimateFisherDiag method supports finite-difference approximation using loss function evaluation. Step counting with saturating addition prevents overflow on very long training runs. Non-finite gradients are skipped to prevent NaN propagation through parameters. Integration with the distributed trainer accumulates gradients before optimizer application. The file provides computeGradNorm for monitoring training stability. Resource cleanup frees all three internal tensors on optimizer destruction.

---

## Index Module (`src/index/`)

### `src/index/ssi.zig`

This file implements the Suffix-Similarity Index for efficient sequence retrieval by hash. The SSI struct maintains a tree structure with configurable maximum height (default 6). Segment records store token sequences, positions, scores, and anchor hashes for ranked retrieval. Node structures use hash-based addressing with collision chains for hash conflicts. The addSequence method computes segment hashes and inserts into the tree with proper balancing. Hash computation uses Wyhash over token bytes and position for stable addressing. Recursive deinit properly frees all nodes, segments, and collision chains. The getSegment method traverses the tree to find segments matching query hashes. Height-based indexing enables O(log n) lookups for balanced trees. Collision handling chains segments with identical hashes for correctness. The size field tracks total segments for capacity monitoring. Integration with the Ranker provides segment retrieval for n-gram scoring. Memory ownership ensures token arrays are duplicated on insert and freed on removal. The file exports utilities for tree statistics and memory estimation. Anchor hash matching supports position-aware retrieval for ordered sequences.

---

## Ranker Module (`src/ranker/`)

### `src/ranker/ranker.zig`

This file implements n-gram-based segment ranking with LSH acceleration for approximate matching. The Ranker struct maintains decay-weighted n-gram weights and LSH hash parameters. Initialization configures n-gram counts, hash function counts, and seed values. Hash parameter generation uses distinct prime multipliers for each hash function. The scoreSequence method computes weighted n-gram scores with SSI segment lookup. Token diversity calculation uses a hash set to count unique tokens for scoring. Anchor proximity measures distance to known anchor positions in the SSI. Combined scoring blends base score, diversity, and proximity with configurable weights. The scoreSequenceWithQuery method adds overlap and Jaccard similarity for query matching. Jaccard computation uses set intersection and union for normalized similarity. LSH bucketing maps sequences to approximate nearest neighbor buckets for fast retrieval. Streaming scoring enables processing long sequences in fixed-size windows. Learning rate configuration supports online weight adaptation from relevance feedback. Integration with the inference server ranks candidate sequences for response selection. Memory cleanup frees weight and hash parameter arrays on destruction.

---

## API Module (`src/api/`)

### `src/api/inference_server.zig`

This file implements an HTTP inference server with rate limiting and batched request processing. ServerConfig specifies port, host, max connections, timeouts, and rate limits per minute. RateLimiter tracks request timestamps per IP address with sliding window counting. The checkAndRecord method prunes old timestamps and enforces per-IP request limits. InferenceRequest parses JSON with text, max_tokens, and return_embeddings fields. Response formatting generates JSON with token sequences and optional embedding vectors. The server uses net.StreamServer with configurable backlog for connection handling. Request routing maps endpoints to handlers for /infer, /health, and /tokenize. Batched processing accumulates requests up to batch_size for GPU-efficient inference. Timeout handling cancels requests exceeding request_timeout_ms. API key validation checks Authorization headers when require_api_key is enabled. Model loading uses importModel to load RSF, MGT, and Ranker from configured paths. Thread pooling handles concurrent connections with proper synchronization. Error responses use standard HTTP status codes with JSON error messages. Integration with the inference pipeline chains MGT encoding, RSF forward, and Ranker scoring.

---

## WASM Module (`src/wasm/`)

### `src/wasm/wasm_bindings.zig`

This file provides WebAssembly bindings for browser-based model deployment. The global_state_mutex protects all global model state for thread-safe access. Memory allocation exports wasmAlloc and wasmFree for JavaScript interop. Model initialization functions wasmInitModel and wasmInitRSF configure tokenizer and processor. The wasmLoadModel function nulls globals before deinit to prevent use-after-free on reload failure. Encoding via wasmEncode tokenizes text and copies tokens to provided output buffer. Decoding via wasmDecode converts token sequences back to text strings. Forward pass wasmForward processes token tensors through the RSF stack. Pointer capture using |*mgt| ensures mutations persist to global state. Error handling returns -1 for failures with valid counts for success. Memory management uses GeneralPurposeAllocator for dynamic allocation. Export declarations use pub export for Wasm visibility. Input validation checks buffer lengths and null states before operations. Integration testing verifies round-trip encode-decode correctness. The file provides wasmGetMemory for JavaScript heap introspection.

---

## Distributed Module (`src/distributed/`)

### `src/distributed/distributed_trainer.zig`

This file implements multi-GPU distributed training with quantum computing integration. DistributedTrainerConfig defines quantum, verification, and checkpoint parameters. QuantumTrainingConfig specifies IBM Quantum credentials and hybrid optimization settings. The trainer manages RSF layers, MGT tokenizer, and SFD optimizer as core components. GPUCoordinator handles NCCL-based gradient synchronization across devices. Quantum gradient computation uses VQE ansatz with parameter-shift differentiation. Formal verification checks invariants at configurable step intervals. The HybridStepResult combines classical loss, quantum contribution, and verification status. Training loops load data, compute gradients, synchronize, and apply optimizer updates. Self-similar relational graphs track training dynamics for quantum-enhanced learning. Edge weights encode parameter correlations with quantum entanglement measures. Checkpoint saving writes optimizer state, model weights, and training progress. The file integrates with IBM Quantum Runtime for cloud-based quantum execution. Error handling covers network failures, quantum job timeouts, and verification violations. Resource cleanup properly shuts down NCCL communicators and frees GPU memory.

### `src/distributed/gpu_coordinator.zig`

This file manages multi-GPU coordination using NCCL for collective operations. GPUCoordinator tracks world size, rank, device ID, and NCCL communicator handle. Initialization queries device count and sets the current device based on rank. NCCL communicator setup uses unique IDs for process group coordination. CUDA stream creation provides asynchronous operation queuing for overlap. Device memory allocation uses cudaMalloc with error checking. Host-device memory transfers use cudaMemcpy with direction specification. AllReduce operations sum gradients across all ranks for distributed training. Broadcast operations distribute initial weights from root to all workers. Reduce operations aggregate values to a single root for statistics collection. AllGather collects local data to form global arrays on all ranks. Stream synchronization ensures operations complete before proceeding. Error handling converts CUDA and NCCL error codes to Zig errors. Resource cleanup destroys streams and NCCL communicators. The file exports utilities for memory capacity and device property queries.

### `src/distributed/nccl_bindings.zig`

This file provides Zig bindings to the NCCL C library for GPU communication. External declarations map NCCL functions with proper C calling conventions. The ncclComm opaque type represents communicator handles. ncclUniqueId stores 128-byte identifiers for communicator initialization. Data type enums map ncclFloat32, ncclFloat16, and ncclInt32. Reduction operation enums cover ncclSum, ncclProd, ncclMax, and ncclMin. CUDA memory copy kinds specify direction for host-device transfers. Error type enums decode ncclSuccess and failure modes. The ncclGetErrorString function converts error codes to descriptive strings. Stream types use opaque pointers compatible with CUDA runtime. Memory allocation and deallocation wrap cudaMalloc and cudaFree. Device enumeration wraps cudaGetDeviceCount and cudaSetDevice. Stream creation and destruction manage asynchronous execution contexts. The file provides type-safe wrappers preventing raw pointer misuse. Integration with gpu_coordinator uses these bindings for all GPU operations.

---

## Hardware Acceleration Module (`src/hw/accel/`)

### `src/hw/accel/futhark_kernels.fut`

This file implements GPU kernels in Futhark for parallel tensor operations. matmul_tiled performs tiled matrix multiplication with 16x16 blocking for cache efficiency. batched_matmul maps single matrix multiplications over batch dimensions. softmax computes numerically stable softmax by subtracting the maximum before exponentiation. layer_norm implements layer normalization with epsilon for numerical stability. relu and gelu implement activation functions with element-wise mapping. spectral_clip enforces minimum Fisher diagonal values for conditioning. batch_reduce sums gradient tensors across batch dimensions. score_segments computes segment scores with hash matching bonuses. topk extracts top-k scored elements using radix sort. rsf_scatter and rsf_flow implement the RSF coupling operations. rsf_forward_layer chains scatter and flow for complete layer processing. rsf_backward_scatter and rsf_backward_flow compute gradients for backpropagation. hash_sequence computes multiplicative hashes over token sequences. ssi_hash_insert maintains sorted hash arrays for binary search. The file exports entry points callable from Zig via FFI bindings.

### `src/hw/accel/main.fut`

This file provides high-level Futhark entry points for RSF training workflows. rsf_spectral_transform applies spectral weights to input batches using f16 precision. rsf_temporal_transform applies temporal weights with identical structure for symmetry. relu clamps negative values to zero for activation. layer_norm normalizes across dimensions with epsilon for stability. rsf_forward chains spectral, relu, temporal, relu, and layer norm. rsf_grad_spectral accumulates weight gradients from input and output gradients. rsf_grad_temporal computes temporal weight gradients symmetrically. sfd_update applies momentum-based updates to weights and velocity buffers. compute_loss calculates mean squared error between outputs and targets. accumulate_gradients sums gradient matrices for batch aggregation. batch_forward applies rsf_forward over batch samples. batch_gradients computes and reduces gradients over batches. xavier_fill_inplace initializes weights with Xavier scaling. training_step combines forward, loss, backward, and update in one call. The file uses f16 for memory efficiency on GPU hardware.

### `src/hw/accel/futhark_bindings.zig`

This file provides Zig FFI bindings to compiled Futhark code. External declarations link to futhark_context_new and futhark_context_free. Array creation wraps futhark_new_f16_2d and similar typed constructors. Array value extraction copies GPU data to host buffers. Context synchronization ensures pending operations complete. Error checking retrieves and clears error strings from context. The opaque futhark_context type manages GPU state and memory pools. Multi-dimensional array types support up to 4D tensors. Memory layout assumes row-major ordering for compatibility. Entry point wrappers call generated Futhark kernels with proper argument marshaling. Return value handling properly frees arrays after extraction. Error propagation converts Futhark errors to Zig error union. The file includes testing utilities for kernel validation. Integration with the accel_interface dispatches to Futhark for GPU operations. Build configuration specifies library paths and linking options.

### `src/hw/accel/accel_interface.zig`

This file provides a unified interface for hardware acceleration backends. AccelBackend enumerates available backends: CPU, CUDA, Futhark, and FPGA. Capability queries detect available hardware at runtime. Dispatch functions route operations to appropriate backend implementations. Tensor upload and download transfer data between host and device memory. The matmul function dispatches to optimized backend-specific implementations. Activation functions route relu and gelu to vectorized implementations. Batch operations process multiple tensors efficiently on parallel hardware. Stream-based execution enables overlapping compute and memory transfers. Backend selection uses compile-time and runtime configuration. Fallback to CPU ensures functionality when accelerators are unavailable. Error handling unifies backend-specific errors into common types. Performance counters track operation timings for profiling. The file exports backend initialization and shutdown functions. Integration with the distributed trainer uses this interface for all tensor math.

---

## Hardware RTL Module (`src/hw/rtl/`)

### `src/hw/rtl/RankerCore.hs`

This file implements the ranking core as synthesizable Clash hardware. Score32, SegmentID64, Position64, and QueryHash64 newtype wrappers ensure type safety. RankRequest bundles query hash, segment ID, position, and base score. RankResult contains final score, segment ID, and rank position. RankerState tracks counter, last score, and last query for streaming. computePositionBias applies inverse-position weighting for recency. computeFinalScore adds base score and position bias for ranking. The rankerCore function uses mealy machine semantics with hidden clock. rankerT transition function handles request processing and state updates. Counter increment on same-query enables streaming rank assignment. topEntity exposes clock, reset, and enable for synthesis. testRankRequest provides example input for simulation. simulateRanker enables pure functional testing of score computation. The file uses Clash.Prelude for hardware-appropriate types. Integration targets FPGA synthesis via Clash compilation. Export declarations support separate compilation and library use.

### `src/hw/rtl/SSISearch.hs`

This file implements SSI tree search as synthesizable Clash hardware. HashKey64 and NodeAddr32 newtype wrappers ensure type-safe addressing. SearchRequest bundles search key and root address for queries. SearchResult contains found address, found flag, and traversal depth. TreeNode represents internal tree structure with key and child pointers. SearchState models the FSM: Idle, Fetching, and Comparing states. maxSearchDepthVal limits traversal to prevent infinite loops. nullAddr constant represents invalid/null node addresses. The ssiSearch function takes request and node signals, outputs memory request and result. ssiSearchT implements the FSM transition logic with pattern matching. Fetching state waits for node data from memory subsystem. checkNode compares keys and navigates left/right based on ordering. Depth tracking prevents runaway searches with configurable maximum. topEntity exposes clock, reset, and enable for synthesis. The file integrates with MemoryArbiter for tree node fetches.

### `src/hw/rtl/MemoryArbiter.hs`

This file implements round-robin memory arbitration for multiple clients. Addr32, Data64, and ClientID4 newtypes provide type-safe memory interface. MemRequest bundles address, write flag, data, and client identifier. MemResponse contains data, client ID, and validity flag. ArbiterState models Idle and Serving states with cycle counter. NumClients and ServiceCycles type-level parameters configure width. memoryArbiter takes client requests and memory response, outputs arbitrated request and per-client responses. filterResp routes responses to requesting clients based on ID. arbiterT implements arbitration with findIndex for round-robin selection. Service cycles parameter ensures fair access duration per client. Grant vector signals which client's request is currently served. topEntity exposes clock, reset, enable, and signal types for synthesis. testInput provides example multi-client request vectors. The file ensures fair access to shared memory resources. Integration with SSISearch provides memory access for tree traversal.

---

## FPGA Module (`hw/fpga/`)

### `hw/fpga/top_level.v`

This file implements the FPGA top-level module integrating SSI and Ranker cores. Parameterized widths for AXI, memory, and LED interfaces enable customization. AXI-Lite slave interface provides register-based control and status access. Memory controller interface connects to external SRAM or DDR. Control register bits start SSI searches and validate ranker inputs. Status register bits indicate search completion and ranker readiness. Configuration register stores operational parameters. Result register provides read-back of computed values. Address map defines register offsets for software access. Byte write enables support partial register updates. State machines manage AXI handshaking protocol compliance. LED outputs display status for debugging. IRQ output signals completion for interrupt-driven software. SSI and Ranker submodule instances connect to internal buses. The file targets Xilinx and Intel FPGA synthesis flows.

---

## Fuzz Testing Module (`hw/fuzz/`)

### `hw/fuzz/fuzz_tensor.zig`

This file implements fuzz testing for the tensor module. Test harnesses exercise tensor creation with random shapes and values. Overflow cases test shape multiplication edge cases. Reference counting tests verify proper retain/release semantics. COW tests ensure copy-on-write creates independent copies. Memory leak detection tracks allocations and frees. Edge cases cover zero-dimension and maximum-size tensors. Operation tests verify matmul, transpose, and element-wise math. Gradient computation tests check numerical correctness. Thread-safety tests run concurrent operations with data race detection. Crash reproduction enables minimizing failing inputs. The file uses std.testing for assertion and reporting. Random seed control enables reproducible test runs. Integration with CI enables continuous fuzz testing. Coverage tracking identifies untested code paths. Results logging captures failure cases for debugging.

### `hw/fuzz/fuzz_ssi.zig`

This file implements fuzz testing for the SSI index module. Random sequence generation creates varied token inputs. Insertion tests verify tree structure integrity. Lookup tests confirm correct segment retrieval. Collision handling tests force hash conflicts. Deletion tests check proper node and chain removal. Memory tracking verifies no leaks during operations. Depth limiting tests verify max height enforcement. Empty tree edge cases test boundary conditions. Large-scale tests stress tree with thousands of entries. Concurrent access tests verify thread safety. The file provides reproducible test execution with fixed seeds. Crash minimization reduces failing inputs for debugging. Performance profiling measures operation latencies. Integration with CI runs tests on each commit. Coverage analysis identifies untested branches.

### `hw/fuzz/fuzz_memory.zig`

This file implements fuzz testing for memory allocators. Arena allocation tests verify alignment and bounds. Pool allocation tests exercise all size classes. Slab allocation tests mixed-size workloads. Secure zeroing tests verify memory clearing. Concurrent allocation tests stress thread safety. Overflow tests attempt allocations exceeding capacity. Fragmentation tests measure utilization under load. Free-list integrity tests verify proper linking. Double-free detection prevents memory corruption. Use-after-free detection catches dangling access. Memory statistics tests verify accounting accuracy. Reset tests ensure clean state restoration. The file enables systematic memory subsystem validation. Integration with address sanitizer catches undefined behavior. Performance benchmarks measure allocation throughput.

---

## Verification Module (`src/verification/`)

### Agda Files (`src/verification/agda/`)

#### `src/verification/agda/RSF.agda`

This file provides formal verification of RSF properties in Agda with dependent types. The module imports Data.Rational for exact arithmetic without floating-point errors. Abstract postulates for exp and log establish axiomatic foundations for transcendental functions. exp-positive-value, exp-zero-is-one, exp-monotonic form the exponential axiom set. log-exp-inverse and exp-log-inverse establish bijection between exp and log. safe-div-ℚ provides division with well-defined behavior on zero denominators. clamp-rational implements bounded clamping with decidable comparison. clamp-in-bounds-lower and clamp-in-bounds-upper prove clamping respects bounds. clamp-idempotent proves repeated clamping is identity. RSFLayerWeights record bundles spectral and temporal weights with clip bounds. vector-clamp-rational applies clamping element-wise to vectors. vector-exp-rational and vector-log-rational lift functions to vectors. vector-mul-rational implements element-wise multiplication. vector-div-rational uses safe division for inverse operations. rsf-forward-inverse-identity proves forward composed with inverse equals identity.

#### `src/verification/agda/Tensor.agda`

This file formalizes tensor operations with dependent types for shape safety. Shape indexed by natural number list encodes dimensions at type level. TensorData wraps Vec ℚ n for fixed-size rational element storage. shape-size computes total elements with recursive multiplication. Shape equality uses list equality decidable procedure. Broadcast compatibility checks dimension alignment per broadcasting rules. Strides computation derives memory layout from shape. Index bounds checking uses Fin types for safe element access. Matrix multiplication specification uses nested sums over contracted dimension. Transpose specification permutes shape according to axis list. The file proves operation equivalences for optimization justification. Element-wise operations preserve shape in type signatures. Reduction operations decrease rank with correct element count. Memory layout lemmas connect abstract operations to implementation. Integration with RSF uses these specifications for correctness arguments.

#### `src/verification/agda/Types.agda`

This file formalizes fixed-point types with overflow detection properties. Fixed-point representation uses integers with implicit scale factors. FP16-mul-overflow proves 16-bit multiplication stays in 32-bit range. FP32-mul-overflow proves 32-bit multiplication stays in 64-bit range. FP64-mul-overflow proves 64-bit multiplication stays in 128-bit range. Wide128-Max correctly bounds the 128-bit intermediate range. check-wide-product-32 and check-wide-product-64 validate products against bounds. Division by zero returns zero as safe default behavior. Overflow detection uses comparison against type maximum values. Conversion functions between fixed-point and rational are specified. Precision loss bounds quantify representation error. Arithmetic properties (associativity, commutativity) are proven. The file connects implementation to mathematical semantics. Integration with tensor operations uses these bounds for safety. Error propagation analysis tracks precision through computations.

#### `src/verification/agda/SFDVerification.agda`

This file proves correctness properties of the SFD optimizer. Bias correction formula uses exact division: value / (1 - β^step). bias-correction-denom-positive ensures denominator is positive for valid steps. Momentum update preserves finiteness with bounded inputs. Velocity update accumulates squared gradients with exponential decay. Fisher diagonal estimation converges to gradient variance. Warmup scaling smoothly increases effective learning rate. Clipping ensures bounded updates preventing instability. Step counting uses saturating arithmetic avoiding overflow. Convergence properties depend on hyperparameter constraints. The file proves update preserves parameter bounds. Gradient norm computation uses correct L2 formula. Integration with training loop uses these guarantees. The file connects to distributed gradient aggregation correctness. Mathematical foundations reference Adam and natural gradient literature.

### Isabelle Files (`src/verification/isabelle/`)

#### `src/verification/isabelle/Tensor.thy`

This theory formalizes tensor operations in Isabelle/HOL. shape_size computes total elements with primitive recursion. shape_size_positive proves non-empty valid shapes yield positive size. compute_strides derives memory layout strides from shape. tensor_error datatype enumerates possible failure modes. cow_state and refcount_state model copy-on-write semantics. mutex_state formalizes locking state for thread safety proofs. tensor_spec record bundles data with refcount, COW state, and mutex. tensor_retain increments refcount and marks shared. tensor_ensure_writable copies data when COW state is Shared. Lemmas prove copy preserves values and ensure exclusive state. refcount management lemmas verify correct increment and decrement. Mutex lock/unlock lemmas verify state transitions. The theory connects to Memory.thy for allocator integration. Type-theoretic shape tracking uses parametric polymorphism. Memory safety properties derive from COW and refcount invariants.

#### `src/verification/isabelle/RSF.thy`

This theory formalizes RSF reversibility in Isabelle/HOL. Coupling function definitions specify forward transformation. Inverse coupling definitions specify backward transformation. Forward-inverse composition lemma proves exact recovery. Clipping preserves invertibility within bounds. Matrix operations use HOL-Multivariate_Analysis library. Fixed-point arithmetic bounds connect to Types.thy. Layer stacking preserves global invertibility. Jacobian determinant computation for normalizing flows. Gradient computation correctness uses chain rule. Parameter update preserves layer structure. Integration with formal verification runner uses this theory. Proof automation uses Isabelle's simplifier and tactics. The theory exports lemmas for use in other modules. Documentation comments explain mathematical foundations.

### Viper Files (`src/verification/viper/`)

#### `src/verification/viper/Tensor.vpr`

This file provides separation logic verification of tensor operations in Viper. Tensor predicate specifies ownership of data, refcount, shape, and mutex fields. TensorNonNegative strengthens predicate with non-negative element constraint. shapeSize function recursively computes total elements with positive shape precondition. isValidShape checks dimension bounds for well-formed tensors. tensor_create method allocates and initializes tensor with postconditions. tensor_retain method increments refcount with permission transfer. tensor_release method decrements refcount with conditional deallocation. tensor_ensure_writable copies on shared state for exclusive access. Method contracts use fold/unfold for predicate manipulation. Loop invariants verify element-wise operations. Memory safety follows from predicate ownership discipline. Shape preservation verified for operations. Integration with Memory.vpr for allocator specifications. Framing ensures operations affect only owned heap regions.

---

## Zero-Knowledge Module (`src/zk/`)

### `src/zk/inference_trace.circom`

This file implements zero-knowledge proof circuits for verifiable inference. Poseidon hash chains provide efficient field-friendly hashing. FIXED_POINT_SCALE and Taylor coefficients support fixed-point arithmetic in circuits. PoseidonChain template chains Poseidon calls over variable-length inputs. Chunk size adaptation handles input arrays of different sizes. Signal declarations enforce constraint satisfaction for soundness. Intermediate signals store hash chain state between chunks. Input validation ensures values are within field bounds. RSF forward pass is encoded as arithmetic constraints. Weight commitments bind to specific model parameters. Inference result commitments prove output correctness. Poseidon parameters use verified secure constants. Circuit size optimization minimizes constraint count. The file targets Groth16 and PLONK proof systems. Integration with snarkjs enables proof generation and verification. Batch verification amortizes prover cost over multiple inferences.

---

## Core Relational Module (`src/core_relational/`)

### `src/core_relational/mod.zig`

This file serves as the public interface for the core_relational subsystem. All submodule imports aggregate into a single namespace. Re-exports expose key types: SelfSimilarRelationalGraph, Node, Edge, EdgeQuality. Quantum types include RelationalQuantumLogic, QuantumState, LogicGate. ZRuntime types expose variable, history, and execution tracking. ChaosCoreKernel and related types provide content-addressable storage. RelationalGraphProcessingUnit types enable hardware simulation. ESSO optimizer types support symmetry-aware optimization. CREV pipeline types handle relation extraction and validation. FNDS types provide fractal data structure navigation. TemporalGraph types enable time-versioned graph queries. VPU types support vector processing simulation. FormalVerificationEngine types provide proof checking. SecurityProofs types enable information flow verification. TypeTheory types support dependent type checking.

### `src/core_relational/nsir_core.zig`

This file implements the Node-Structured Information Representation graph. EdgeQuality enum models quantum-inspired edge states: superposition, entangled, coherent, collapsed, fractal. Node struct stores ID, data, quantum state (complex amplitude), phase, and metadata. Clone and setMetadata methods enable deep copying and property updates. Edge struct connects source to destination with weight, quality, and metadata. EdgeKey provides hash-based edge lookup with custom context. SelfSimilarRelationalGraph manages nodes and edges with fractal depth tracking. Node addition stores nodes by ID with collision handling. Edge addition appends to adjacency lists keyed by source node. Quantum gate functions (Hadamard, Pauli-X/Y/Z, Phase, Identity) transform node states. getNeighbors returns adjacent nodes for graph traversal. Topology hash computation enables efficient graph comparison. The file provides foundation for all graph-based algorithms. Integration with formal verification uses graph invariants. Memory management ensures proper cleanup of all allocated data.

### `src/core_relational/quantum_logic.zig`

This file implements quantum circuit simulation for hybrid classical-quantum computing. LogicGate enum defines supported gates: Hadamard, Pauli, Phase, CNOT, Toffoli, Relational. QuantumState struct holds amplitude (real/imaginary), phase, and entanglement degree. normalize adjusts amplitude to unit magnitude. magnitude and probability compute state observables. QuantumCircuit manages qubit states and gate history. applyGate dispatches to gate-specific implementations. Single-qubit gates modify individual qubit states. Two-qubit gates (CNOT) create entanglement between qubits. Measurement collapses superposition with probabilistic outcome. MeasurementResult records outcome, probability, and collapsed state. Gate history enables circuit replay and debugging. The file supports quantum-classical hybrid optimization. Integration with distributed trainer uses quantum gradient computation. Error handling covers invalid qubit indices and gate misapplication.

### `src/core_relational/ibm_quantum.zig`

This file provides client integration with IBM Quantum cloud services. IBMQuantumClient stores allocator, API token, CRN, and HTTP client. Initialization duplicates credentials for ownership. CRN can be overridden or read from IBM_QUANTUM_CRN environment variable. submitJob posts QASM circuit strings to IBM's job API. Request construction includes authorization header and JSON payload. Response parsing extracts job ID from submission response. getJobResult polls job status until completion. Result extraction returns measurement counts. Error handling covers network failures and API errors. Memory cleanup frees duplicated credentials and HTTP client. Integration with distributed trainer submits VQE circuits. Job timeouts prevent hanging on stalled quantum jobs. The file abstracts cloud quantum access for training integration.

### `src/core_relational/formal_verification.zig`

This file implements a formal verification engine for graph invariants. InvariantType enum covers connectivity, symmetry, coherence, entanglement, fractal dimension, quantum state, memory safety, type safety, temporal consistency. ProofRule enum defines logical inference rules from axiom to consequence. Proposition represents logical statements with type and string content. ProofStep chains propositions with justifying rules. FormalVerificationEngine manages context, propositions, rules, and proof state. addAxiom and deriveProposition construct proofs. checkInvariant verifies specific invariant types against graphs. verifyMemorySafety checks allocation/deallocation pairing. verifyTypeSafety checks type consistency of operations. verifyTemporalConsistency checks temporal ordering. Integration with distributed training validates invariants during optimization. Proof serialization enables proof persistence and replay. The file provides formal grounding for system correctness claims.

### `src/core_relational/z_runtime.zig`

This file implements the Z relational runtime for dynamic variable tracking. HistoryEntryType enum: assign, transform, relate, measure, entangle. HistoryEntry records operation type, value, and timestamp. ExecutionAction enum covers variable lifecycle and operations. ExecutionHistoryEntry tracks action, targets, operation type, and results. ZVariable stores name, value, quantum state, and operation history. ZRuntime manages variables with creation, deletion, and transformation. Relational operations connect variables with typed relationships. Entanglement links variable states for correlated evolution. Measurement collapses variable quantum states with recorded outcomes. SystemState serializes complete runtime state for checkpointing. Replay functionality enables deterministic re-execution from history. Integration with quantum logic uses runtime for state management. Memory cleanup frees all variables and history on destruction.

### `src/core_relational/chaos_core.zig`

This file implements content-addressable storage and dynamic task scheduling. MemoryBlockState enum: free, allocated, entangled, migrating. MemoryBlock stores ID, content hash, data, size, state, affinity, access count, and entangled blocks. ContentAddressableStorage maps content hashes to blocks. Store and retrieve operations use SHA-256 hashing. DynamicTaskScheduler manages priority queues for task execution. TaskDescriptor holds task metadata and execution context. ProcessingCore simulates multi-core execution with state tracking. ChaosCoreKernel orchestrates storage and scheduling. Load balancing distributes tasks based on core utilization. Entropy-based scheduling introduces controlled randomness. Statistics tracking monitors storage and scheduler performance. Integration with fractal data structures enables hierarchical caching. Memory management ensures proper block lifecycle handling.

### `src/core_relational/r_gpu.zig`

This file simulates a relational graph processing unit architecture. CoreState enum: idle, processing, communicating, power_gated. MessageType enum: weight_update, graph_sync, isomorphism_result, power_control, data_transfer. ProcessingCore tracks position, state, neighbors, local graph, and message queue. NoCMessage bundles type, source, destination, and payload. AsynchronousNoC implements network-on-chip message routing. RelationalGraphProcessingUnit manages core grid and NoC. GraphIsomorphismProcessor detects graph structural equivalence. DynamicEdgeWeighting adapts edge weights based on usage patterns. SparseActivationManager tracks active portions for power efficiency. PowerGatingController manages core sleep states. Statistics aggregate processing, communication, and energy metrics. The file models hardware for architecture exploration. Integration with optimization uses RGPU for graph operations.

### `src/core_relational/esso_optimizer.zig`

This file implements the Entangled Stochastic Symmetry Optimizer. SymmetryGroup enum: identity, reflection, rotation variants, translation. SymmetryTransform applies group elements to graph coordinates. SymmetryPattern records detected symmetries with confidence scores. EntanglementInfo tracks node pair entanglement relationships. ObjectiveFunction type alias for graph scoring functions. defaultGraphObjective, connectivityObjective, quantumCoherenceObjective, fractalDimensionObjective provide built-in objectives. EntangledStochasticSymmetryOptimizer manages optimization state. OptimizationStep applies symmetry-aware perturbations. Stochastic sampling explores symmetry-constrained search space. Entanglement guides correlated parameter updates. cloneGraph creates deep copies for speculative evaluation. Statistics track objective values and symmetry exploitation. Integration with distributed training provides quantum-inspired optimization. The file combines group theory with stochastic optimization.

### `src/core_relational/crev_pipeline.zig`

This file implements the Continuous Relation Extraction and Validation pipeline. ExtractionStage enum: tokenization, triplet_extraction, validation, integration, indexing. RelationalTriplet stores subject, relation, object, confidence, source hash, and metadata. ValidationResult records validation outcome with error details. KnowledgeGraphIndex provides efficient triplet lookup. StreamBuffer enables streaming pipeline processing. TokenizerConfig specifies extraction parameters. CREVPipeline orchestrates multi-stage extraction. Triplet extraction uses pattern matching on token sequences. Validation checks consistency with existing knowledge graph. Integration merges validated triplets into graph. Indexing builds lookup structures for efficient querying. Statistics track extraction rates and validation accuracy. The file enables continuous knowledge acquisition. Integration with graph structures uses extracted triplets. Error handling manages malformed inputs and conflicts.

### `src/core_relational/fnds.zig`

This file implements the Fractal Nested Data Structure for hierarchical storage. FNDSStatistics tracks trees, indices, cache performance, and memory usage. FractalNodeData stores ID, data, weight, scale, signature, and metadata. FractalEdgeData links nodes with weight and scale inheritance. FractalLevel represents one level of the fractal hierarchy. FractalTree manages levels with cross-level connections. SelfSimilarIndex provides pattern-based lookup across levels. PatternLocation records level and position for pattern matches. LRUCache implements least-recently-used eviction for hot data. LRUCacheEntry tracks key, value, and access ordering. TraversalOrder enum: depth_first, breadth_first, fractal_order. TraversalCallback type for visitor pattern traversal. FNDSManager orchestrates trees, indices, and caches. The file provides efficient hierarchical data access. Integration with graph operations uses fractal organization. Statistics enable cache tuning and capacity planning.

### `src/core_relational/temporal_graph.zig`

This file implements time-versioned graphs for temporal reasoning. Timestamp type alias for i64 nanosecond precision. NodeVersion records version number, timestamp, quantum data, and properties. EdgeVersion records version number, timestamp, weight, quality, and properties. TemporalNode manages version history for nodes. TemporalEdge manages version history for edges. GraphSnapshot represents graph state at a specific time. TemporalQuery specifies time range and filter criteria. TemporalQueryResult returns matching nodes and edges. TemporalGraph manages temporal nodes and edges with versioning. addNodeVersion and addEdgeVersion append new versions. getNodeAtTime and getEdgeAtTime retrieve historical state. HistoryEntry records graph-level modifications. The file enables time-travel queries over graph history. Integration with verification uses temporal consistency checks. Memory management handles version pruning and compaction.

### `src/core_relational/vpu.zig`

This file simulates a vector processing unit for SIMD operations. VectorType enum: f32x4, f32x8, f64x2, f64x4, i32x4, i32x8. Each type specifies lanes, element size, total size, and alignment. VectorError covers invalid operations, type mismatches, and bounds errors. SimdVector generic implements SIMD operations for any supported type. Arithmetic operations: add, sub, mul, div with element-wise semantics. Reduction operations: sum, product, min, max across lanes. Comparison operations return masks for conditional selection. Load and store operations handle aligned memory access. Shuffle operations permute lanes according to index vectors. VPU struct manages vector registers and operation dispatch. Statistics track instruction counts and register pressure. The file models SIMD hardware for optimization. Integration with tensor operations uses VPU for vectorization. Error handling validates types and bounds before operations.

### `src/core_relational/type_theory.zig`

This file implements a dependent type theory for formal verification. TypeTheoryError covers type mismatches, linearity violations, and proof failures. TypeKind enum includes base types, dependent functions, dependent pairs, universes, and identity types. TypeExpression represents type terms with kind and subexpressions. TermExpression represents value terms with type annotations. Context manages variable bindings for type checking. TypeChecker implements typing rules and judgments. Type unification handles polymorphic type inference. Subtyping checks structural compatibility. Linearity tracking enforces linear type discipline. Universe levels prevent impredicativity. Identity type formation and elimination rules. The file provides formal type theory for security proofs. Integration with formal verification uses type judgments. Category theory constructs model type composition.

### `src/core_relational/security_proofs.zig`

This file implements information flow security verification. SecurityLevel enum: PUBLIC, INTERNAL, CONFIDENTIAL, SECRET, TOP_SECRET. AccessRights flags: READ, WRITE, EXECUTE, DELETE, ADMIN. SecurityLabel combines level, compartments, and integrity. Principal represents security subjects with clearance. Object represents security objects with classification. BellLaPadulaPolicy enforces no-read-up, no-write-down. BibaPolicy enforces integrity with no-read-down, no-write-up. NonInterference verifies information flow isolation. MerkleProof enables authenticated data structures. HashChain provides append-only integrity. CommitmentScheme supports commit-reveal protocols. The file proves security properties of graph operations. Integration with formal verification uses security assertions. Cryptographic utilities support proof generation.

---

## Scripts (`scripts/` and `src/scripts/`)

### `scripts/verify_all.sh`

This script orchestrates formal verification across all proof systems. Cache directory checking ensures verification libraries are bootstrapped. Results directory creation organizes outputs by proof system. run_verification function executes verifiers with timing and logging. Lean4 verification uses lake build with Mathlib dependency. Isabelle verification uses isabelle build for theory compilation. Agda verification uses agda with --without-K flag. Viper verification uses Silicon backend with Z3. TLA+ verification uses TLC model checker. Artifact collection gathers compiled proof objects. Summary generation reports pass/fail status for each system. Exit code reflects overall verification status. Integration with CI enables automated verification. Error output capture aids debugging failures. The script provides comprehensive formal assurance.

### `src/scripts/check_proofs_all.py`

This Python script checks proof files for completeness and validity. Prover configuration maps file extensions to verification commands. Placeholder detection finds TODO markers indicating incomplete proofs. Type checking invokes prover-specific commands. Result aggregation collects status across all files. Color-coded output aids visual inspection. Parallel execution speeds up multi-file checking. Exit codes enable CI integration. Path handling normalizes across platforms. Environment variable configuration for tool paths. Semantic directory traversal finds all proof files. The script provides lightweight proof checking. Integration with git hooks enables pre-commit verification. Summary reporting counts passes, failures, and placeholders.

### `src/scripts/generate_hungarian_dataset.py`

This script generates Hungarian language datasets for tokenizer training. Text preprocessing handles Hungarian-specific characters. Sentence segmentation uses language-appropriate rules. Token frequency counting informs vocabulary selection. Output formatting matches training data expectations. File handling with proper Unicode encoding. Configurable sample counts and length limits. Random sampling for train/validation splits. Statistics output for dataset characterization. Integration with MGT tokenizer training pipeline. Error handling for malformed input files.

### `src/scripts/modal_train.py`

This script implements Modal cloud integration for distributed training. Modal function definitions wrap training loops. GPU specification requests appropriate hardware. Volume mounting provides data access. Checkpointing saves progress between Modal invocations. Environment setup installs required dependencies. Training loop calls RSF forward and SFD update. Logging tracks loss and metrics. Error handling manages Modal execution failures. Integration with distributed trainer architecture. Configuration through environment variables and arguments.

---

## Test Files (`src/tests/`)

### `src/tests/stress_tensor_refcount.zig`

This file implements stress tests for tensor reference counting. High-concurrency tests spawn many threads operating on shared tensors. Retain/release ordering tests verify atomic operation correctness. COW triggering tests verify copy-on-write semantics under load. Memory leak detection tracks allocation balance. Race condition detection through ThreadSanitizer compatibility. Edge case tests cover overflow and underflow scenarios. Long-running tests verify stability over time. Statistics collection measures operation latencies. Reproducible seeds enable debugging failures. Integration with CI runs tests on each commit. The file provides confidence in memory safety. Error injection tests recovery from allocation failures.

---

## Main Entry Points (`src/`)

### `src/main.zig`

This file provides the main entry point for the JAIDE v40 application. MainConfig defines default hyperparameters and limits. Config struct parses command-line arguments with validation. Component initialization creates RSF, MGT, SFD, SSI, and Ranker. Training loop iterates epochs with batch processing. Validation evaluation computes held-out metrics. REPL mode enables interactive inference. Model saving exports trained components. Memory cleanup frees all allocated resources. Error handling reports failures with context. Logging tracks training progress. Integration with all modules exercises full pipeline. The file demonstrates complete system usage.

### `src/inference_server_main.zig`

This file provides the entry point for the inference server binary. Command-line parsing extracts configuration options. Server initialization loads models and starts listeners. Signal handling enables graceful shutdown. Logging configuration sets verbosity levels. The file enables deployment as standalone service.

### `src/main_distributed.zig`

This file provides the entry point for distributed training. World size and rank parsing from environment or arguments. Coordinator initialization establishes NCCL communication. Training loop with gradient synchronization. Checkpointing saves distributed state. The file enables multi-GPU training execution.

### `src/main_gpu.zig`

This file provides GPU-accelerated training entry point. Device selection and initialization. Futhark context creation. Training loop with GPU-accelerated operations. Memory transfer optimization. The file enables single-GPU accelerated training.

---

This document provides complete architectural documentation of JAIDE v40, covering all implementation files with their purposes, algorithms, data structures, and integration points.
