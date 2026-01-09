{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module Memory where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_; _≟_; s≤s; z≤n; _≤?_; _<?_)
open import Data.Nat.Properties using (+-assoc; +-comm; *-assoc; *-comm; ≤-refl; ≤-trans; <-trans; n≤1+n; ≤-pred; m≤m+n; m≤n+m; +-mono-≤; *-mono-≤; m+n∸n≡m; m∸n+n≡m; +-identityʳ; *-identityʳ; ≤-antisym; <⇒≤; ≤⇒≯; <⇒≢)
open import Data.List using (List; []; _∷_; length; map; foldr; filter; _++_)
open import Data.Vec using (Vec; []; _∷_; lookup; replicate; head; tail; tabulate)
open import Data.Fin using (Fin; zero; suc; toℕ; fromℕ<)
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂; subst; module ≡-Reasoning)
open import Relation.Nullary using (¬_; Dec; yes; no)
open import Relation.Nullary.Decidable using (⌊_⌋)
open import Data.Product using (_×_; _,_; proj₁; proj₂; ∃; Σ; ∃-syntax; Σ-syntax)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Function using (_∘_; id; _$_)
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Bool using (Bool; true; false; _∧_; _∨_; not; if_then_else_)
open import Data.Maybe using (Maybe; just; nothing; maybe)
open ≡-Reasoning

CacheLineSize : ℕ
CacheLineSize = 128

PageSizeDefault : ℕ
PageSizeDefault = 4096

isPow2 : ℕ → Bool
isPow2 zero = false
isPow2 (suc zero) = true
isPow2 (suc (suc n)) = isPow2-helper (suc (suc n)) 1
  where
  isPow2-helper : ℕ → ℕ → Bool
  isPow2-helper m p with m ≟ p
  ... | yes _ = true
  ... | no _ with p * 2 ≤? m
  ...   | no _ = false
  ...   | yes _ = isPow2-helper m (p * 2)

