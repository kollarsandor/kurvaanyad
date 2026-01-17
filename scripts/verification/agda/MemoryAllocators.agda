{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module MemoryAllocators where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_; _≟_; s≤s; z≤n; _≤?_; _<?_)
open import Data.Nat.Properties using (+-assoc; +-comm; *-assoc; *-comm; ≤-refl; ≤-trans; <-trans; n≤1+n; ≤-pred; m+n∸n≡m; +-mono-≤)
open import Data.List using (List; []; _∷_; length; map; foldr; filter; all)
open import Data.Vec using (Vec; []; _∷_; lookup; _++_; head; tail; splitAt; replicate)
open import Data.Fin using (Fin; zero; suc; toℕ; fromℕ<; inject₁; raise)
open import Data.Bool using (Bool; true; false; _∧_; _∨_; not; if_then_else_)
open import Relation.Binary.PropositionalEquality using (_≡_; _≢_; refl; sym; trans; cong; cong₂; subst; module ≡-Reasoning)
open import Relation.Nullary using (¬_; Dec; yes; no)
open import Relation.Nullary.Decidable using (⌊_⌋)
open import Data.Product using (_×_; _,_; proj₁; proj₂; ∃; Σ; ∃-syntax)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Function using (_∘_; id; _$_)
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Maybe using (Maybe; just; nothing)
open import Level using (Level; _⊔_)
open ≡-Reasoning

PageSize : ℕ
PageSize = 4096

record MemoryBlock : Set where
  constructor mkMemoryBlock
  field
    base : ℕ
    size : ℕ
    allocated : Bool

open MemoryBlock

data AllocatorState : Set where
  mkAllocatorState : (total-size : ℕ) → (offset : ℕ) → (blocks : List MemoryBlock) → AllocatorState

get-total-size : AllocatorState → ℕ
get-total-size (mkAllocatorState ts _ _) = ts

get-offset : AllocatorState → ℕ
get-offset (mkAllocatorState _ off _) = off

get-blocks : AllocatorState → List MemoryBlock
get-blocks (mkAllocatorState _ _ bs) = bs

div-helper : ℕ → ℕ → ℕ → ℕ
div-helper zero _ _ = zero
div-helper (suc n) divisor zero = suc (div-helper n divisor divisor)
div-helper (suc n) divisor (suc counter) = div-helper n divisor counter

_div_ : ℕ → ℕ → ℕ
_ div zero = zero
n div (suc d) = div-helper n (suc d) (suc d)

alignForward : ℕ → ℕ → ℕ
alignForward value zero = value
alignForward value (suc a) = ((value + a) div (suc a)) * (suc a)

lemma-alignForward-zero : ∀ (value : ℕ) → alignForward value 0 ≡ value
lemma-alignForward-zero value = refl

record Arena : Set where
  constructor mkArena
  field
    buffer-size : ℕ
    offset : ℕ
    offset-valid : offset ≤ buffer-size

open Arena

arena-init : (size : ℕ) → Arena
arena-init size = mkArena (alignForward size PageSize) 0 z≤n

arena-alloc : Arena → ℕ → ℕ → Maybe (ℕ × Arena)
arena-alloc arena size alignment with alignForward (offset arena) alignment
... | aligned-offset with aligned-offset + size ≤? buffer-size arena
...   | yes p = just (aligned-offset , mkArena (buffer-size arena) (aligned-offset + size) p)
...   | no _ = nothing

arena-reset : Arena → Arena
arena-reset arena = mkArena (buffer-size arena) 0 z≤n

theorem-arena-reset-preserves-buffer : ∀ (arena : Arena) → buffer-size (arena-reset arena) ≡ buffer-size arena
theorem-arena-reset-preserves-buffer arena = refl

theorem-arena-reset-zeros-offset : ∀ (arena : Arena) → offset (arena-reset arena) ≡ 0
theorem-arena-reset-zeros-offset arena = refl

arena-allocated : Arena → ℕ
arena-allocated arena = offset arena

arena-remaining : Arena → ℕ
arena-remaining arena = buffer-size arena ∸ offset arena

theorem-arena-allocated-plus-remaining : ∀ (arena : Arena) → arena-allocated arena + arena-remaining arena ≡ buffer-size arena
theorem-arena-allocated-plus-remaining arena = helper (buffer-size arena) (offset arena) (offset-valid arena)
  where
  helper : ∀ (m n : ℕ) → n ≤ m → n + (m ∸ n) ≡ m
  helper m zero z≤n = refl
  helper (suc m) (suc n) (s≤s p) = cong suc (helper m n p)

data SlabState : ℕ → Set where
  mkSlabState : (num-blocks : ℕ) → (block-size : ℕ) → (free-blocks : List (Fin num-blocks)) → SlabState num-blocks

slab-num-blocks : ∀ {n} → SlabState n → ℕ
slab-num-blocks {n} _ = n

slab-block-size : ∀ {n} → SlabState n → ℕ
slab-block-size (mkSlabState _ bs _) = bs

slab-free-blocks : ∀ {n} → SlabState n → List (Fin n)
slab-free-blocks (mkSlabState _ _ fb) = fb

slab-init : (num-blocks : ℕ) → (block-size : ℕ) → SlabState num-blocks
slab-init num-blocks block-size = mkSlabState num-blocks block-size []

slab-alloc : ∀ {n} → SlabState n → Maybe (Fin n × SlabState n)
slab-alloc (mkSlabState num-blocks block-size []) = nothing
slab-alloc (mkSlabState num-blocks block-size (x ∷ xs)) = just (x , mkSlabState num-blocks block-size xs)

theorem-slab-alloc-decreases-free : ∀ {n} (slab : SlabState n) (result : Fin n × SlabState n) →
  slab-alloc slab ≡ just result →
  length (slab-free-blocks (proj₂ result)) ≡ length (slab-free-blocks slab) ∸ 1
theorem-slab-alloc-decreases-free (mkSlabState num-blocks block-size []) result ()
theorem-slab-alloc-decreases-free (mkSlabState num-blocks block-size (x ∷ xs)) result refl = refl

slab-free : ∀ {n} → SlabState n → Fin n → SlabState n
slab-free (mkSlabState num-blocks block-size free-blocks) block-idx = 
  mkSlabState num-blocks block-size (block-idx ∷ free-blocks)

theorem-slab-free-increases-free : ∀ {n} (slab : SlabState n) (block : Fin n) →
  length (slab-free-blocks (slab-free slab block)) ≡ suc (length (slab-free-blocks slab))
theorem-slab-free-increases-free (mkSlabState num-blocks block-size free-blocks) block = refl

theorem-slab-alloc-free-identity : ∀ {n} (slab : SlabState n) (result : Fin n × SlabState n) →
  slab-alloc slab ≡ just result →
  slab-free-blocks (slab-free (proj₂ result) (proj₁ result)) ≡ slab-free-blocks slab
theorem-slab-alloc-free-identity (mkSlabState num-blocks block-size []) result ()
theorem-slab-alloc-free-identity (mkSlabState num-blocks block-size (x ∷ xs)) result refl = refl

data PoolState : ℕ → Set where
  mkPoolState : (num-blocks : ℕ) → (block-size : ℕ) → (free-list-head : Maybe (Fin num-blocks)) → (used-count : ℕ) → PoolState num-blocks

pool-init : (num-blocks : ℕ) → (block-size : ℕ) → PoolState num-blocks
pool-init zero block-size = mkPoolState zero block-size nothing 0
pool-init (suc n) block-size = mkPoolState (suc n) block-size (just zero) 0

pool-alloc : ∀ {n} → PoolState n → Maybe (Fin n × PoolState n)
pool-alloc (mkPoolState num-blocks block-size nothing used) = nothing
pool-alloc (mkPoolState num-blocks block-size (just head-idx) used) = 
  just (head-idx , mkPoolState num-blocks block-size nothing (suc used))