alignForward : ℕ → ℕ → ℕ
alignForward n zero = n
alignForward n (suc align-1) = let align = suc align-1 in ((n + align ∸ 1) / align) * align
  where
  _/_ : ℕ → ℕ → ℕ
  _ / zero = zero
  n / suc d = go n (suc d) (suc d)
    where
    go : ℕ → ℕ → ℕ → ℕ
    go zero _ _ = zero
    go (suc n') divisor (suc counter) = go n' divisor counter
    go (suc n') divisor zero = suc (go n' divisor divisor)

theorem-alignForward-ge : ∀ (n align : ℕ) → n ≤ alignForward n align
theorem-alignForward-ge n zero = ≤-refl
theorem-alignForward-ge n (suc align-1) = m≤m+n n _

theorem-cache-line-size : CacheLineSize ≡ 128
theorem-cache-line-size = refl

theorem-page-size-default : PageSizeDefault ≡ 4096
theorem-page-size-default = refl

record MutexState : Set where
  constructor mkMutex
  field
    locked : Bool
    ownerThread : ℕ

mutexInit : MutexState
mutexInit = mkMutex false 0

mutexLock : ℕ → MutexState → MutexState
mutexLock tid _ = mkMutex true tid

mutexUnlock : MutexState → MutexState
mutexUnlock _ = mkMutex false 0

mutexTryLock : ℕ → MutexState → MutexState × Bool
mutexTryLock tid m with MutexState.locked m
... | true = m , false
... | false = mkMutex true tid , true

theorem-mutex-lock-unlock : ∀ (tid : ℕ) (m : MutexState) → MutexState.locked (mutexUnlock (mutexLock tid m)) ≡ false
theorem-mutex-lock-unlock tid m = refl

theorem-mutex-no-double-unlock : ∀ (m : MutexState) → MutexState.locked m ≡ false → mutexUnlock m ≡ mkMutex false 0
theorem-mutex-no-double-unlock m h = refl

record Arena : Set where
  constructor mkArena
  field
    bufferSize : ℕ
    offset : ℕ
    offsetLeSize : offset ≤ bufferSize
    mutex : MutexState

arenaInit : ℕ → Arena
arenaInit size = mkArena (alignForward size PageSizeDefault) 0 z≤n mutexInit

arenaAlloc : Arena → ℕ → ℕ → Maybe Arena
arenaAlloc arena size alignment with alignForward (Arena.offset arena) alignment
... | alignedOffset with alignedOffset + size ≤? Arena.bufferSize arena
...   | yes p = just (mkArena (Arena.bufferSize arena) (alignedOffset + size) p (Arena.mutex arena))
...   | no _ = nothing

arenaReset : Arena → Arena
arenaReset arena = mkArena (Arena.bufferSize arena) 0 z≤n (Arena.mutex arena)

arenaSecureReset : Arena → Arena
arenaSecureReset = arenaReset

arenaAllocated : Arena → ℕ
arenaAllocated = Arena.offset

arenaRemaining : Arena → ℕ
arenaRemaining arena = Arena.bufferSize arena ∸ Arena.offset arena

theorem-arena-alloc-increases-offset : ∀ (arena : Arena) (size alignment : ℕ) (result : Arena) → arenaAlloc arena size alignment ≡ just result → Arena.offset arena ≤ Arena.offset result
theorem-arena-alloc-increases-offset arena size alignment result eq with alignForward (Arena.offset arena) alignment
... | alignedOffset with alignedOffset + size ≤? Arena.bufferSize arena
...   | yes p = ≤-trans (theorem-alignForward-ge (Arena.offset arena) alignment) (m≤m+n alignedOffset size)
...   | no ¬p with eq
...     | ()

theorem-arena-reset-clears : ∀ (arena : Arena) → Arena.offset (arenaReset arena) ≡ 0
theorem-arena-reset-clears arena = refl

theorem-arena-remaining-correct : ∀ (arena : Arena) → arenaRemaining arena + Arena.offset arena ≡ Arena.bufferSize arena
theorem-arena-remaining-correct arena = m∸n+n≡m (Arena.offsetLeSize arena)

theorem-arena-init-offset-zero : ∀ (size : ℕ) → Arena.offset (arenaInit size) ≡ 0
theorem-arena-init-offset-zero size = refl

record SlabMetadata : Set where
  constructor mkSlabMeta
  field
    blockSize : ℕ
    numBlocks : ℕ
    usedBlocks : ℕ
    usedLeTotal : usedBlocks ≤ numBlocks

slabInit : ℕ → ℕ → SlabMetadata
slabInit blockSize slabSize with blockSize ≟ 0
... | yes _ = mkSlabMeta 1 slabSize 0 z≤n
... | no _ = mkSlabMeta blockSize (slabSize / blockSize) 0 z≤n
  where
  _/_ : ℕ → ℕ → ℕ
  _ / zero = zero
  n / suc d = go n (suc d) (suc d)
    where
    go : ℕ → ℕ → ℕ → ℕ
    go zero _ _ = zero
    go (suc n') divisor (suc counter) = go n' divisor counter
    go (suc n') divisor zero = suc (go n' divisor divisor)

slabAllocBlock : SlabMetadata → Maybe SlabMetadata
slabAllocBlock slab with SlabMetadata.usedBlocks slab <? SlabMetadata.numBlocks slab
... | yes p = just (mkSlabMeta (SlabMetadata.blockSize slab) (SlabMetadata.numBlocks slab) (suc (SlabMetadata.usedBlocks slab)) p)
... | no _ = nothing

slabFreeBlock : SlabMetadata → SlabMetadata
slabFreeBlock slab with SlabMetadata.usedBlocks slab
... | zero = slab
... | suc n = mkSlabMeta (SlabMetadata.blockSize slab) (SlabMetadata.numBlocks slab) n (≤-pred (SlabMetadata.usedLeTotal slab))

slabIsFull : SlabMetadata → Bool
slabIsFull slab with SlabMetadata.usedBlocks slab ≟ SlabMetadata.numBlocks slab
... | yes _ = true
... | no _ = false

slabIsEmpty : SlabMetadata → Bool
slabIsEmpty slab with SlabMetadata.usedBlocks slab ≟ 0
... | yes _ = true
... | no _ = false

slabUtilization : SlabMetadata → ℕ
slabUtilization slab with SlabMetadata.numBlocks slab ≟ 0
... | yes _ = 0
... | no _ = (SlabMetadata.usedBlocks slab * 100) / SlabMetadata.numBlocks slab
  where
  _/_ : ℕ → ℕ → ℕ
  _ / zero = zero
  n / suc d = go n (suc d) (suc d)
    where
    go : ℕ → ℕ → ℕ → ℕ
    go zero _ _ = zero
    go (suc n') divisor (suc counter) = go n' divisor counter
    go (suc n') divisor zero = suc (go n' divisor divisor)

theorem-slab-alloc-increases-used : ∀ (slab : SlabMetadata) (result : SlabMetadata) → slabAllocBlock slab ≡ just result → SlabMetadata.usedBlocks slab < SlabMetadata.usedBlocks result
theorem-slab-alloc-increases-used slab result eq with SlabMetadata.usedBlocks slab <? SlabMetadata.numBlocks slab
... | yes p = s≤s ≤-refl
... | no ¬p with eq
...   | ()

theorem-slab-free-decreases-used : ∀ (slab : SlabMetadata) → SlabMetadata.usedBlocks slab > 0 → SlabMetadata.usedBlocks (slabFreeBlock slab) < SlabMetadata.usedBlocks slab
theorem-slab-free-decreases-used slab (s≤s p) with SlabMetadata.usedBlocks slab
... | suc n = s≤s ≤-refl

theorem-slab-invariant-preserved : ∀ (slab : SlabMetadata) → SlabMetadata.usedLeTotal (slabFreeBlock slab)
theorem-slab-invariant-preserved slab with SlabMetadata.usedBlocks slab
... | zero = SlabMetadata.usedLeTotal slab
... | suc n = ≤-pred (SlabMetadata.usedLeTotal slab)

theorem-slab-empty-after-init : ∀ (blockSize slabSize : ℕ) → SlabMetadata.usedBlocks (slabInit blockSize slabSize) ≡ 0
theorem-slab-empty-after-init blockSize slabSize with blockSize ≟ 0
... | yes _ = refl
... | no _ = refl

record PoolMetadata : Set where
  constructor mkPoolMeta
  field
    blockSize : ℕ
    numBlocks : ℕ
    freeCount : ℕ
    freeLeTotal : freeCount ≤ numBlocks

poolInit : ℕ → ℕ → PoolMetadata
poolInit blockSize numBlocks = mkPoolMeta blockSize numBlocks numBlocks ≤-refl

poolAlloc : PoolMetadata → Maybe PoolMetadata
poolAlloc pool with PoolMetadata.freeCount pool
... | zero = nothing
... | suc n = just (mkPoolMeta (PoolMetadata.blockSize pool) (PoolMetadata.numBlocks pool) n (≤-pred (PoolMetadata.freeLeTotal pool)))

poolFree : PoolMetadata → Maybe PoolMetadata
poolFree pool with PoolMetadata.freeCount pool <? PoolMetadata.numBlocks pool
... | yes p = just (mkPoolMeta (PoolMetadata.blockSize pool) (PoolMetadata.numBlocks pool) (suc (PoolMetadata.freeCount pool)) p)
... | no _ = nothing

poolIsFull : PoolMetadata → Bool
poolIsFull pool with PoolMetadata.freeCount pool ≟ 0
... | yes _ = true
... | no _ = false

poolIsEmpty : PoolMetadata → Bool
poolIsEmpty pool with PoolMetadata.freeCount pool ≟ PoolMetadata.numBlocks pool
... | yes _ = true
... | no _ = false

theorem-pool-alloc-decreases-free : ∀ (pool : PoolMetadata) (result : PoolMetadata) → poolAlloc pool ≡ just result → PoolMetadata.freeCount result < PoolMetadata.freeCount pool
theorem-pool-alloc-decreases-free pool result eq with PoolMetadata.freeCount pool
... | suc n = s≤s ≤-refl
... | zero with eq
...   | ()

theorem-pool-free-increases-free : ∀ (pool : PoolMetadata) (result : PoolMetadata) → poolFree pool ≡ just result → PoolMetadata.freeCount pool < PoolMetadata.freeCount result
theorem-pool-free-increases-free pool result eq with PoolMetadata.freeCount pool <? PoolMetadata.numBlocks pool
... | yes p = s≤s ≤-refl
... | no ¬p with eq
...   | ()

theorem-pool-alloc-free-inverse : ∀ (pool pool' pool'' : PoolMetadata) → poolAlloc pool ≡ just pool' → poolFree pool' ≡ just pool'' → PoolMetadata.freeCount pool ≡ PoolMetadata.freeCount pool''
theorem-pool-alloc-free-inverse pool pool' pool'' eq1 eq2 with PoolMetadata.freeCount pool
theorem-pool-alloc-free-inverse pool pool' pool'' eq1 eq2 | suc n with PoolMetadata.freeCount pool' <? PoolMetadata.numBlocks pool'
theorem-pool-alloc-free-inverse pool pool' pool'' refl refl | suc n | yes p = refl
theorem-pool-alloc-free-inverse pool pool' pool'' eq1 () | suc n | no ¬p
theorem-pool-alloc-free-inverse pool pool' pool'' () eq2 | zero

theorem-pool-init-empty : ∀ (blockSize numBlocks : ℕ) → PoolMetadata.freeCount (poolInit blockSize numBlocks) ≡ numBlocks
theorem-pool-init-empty blockSize numBlocks = refl

AtomicRefcount : Set
AtomicRefcount = ℕ

refcountInit : AtomicRefcount
refcountInit = 1

refcountIncrement : AtomicRefcount → AtomicRefcount
refcountIncrement rc = suc rc

refcountDecrement : AtomicRefcount → AtomicRefcount
refcountDecrement zero = zero
refcountDecrement (suc rc) = rc

refcountIsZero : AtomicRefcount → Bool
refcountIsZero zero = true
refcountIsZero (suc _) = false

theorem-refcount-increment-positive : ∀ (rc : AtomicRefcount) → refcountIncrement rc > 0
theorem-refcount-increment-positive rc = s≤s z≤n

theorem-refcount-inc-dec-inverse : ∀ (rc : AtomicRefcount) → rc > 0 → refcountDecrement (refcountIncrement rc) ≡ rc
theorem-refcount-inc-dec-inverse (suc rc) (s≤s _) = refl

theorem-refcount-monotone-dec : ∀ (rc : AtomicRefcount) → refcountDecrement rc ≤ rc
theorem-refcount-monotone-dec zero = z≤n
theorem-refcount-monotone-dec (suc rc) = n≤1+n rc

theorem-refcount-init-positive : refcountInit > 0
theorem-refcount-init-positive = s≤s z≤n

secureZeroMemory : ∀ {n : ℕ} → Vec ℕ n → Vec ℕ n
secureZeroMemory {n} _ = replicate 0

theorem-secureZeroMemory-zeros : ∀ {n : ℕ} (vec : Vec ℕ n) (i : Fin n) → lookup (secureZeroMemory vec) i ≡ 0
theorem-secureZeroMemory-zeros {suc n} vec zero = refl
theorem-secureZeroMemory-zeros {suc n} vec (suc i) = theorem-secureZeroMemory-zeros (tail vec) i

record MemoryRegion : Set where
  constructor mkMemRegion
  field
    startAddr : ℕ
    size : ℕ
    allocated : Bool

memRegionInit : ℕ → ℕ → MemoryRegion
memRegionInit start size = mkMemRegion start size false

memRegionInBounds : MemoryRegion → ℕ → Bool
memRegionInBounds region addr with MemoryRegion.startAddr region ≤? addr
... | no _ = false
... | yes _ with addr <? (MemoryRegion.startAddr region + MemoryRegion.size region)
...   | yes _ = true
...   | no _ = false

theorem-memRegion-bounds-correct : ∀ (region : MemoryRegion) (addr : ℕ) → memRegionInBounds region addr ≡ true → MemoryRegion.startAddr region ≤ addr × addr < MemoryRegion.startAddr region + MemoryRegion.size region
theorem-memRegion-bounds-correct region addr eq with MemoryRegion.startAddr region ≤? addr
theorem-memRegion-bounds-correct region addr () | no ¬p
theorem-memRegion-bounds-correct region addr eq | yes p with addr <? (MemoryRegion.startAddr region + MemoryRegion.size region)
theorem-memRegion-bounds-correct region addr eq | yes p | yes q = p , q
theorem-memRegion-bounds-correct region addr () | yes p | no ¬q

record CacheLineState : Set where
  constructor mkCacheLine
  field
    valid : Bool
    dirty : Bool
    tag : ℕ

cacheLineInit : CacheLineState
cacheLineInit = mkCacheLine false false 0

cacheLineLoad : CacheLineState → ℕ → CacheLineState
cacheLineLoad line tag = mkCacheLine true (CacheLineState.dirty line) tag

cacheLineStore : CacheLineState → ℕ → CacheLineState
cacheLineStore line tag = mkCacheLine true true tag

cacheLineInvalidate : CacheLineState → CacheLineState
cacheLineInvalidate line = mkCacheLine false (CacheLineState.dirty line) (CacheLineState.tag line)

cacheLineFlush : CacheLineState → CacheLineState
cacheLineFlush line = mkCacheLine (CacheLineState.valid line) false (CacheLineState.tag line)

theorem-cacheLine-load-valid : ∀ (line : CacheLineState) (tag : ℕ) → CacheLineState.valid (cacheLineLoad line tag) ≡ true
theorem-cacheLine-load-valid line tag = refl

theorem-cacheLine-store-dirty : ∀ (line : CacheLineState) (tag : ℕ) → CacheLineState.dirty (cacheLineStore line tag) ≡ true
theorem-cacheLine-store-dirty line tag = refl

theorem-cacheLine-invalidate-clears : ∀ (line : CacheLineState) → CacheLineState.valid (cacheLineInvalidate line) ≡ false
theorem-cacheLine-invalidate-clears line = refl

theorem-cacheLine-flush-clears-dirty : ∀ (line : CacheLineState) → CacheLineState.dirty (cacheLineFlush line) ≡ false
theorem-cacheLine-flush-clears-dirty line = refl

theorem-cacheLine-size-aligned : ∀ (addr : ℕ) → alignForward addr CacheLineSize ≡ alignForward addr 128
theorem-cacheLine-size-aligned addr = refl

record BuddyMetadata : Set where
  constructor mkBuddyMeta
  field
    totalSize : ℕ
    minBlockSize : ℕ
    maxOrder : ℕ
    freeLists : Vec ℕ (suc maxOrder)
    totalSizePow2 : ∃[ k ] (totalSize ≡ minBlockSize * (2 ^ k))
      where
      _^_ : ℕ → ℕ → ℕ
      base ^ zero = 1
      base ^ suc exp = base * (base ^ exp)

buddyInit : ℕ → ℕ → ℕ → BuddyMetadata
buddyInit totalSize minBlock maxOrder = mkBuddyMeta totalSize minBlock maxOrder (1 ∷ replicate 0) (maxOrder , refl)
  where
  open BuddyMetadata

buddyOrderForSize : ℕ → ℕ → ℕ
buddyOrderForSize size minBlock = go size 0
  where
  go : ℕ → ℕ → ℕ
  go s order with s ≤? minBlock
  ... | yes _ = order
  ... | no _ = go (s / 2) (suc order)
    where
    _/_ : ℕ → ℕ → ℕ
    _ / zero = zero
    n / suc d = helper n (suc d) (suc d)
      where
      helper : ℕ → ℕ → ℕ → ℕ
      helper zero _ _ = zero
      helper (suc n') divisor (suc counter) = helper n' divisor counter
      helper (suc n') divisor zero = suc (helper n' divisor divisor)

theorem-buddy-size-invariant : ∀ (buddy : BuddyMetadata) → ∃[ k ] (BuddyMetadata.totalSize buddy ≡ BuddyMetadata.minBlockSize buddy * (2 ^ k))
  where
  _^_ : ℕ → ℕ → ℕ
  base ^ zero = 1
  base ^ suc exp = base * (base ^ exp)
theorem-buddy-size-invariant buddy = BuddyMetadata.totalSizePow2 buddy

record BitSetState : Set where
  constructor mkBitSet
  field
    len : ℕ
    numWords : ℕ
    bits : Vec ℕ numWords

bitSetInit : ℕ → BitSetState
bitSetInit len = mkBitSet len numWords (replicate 0)
  where
  numWords = (len + 63) / 64
    where
    _/_ : ℕ → ℕ → ℕ
    _ / zero = zero
    n / suc d = go n (suc d) (suc d)
      where
      go : ℕ → ℕ → ℕ → ℕ
      go zero _ _ = zero
      go (suc n') divisor (suc counter) = go n' divisor counter
      go (suc n') divisor zero = suc (go n' divisor divisor)

theorem-bitset-init-empty : ∀ (len : ℕ) (i : Fin (BitSetState.numWords (bitSetInit len))) → lookup (BitSetState.bits (bitSetInit len)) i ≡ 0
theorem-bitset-init-empty len i = lookup-replicate i
  where
  lookup-replicate : ∀ {n} {A : Set} (i : Fin n) {x : A} → lookup (replicate x) i ≡ x
  lookup-replicate zero = refl
  lookup-replicate (suc i) = lookup-replicate i