pool-state-parts : ∀ {n} → PoolState n → (ℕ × ℕ × Maybe (Fin n) × ℕ)
pool-state-parts (mkPoolState nb bs fh uc) = (bs , nb , fh , uc)

pool-block-size : ∀ {n} → PoolState n → ℕ
pool-block-size (mkPoolState _ bs _ _) = bs

pool-free-head : ∀ {n} → PoolState n → Maybe (Fin n)
pool-free-head (mkPoolState _ _ fh _) = fh

pool-used-count : ∀ {n} → PoolState n → ℕ
pool-used-count (mkPoolState _ _ _ uc) = uc

theorem-pool-alloc-increases-used : ∀ {n} (pool : PoolState n) (result : Fin n × PoolState n) →
  pool-alloc pool ≡ just result →
  ∃[ used ] (pool-used-count (proj₂ result) ≡ suc used)
theorem-pool-alloc-increases-used (mkPoolState num-blocks block-size nothing used) result ()
theorem-pool-alloc-increases-used (mkPoolState num-blocks block-size (just head-idx) used) result refl = used , refl

pool-free : ∀ {n} → PoolState n → Fin n → PoolState n
pool-free (mkPoolState num-blocks block-size free-list-head zero) block-idx = 
  mkPoolState num-blocks block-size (just block-idx) zero
pool-free (mkPoolState num-blocks block-size free-list-head (suc used)) block-idx = 
  mkPoolState num-blocks block-size (just block-idx) used

theorem-pool-free-decreases-used : ∀ {n} (pool : PoolState n) (block : Fin n) →
  pool-used-count pool ≢ 0 →
  pool-used-count (pool-free pool block) ≡ pool-used-count pool ∸ 1
theorem-pool-free-decreases-used (mkPoolState nb bs fh zero) block pf = ⊥-elim (pf refl)
theorem-pool-free-decreases-used (mkPoolState nb bs fh (suc used)) block pf = refl

data BuddyTree : ℕ → Set where
  leaf : BuddyTree 0
  node : ∀ {n} → Bool → BuddyTree n → BuddyTree n → BuddyTree (suc n)

buddy-tree-height : ∀ {n} → BuddyTree n → ℕ
buddy-tree-height {n} _ = n

buddy-tree-mark : ∀ {n} → BuddyTree n → Bool → BuddyTree n
buddy-tree-mark tree true = tree
buddy-tree-mark leaf false = leaf
buddy-tree-mark (node allocated left right) false = node true left right

buddy-tree-unmark : ∀ {n} → BuddyTree n → Bool → BuddyTree n
buddy-tree-unmark tree true = tree
buddy-tree-unmark leaf false = leaf
buddy-tree-unmark (node allocated left right) false = node false left right

theorem-buddy-tree-mark-unmark : ∀ {n} (tree : BuddyTree n) →
  buddy-tree-unmark (buddy-tree-mark tree false) false ≡ buddy-tree-unmark tree false
theorem-buddy-tree-mark-unmark leaf = refl
theorem-buddy-tree-mark-unmark (node allocated left right) = refl

record RefCount : Set where
  constructor mkRefCount
  field
    count : ℕ
    valid : 0 < count

open RefCount

refcount-init : RefCount
refcount-init = mkRefCount 1 (s≤s z≤n)

refcount-inc : RefCount → RefCount
refcount-inc rc = mkRefCount (suc (count rc)) (s≤s z≤n)

refcount-dec : RefCount → Maybe RefCount
refcount-dec (mkRefCount (suc zero) _) = nothing
refcount-dec (mkRefCount (suc (suc n)) _) = just (mkRefCount (suc n) (s≤s z≤n))

theorem-refcount-inc-dec : ∀ (rc : RefCount) →
  ∃[ rc' ] ((refcount-dec (refcount-inc rc) ≡ just rc') × (count rc' ≡ count rc))
theorem-refcount-inc-dec (mkRefCount (suc n) _) = mkRefCount (suc n) (s≤s z≤n) , refl , refl

theorem-refcount-always-positive : ∀ (rc : RefCount) → 0 < count rc
theorem-refcount-always-positive rc = valid rc

data MemorySafetyProperty : Set where
  NoDoubleFree : MemorySafetyProperty
  NoUseAfterFree : MemorySafetyProperty
  NoMemoryLeak : MemorySafetyProperty
  BoundsChecked : MemorySafetyProperty

record SafeMemoryOp : Set where
  constructor mkSafeMemoryOp
  field
    operation : AllocatorState → AllocatorState
    preserves-invariant : ∀ (state : AllocatorState) → get-offset state ≤ get-total-size state → get-offset (operation state) ≤ get-total-size (operation state)

safe-noop : SafeMemoryOp
safe-noop = mkSafeMemoryOp id (λ state inv → inv)

theorem-safe-composition : ∀ (op1 op2 : SafeMemoryOp) →
  ∃[ op3 ] (∀ (state : AllocatorState) → SafeMemoryOp.operation op3 state ≡ SafeMemoryOp.operation op2 (SafeMemoryOp.operation op1 state))
theorem-safe-composition op1 op2 = 
  mkSafeMemoryOp (SafeMemoryOp.operation op2 ∘ SafeMemoryOp.operation op1) 
    (λ state inv → SafeMemoryOp.preserves-invariant op2 (SafeMemoryOp.operation op1 state) (SafeMemoryOp.preserves-invariant op1 state inv)) , 
  λ state → refl

data AllocatorType : Set where
  ArenaAlloc : AllocatorType
  SlabAlloc : AllocatorType
  PoolAlloc : AllocatorType
  BuddyAlloc : AllocatorType

record AllocatorSpec : Set where
  constructor mkAllocatorSpec
  field
    allocator-type : AllocatorType
    min-alignment : ℕ
    max-allocation : ℕ
    thread-safe : Bool

allocator-spec-arena : AllocatorSpec
allocator-spec-arena = mkAllocatorSpec ArenaAlloc 8 0 false

allocator-spec-pool : AllocatorSpec
allocator-spec-pool = mkAllocatorSpec PoolAlloc 8 4096 true

data AccessPattern : Set where
  SingleThreaded : AccessPattern
  MultiThreaded : AccessPattern
  LockFree : AccessPattern

record AllocatorConfig : Set where
  constructor mkAllocatorConfig
  field
    allocator-spec : AllocatorSpec
    allocator-access-pattern : AccessPattern
    allocator-initial-size : ℕ

default-config : AllocatorConfig
default-config = mkAllocatorConfig allocator-spec-arena SingleThreaded 4096

theorem-arena-spec-not-thread-safe : AllocatorSpec.thread-safe allocator-spec-arena ≡ false
theorem-arena-spec-not-thread-safe = refl

theorem-pool-spec-thread-safe : AllocatorSpec.thread-safe allocator-spec-pool ≡ true
theorem-pool-spec-thread-safe = refl

theorem-default-config-single-threaded : AllocatorConfig.allocator-access-pattern default-config ≡ SingleThreaded
theorem-default-config-single-threaded = refl

requires-synchronization : AllocatorConfig → Bool
requires-synchronization cfg with AllocatorConfig.allocator-access-pattern cfg
... | SingleThreaded = false
... | MultiThreaded = true
... | LockFree = false

theorem-single-threaded-no-sync : ∀ (cfg : AllocatorConfig) → AllocatorConfig.allocator-access-pattern cfg ≡ SingleThreaded → requires-synchronization cfg ≡ false
theorem-single-threaded-no-sync cfg pf rewrite pf = refl

theorem-multi-threaded-sync : ∀ (cfg : AllocatorConfig) → AllocatorConfig.allocator-access-pattern cfg ≡ MultiThreaded → requires-synchronization cfg ≡ true
theorem-multi-threaded-sync cfg pf rewrite pf = refl
